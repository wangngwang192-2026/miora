import Foundation
import UIKit
import WebKit
import Combine

/// Miora 适配器：不重写协议与登录，底层整套复用实验版已真机验证的
/// ChatModel（连接/重连/保活）+ MuseProtocolClient（Noise 协议）
/// + WebHolder（隔离容器登录取 Cookie）+ AvatarStore（真实动态头像同步）。
/// 本文件只做 MuseService 接口转译。
/// 凭据只在隔离 WKWebsiteDataStore 与内存中，不进日志/源码/Keychain 明文。
@MainActor
final class ExistingMuseAdapter: MuseService {

    var onEvent: (@MainActor (MuseEvent) -> Void)?

    var probeWebView: UIView? { web.webView }

    private let web = WebHolder()
    private let avatar = AvatarStore()
    private let model = ChatModel()
    private var bag = Set<AnyCancellable>()
    private var started = false
    private var lastProfileRevision = ""
    /// clientMessageID -> assistant messageID，避免重复消息
    private var replyIDs: [String: String] = [:]

    init() {
        model.web = web
        model.avatar = avatar
        model.$phase
            .sink { [weak self] phase in
                guard let self else { return }
                self.onEvent?(.session(self.sessionState))
                switch phase {
                case .connected:
                    self.onEvent?(.connection(.connected))
                case .connecting, .reconnecting, .checking:
                    self.onEvent?(.connection(.connecting))
                case .loggedOut:
                    break
                }
            }
            .store(in: &bag)
        model.$taskText
            .sink { [weak self] title in
                guard let self, let cid = self.model.selectedSessionId else { return }
                self.onEvent?(.task(conversationID: cid, title: title))
            }
            .store(in: &bag)
        avatar.$name
            .combineLatest(avatar.$videoURL, avatar.$image)
            .sink { [weak self] _, _, _ in
                guard let self else { return }
                let p = self.currentProfile()
                let rev = p.id + ":" + p.avatarRevision
                if rev != self.lastProfileRevision {
                    self.lastProfileRevision = rev
                    self.onEvent?(.profile(p))
                }
            }
            .store(in: &bag)
    }

    var sessionState: SessionState {
        switch model.phase {
        case .connected: return .signedIn
        case .loggedOut: return .signedOut
        case .checking, .connecting, .reconnecting: return .restoring
        }
    }

    private var client: MuseProtocolClient? { model.protocolClient }

    private func ensureStarted() {
        guard !started else { return }
        started = true
        model.start()
    }

    private func waitForPhase(timeout: TimeInterval = 35) async {
        let deadline = Date().addingTimeInterval(timeout)
        while Date() < deadline {
            if model.phase == .connected || model.phase == .loggedOut { return }
            try? await Task.sleep(nanoseconds: 300_000_000)
        }
    }

    // MARK: 登录 / 会话恢复

    func restoreSession() async throws {
        ensureStarted()
        await waitForPhase()
        if model.phase == .loggedOut {
            throw MuseProtoError.needsAuth("尚未登录")
        }
    }

    func login() async throws {
        ensureStarted()
        // 复用实验版登录方式：隔离容器网页登录，轮询 authCheck，
        // 成功自动关闭并自动连接，不接触密码。
        let presenter = Self.topViewController()
        let holder = LoginWebController(webView: web.webView)
        presenter?.present(holder, animated: true)
        defer { holder.dismiss(animated: true) }
        let deadline = Date().addingTimeInterval(600)
        while Date() < deadline {
            if holder.cancelled { throw CancellationError() }
            try? await Task.sleep(nanoseconds: 1_500_000_000)
            let snap = await web.cookieSnapshot()
            guard !snap.header.isEmpty else { continue }
            let probe = MuseProtocolClient(cookieHeader: snap.header,
                                           cookieNames: snap.names)
            if (try? await probe.authCheck()) != nil {
                web.reload()  // 登录后重载探针页，确保头像 DOM 渲染出来
                model.afterLogin()
                await waitForPhase()
                if model.phase == .connected { return }
                throw MuseProtoError.fallback("登录后连接失败，请重试")
            }
        }
        throw MuseProtoError.fallback("登录超时")
    }

