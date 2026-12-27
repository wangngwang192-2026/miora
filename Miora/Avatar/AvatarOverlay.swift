import UIKit
import Combine
import AVFoundation

@MainActor
final class AvatarOverlay: UIView {

    private let container = UIView()
    private let verticalFade = CAGradientLayer()
    private let sideFade = CAGradientLayer()
    private var videoObservation: NSKeyValueObservation?
    private var offset: CGFloat = 0
    private var messagesVisible = false
    private var opacity: CGFloat = 0.7
    private var vivid = true
    private var pendingRevision: String?

    private let taskLabel = UILabel()

    private var widthConstraint: NSLayoutConstraint!

    private var subscriptions = Set<AnyCancellable>()

    private var currentRevision: String?

    private var loadingTask: Task<Void, Never>?

    private var generation = UUID()

    override init(frame: CGRect) {

        super.init(frame: frame)

        isUserInteractionEnabled = false

        backgroundColor = .clear

        container.backgroundColor = .clear

        container.isUserInteractionEnabled = false

        container.clipsToBounds = false

        taskLabel.font = .systemFont(
            ofSize: 13,
            weight: .medium
        )

        taskLabel.textAlignment = .center

        taskLabel.textColor = .secondaryLabel

        taskLabel.numberOfLines = 2

        taskLabel.isHidden = true

        taskLabel.backgroundColor = .clear

        [container, taskLabel].forEach {

            $0.translatesAutoresizingMaskIntoConstraints = false

            addSubview($0)
        }

        widthConstraint = container.widthAnchor.constraint(
            equalTo: widthAnchor,
            multiplier: 0.8
        )

        NSLayoutConstraint.activate([

            container.topAnchor.constraint(
                equalTo: topAnchor
            ),

            container.centerXAnchor.constraint(
                equalTo: centerXAnchor
            ),

            widthConstraint,

            container.heightAnchor.constraint(
                equalTo: container.widthAnchor
            ),

            taskLabel.topAnchor.constraint(
                equalTo: container.bottomAnchor,
                constant: 4
            ),

            taskLabel.centerXAnchor.constraint(
                equalTo: centerXAnchor
            ),

            taskLabel.widthAnchor.constraint(
                lessThanOrEqualTo: widthAnchor,
                multiplier: 0.9
            ),

            taskLabel.bottomAnchor.constraint(
                equalTo: bottomAnchor
            )

        ])

        let solid = UIColor.black.cgColor
        let clear = UIColor.clear.cgColor
        verticalFade.colors = [clear, solid, solid, clear]
        verticalFade.locations = [0, 0.025, 0.74, 1]
        sideFade.startPoint = CGPoint(x: 0, y: 0.5)
        sideFade.endPoint = CGPoint(x: 1, y: 0.5)
        sideFade.colors = [clear, solid, solid, clear]
        sideFade.locations = [0, 0.075, 0.925, 1]
        verticalFade.mask = sideFade
        container.layer.mask = verticalFade
        observePreferences()
    }

    required init?(coder: NSCoder) {
        fatalError()
    }

    private func observePreferences() {

        let preferences = AvatarPreferences.shared

        preferences.$width
            .removeDuplicates()
            .sink { [weak self] value in

                guard let self else { return }

                widthConstraint.isActive = false

                widthConstraint = container.widthAnchor.constraint(
                    equalTo: widthAnchor,
                    multiplier: CGFloat(
                        min(1, max(0.5, value))
                    )
                )

                widthConstraint.isActive = true
            }
            .store(in: &subscriptions)

        preferences.$horizontalOffset.sink { [weak self] value in
            self?.offset = CGFloat(min(0.15, max(-0.15, value)))
            self?.setNeedsLayout()
        }.store(in: &subscriptions)

        preferences.$opacity.combineLatest(preferences.$vividWhenEmpty)
            .sink { [weak self] value, vivid in
                self?.opacity = CGFloat(min(1, max(0.2, value)))
                self?.vivid = vivid
                self?.updateOpacity()
            }.store(in: &subscriptions)
    }

    func setMessagesVisible(_ visible: Bool) {
        guard messagesVisible != visible else { return }
        messagesVisible = visible
        updateOpacity()
    }

    private func updateOpacity() {
        container.alpha = vivid && !messagesVisible ? 1 : opacity
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        let bounds = container.bounds
        guard bounds.width > 0, bounds.height > 0 else { return }
        // Fade at the actual aspect-fit media edge, including letterboxed clips.
        var picture = bounds
        if let video = container.subviews.first?.layer as? AVPlayerLayer,
           !video.videoRect.isEmpty {
            picture = video.videoRect
        } else if let image = (container.subviews.first as? UIImageView)?.image {
            picture = AVMakeRect(aspectRatio: image.size, insideRect: bounds)
        }
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        container.transform = CGAffineTransform(translationX: bounds.width * offset, y: 0)
        verticalFade.frame = picture
        sideFade.frame = verticalFade.bounds
        CATransaction.commit()
    }

    func install(
        profile: MuseProfile,
        service: MuseService,
        force: Bool = false
    ) {

        let revision = profile.id + ":" + profile.avatarRevision

        guard force || pendingRevision != revision else { return }
        if !force && currentRevision == revision {
            loadingTask?.cancel()
            pendingRevision = nil
            return
        }
        pendingRevision = revision

        loadingTask?.cancel()

        generation = UUID()

        let token = generation

        loadingTask = Task { [weak self] in

            do {

                let renderer = try await service.avatarView(
                    profile: profile
                )

                guard let self,
                      !Task.isCancelled,
                      token == generation else {
                    return
                }

                renderer.isUserInteractionEnabled = false

                renderer.backgroundColor = .clear

                renderer.translatesAutoresizingMaskIntoConstraints = false

                container.subviews.forEach {
                    $0.removeFromSuperview()
                }

                container.addSubview(renderer)

                NSLayoutConstraint.activate([

                    renderer.topAnchor.constraint(
                        equalTo: container.topAnchor
                    ),

                    renderer.bottomAnchor.constraint(
                        equalTo: container.bottomAnchor
                    ),

                    renderer.leadingAnchor.constraint(
                        equalTo: container.leadingAnchor
                    ),

                    renderer.trailingAnchor.constraint(
                        equalTo: container.trailingAnchor
                    )

                ])

                videoObservation = (renderer.layer as? AVPlayerLayer)?.observe(
                    \.videoRect, options: [.new]
                ) { [weak self] _, _ in
                    Task { @MainActor in self?.setNeedsLayout() }
                }
                setNeedsLayout()
                pendingRevision = nil
                currentRevision = revision

            } catch {

                guard !Task.isCancelled else { return }

                self?.currentRevision = nil

                // 失败不静默吞掉：稍后自动重试，避免头像永久空白
                try? await Task.sleep(nanoseconds: 6_000_000_000)
                guard !Task.isCancelled, token == self?.generation else { return }
                self?.install(profile: profile, service: service, force: true)
            }
        }
    }

    func setTask(_ title: String?) {

        let value = title?.trimmingCharacters(
            in: .whitespacesAndNewlines
        )

        taskLabel.text = value

        taskLabel.isHidden = value?.isEmpty ?? true
    }

    func clear() {

        generation = UUID()

        loadingTask?.cancel()

        currentRevision = nil
        pendingRevision = nil
        videoObservation = nil

        container.subviews.forEach {
            $0.removeFromSuperview()
        }

        setTask(nil)
    }

    override func point(
        inside point: CGPoint,
        with event: UIEvent?
    ) -> Bool {

        false
    }
}
