import Foundation
import UIKit

enum SessionState: Equatable {
    case signedOut
    case restoring
    case signedIn
    case expired
}

enum LinkState: Equatable {
    case connected
    case connecting
    case failed(String)
}

struct MuseProfile: Equatable {
    let id: String
    let name: String
    let avatarURL: URL?
    let avatarRevision: String
}

struct MuseConversation: Identifiable, Hashable {
    let id: String
    var title: String
    var updatedAt: Date
}

struct MuseChoice: Identifiable, Hashable {
    let id: String
    let title: String
}

struct MuseChoiceGroup: Identifiable, Hashable {
    let id: String
    let title: String
    let choices: [MuseChoice]
    let allowsMultiple: Bool
    var submitted: Bool
}

enum MessageMedia: Hashable {
    case image(URL)
    case video(URL)
    case audio(URL)
    case choices(MuseChoiceGroup)
}

enum MessageRole: Hashable {
    case user
    case assistant
    case system
}

enum DeliveryState: Hashable {
    case sending
    case streaming
    case delivered
    case failed
}

struct MuseMessage: Identifiable, Hashable {
    var id: String
    let conversationID: String
    let role: MessageRole
    var text: String
    var media: [MessageMedia]
    let createdAt: Date
    var delivery: DeliveryState
}

struct MessagePage {
    let messages: [MuseMessage]
    let previousCursor: String?
}

enum StreamContent {
    case delta(String)
    case snapshot(String)
}

enum MuseEvent {
    case session(SessionState)
    case connection(LinkState)
    case profile(MuseProfile)
    case task(conversationID: String, title: String?)
    case message(MuseMessage)

    case stream(
        conversationID: String,
        messageID: String,
        sequence: Int,
        content: StreamContent
    )

    case finished(
        conversationID: String,
        messageID: String,
        finalText: String?
    )

    case failed(
        conversationID: String,
        messageID: String
    )
}

@MainActor
protocol MuseService: AnyObject {

    var sessionState: SessionState { get }

    var onEvent: (@MainActor (MuseEvent) -> Void)? { get set }

    /// 头像/名字探针网页层：必须常驻挂在界面层级里（近乎透明、不抢触摸），
    /// 否则页面不渲染、探针拿不到头像与名字（实验版真机验证的挂法）。
    var probeWebView: UIView? { get }

    func restoreSession() async throws

    func login() async throws

    func logout() async throws

    func resetLocalSession() async throws

    func profile(forceRefresh: Bool) async throws -> MuseProfile

    func conversations() async throws -> [MuseConversation]

    func createConversation() async throws -> MuseConversation

    func renameConversation(
        id: String,
        title: String
    ) async throws

    func openConversation(id: String) async throws

    func history(
        conversationID: String,
        cursor: String?
    ) async throws -> MessagePage

    func send(
        text: String,
        conversationID: String,
        clientMessageID: String
    ) async throws

    func submitChoices(
        conversationID: String,
        groupID: String,
        selectedIDs: [String]
    ) async throws

    func avatarView(
        profile: MuseProfile
    ) async throws -> UIView

    func mediaURL(
        for source: URL
    ) async throws -> URL
}

