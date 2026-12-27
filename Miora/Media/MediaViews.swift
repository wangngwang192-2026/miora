import UIKit
import AVFoundation
import AVKit
import ImageIO

@MainActor
final class MessageImageView: UIImageView {

    static let cache = NSCache<NSURL, UIImage>()

    private var loading: Task<Void, Never>?

    var onOpen: (@MainActor (UIImage) -> Void)?

    init(url: URL, service: MuseService) {

        super.init(frame: .zero)

        contentMode = .scaleAspectFit

        clipsToBounds = true

        layer.cornerRadius = 16

        backgroundColor = .secondarySystemBackground

        isUserInteractionEnabled = true

        heightAnchor.constraint(
            equalToConstant: 240
        ).isActive = true

        addGestureRecognizer(

            UITapGestureRecognizer(
                target: self,
                action: #selector(open)
            )
        )

        if let cached = Self.cache.object(
            forKey: url as NSURL
        ) {

            image = cached

            return
        }

        loading = Task { [weak self] in

            do {

                let resolved = try await service.mediaURL(
                    for: url
                )

                let data: Data

                if resolved.isFileURL {

                    data = try await Task.detached {
                        try Data(contentsOf: resolved)
                    }.value

                } else {

                    let response = try await URLSession.shared.data(
                        from: resolved
                    )

                    if let http = response.1 as? HTTPURLResponse,
                       !(200...299).contains(http.statusCode) {

                        throw URLError(.badServerResponse)
                    }

                    data = response.0
                }

                guard !Task.isCancelled else {
                    return
                }

                guard let image = UIImage(data: data) else {
                    return
                }

                Self.cache.totalCostLimit = 64 * 1024 * 1024

                Self.cache.setObject(
                    image,
                    forKey: url as NSURL,
                    cost: data.count
                )

                self?.image = image

            } catch {

                guard !Task.isCancelled else {
                    return
                }

                self?.image = UIImage(
                    systemName: "photo.badge.exclamationmark"
                )
            }
        }
    }

    required init?(coder: NSCoder) {
        fatalError()
    }

    @objc private func open() {

        if let image {
            onOpen?(image)
        }
    }

    deinit {
        loading?.cancel()
    }
}

@MainActor
final class ImageViewerController:
    UIViewController,
    UIScrollViewDelegate {

    private let scroll = UIScrollView()

    private let imageView: UIImageView

    init(image: UIImage) {

        imageView = UIImageView(image: image)

        super.init(nibName: nil, bundle: nil)

        modalPresentationStyle = .fullScreen
    }

    required init?(coder: NSCoder) {
        fatalError()
    }

    override func viewDidLoad() {

        super.viewDidLoad()

        view.backgroundColor = .black

        scroll.frame = view.bounds

        scroll.autoresizingMask = [
            .flexibleWidth,
            .flexibleHeight
        ]

        scroll.minimumZoomScale = 1

        scroll.maximumZoomScale = 6

        scroll.delegate = self

        view.addSubview(scroll)

        imageView.contentMode = .scaleAspectFit

        imageView.frame = scroll.bounds

        scroll.addSubview(imageView)

        let close = UIButton(type: .system)

        close.setImage(
            UIImage(systemName: "xmark.circle.fill"),
            for: .normal
        )

        close.tintColor = .white

        close.translatesAutoresizingMaskIntoConstraints = false

        close.addTarget(
            self,
            action: #selector(dismissViewer),
            for: .touchUpInside
        )

        view.addSubview(close)

        NSLayoutConstraint.activate([

            close.trailingAnchor.constraint(
                equalTo: view.trailingAnchor,
                constant: -12
            ),

            close.topAnchor.constraint(
                equalTo: view.safeAreaLayoutGuide.topAnchor
            ),

            close.widthAnchor.constraint(equalToConstant: 44),

            close.heightAnchor.constraint(equalToConstant: 44)
        ])
    }

    func viewForZooming(
        in scrollView: UIScrollView
    ) -> UIView? {

        imageView
    }

    @objc private func dismissViewer() {
        dismiss(animated: true)
    }
}

@MainActor
final class InlinePlayerView: UIView {

    private let player = AVPlayer()

    private let videoLayer = AVPlayerLayer()

    private let playButton = UIButton(type: .system)

    private let slider = UISlider()

    private let timeLabel = UILabel()

    private var observer: Any?

    private var loading: Task<Void, Never>?

    private let video: Bool

