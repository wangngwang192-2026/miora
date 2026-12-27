import UIKit

@MainActor
final class ConversationController: UITableViewController {

    private let service: MuseService

    private var items: [MuseConversation] = []

    var onSelect: ((String) -> Void)?

    init(service: MuseService) {

        self.service = service

        super.init(style: .insetGrouped)
    }

    required init?(coder: NSCoder) {
        fatalError()
    }

    override func viewDidLoad() {

        super.viewDidLoad()

        title = "会话"

        navigationItem.leftBarButtonItem = UIBarButtonItem(

            barButtonSystemItem: .close,

            target: self,

            action: #selector(close)
        )

        navigationItem.rightBarButtonItem = UIBarButtonItem(

            barButtonSystemItem: .add,

            target: self,

            action: #selector(create)
        )

        refreshControl = UIRefreshControl()

        refreshControl?.addTarget(
            self,
            action: #selector(loadConversations),
            for: .valueChanged
        )

        loadConversations()
    }

    @objc private func loadConversations() {

        Task {

            defer {
                refreshControl?.endRefreshing()
            }

            do {

                items = try await service.conversations()
                    .sorted {
                        $0.updatedAt > $1.updatedAt
                    }

                tableView.reloadData()

            } catch {

                showError("加载会话失败")
            }
        }
    }

    override func tableView(

        _ tableView: UITableView,

        numberOfRowsInSection section: Int

    ) -> Int {

        items.count
    }

    override func tableView(

        _ tableView: UITableView,

        cellForRowAt indexPath: IndexPath

    ) -> UITableViewCell {

        let cell = UITableViewCell(
            style: .subtitle,
            reuseIdentifier: nil
        )

        let item = items[indexPath.row]

        cell.textLabel?.text = item.title

        cell.detailTextLabel?.text = item.updatedAt.formatted(
            date: .abbreviated,
            time: .shortened
        )

        cell.detailTextLabel?.textColor = .secondaryLabel

        cell.accessoryType = .disclosureIndicator

        return cell
    }

    override func tableView(

        _ tableView: UITableView,

        didSelectRowAt indexPath: IndexPath

    ) {

        select(items[indexPath.row].id)
    }

    override func tableView(

        _ tableView: UITableView,

        trailingSwipeActionsConfigurationForRowAt indexPath: IndexPath

    ) -> UISwipeActionsConfiguration? {

        let item = items[indexPath.row]

        let rename = UIContextualAction(

            style: .normal,

            title: "改名"

        ) { [weak self] _, _, completion in

            self?.rename(item)

            completion(true)
        }

        rename.backgroundColor = .systemBlue

        return UISwipeActionsConfiguration(
            actions: [rename]
        )
    }

    private func rename(_ item: MuseConversation) {

        let alert = UIAlertController(

            title: "修改会话名称",

            message: nil,

            preferredStyle: .alert
        )

        alert.addTextField {
            $0.text = item.title
        }

        alert.addAction(
            UIAlertAction(
                title: "取消",
                style: .cancel
            )
        )

        alert.addAction(

            UIAlertAction(
                title: "保存",
                style: .default
            ) { [weak self, weak alert] _ in

                guard let self,

                      let title = alert?.textFields?.first?
                        .text?.trimmingCharacters(
                            in: .whitespacesAndNewlines
                        ),

                      !title.isEmpty else {
                    return
                }

                Task {

                    do {

                        try await self.service.renameConversation(
                            id: item.id,
                            title: title
                        )

                        self.loadConversations()

                    } catch {

                        self.showError("改名失败")
                    }
                }
            }
        )

        present(alert, animated: true)
    }

    @objc private func create() {

        Task {

            do {

                let item = try await service.createConversation()

                select(item.id)

            } catch {

                showError("创建会话失败")
            }
        }
    }

    private func select(_ id: String) {

        let callback = onSelect

        dismiss(animated: true) {

            callback?(id)
        }
    }

    @objc private func close() {
        dismiss(animated: true)
    }

    private func showError(_ message: String) {

        let alert = UIAlertController(
            title: message,
            message: nil,
            preferredStyle: .alert
        )

        alert.addAction(
            UIAlertAction(
                title: "确定",
                style: .default
            )
        )

        present(alert, animated: true)
    }
}
