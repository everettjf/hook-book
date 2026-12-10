import UIKit

@objc(BookFixtureAction)
final class ActionViewController: UIViewController {
    private let input = UILabel()
    private var nonce: String?

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .systemBackground
        input.accessibilityIdentifier = "extension-input"
        input.text = "Reading input"
        let complete = UIButton(type: .system)
        complete.setTitle("Complete fixture action", for: .normal)
        complete.addTarget(self, action: #selector(completeAction), for: .touchUpInside)
        let cancel = UIButton(type: .system)
        cancel.setTitle("Cancel fixture action", for: .normal)
        cancel.addTarget(self, action: #selector(cancelAction), for: .touchUpInside)
        let stack = UIStackView(arrangedSubviews: [input, complete, cancel])
        stack.axis = .vertical
        stack.alignment = .center
        stack.spacing = 24
        stack.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            stack.centerYAnchor.constraint(equalTo: view.centerYAnchor),
        ])

        let item = extensionContext?.inputItems.first as? NSExtensionItem
        guard let provider = item?.attachments?.first,
              provider.canLoadObject(ofClass: NSString.self) else {
            input.text = "Missing text input"
            return
        }
        provider.loadObject(ofClass: NSString.self) { [weak self] object, _ in
            DispatchQueue.main.async {
                let text = object as? String
                guard let self, let text, text.hasPrefix("book-") else {
                    self?.input.text = "Unexpected text input"
                    return
                }
                self.nonce = text
                self.input.text = text
            }
        }
    }

    @objc private func completeAction() {
        guard let nonce else { return }
        let result = NSExtensionItem()
        result.attributedContentText = NSAttributedString(string: "\(nonce):\(getpid())")
        extensionContext?.completeRequest(returningItems: [result])
    }

    @objc private func cancelAction() {
        guard nonce != nil else { return }
        extensionContext?.cancelRequest(withError: NSError(domain: "org.hookbook.extensionlab", code: 7))
    }
}
