import UIKit

final class ViewController: UIViewController {
    private let titleLabel = UILabel()
    private let statusLabel = UILabel()
    private let textField = UITextField()
    private let tapButton = UIButton(type: .system)
    private let footerLabel = UILabel()

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .systemBackground

        let stack = UIStackView(arrangedSubviews: [titleLabel, statusLabel, textField, tapButton, footerLabel])
        stack.axis = .vertical
        stack.spacing = 20
        stack.alignment = .fill
        stack.translatesAutoresizingMaskIntoConstraints = false

        titleLabel.text = "Smoke Test Fixture"
        titleLabel.font = .preferredFont(forTextStyle: .largeTitle)
        titleLabel.accessibilityIdentifier = "fixture.title"

        statusLabel.text = "Idle"
        statusLabel.font = .preferredFont(forTextStyle: .title2)
        statusLabel.accessibilityIdentifier = "fixture.status"

        textField.borderStyle = .roundedRect
        textField.placeholder = "Type here"
        textField.text = ""
        textField.accessibilityIdentifier = "fixture.input"
        textField.accessibilityLabel = "Fixture Input"

        tapButton.setTitle("Tap Me", for: .normal)
        tapButton.titleLabel?.font = .preferredFont(forTextStyle: .headline)
        tapButton.accessibilityIdentifier = "fixture.tap"
        tapButton.addTarget(self, action: #selector(didTapButton), for: .touchUpInside)

        footerLabel.text = "Swipe anywhere vertically to update the status label."
        footerLabel.numberOfLines = 0
        footerLabel.accessibilityIdentifier = "fixture.instructions"

        view.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.leadingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.leadingAnchor, constant: 24),
            stack.trailingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.trailingAnchor, constant: -24),
            stack.centerYAnchor.constraint(equalTo: view.centerYAnchor),
        ])

        let swipeUp = UISwipeGestureRecognizer(target: self, action: #selector(didSwipe))
        swipeUp.direction = .up
        let swipeDown = UISwipeGestureRecognizer(target: self, action: #selector(didSwipe))
        swipeDown.direction = .down
        view.addGestureRecognizer(swipeUp)
        view.addGestureRecognizer(swipeDown)
    }

    @objc private func didTapButton() {
        statusLabel.text = "Tapped"
    }

    @objc private func didSwipe() {
        statusLabel.text = "Swiped"
    }
}