    func logout() async throws {
        model.logout()
        await waitForPhase(timeout: 10)
    }

    /// 只清本机登录态与缓存，绝不调用服务器删除接口。
    func resetLocalSession() async throws {
        model.resetAccount()
        await waitForPhase(timeout: 10)
    }

    // MARK: 资料 / 头像

    private func currentProfile() -> MuseProfile {
        let name = avatar.name
        let rev = "\(name)|\(avatar.videoURL?.lastPathComponent ?? "")|\(avatar.image == nil ? 0 : 1)"
        return MuseProfile(id: "current", name: name,
                           avatarURL: avatar.videoURL, avatarRevision: rev)
    }

    func profile(forceRefresh: Bool) async throws -> MuseProfile {
        if forceRefresh {
            await avatar.refresh(from: web)
        } else {
            model.refreshAvatarNow()
        }
        return currentProfile()
    }

    func avatarView(profile: MuseProfile) async throws -> UIView {
        // 同步可能慢于首屏：重试几轮等探针网页渲染出头像，
        // 实在拿不到也给静态占位图，绝不空白（后续 profile 事件会换上真头像）。
        for attempt in 0..<6 {
            if avatar.videoURL != nil || avatar.image != nil { break }
            await avatar.refresh(from: web)
            if avatar.videoURL == nil && avatar.image == nil && attempt < 5 {
                try? await Task.sleep(nanoseconds: 4_000_000_000)
            }
        }
        // 真实动态资源：官方各状态 MP4 本地文件，AVPlayerLooper 无缝循环；
        // 无直链时 AvatarStore 已采样 60 帧拼 animatedImage。
        if let url = avatar.videoURL {
            return LoopAvatarView(url: url)
        }
        if let image = avatar.image {
            let v = UIImageView(image: image)
            v.contentMode = .scaleAspectFit
            v.backgroundColor = .clear
            v.isUserInteractionEnabled = false
            return v
        }
        let placeholder = UIImageView(
            image: UIImage(systemName: "person.crop.circle.fill"))
        placeholder.tintColor = .tertiaryLabel
        placeholder.contentMode = .scaleAspectFit
        placeholder.backgroundColor = .clear
        placeholder.isUserInteractionEnabled = false
        return placeholder
    }

    // MARK: 会话

    func conversations() async throws -> [MuseConversation] {
        if let client, let list = try? await client.sessionList() {
            return list.map {
                MuseConversation(id: $0.id, title: $0.title,
                                 updatedAt: $0.updatedAt ?? Date())
            }
        }
        return model.sessions.map {
            MuseConversation(id: $0.id, title: $0.title,
                             updatedAt: $0.updatedAt ?? Date())
        }
    }

    func createConversation() async throws -> MuseConversation {
        guard let client else { throw MuseProtoError.fallback("尚未连接") }
        let id = try await client.startSession()
        await model.refreshSessions()
        model.selectedSessionId = id
        let title = model.sessions.first { $0.id == id }?.title ?? "新会话"
        return MuseConversation(id: id, title: title, updatedAt: Date())
    }

    func renameConversation(id: String, title: String) async throws {
        guard let client else { throw MuseProtoError.fallback("尚未连接") }
        try await client.renameSession(id: id, title: title)
        await model.refreshSessions()
    }

    func openConversation(id: String) async throws {
        model.selectedSessionId = id
        if let client {
            try? await client.subscribe(sessionId: id)
        }
    }

    // MARK: 历史

    func history(conversationID: String, cursor: String?) async throws -> MessagePage {
        guard let client else { throw MuseProtoError.fallback("尚未连接") }
        // 协议只有 limit 窗口：cursor 编码为窗口大小，扩大窗口重拉更早历史。
        let limit = cursor.flatMap { Int($0) } ?? 40
        let hist = try await client.history(sessionId: conversationID, limit: limit)
        let messages = hist.enumerated().map { idx, h in
            Self.mapMessage(h, conversationID: conversationID, index: idx)
        }
        let next = hist.count >= limit && limit < 400
            ? String(min(limit * 2, 400)) : nil
        return MessagePage(messages: messages, previousCursor: next)
    }

