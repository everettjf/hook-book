import UIKit

@main
final class AppDelegate: UIResponder, UIApplicationDelegate {}

@objc(BookHostSceneDelegate)
final class HostSceneDelegate: UIResponder, UIWindowSceneDelegate {
    var window: UIWindow?

    func scene(
        _ scene: UIScene,
        willConnectTo session: UISceneSession,
        options connectionOptions: UIScene.ConnectionOptions
    ) {
        guard let windowScene = scene as? UIWindowScene else { return }
        let window = UIWindow(windowScene: windowScene)
        window.rootViewController = HostViewController()
        window.makeKeyAndVisible()
        self.window = window
    }
}

final class HostViewController: UIViewController {
    private let request = UILabel()
    private let result = UILabel()

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .systemBackground
        request.accessibilityIdentifier = "request"
        result.accessibilityIdentifier = "result"
        request.text = "Ready"
        result.text = "No result"
        let share = UIButton(type: .system)
        share.setTitle("Share fixture text", for: .normal)
        share.addTarget(self, action: #selector(openSheet), for: .touchUpInside)
        let stack = UIStackView(arrangedSubviews: [request, share, result])
        stack.axis = .vertical
        stack.alignment = .center
        stack.spacing = 24
        stack.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            stack.centerYAnchor.constraint(equalTo: view.centerYAnchor),
        ])
    }

    @objc private func openSheet() {
        let nonce = "book-" + UUID().uuidString.prefix(8)
        request.text = nonce
        result.text = "Waiting"
        let provider = NSItemProvider(object: nonce as NSString)
        let configuration = UIActivityItemsConfiguration(itemProviders: [provider])
        let sheet = UIActivityViewController(activityItemsConfiguration: configuration)
        sheet.completionWithItemsHandler = { [weak self] activity, completed, items, _ in
            guard let self else { return }
            if !completed {
                self.result.text = activity == nil ? "Sheet dismissed" : "Action cancelled"
                return
            }
            let extensionItems = items?.compactMap { $0 as? NSExtensionItem } ?? []
            let returned = extensionItems.first?.attributedContentText?.string
            let fields = returned?.split(separator: ":") ?? []
            if fields.count == 2, fields[0] == nonce,
               let extensionPID = Int32(fields[1]), extensionPID > 0, extensionPID != getpid() {
                self.result.text = "Completed \(nonce)"
            } else {
                self.result.text = "Unexpected result \(returned ?? "nil")"
            }
        }
        present(sheet, animated: true)
    }
}
