import UIKit
import Combine

@MainActor
final class AvatarOverlay: UIView {

    private let container = UIView()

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

        preferences.$opacity
            .removeDuplicates()
            .sink { [weak self] value in

                self?.container.alpha = CGFloat(
                    min(1, max(0.2, value))
                )
            }
            .store(in: &subscriptions)
    }

    func install(
        profile: MuseProfile,
        service: MuseService,
        force: Bool = false
    ) {

        let revision = profile.id + ":" + profile.avatarRevision

        guard force || currentRevision != revision else {
            return
        }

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