    private static func mapMessage(_ h: MuseHistoryMessage,
                                   conversationID: String,
                                   index: Int) -> MuseMessage {
        let (text, media) = extractMedia(h.text)
        return MuseMessage(
            id: h.id.isEmpty ? "\(conversationID)-h\(index)" : h.id,
            conversationID: conversationID,
            role: h.mine ? .user : .assistant,
            text: text,
            media: media,
            createdAt: h.date ?? Date(timeIntervalSince1970: TimeInterval(index)),
            delivery: .delivered)
    }

    /// 实验版把媒体渲染进 Markdown 文本（sandbox:// 链接等），
    /// 这里拆回结构化 media，文本保留其余部分。
    static func extractMedia(_ raw: String) -> (String, [MessageMedia]) {
        var media: [MessageMedia] = []
        var text = raw
        // [[muse_options]] 选项块 -> 结构化选项卡（历史与最终回复都走这里）
        if let start = text.range(of: "[[muse_options]]"),
           let end = text.range(of: "[[/muse_options]]",
                                range: start.upperBound..<text.endIndex) {
            let body = String(text[start.upperBound..<end.lowerBound])
            let choices = body.split(separator: "\n").compactMap { line -> MuseChoice? in
                var t = line.trimmingCharacters(in: .whitespaces)
                for prefix in ["•", "-", "*", "·"] where t.hasPrefix(prefix) {
                    t = String(t.dropFirst()).trimmingCharacters(in: .whitespaces)
                }
                return t.isEmpty ? nil : MuseChoice(id: t, title: t)
            }
            if !choices.isEmpty {
                let gid = "options-" + String(abs(choices.map(\.id).joined().hashValue))
                media.append(.choices(MuseChoiceGroup(
                    id: gid, title: "请选择", choices: choices,
                    allowsMultiple: false, submitted: false)))
            }
            text.removeSubrange(start.lowerBound..<end.upperBound)
        }
        let pattern = #"!?\[[^\]]*\]\(([^)\s]+)\)"#
        if let re = try? NSRegularExpression(pattern: pattern) {
            let ns = text as NSString
            for m in re.matches(in: text, range: NSRange(location: 0, length: ns.length)).reversed() {
                let src = ns.substring(with: m.range(at: 1))
                let lower = src.lowercased()
                let ext = (lower.split(separator: "?").first.map(String.init) ?? lower)
                let url = URL(string: src) ?? URL(fileURLWithPath: src)
                if ["png", "jpg", "jpeg", "gif", "webp", "heic"].contains(where: ext.hasSuffix) {
                    media.insert(.image(url), at: 0)
                } else if ["mp4", "mov", "m4v", "webm"].contains(where: ext.hasSuffix) {
                    media.insert(.video(url), at: 0)
                } else if ["mp3", "m4a", "wav", "aac", "ogg"].contains(where: ext.hasSuffix) {
                    media.insert(.audio(url), at: 0)
                } else {
                    continue
                }
                text = (text as NSString).replacingCharacters(in: m.range, with: "")
            }
        }
        return (text.trimmingCharacters(in: .whitespacesAndNewlines), media)
    }

    // MARK: 发送 / 流式

