import UIKit

@MainActor
final class ChoiceCard: UIStackView {

    private var selected = Set<String>()

    private var buttons: [String: UIButton] = [:]

    private let submitButton = UIButton(type: .system)

    private let group: MuseChoiceGroup

    private let action: ([String]) async throws -> Void

    init(
        group: MuseChoiceGroup,
        submit: @escaping ([String]) async throws -> Void
    ) {

        self.group = group

        self.action = submit

        super.init(frame: .zero)

        axis = .vertical

        spacing = 8

        isLayoutMarginsRelativeArrangement = true

        directionalLayoutMargins = NSDirectionalEdgeInsets(
            top: 14,
            leading: 14,
            bottom: 14,
            trailing: 14
        )

        backgroundColor = .secondarySystemBackground

        layer.cornerRadius = 18

        let title = UILabel()

        title.font = .preferredFont(forTextStyle: .headline)

        title.numberOfLines = 0

        title.text = group.title

        addArrangedSubview(title)

        for choice in group.choices {

            let button = UIButton(type: .system)

            var configuration = UIButton.Configuration.tinted()

            configuration.title = choice.title

            configuration.titleLineBreakMode = .byWordWrapping

            configuration.cornerStyle = .medium

            button.configuration = configuration

            button.contentHorizontalAlignment = .leading

            button.titleLabel?.numberOfLines = 0

            button.heightAnchor.constraint(
                greaterThanOrEqualToConstant: 44
            ).isActive = true

            button.addAction(

                UIAction { [weak self] _ in

                    self?.choose(choice.id)
                },

                for: .touchUpInside
            )

            buttons[choice.id] = button

            addArrangedSubview(button)
        }

        submitButton.configuration = .filled()

        submitButton.setTitle(
            group.submitted ? "已提交" : "确认选择",
            for: .normal
        )

        submitButton.isEnabled = false

        submitButton.addTarget(
            self,
            action: #selector(submitTapped),
            for: .touchUpInside
        )

        addArrangedSubview(submitButton)

        if group.submitted {

            buttons.values.forEach {
                $0.isEnabled = false
            }
        }
    }

    required init(coder: NSCoder) {
        fatalError()
    }

    private func choose(_ id: String) {

        if group.allowsMultiple {

            if selected.contains(id) {

                selected.remove(id)

            } else {

                selected.insert(id)
            }

        } else {

            selected = [id]
        }

        for (key, button) in buttons {

            button.configuration?.image = UIImage(
                systemName: selected.contains(key)
                    ? "checkmark.circle.fill"
                    : "circle"
            )

            button.configuration?.imagePadding = 8
        }

        submitButton.isEnabled = !selected.isEmpty
    }

    @objc private func submitTapped() {

        guard !selected.isEmpty else {
            return
        }

        submitButton.isEnabled = false

        buttons.values.forEach {
            $0.isEnabled = false
        }

        let values = Array(selected)

        Task { [weak self] in

            guard let self else { return }

            do {

                try await action(values)

                submitButton.setTitle(
                    "已提交",
                    for: .normal
                )

            } catch {

                submitButton.setTitle(
                    "提交失败，重试",
                    for: .normal
                )

                submitButton.isEnabled = true

                buttons.values.forEach {
                    $0.isEnabled = true
                }
            }
        }
    }
}
