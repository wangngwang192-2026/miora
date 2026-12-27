import UIKit
import SwiftUI

@MainActor
final class ChatViewController:
    UIViewController,
    UICollectionViewDelegate {

    private let service: MuseService

    private let avatar = AvatarOverlay()

    private let composer = GlassComposer()

    private let stream = StreamStore()

    private let connectionLabel = UILabel()

    private let bottomButton = UIButton(type: .system)

    private let refresh = UIRefreshControl()

    private var conversationID: String?

    private var cursor: String?

    private var generation = UUID()

    private var loadingHistory = false

    private var messages: [String: MuseMessage] = [:]

    private var order: [String] = []

    private var followBottom = true

    private var previousHeight: CGFloat = 0

    private var activated = false
    private let titleLabel = UILabel()
    private var currentProfile: MuseProfile?

    private lazy var collection: UICollectionView = {

        let size = NSCollectionLayoutSize(
            widthDimension: .fractionalWidth(1),
            heightDimension: .estimated(72)
        )

        let item = NSCollectionLayoutItem(
            layoutSize: size
        )

        let group = NSCollectionLayoutGroup.vertical(
            layoutSize: size,
            subitems: [item]
        )

        let section = NSCollectionLayoutSection(
            group: group
        )

        let layout = UICollectionViewCompositionalLayout(
            section: section
        )

        let view = UICollectionView(
            frame: .zero,
            collectionViewLayout: layout
        )

        view.backgroundColor = .clear

        view.keyboardDismissMode = .interactive

        view.alwaysBounceVertical = true

        view.contentInsetAdjustmentBehavior = .never

        view.contentInset = UIEdgeInsets(
            top: 12,
            left: 0,
            bottom: 10,
            right: 0
        )

        view.delegate = self

        view.register(
            MessageCell.self,
            forCellWithReuseIdentifier: MessageCell.reuseID
        )

        return view
    }()

    private var dataSource:
        UICollectionViewDiffableDataSource<Int, String>!

    init(service: MuseService) {

        self.service = service

        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) {
        fatalError()
    }

    override func viewDidLoad() {

        super.viewDidLoad()

        view.backgroundColor = .systemBackground

        configureNavigation()

        configureLayout()

        configureDataSource()

        configureEvents()

        setControlsEnabled(false)
    }

    private func setControlsEnabled(_ enabled: Bool) {
        navigationItem.leftBarButtonItem?.isEnabled = enabled
        navigationItem.rightBarButtonItems?.forEach { $0.isEnabled = enabled }
        composer.isUserInteractionEnabled = enabled
    }

    func beginRestoring() {
        loadViewIfNeeded()
        receive(.connection(.connecting))
    }

    func activateSession() {
        loadViewIfNeeded()
        receive(.connection(.connected))
        if let alert = presentedViewController as? UIAlertController,
           alert.title == "暂时无法连接" {
            alert.dismiss(animated: true)
        }
        guard !activated else { return }
        activated = true
        setControlsEnabled(true)
        Task { [weak self] in await self?.initialLoad() }
    }

    private func configureNavigation() {
        titleLabel.font = .systemFont(ofSize: 17, weight: .semibold)
        titleLabel.text = "Miora"
        titleLabel.lineBreakMode = .byTruncatingTail
        let titleStack = UIStackView(arrangedSubviews: [titleLabel, connectionLabel])
        titleStack.axis = .vertical
        titleStack.alignment = .center
        navigationItem.titleView = titleStack

        navigationItem.leftBarButtonItem = UIBarButtonItem(

            image: UIImage(systemName: "line.3.horizontal"),

            style: .plain,

            target: self,

            action: #selector(showConversations)
        )

        navigationItem.rightBarButtonItems = [

            UIBarButtonItem(

                image: UIImage(systemName: "square.and.pencil"),

                style: .plain,

                target: self,

                action: #selector(newConversation)
            ),

            UIBarButtonItem(

                image: UIImage(systemName: "gearshape"),

                style: .plain,

                target: self,

                action: #selector(showSettings)
            )
        ]
    }

    private func configureLayout() {

        refresh.addTarget(
            self,
            action: #selector(loadEarlier),
            for: .valueChanged
        )

        collection.refreshControl = refresh

        connectionLabel.font = .preferredFont(
            forTextStyle: .caption1
        )

        connectionLabel.textColor = .secondaryLabel

        connectionLabel.textAlignment = .center

        connectionLabel.isHidden = true

        bottomButton.setImage(
            UIImage(
                systemName: "arrow.down.circle.fill",
                withConfiguration:
                    UIImage.SymbolConfiguration(
                        pointSize: 32
                    )
            ),
            for: .normal
        )

        bottomButton.isHidden = true

        bottomButton.addTarget(
            self,
            action: #selector(jumpToBottom),
            for: .touchUpInside
        )

        // 探针网页常驻挂载（实验版真机验证挂法）：不挂则页面不渲染，
        // 头像/名字探针永远拿不到数据。近乎透明、不抢触摸、不露面。
        if let probe = service.probeWebView {
            probe.translatesAutoresizingMaskIntoConstraints = false
            probe.alpha = 0.01
            probe.isUserInteractionEnabled = false
            view.addSubview(probe)
            NSLayoutConstraint.activate([
                probe.topAnchor.constraint(equalTo: view.topAnchor),
                probe.leadingAnchor.constraint(equalTo: view.leadingAnchor),
                probe.widthAnchor.constraint(equalToConstant: 390),
                probe.heightAnchor.constraint(equalToConstant: 700),
            ])
        }

        [collection, avatar,
         composer, bottomButton].forEach {

            $0.translatesAutoresizingMaskIntoConstraints = false

            view.addSubview($0)
        }

        let safe = view.safeAreaLayoutGuide

        NSLayoutConstraint.activate([

            collection.topAnchor.constraint(
                equalTo: safe.topAnchor
            ),

            collection.leadingAnchor.constraint(
                equalTo: view.leadingAnchor
            ),

            collection.trailingAnchor.constraint(
                equalTo: view.trailingAnchor
            ),

            collection.bottomAnchor.constraint(
                equalTo: composer.topAnchor
            ),

            avatar.topAnchor.constraint(
                equalTo: safe.topAnchor,
                constant: 8
            ),

            avatar.leadingAnchor.constraint(
                equalTo: view.leadingAnchor
            ),

            avatar.trailingAnchor.constraint(
                equalTo: view.trailingAnchor
            ),

            composer.leadingAnchor.constraint(
                equalTo: safe.leadingAnchor,
                constant: 12
            ),

            composer.trailingAnchor.constraint(
                equalTo: safe.trailingAnchor,
                constant: -12
            ),

            composer.bottomAnchor.constraint(
                equalTo: view.keyboardLayoutGuide.topAnchor,
                constant: -5
            ),

            bottomButton.trailingAnchor.constraint(
                equalTo: safe.trailingAnchor,
                constant: -12
            ),

            bottomButton.bottomAnchor.constraint(
                equalTo: composer.topAnchor,
                constant: -8
            ),

            bottomButton.widthAnchor.constraint(
                equalToConstant: 44
            ),

            bottomButton.heightAnchor.constraint(
                equalToConstant: 44
            )
        ])

        composer.onSend = { [weak self] text in
            self?.send(text)
        }
    }

    private func configureDataSource() {

        dataSource = UICollectionViewDiffableDataSource<
            Int,
            String
        >(collectionView: collection) {

            [weak self] collection, indexPath, id in

            guard let self,

                  let message = messages[id],

                  let cell = collection.dequeueReusableCell(
                    withReuseIdentifier: MessageCell.reuseID,
                    for: indexPath
                  ) as? MessageCell else {

                return nil
            }

            var showTime = true

            if indexPath.item > 0,

               indexPath.item <= order.count,

               let previous = messages[
                    order[indexPath.item - 1]
               ] {

                showTime = message.createdAt.timeIntervalSince(
                    previous.createdAt
                ) >= 300
            }

            cell.configure(

                message: message,

                showTime: showTime,

                retry: { [weak self] in
                    self?.retry(id)
                },

                mediaBuilder: { [weak self] media in

                    self?.makeMedia(
                        media,
                        conversationID: message.conversationID
                    ) ?? UIView()
                }
            )

            return cell
        }
    }

    private func configureEvents() {

        stream.onRender = { [weak self] id, text in

            guard let self,

                  var message = messages[id] else {
                return
            }

            message.text = text

            messages[id] = message

            refreshMessage(id)
        }

        stream.onGap = { [weak self] _ in

            Task {
                await self?.reconcile()
            }
        }
    }

    func receive(_ event: MuseEvent) {

        if !activated {
            guard case .connection = event else { return }
        }
        switch event {

        case .session:
            break

        case .connection(let state):

            switch state {

            case .connected:

                connectionLabel.isHidden = true

            case .connecting:

                connectionLabel.text = "连接中…"

                connectionLabel.isHidden = false

            case .failed:

                connectionLabel.text = "连接异常"

                connectionLabel.isHidden = false
            }

        case .profile(let profile):

            applyProfile(profile)

        case .task(let id, let title):

            guard id == conversationID else {
                return
            }

            avatar.setTask(title)

        case .message(let message):

            guard message.conversationID == conversationID else {
                return
            }

            upsert(message)

        case .stream(let cid, let id, let sequence, let content):

            guard cid == conversationID else {
                return
            }

            if messages[id] == nil {

                upsert(

                    MuseMessage(
                        id: id,
                        conversationID: cid,
                        role: .assistant,
                        text: "",
                        media: [],
                        createdAt: Date(),
                        delivery: .streaming
                    )
                )
            }

            stream.receive(
                id: id,
                sequence: sequence,
                content: content
            )

        case .finished(let cid, let id, let finalText):

            guard cid == conversationID else {
                return
            }

            stream.finish(
                id: id,
                finalText: finalText
            )

            messages[id]?.delivery = .delivered

            refreshMessage(id)

            if finalText == nil {

                Task {
                    await reconcile()
                }
            }

        case .failed(let cid, let id):

            guard cid == conversationID else {
                return
            }

            messages[id]?.delivery = .failed

            refreshMessage(id)
        }
    }

    private func initialLoad() async {

        do {

            let profile = try await service.profile(
                forceRefresh: false
            )

            applyProfile(profile)

            let conversations = try await service.conversations()

            if let first = conversations.first {

                await open(first.id)

            } else {

                let created = try await service.createConversation()

                await open(created.id)
            }

        } catch {

            showError("无法加载会话，请检查连接。")
        }
    }

    private func applyProfile(
        _ profile: MuseProfile,
        force: Bool = false
    ) {

        currentProfile = profile

        titleLabel.text = profile.name

        avatar.install(
            profile: profile,
            service: service,
            force: force
        )
    }

    func open(_ id: String) async {

        generation = UUID()

        let token = generation

        stream.reset()

        avatar.setTask(nil)

        conversationID = id

        cursor = nil

        messages.removeAll()

        order.removeAll()

        followBottom = true

        applySnapshot()

        do {

            try await service.openConversation(id: id)

            let page = try await service.history(
                conversationID: id,
                cursor: nil
            )

            guard token == generation else {
                return
            }

            cursor = page.previousCursor

            mergeHistory(page.messages)

            applySnapshot(scrollToEnd: true)

        } catch {

            guard token == generation else {
                return
            }

            showError("无法打开会话。")
        }
    }

    private func mergeHistory(_ values: [MuseMessage]) {

        for message in values {

            if let local = messages[message.id],
               local.delivery == .streaming {

                continue
            }

            messages[message.id] = message
        }

        order = messages.values.sorted {

            if $0.createdAt == $1.createdAt {
                return $0.id < $1.id
            }

            return $0.createdAt < $1.createdAt

        }.map(\.id)
    }

    private func reconcile() async {

        guard let id = conversationID else {
            return
        }

        let token = generation

        do {

            let page = try await service.history(
                conversationID: id,
                cursor: nil
            )

            guard token == generation else {
                return
            }

            for message in page.messages {

                if message.delivery == .delivered {

                    messages[message.id] = message
                }
            }

            mergeHistory(page.messages)

            applySnapshot(
                scrollToEnd: followBottom,
                refreshExisting: true
            )

        } catch {

            connectionLabel.text = "同步失败"

            connectionLabel.isHidden = false
        }
    }

    @objc private func loadEarlier() {

        guard !loadingHistory,

              let id = conversationID,

              let cursor else {

            refresh.endRefreshing()

            return
        }

        loadingHistory = true

        let token = generation

        let anchor = collection.indexPathsForVisibleItems
            .sorted()
            .first

        let anchorID = anchor.flatMap {
            dataSource.itemIdentifier(for: $0)
        }

        let oldY = anchor.flatMap {
            collection.layoutAttributesForItem(at: $0)?
                .frame.minY
        } ?? 0

        let oldOffset = collection.contentOffset.y

        Task { [weak self] in

            guard let self else { return }

            defer {

                loadingHistory = false

                refresh.endRefreshing()
            }

            do {

                let page = try await service.history(
                    conversationID: id,
                    cursor: cursor
                )

                guard token == generation else {
                    return
                }

                self.cursor = page.previousCursor

                mergeHistory(page.messages)

                applySnapshot {

                    guard let anchorID,

                          let path = self.dataSource.indexPath(
                            for: anchorID
                          ) else {

                        return
                    }

                    self.collection.layoutIfNeeded()

                    if let newY = self.collection
                        .layoutAttributesForItem(at: path)?
                        .frame.minY {

                        self.collection.contentOffset.y =
                            oldOffset + newY - oldY
                    }
                }

            } catch {

                showError("更早的消息加载失败。")
            }
        }
    }

    private func send(_ text: String) {

        guard let conversationID else {

            composer.restoreDraft(text)

            return
        }

        let id = UUID().uuidString

        let message = MuseMessage(

            id: id,

            conversationID: conversationID,

            role: .user,

            text: text,

            media: [],

            createdAt: Date(),

            delivery: .sending
        )

        followBottom = true

        upsert(message)

        transmit(message)
    }

    private func retry(_ id: String) {

        guard var message = messages[id],

              message.role == .user,

              message.delivery == .failed else {
            return
        }

        message.delivery = .sending

        messages[id] = message

        refreshMessage(id)

        transmit(message)
    }

    private func transmit(_ message: MuseMessage) {

        let token = generation

        Task { [weak self] in

            guard let self else { return }

            do {

                try await service.send(

                    text: message.text,

                    conversationID: message.conversationID,

                    clientMessageID: message.id
                )

                guard token == generation else {
                    return
                }

                messages[message.id]?.delivery = .delivered

                refreshMessage(message.id)

            } catch {

                guard token == generation else {
                    return
                }

                messages[message.id]?.delivery = .failed

                refreshMessage(message.id)
            }
        }
    }

    private func upsert(_ message: MuseMessage) {

        let exists = messages[message.id] != nil

        messages[message.id] = message

        if exists {

            refreshMessage(message.id)

        } else {

            order.append(message.id)

            applySnapshot(scrollToEnd: followBottom)
        }
    }

    private func applySnapshot(

        scrollToEnd: Bool = false,

        refreshExisting: Bool = false,

        completion: (@MainActor () -> Void)? = nil

    ) {

        var snapshot = NSDiffableDataSourceSnapshot<
            Int,
            String
        >()

        snapshot.appendSections([0])

        snapshot.appendItems(order)
        avatar.setMessagesVisible(!order.isEmpty)

        if refreshExisting {

            let existing = Set(
                dataSource.snapshot().itemIdentifiers
            )

            snapshot.reconfigureItems(
                order.filter { existing.contains($0) }
            )
        }

        dataSource.apply(
            snapshot,
            animatingDifferences: false
        ) { [weak self] in

            guard let self else { return }

            if scrollToEnd && followBottom {

                scrollBottom(animated: false)
            }

            completion?()
        }
    }

    private func refreshMessage(_ id: String) {

        var snapshot = dataSource.snapshot()

        guard snapshot.indexOfItem(id) != nil else {
            return
        }

        snapshot.reconfigureItems([id])

        dataSource.apply(
            snapshot,
            animatingDifferences: false
        ) { [weak self] in

            guard let self, followBottom else {
                return
            }

            scrollBottom(animated: false)
        }
    }

    override func viewDidLayoutSubviews() {

        super.viewDidLayoutSubviews()

        let height = collection.bounds.height

        if abs(previousHeight - height) > 0.5 {

            previousHeight = height

            if followBottom &&
                !collection.isDragging &&
                !collection.isDecelerating {

                scrollBottom(animated: false)
            }
        }
    }

    private func scrollBottom(animated: Bool) {

        collection.layoutIfNeeded()

        let target = max(

            -collection.adjustedContentInset.top,

            collection.contentSize.height
                - collection.bounds.height
                + collection.adjustedContentInset.bottom
        )

        collection.setContentOffset(
            CGPoint(x: 0, y: target),
            animated: animated
        )
    }

    @objc private func jumpToBottom() {

        followBottom = true

        scrollBottom(animated: true)
    }

    func scrollViewDidScroll(
        _ scrollView: UIScrollView
    ) {

        let distance = scrollView.contentSize.height
            + scrollView.adjustedContentInset.bottom
            - scrollView.bounds.height
            - scrollView.contentOffset.y

        if scrollView.isDragging ||
            scrollView.isDecelerating {

            followBottom = distance < 75
        }

        bottomButton.isHidden = distance < 160
    }

    private func makeMedia(

        _ media: MessageMedia,

        conversationID: String

    ) -> UIView {

        switch media {

        case .image(let url):

            let image = MessageImageView(
                url: url,
                service: service
            )

            image.onOpen = { [weak self] value in

                self?.present(
                    ImageViewerController(image: value),
                    animated: true
                )
            }

            return image

        case .video(let url):

            return InlinePlayerView(
                url: url,
                video: true,
                service: service
            )

        case .audio(let url):

            return InlinePlayerView(
                url: url,
                video: false,
                service: service
            )

        case .choices(let group):

            return ChoiceCard(group: group) {

                [weak self] selected in

                guard let self else {
                    throw CancellationError()
                }

                try await service.submitChoices(

                    conversationID: conversationID,

                    groupID: group.id,

                    selectedIDs: selected
                )

                await reconcile()
            }
        }
    }

    @objc private func newConversation() {

        Task {

            do {

                let conversation =
                    try await service.createConversation()

                await open(conversation.id)

            } catch {

                showError("创建会话失败。")
            }
        }
    }

    @objc private func showConversations() {

        let controller = ConversationController(
            service: service
        )

        controller.onSelect = { [weak self] id in

            Task {
                await self?.open(id)
            }
        }

        let navigation = UINavigationController(
            rootViewController: controller
        )

        present(navigation, animated: true)
    }

    @objc private func showSettings() {

        let settings = SettingsScreen(

            service: service,

            onAvatarRefresh: { [weak self] profile in

                self?.applyProfile(profile, force: true)
            }
        )

        present(
            UIHostingController(rootView: settings),
            animated: true
        )
    }

    private func showError(_ text: String) {

        guard presentedViewController == nil else {
            return
        }

        let alert = UIAlertController(
            title: "提示",
            message: text,
            preferredStyle: .alert
        )

        alert.addAction(
            UIAlertAction(
                title: "知道了",
                style: .default
            )
        )

        present(alert, animated: true)
    }
}