    func send(text: String, conversationID: String,
              clientMessageID: String) async throws {
        guard let client else { throw MuseProtoError.fallback("尚未连接") }
        let replyID = replyIDs[clientMessageID] ?? (clientMessageID + "-reply")
        replyIDs[clientMessageID] = replyID
        let sequence = SequenceBox()
        onEvent?(.task(conversationID: conversationID, title: "正在思考"))
        do {
            let final = try await client.sendChat(
                text: text, sessionId: conversationID,
                onDelta: { [weak self] cumulative in
                    Task { @MainActor in
                        guard let self else { return }
                        var shown = cumulative
                        if let r = shown.range(of: "[[muse_options]]") {
                            shown = String(shown[..<r.lowerBound])
                                .trimmingCharacters(in: .whitespacesAndNewlines)
                        }
                        self.onEvent?(.stream(
                            conversationID: conversationID,
                            messageID: replyID,
                            sequence: sequence.next(),
                            content: .snapshot(shown)))
                    }
                },
                onStatus: { [weak self] code in
                    Task { @MainActor in
                        guard let self else { return }
                        if let label = ChatModel.taskLabel(for: code) {
                            self.onEvent?(.task(conversationID: conversationID,
                                                title: label))
                        }
                    }
                })
            let (clean, media) = Self.extractMedia(final)
            if !media.isEmpty {
                onEvent?(.message(MuseMessage(
                    id: replyID, conversationID: conversationID,
                    role: .assistant, text: clean, media: media,
                    createdAt: Date(), delivery: .delivered)))
            }
            onEvent?(.finished(conversationID: conversationID,
                               messageID: replyID, finalText: clean))
            onEvent?(.task(conversationID: conversationID, title: nil))
            await model.refreshSessions()
        } catch {
            onEvent?(.failed(conversationID: conversationID, messageID: replyID))
            onEvent?(.task(conversationID: conversationID, title: nil))
            throw error
        }
    }

    /// 选项提交：实验版验证过的路径是把选项文字作为一条消息发出。
    func submitChoices(conversationID: String, groupID: String,
                       selectedIDs: [String]) async throws {
        let text = selectedIDs.joined(separator: "、")
        guard !text.isEmpty else { return }
        try await send(text: text, conversationID: conversationID,
                       clientMessageID: "choice-" + groupID)
    }

    // MARK: 媒体

    func mediaURL(for source: URL) async throws -> URL {
        // 复用实验版 mediaFile：http 直下、data 解码、其余经 /fs/raw/ 拉取并缓存本地。
        if source.isFileURL { return source }
        let name = source.lastPathComponent
        if let file = await model.mediaFile(source: source.absoluteString, name: name) {
            return file
        }
        if source.scheme == "http" || source.scheme == "https" {
            return source
        }
        throw MuseProtoError.fallback("媒体加载失败")
    }

    private static func topViewController() -> UIViewController? {
        let scene = UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }.first
        var vc = scene?.windows.first { $0.isKeyWindow }?.rootViewController
        while let presented = vc?.presentedViewController { vc = presented }
        return vc
    }
}

/// 登录网页层：只在登录时露出，成功后由适配器自动关闭。
@MainActor
private final class LoginWebController: UIViewController {
    private let webView: WKWebView
    private(set) var cancelled = false

    init(webView: WKWebView) {
        self.webView = webView
        super.init(nibName: nil, bundle: nil)
        modalPresentationStyle = .fullScreen
    }

    required init?(coder: NSCoder) { fatalError() }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .systemBackground
        webView.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(webView)
        let close = UIButton(type: .system)
        close.setImage(UIImage(systemName: "xmark.circle.fill"), for: .normal)
        close.tintColor = .secondaryLabel
        close.translatesAutoresizingMaskIntoConstraints = false
        close.addTarget(self, action: #selector(cancel), for: .touchUpInside)
        view.addSubview(close)
        NSLayoutConstraint.activate([
            webView.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor),
            webView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            webView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            webView.bottomAnchor.constraint(equalTo: view.bottomAnchor),
            close.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 8),
            close.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 16),
        ])
        webView.load(URLRequest(url: URL(string: "https://muse.ai")!))
    }

    @objc private func cancel() {
        cancelled = true
        dismiss(animated: true)
    }
}

/// 流式序号盒：onDelta 在协议队列回调，保证序号单调递增。
private final class SequenceBox {
    private var value = 0
    private let lock = NSLock()
    func next() -> Int {
        lock.lock(); defer { lock.unlock() }
        let v = value; value += 1; return v
    }
}
