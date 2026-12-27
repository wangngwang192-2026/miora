import UIKit

@MainActor
final class GlassComposer:
    UIVisualEffectView,
    UITextViewDelegate {

    let input = UITextView()

    private let sendButton = UIButton(type: .system)

    private let placeholder = UILabel()

    private var inputHeight: NSLayoutConstraint!

    var onSend: (@MainActor (String) -> Void)?

    init() {

        super.init(
            effect: UIBlurEffect(
                style: .systemUltraThinMaterial
            )
        )

        layer.cornerRadius = 25

        layer.cornerCurve = .continuous

        clipsToBounds = true

        layer.borderWidth = 0.5

        layer.borderColor = UIColor.white
            .withAlphaComponent(0.24)
            .cgColor

        input.backgroundColor = .clear

        input.font = .preferredFont(forTextStyle: .body)

        input.adjustsFontForContentSizeCategory = true

        input.textContainerInset = UIEdgeInsets(
            top: 9,
            left: 0,
            bottom: 9,
            right: 0
        )

        input.textContainer.lineFragmentPadding = 0

        input.delegate = self

        input.isScrollEnabled = false

        input.returnKeyType = .default

        placeholder.text = "输入消息…"

        placeholder.textColor = .placeholderText

        placeholder.font = input.font

        placeholder.isUserInteractionEnabled = false

        sendButton.setImage(

            UIImage(
                systemName: "arrow.up.circle.fill",
                withConfiguration:
                    UIImage.SymbolConfiguration(
                        pointSize: 32,
                        weight: .semibold
                    )
            ),

            for: .normal
        )

        sendButton.accessibilityLabel = "发送消息"

        sendButton.isEnabled = false

        sendButton.addTarget(
            self,
            action: #selector(send),
            for: .touchUpInside
        )

        [input, placeholder, sendButton].forEach {

            $0.translatesAutoresizingMaskIntoConstraints = false

            contentView.addSubview($0)
        }

        inputHeight = input.heightAnchor.constraint(
            equalToConstant: 40
        )

        NSLayoutConstraint.activate([

            input.leadingAnchor.constraint(
                equalTo: contentView.leadingAnchor,
                constant: 17
            ),

            input.topAnchor.constraint(
                equalTo: contentView.topAnchor,
                constant: 5
            ),

            input.bottomAnchor.constraint(
                equalTo: contentView.bottomAnchor,
                constant: -5
            ),

            input.trailingAnchor.constraint(
                equalTo: sendButton.leadingAnchor,
                constant: -8
            ),

            inputHeight,

            placeholder.leadingAnchor.constraint(
                equalTo: input.leadingAnchor
            ),

            placeholder.topAnchor.constraint(
                equalTo: input.topAnchor,
                constant: 9
            ),

            sendButton.trailingAnchor.constraint(
                equalTo: contentView.trailingAnchor,
                constant: -5
            ),

            sendButton.bottomAnchor.constraint(
                equalTo: contentView.bottomAnchor,
                constant: -3
            ),

            sendButton.widthAnchor.constraint(
                equalToConstant: 44
            ),

            sendButton.heightAnchor.constraint(
                equalToConstant: 44
            )

        ])
    }

    required init?(coder: NSCoder) {
        fatalError()
    }

    func textViewDidChange(_ textView: UITextView) {

        placeholder.isHidden = !textView.text.isEmpty

        sendButton.isEnabled = !textView.text
            .trimmingCharacters(
                in: .whitespacesAndNewlines
            )
            .isEmpty

        guard textView.bounds.width > 0 else {
            return
        }

        let target = textView.sizeThatFits(

            CGSize(
                width: textView.bounds.width,
                height: .greatestFiniteMagnitude
            )
        )

        let height = min(
            132,
            max(40, ceil(target.height))
        )

        inputHeight.constant = height

        textView.isScrollEnabled = target.height > 132

        superview?.setNeedsLayout()
    }

    @objc private func send() {

        guard input.markedTextRange == nil else {
            return
        }

        let text = input.text.trimmingCharacters(
            in: .whitespacesAndNewlines
        )

        guard !text.isEmpty else {
            return
        }

        onSend?(text)

        input.text = ""

        textViewDidChange(input)

        UIImpactFeedbackGenerator(
            style: .light
        ).impactOccurred()
    }

    func restoreDraft(_ text: String) {

        input.text = text

        textViewDidChange(input)
    }
}
