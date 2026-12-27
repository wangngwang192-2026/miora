import UIKit

@MainActor
final class SceneDelegate:
    UIResponder,
    UIWindowSceneDelegate {

    var window: UIWindow?

    private var coordinator: AppCoordinator?

    func scene(

        _ scene: UIScene,

        willConnectTo session: UISceneSession,

        options connectionOptions: UIScene.ConnectionOptions

    ) {

        guard let windowScene = scene as? UIWindowScene else {
            return
        }

        let window = UIWindow(windowScene: windowScene)

        self.window = window

        // 适配器复用已真机验证的协议核心，见 Core/ExistingMuseAdapter.swift

        let service: MuseService = ExistingMuseAdapter()

        let coordinator = AppCoordinator(

            window: window,

            service: service
        )

        self.coordinator = coordinator

        coordinator.start()
    }
}

