import UIKit

@MainActor
final class LoginViewController: UIViewController {

    private let service: MuseService

    private let loginButton = UIButton(type: .system)

    private let indicator = UIActivityIndicatorView(
        style: .medium
    )

    private let errorLabel = UILabel()

    var onAuthenticated: (() -> Void)?

    init(service: MuseService) {

        self.service = service

        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) {
        fatalError()
    }

    override func viewDidLoad() {

        super.viewDidLoad()

        view.backgroundColor = .systemBackground

        let symbol = UIImageView(

            image: UIImage(
                systemName: "sparkles",
                withConfiguration:
                    UIImage.SymbolConfiguration(
                        pointSize: 64,
                        weight: .light
                    )
            )
        )

        symbol.contentMode = .scaleAspectFit

        symbol.tintColor = .systemIndigo

        let title = UILabel()

        title.text = "Miora"

        title.textAlignment = .center

        title.font = .systemFont(
            ofSize: 36,
            weight: .semibold
        )

        let subtitle = UILabel()

        subtitle.text = "登录你的 Muse 账号"

        subtitle.textAlignment = .center

        subtitle.font = .preferredFont(forTextStyle: .body)

        subtitle.textColor = .secondaryLabel

        loginButton.configuration = .filled()

        loginButton.configuration?.cornerStyle = .capsule

        loginButton.configuration?.title = "登录 Muse"

        loginButton.addTarget(

            self,

            action: #selector(login),

            for: .touchUpInside
        )

        errorLabel.font = .preferredFont(
            forTextStyle: .footnote
        )

        errorLabel.textColor = .systemRed

        errorLabel.numberOfLines = 0

        errorLabel.textAlignment = .center

        indicator.hidesWhenStopped = true

        let stack = UIStackView(

            arrangedSubviews: [

                symbol,

                title,

                subtitle,

                loginButton,

                indicator,

                errorLabel
            ]
        )

        stack.axis = .vertical

        stack.spacing = 18

        stack.setCustomSpacing(
            38,
            after: subtitle
        )

        stack.translatesAutoresizingMaskIntoConstraints = false

        view.addSubview(stack)

        NSLayoutConstraint.activate([

            stack.centerYAnchor.constraint(
                equalTo: view.centerYAnchor,
                constant: -20
            ),

            stack.centerXAnchor.constraint(
                equalTo: view.centerXAnchor
            ),

            stack.widthAnchor.constraint(
                equalTo: view.widthAnchor,
                multiplier: 0.78
            ),

            symbol.heightAnchor.constraint(
                equalToConstant: 90
            ),

            loginButton.heightAnchor.constraint(
                equalToConstant: 54
            )
        ])
    }

    @objc private func login() {

        loginButton.isEnabled = false

        errorLabel.text = nil

        indicator.startAnimating()

        Task { [weak self] in

            guard let self else { return }

            defer {

                loginButton.isEnabled = true

                indicator.stopAnimating()
            }

            do {

                try await service.login()

                if service.sessionState == .signedIn {

                    onAuthenticated?()
                }

            } catch {

                errorLabel.text = "登录未完成，请重新尝试。"
            }
        }
    }
}

