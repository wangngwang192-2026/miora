import UIKit

@MainActor
final class AppCoordinator {

    private let window: UIWindow

    private let service: MuseService

    private weak var chat: ChatViewController?

    private var visibleState: SessionState?

    init(
        window: UIWindow,
        service: MuseService
    ) {

        self.window = window

        self.service = service
    }

    func start() {

        service.onEvent = { [weak self] event in

            guard let self else { return }

            if case .session(let state) = event {

                // @Published can notify while the previous phase is still readable.
                Task { @MainActor [weak self] in
                    guard let self else { return }
                    self.route(state == .expired ? .expired : self.service.sessionState)
                }

                return
            }

            chat?.receive(event)
        }

        if service.sessionState == .signedIn {

            route(.signedIn)

        } else {

            route(.restoring)

            Task { [weak self] in

                guard let self else { return }

                do {

                    try await service.restoreSession()

                    guard visibleState == .restoring else { return }
                    if service.sessionState == .restoring {
                        showRestoreFailure()
                    } else {
                        route(service.sessionState)
                    }

                } catch {
                    guard visibleState == .restoring else { return }

                    if service.sessionState == .expired ||
                        service.sessionState == .signedOut {

                        route(.signedOut)

                    } else {

                        showRestoreFailure()
                    }
                }
            }
        }

        window.makeKeyAndVisible()
    }

    private func route(_ state: SessionState) {

        if visibleState == state,
           window.rootViewController != nil {

            return
        }

        // The login sheet owns its transition until the session is authenticated.
        if state == .restoring && (visibleState == .signedOut || visibleState == .expired) {
            return
        }
        visibleState = state

        switch state {

        case .signedIn:

            showChat().activateSession()

        case .signedOut, .expired:

            chat = nil

            let login = LoginViewController(
                service: service
            )

            login.onAuthenticated = { [weak self] in

                self?.route(.signedIn)
            }

            replaceRoot(login)

        case .restoring:

            // Keep the same renderer and scroll position across reconnects.
            showChat().beginRestoring()
        }
    }

    private func showChat() -> ChatViewController {
        if let chat { return chat }
        let controller = ChatViewController(service: service)
        chat = controller
        replaceRoot(UINavigationController(rootViewController: controller))
        return controller
    }

    private func replaceRoot(
        _ controller: UIViewController
    ) {

        guard window.rootViewController != nil else {

            window.rootViewController = controller

            return
        }

        UIView.transition(

            with: window,

            duration: 0.22,

            options: .transitionCrossDissolve

        ) {

            self.window.rootViewController = controller
        }
    }

    private func showRestoreFailure() {

        let alert = UIAlertController(

            title: "暂时无法连接",

            message: "请检查网络后重试。",

            preferredStyle: .alert
        )

        alert.addAction(

            UIAlertAction(
                title: "重试",
                style: .default
            ) { [weak self] _ in

                self?.visibleState = nil

                self?.start()
            }
        )

        window.rootViewController?.present(
            alert,
            animated: true
        )
    }
}
