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

                route(state)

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

                    route(service.sessionState)

                } catch {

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

        visibleState = state

        switch state {

        case .signedIn:

            let controller = ChatViewController(
                service: service
            )

            chat = controller

            let navigation = UINavigationController(
                rootViewController: controller
            )

            navigation.navigationBar.prefersLargeTitles = false

            replaceRoot(navigation)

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

            let controller = UIViewController()

            controller.view.backgroundColor = .systemBackground

            let indicator = UIActivityIndicatorView(
                style: .large
            )

            indicator.translatesAutoresizingMaskIntoConstraints = false

            controller.view.addSubview(indicator)

            NSLayoutConstraint.activate([

                indicator.centerXAnchor.constraint(
                    equalTo: controller.view.centerXAnchor
                ),

                indicator.centerYAnchor.constraint(
                    equalTo: controller.view.centerYAnchor
                )
            ])

            indicator.startAnimating()

            replaceRoot(controller)
        }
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
