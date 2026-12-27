import UIKit
import AVFoundation

@MainActor
final class LoopAvatarView: UIView {

    override class var layerClass: AnyClass {
        AVPlayerLayer.self
    }

    private let player = AVQueuePlayer()

    private var looper: AVPlayerLooper?

    private var activeObserver: NSObjectProtocol?

    private var inactiveObserver: NSObjectProtocol?

    init(url: URL) {

        super.init(frame: .zero)

        isUserInteractionEnabled = false

        backgroundColor = .clear

        guard let surface = layer as? AVPlayerLayer else {
            return
        }

        surface.videoGravity = .resizeAspect

        surface.player = player

        player.isMuted = true

        player.automaticallyWaitsToMinimizeStalling = true

        let item = AVPlayerItem(url: url)

        looper = AVPlayerLooper(
            player: player,
            templateItem: item
        )

        activeObserver = NotificationCenter.default.addObserver(
            forName: UIApplication.didBecomeActiveNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in

            Task { @MainActor in
                self?.updatePlayback()
            }
        }

        inactiveObserver = NotificationCenter.default.addObserver(
            forName: UIApplication.willResignActiveNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in

            Task { @MainActor in
                self?.player.pause()
            }
        }
    }

    required init?(coder: NSCoder) {
        fatalError()
    }

    override func didMoveToWindow() {

        super.didMoveToWindow()

        updatePlayback()
    }

    private func updatePlayback() {

        if window != nil &&
            UIApplication.shared.applicationState == .active {

            player.play()

        } else {

            player.pause()
        }
    }

    deinit {

        if let activeObserver {
            NotificationCenter.default.removeObserver(activeObserver)
        }

        if let inactiveObserver {
            NotificationCenter.default.removeObserver(inactiveObserver)
        }

        player.pause()
    }
}