    init(
        url: URL,
        video: Bool,
        service: MuseService
    ) {

        self.video = video

        super.init(frame: .zero)

        backgroundColor = video
            ? .black
            : .secondarySystemBackground

        clipsToBounds = true

        layer.cornerRadius = 16

        heightAnchor.constraint(
            equalToConstant: video ? 245 : 62
        ).isActive = true

        if video {

            videoLayer.player = player

            videoLayer.videoGravity = .resizeAspect

            layer.addSublayer(videoLayer)
        }

        playButton.tintColor = video
            ? .white
            : .systemBlue

        playButton.setImage(
            UIImage(systemName: "play.fill"),
            for: .normal
        )

        playButton.addTarget(
            self,
            action: #selector(toggle),
            for: .touchUpInside
        )

        slider.addTarget(
            self,
            action: #selector(seek),
            for: .touchUpInside
        )

        slider.addTarget(
            self,
            action: #selector(seek),
            for: .touchUpOutside
        )

        timeLabel.font = .monospacedDigitSystemFont(
            ofSize: 12,
            weight: .regular
        )

        timeLabel.textColor = video
            ? .white
            : .secondaryLabel

        timeLabel.text = "00:00"

        let controls = UIStackView(
            arrangedSubviews: [
                playButton,
                slider,
                timeLabel
            ]
        )

        controls.spacing = 10

        controls.alignment = .center

        controls.translatesAutoresizingMaskIntoConstraints = false

        addSubview(controls)

        NSLayoutConstraint.activate([

            controls.leadingAnchor.constraint(
                equalTo: leadingAnchor,
                constant: 10
            ),

            controls.trailingAnchor.constraint(
                equalTo: trailingAnchor,
                constant: -12
            ),

            controls.bottomAnchor.constraint(
                equalTo: bottomAnchor,
                constant: -6
            ),

            controls.heightAnchor.constraint(
                equalToConstant: 46
            ),

            playButton.widthAnchor.constraint(
                equalToConstant: 44
            ),

            timeLabel.widthAnchor.constraint(
                equalToConstant: 52
            )
        ])

        loading = Task { [weak self] in

            do {

                let resolved = try await service.mediaURL(
                    for: url
                )

                guard let self, !Task.isCancelled else {
                    return
                }

                player.replaceCurrentItem(
                    with: AVPlayerItem(url: resolved)
                )

            } catch {

                self?.timeLabel.text = "失败"
            }
        }

        observer = player.addPeriodicTimeObserver(

            forInterval: CMTime(
                seconds: 0.25,
                preferredTimescale: 600
            ),

            queue: .main

        ) { [weak self] time in

            Task { @MainActor in

                self?.update(time)
            }
        }
    }

    required init?(coder: NSCoder) {
        fatalError()
    }

    override func layoutSubviews() {

        super.layoutSubviews()

        if video {

            CATransaction.begin()

            CATransaction.setDisableActions(true)

            videoLayer.frame = bounds.inset(
                by: UIEdgeInsets(
                    top: 0,
                    left: 0,
                    bottom: 48,
                    right: 0
                )
            )

            CATransaction.commit()
        }
    }

    @objc private func toggle() {

        if player.timeControlStatus == .playing {

            player.pause()

            playButton.setImage(
                UIImage(systemName: "play.fill"),
                for: .normal
            )

        } else {

            if let duration = player.currentItem?
                .duration.seconds,
               duration.isFinite,
               player.currentTime().seconds >= duration - 0.1 {

                player.seek(to: .zero)
            }

            player.play()

            playButton.setImage(
                UIImage(systemName: "pause.fill"),
                for: .normal
            )
        }
    }

    @objc private func seek() {

        player.seek(
            to: CMTime(
                seconds: Double(slider.value),
                preferredTimescale: 600
            )
        )
    }

    private func update(_ time: CMTime) {

        guard let duration = player.currentItem?
            .duration.seconds,

            duration.isFinite,

            duration > 0,

            time.seconds.isFinite else {
                return
            }

        slider.maximumValue = Float(duration)

        if !slider.isTracking {

            slider.value = Float(time.seconds)
        }

        let seconds = max(0, Int(time.seconds))

        timeLabel.text = String(
            format: "%02d:%02d",
            seconds / 60,
            seconds % 60
        )

        if time.seconds >= duration - 0.1 {

            playButton.setImage(
                UIImage(systemName: "play.fill"),
                for: .normal
            )
        }
    }

    override func didMoveToWindow() {

        super.didMoveToWindow()

        if window == nil {

            player.pause()

            playButton.setImage(
                UIImage(systemName: "play.fill"),
                for: .normal
            )
        }
    }

    deinit {

        loading?.cancel()

        player.pause()

        if let observer {
            player.removeTimeObserver(observer)
        }
    }
}
