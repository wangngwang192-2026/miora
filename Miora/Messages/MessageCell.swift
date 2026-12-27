import UIKit

@MainActor
final class MessageCell: UICollectionViewCell {

    static let reuseID = "MioraMessageCell"

    private let column = UIStackView()

    private let timeLabel = UILabel()

    private let textView = UITextView()

    private let mediaColumn = UIStackView()

    private let retryButton = UIButton(type: .system)

    private var representedID: String?

    private var previousMedia: [MessageMedia] = []

    private var retryAction: (@MainActor () -> Void)?

    override init(frame: CGRect) {

        super.init(frame: frame)

        backgroundColor = .clear

        contentView.backgroundColor = .clear

        column.axis = .vertical

        column.spacing = 8

        column.translatesAutoresizingMaskIntoConstraints = false

        mediaColumn.axis = .vertical

        mediaColumn.spacing = 10

        timeLabel.font = .preferredFont(
            forTextStyle: .caption1
        )

        timeLabel.textColor = .secondaryLabel

        timeLabel.textAlignment = .center

        textView.isEditable = false

        textView.isSelectable = true

        textView.isScrollEnabled = false

        textView.backgroundColor = .clear

        textView.textContainerInset = UIEdgeInsets(
            top: 8,
            left: 10,
            bottom: 8,
            right: 10
        )

        textView.textContainer.lineFragmentPadding = 0

        textView.layer.cornerRadius = 18

        textView.clipsToBounds = true

        retryButton.setTitle(
            "发送失败，点击重试",
            for: .normal
        )

        retryButton.tintColor = .systemRed

        retryButton.addTarget(
            self,
            action: #selector(retry),
            for: .touchUpInside
        )

        contentView.addSubview(column)

        column.addArrangedSubview(timeLabel)

        column.addArrangedSubview(textView)

        column.addArrangedSubview(mediaColumn)

        column.addArrangedSubview(retryButton)

        NSLayoutConstraint.activate([

            column.leadingAnchor.constraint(
                equalTo: contentView.leadingAnchor,
                constant: 16
            ),

            column.trailingAnchor.constraint(
                equalTo: contentView.trailingAnchor,
                constant: -16
            ),

            column.topAnchor.constraint(
                equalTo: contentView.topAnchor,
                constant: 5
            ),

            column.bottomAnchor.constraint(
                equalTo: contentView.bottomAnchor,
                constant: -5
            )
        ])
    }

    required init?(coder: NSCoder) {
        fatalError()
    }

    func configure(

        message: MuseMessage,

        showTime: Bool,

        retry: @escaping @MainActor () -> Void,

        mediaBuilder: (MessageMedia) -> UIView

    ) {

        let identityChanged = representedID != message.id

        representedID = message.id

        retryAction = retry

        timeLabel.isHidden = !showTime

        timeLabel.text = message.createdAt.formatted(
            date: .abbreviated,
            time: .shortened
        )

        retryButton.isHidden = message.delivery != .failed

        textView.isHidden = message.text.isEmpty

        textView.backgroundColor = message.role == .user
            ? UIColor.systemBlue.withAlphaComponent(0.12)
            : .clear

        if message.delivery == .streaming {

            textView.attributedText = NSAttributedString(
                string: message.text,
                attributes: [
                    .font: UIFont.preferredFont(
                        forTextStyle: .body
                    ),
                    .foregroundColor: UIColor.label
                ]
            )

        } else {

            textView.attributedText = MarkdownRenderer.render(
                message.text
            )
        }

        textView.textAlignment = message.role == .user
            ? .right
            : .natural

        if identityChanged || previousMedia != message.media {

            previousMedia = message.media

            mediaColumn.arrangedSubviews.forEach {

                mediaColumn.removeArrangedSubview($0)

                $0.removeFromSuperview()
            }

            for media in message.media {

                mediaColumn.addArrangedSubview(
                    mediaBuilder(media)
                )
            }
        }

        mediaColumn.isHidden = message.media.isEmpty
    }

    @objc private func retry() {
        retryAction?()
    }

    override func prepareForReuse() {

        super.prepareForReuse()

        representedID = nil

        retryAction = nil

        previousMedia.removeAll()

        textView.attributedText = nil

        mediaColumn.arrangedSubviews.forEach {
            $0.removeFromSuperview()
        }
    }
}
