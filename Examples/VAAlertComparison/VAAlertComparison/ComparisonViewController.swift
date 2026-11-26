import VAAlert
import UIKit

enum AlertScenario: String, CaseIterable {
    case confirmation = "Confirmation"
    case destructive = "Destructive"
    case longContent = "Long content"
    case multipleActions = "Multiple actions"
    case customContent = "Custom content"

    var title: String { self == .destructive ? "Delete recording?" : "Allow notifications?" }
    var message: String {
        switch self {
        case .longContent:
            return Array(repeating: "Notifications keep you informed about activity in your selected networks. You can change this preference in Settings at any time.", count: 8).joined(separator: "\n\n")
        case .destructive: return "This recording will be permanently deleted. This action cannot be undone."
        default: return "Notifications keep you informed about activity in your selected networks."
        }
    }

    var actionTitles: [String] {
        self == .multipleActions ? ["Allow", "Remind Me Later", "Cancel"] : ["Cancel", self == .destructive ? "Delete" : "Allow"]
    }
}

@MainActor
final class ComparisonViewController: UITableViewController {
    private var scenario: AlertScenario = .confirmation
    private var style: UIUserInterfaceStyle = .unspecified
    private var category: UIContentSizeCategory?
    private var direction: UISemanticContentAttribute = .unspecified
    private var forcedBlur = false
    private var animated = true
    private var tint: UIColor = .systemBlue
    private var eventLines: [String] = []
    private var cycleTask: Task<Void, Never>?
    private let startTime = CACurrentMediaTime()
    private weak var lastTrigger: UIView?
    private let motion = MotionRecorder()
    private let statusLabel = UILabel()
    private weak var activeAlert: UIViewController?

    init() { super.init(style: .insetGrouped) }
    required init?(coder: NSCoder) { fatalError("Use init()") }

    override func viewDidLoad() {
        super.viewDidLoad()
        title = "Alert comparison"
        let titleLabel = UILabel()
        titleLabel.text = title
        titleLabel.font = .preferredFont(forTextStyle: .headline)
        titleLabel.textAlignment = .center
        statusLabel.text = "Ready"
        statusLabel.font = .preferredFont(forTextStyle: .caption1)
        statusLabel.textColor = .secondaryLabel
        statusLabel.textAlignment = .center
        statusLabel.accessibilityIdentifier = "comparison.status"
        let titleStack = UIStackView(arrangedSubviews: [titleLabel, statusLabel])
        titleStack.axis = .vertical
        navigationItem.titleView = titleStack
        tableView.accessibilityIdentifier = "comparison.controls"
        navigationItem.rightBarButtonItem = UIBarButtonItem(title: "Clear log", style: .plain, target: self, action: #selector(clearLog))
        log("Ready · iOS \(UIDevice.current.systemVersion) · \(materialDescription)")
    }

    override func numberOfSections(in tableView: UITableView) -> Int { 5 }
    override func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        [AlertScenario.allCases.count, 3, 6, 1, 1][section]
    }

    override func tableView(_ tableView: UITableView, titleForHeaderInSection section: Int) -> String? {
        ["Matching scenarios", "Present and interact", "Display and motion", "Accessibility", "Event log"][section]
    }

    override func tableView(_ tableView: UITableView, titleForFooterInSection section: Int) -> String? {
        switch section {
        case 0: return "Both alerts receive identical text, actions, and preferred action. Custom content adds an SF Symbol to the package body; Native shows the equivalent text."
        case 1: return "The sequence presents Native, then VAAlert, twice. Tap individual alerts to compare action handling."
        case 2: return "\(materialDescription). Forced blur affects VAAlert only. Appearance and text size apply to both alerts."
        case 3: return "Use Simulator Settings to enable VoiceOver, Reduce Motion, Reduce Transparency, and Increase Contrast. Compare initial focus, reading order, Escape, and restored focus. Rotate or fold Duo while an alert is open."
        default: return "Times are relative to launch. Completion callbacks and public CALayer motion samples are logged. Measurements describe this runtime; the package never reads UIKit's private alert implementation."
        }
    }

    override func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let cell = UITableViewCell(style: .subtitle, reuseIdentifier: nil)
        cell.textLabel?.numberOfLines = 0
        cell.textLabel?.adjustsFontForContentSizeCategory = true
        switch indexPath.section {
        case 0:
            let value = AlertScenario.allCases[indexPath.row]
            cell.textLabel?.text = value.rawValue
            cell.accessibilityIdentifier = "scenario.\(indexPath.row)"
            cell.accessoryType = scenario == value ? .checkmark : .none
        case 1:
            cell.textLabel?.text = ["Present Native", "Present VAAlert", cycleTask == nil ? "Run comparison sequence" : "Stop sequence"][indexPath.row]
            cell.textLabel?.textColor = .systemBlue
            cell.accessibilityTraits.insert(.button)
            cell.accessibilityIdentifier = ["present.native", "present.package", "present.sequence"][indexPath.row]
        case 2:
            switch indexPath.row {
            case 0: segments(cell, title: "Appearance", options: ["System", "Light", "Dark"], selected: style.rawValue, selector: #selector(styleChanged))
            case 1: segments(cell, title: "Text size", options: ["System", "XXX Large", "AX 3"], selected: category == nil ? 0 : category == .extraExtraExtraLarge ? 1 : 2, selector: #selector(sizeChanged))
            case 2: toggle(cell, title: "Force blur", on: forcedBlur, selector: #selector(blurChanged))
            case 3: toggle(cell, title: "Animate transitions", on: animated, selector: #selector(animationChanged))
            case 4: segments(cell, title: "Tint", options: ["Blue", "Purple", "Orange"], selected: tint == .systemBlue ? 0 : tint == .systemPurple ? 1 : 2, selector: #selector(tintChanged))
            default: segments(cell, title: "Layout direction", options: ["System", "LTR", "RTL"], selected: direction == .unspecified ? 0 : direction == .forceLeftToRight ? 1 : 2, selector: #selector(directionChanged))
            }
        case 3:
            cell.textLabel?.text = "VoiceOver: \(UIAccessibility.isVoiceOverRunning ? "On" : "Off") · Reduce Motion: \(UIAccessibility.isReduceMotionEnabled ? "On" : "Off")\nReduce Transparency: \(UIAccessibility.isReduceTransparencyEnabled ? "On" : "Off") · Contrast: \(traitCollection.accessibilityContrast == .high ? "Increased" : "Standard")"
        default:
            cell.textLabel?.text = eventLines.suffix(18).joined(separator: "\n")
            cell.textLabel?.font = .monospacedSystemFont(ofSize: 11, weight: .regular)
            cell.accessibilityIdentifier = "comparison.log"
        }
        return cell
    }

    override func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        tableView.deselectRow(at: indexPath, animated: true)
        if indexPath.section == 0 {
            scenario = AlertScenario.allCases[indexPath.row]
            tableView.reloadSections(IndexSet(integer: 0), with: .none)
        } else if indexPath.section == 1 {
            lastTrigger = tableView.cellForRow(at: indexPath)
            switch indexPath.row {
            case 0: show(native: true)
            case 1: show(native: false)
            default: runSequence()
            }
        }
    }

    private var materialDescription: String {
        if #available(iOS 26.0, *) { return "VAAlert: \(forcedBlur ? "blur" : "Liquid Glass")" }
        return "VAAlert: blur fallback"
    }

    func makeAlert(native: Bool) -> UIViewController {
        let controller: UIViewController
        if native {
            let alert = UIAlertController(title: scenario.title, message: scenario.message, preferredStyle: .alert)
            for title in scenario.actionTitles {
                let action = UIAlertAction(title: title, style: title == "Cancel" ? .cancel : title == "Delete" ? .destructive : .default) { [weak self, weak alert] _ in
                    self?.statusLabel.text = "Native: \(title)"
                    self?.log("Native action: \(title); presented=\(alert?.presentingViewController != nil)")
                }
                alert.addAction(action)
                if title == "Allow" || title == "Delete" { alert.preferredAction = action }
            }
            if scenario == .customContent, let preferred = alert.preferredAction {
                alert.addTextField { self.configureTextField($0) }
                let field = alert.textFields!.first!
                preferred.isEnabled = false
                field.addAction(UIAction { [weak field, weak preferred] _ in
                    preferred?.isEnabled = field?.text?.isEmpty == false
                }, for: .editingChanged)
            }
            controller = alert
        } else {
            var appearance = VAAlertAppearance()
            appearance.material = forcedBlur ? .blur : .automatic
            appearance.tintColor = tint
            let alert: VAAlertController
            var customField: UITextField?
            if scenario == .customContent {
                let title = label(scenario.title, style: .headline)
                title.accessibilityTraits.insert(.header)
                let symbol = UIImageView(image: UIImage(systemName: "bell.badge"))
                symbol.contentMode = .scaleAspectFit
                symbol.tintColor = tint
                symbol.heightAnchor.constraint(equalToConstant: 32).isActive = true
                symbol.isAccessibilityElement = false
                let body = UIStackView(arrangedSubviews: [symbol, label(scenario.message, style: .subheadline)])
                body.axis = .vertical
                body.spacing = 12
                let field = UITextField()
                configureTextField(field)
                field.heightAnchor.constraint(greaterThanOrEqualToConstant: 36).isActive = true
                body.addArrangedSubview(field)
                customField = field
                alert = VAAlertController(titleView: title, bodyView: body, appearance: appearance)
            } else {
                alert = VAAlertController(title: scenario.title, message: scenario.message, appearance: appearance)
            }
            for title in scenario.actionTitles {
                let action = VAAlertAction(title: title, style: title == "Cancel" ? .cancel : title == "Delete" ? .destructive : .default) { [weak self, weak alert] _ in
                    self?.statusLabel.text = "VAAlert: \(title)"
                    self?.log("VAAlert action: \(title); presented=\(alert?.presentingViewController != nil)")
                }
                alert.addAction(action)
                if title == "Allow" || title == "Delete" {
                    alert.preferredAction = action
                    if let field = customField {
                        action.isEnabled = false
                        field.addAction(UIAction { [weak field, weak action] _ in
                            action?.isEnabled = field?.text?.isEmpty == false
                        }, for: .editingChanged)
                    }
                }
            }
            controller = alert
        }
        controller.view.semanticContentAttribute = direction
        controller.view.tintColor = tint
        controller.overrideUserInterfaceStyle = style
        if #available(iOS 17.0, *), let category { controller.traitOverrides.preferredContentSizeCategory = category }
        return controller
    }

    private func show(native: Bool, completion: (() -> Void)? = nil) {
        guard activeAlert?.presentingViewController == nil else { completion?(); return }
        let alert = makeAlert(native: native)
        activeAlert = alert
        let name = native ? "Native" : "VAAlert"
        let started = CACurrentMediaTime()
        log("\(name) present requested")
        motion.begin(alert)
        present(alert, animated: animated) { [weak self] in
            self?.log("\(name) appeared: \(Int((CACurrentMediaTime() - started) * 1000)) ms")
            self?.finishMotion()
            if self?.scenario == .customContent {
                @MainActor
                func textInput(in view: UIView) -> UITextField? {
                    if let field = view as? UITextField { return field }
                    for subview in view.subviews {
                        if let field = textInput(in: subview) { return field }
                    }
                    return nil
                }
                textInput(in: alert.view)?.becomeFirstResponder()
            }
            completion?()
        }
    }

    private func runSequence() {
        if let cycleTask {
            cycleTask.cancel()
            self.cycleTask = nil
            statusLabel.text = "Sequence stopped"
            activeAlert?.dismiss(animated: animated)
            tableView.reloadData()
            return
        }
        cycleTask = Task { [weak self] in
            guard let self else { return }
            for native in [true, false, true, false] {
                guard !Task.isCancelled else { break }
                await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
                    self.show(native: native) { continuation.resume() }
                }
                try? await Task.sleep(nanoseconds: 1_500_000_000)
                guard !Task.isCancelled else { break }
                let started = CACurrentMediaTime()
                await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
                    guard let alert = self.activeAlert, alert.presentingViewController != nil else { continuation.resume(); return }
                    self.motion.begin(alert)
                    alert.dismiss(animated: self.animated) { [weak self] in
                        self?.activeAlert = nil
                        self?.log("\(native ? "Native" : "VAAlert") dismissed: \(Int((CACurrentMediaTime() - started) * 1000)) ms")
                        self?.finishMotion()
                        continuation.resume()
                    }
                }
                try? await Task.sleep(nanoseconds: 300_000_000)
            }
            cycleTask = nil
            statusLabel.text = Task.isCancelled ? "Sequence stopped" : "Sequence finished"
            log(statusLabel.text!)
            UIAccessibility.post(notification: .screenChanged, argument: lastTrigger)
            tableView.reloadData()
        }
        statusLabel.text = "Sequence running"
        tableView.reloadData()
    }

    private func finishMotion() {
        let samples = motion.end()
        if !samples.isEmpty { log("Motion: \(samples.prefix(2).joined(separator: "; ")) … \(samples.last!)") }
    }

    private func log(_ message: String) {
        eventLines.append(String(format: "%6.2f  %@", CACurrentMediaTime() - startTime, message))
        print("AlertComparison \(message)")
        if isViewLoaded { tableView.reloadSections(IndexSet(integer: 4), with: .none) }
    }

    private func label(_ text: String, style: UIFont.TextStyle) -> UILabel {
        let label = UILabel()
        label.text = text
        label.font = .preferredFont(forTextStyle: style)
        label.textAlignment = .center
        label.numberOfLines = 0
        label.adjustsFontForContentSizeCategory = true
        return label
    }

    private func configureTextField(_ field: UITextField) {
        field.placeholder = "Your name"
        field.accessibilityLabel = "Your name"
        field.borderStyle = .roundedRect
        field.returnKeyType = .done
        field.font = .preferredFont(forTextStyle: .body)
        field.adjustsFontForContentSizeCategory = true
    }

    private func segments(_ cell: UITableViewCell, title: String, options: [String], selected: Int, selector: Selector) {
        cell.textLabel?.text = title
        let control = UISegmentedControl(items: options)
        control.selectedSegmentIndex = selected
        control.accessibilityLabel = title
        control.addTarget(self, action: selector, for: .valueChanged)
        cell.accessoryView = control
    }

    private func toggle(_ cell: UITableViewCell, title: String, on: Bool, selector: Selector) {
        cell.textLabel?.text = title
        let control = UISwitch()
        control.isOn = on
        control.accessibilityLabel = title
        control.addTarget(self, action: selector, for: .valueChanged)
        cell.accessoryView = control
    }

    @objc private func clearLog() { eventLines = []; log("Log cleared") }
    @objc private func blurChanged(_ control: UISwitch) { forcedBlur = control.isOn; tableView.reloadData() }
    @objc private func animationChanged(_ control: UISwitch) { animated = control.isOn }
    @objc private func styleChanged(_ control: UISegmentedControl) {
        style = UIUserInterfaceStyle(rawValue: control.selectedSegmentIndex) ?? .unspecified
        navigationController?.overrideUserInterfaceStyle = style
    }
    @objc private func sizeChanged(_ control: UISegmentedControl) {
        category = control.selectedSegmentIndex == 0 ? nil : control.selectedSegmentIndex == 1 ? .extraExtraExtraLarge : .accessibilityExtraExtraLarge
        if #available(iOS 17.0, *) {
            if let category { traitOverrides.preferredContentSizeCategory = category }
            else { traitOverrides.remove(UITraitPreferredContentSizeCategory.self) }
        }
        tableView.reloadData()
    }
    @objc private func directionChanged(_ control: UISegmentedControl) {
        direction = [UISemanticContentAttribute.unspecified, .forceLeftToRight, .forceRightToLeft][control.selectedSegmentIndex]
    }
    @objc private func tintChanged(_ control: UISegmentedControl) { tint = [UIColor.systemBlue, .systemPurple, .systemOrange][control.selectedSegmentIndex] }
}

@MainActor
private final class MotionRecorder: NSObject {
    private var link: CADisplayLink?
    private weak var alert: UIViewController?
    private var start = 0.0
    private var samples: [String] = []

    func begin(_ alert: UIViewController) {
        link?.invalidate()
        self.alert = alert
        start = CACurrentMediaTime()
        samples = []
        let link = CADisplayLink(target: self, selector: #selector(sample))
        link.add(to: .main, forMode: .common)
        self.link = link
    }

    func end() -> [String] { link?.invalidate(); link = nil; return samples }

    @objc private func sample() {
        guard let alert else { return }
        func animatedLayers(_ layer: CALayer) -> [CALayer] {
            (layer.animationKeys()?.isEmpty == false ? [layer] : []) + (layer.sublayers ?? []).flatMap(animatedLayers)
        }
        if let layer = animatedLayers(alert.view.layer).first, let presentation = layer.presentation() {
            let elapsed = Int((CACurrentMediaTime() - start) * 1000)
            let layers = [presentation] + (alert.view.layer.sublayers ?? []).compactMap { $0.presentation() }
            let scale = layers.map { $0.transform.m11 }.first { abs($0 - 1) > 0.001 } ?? presentation.transform.m11
            samples.append("\(elapsed)ms α=\(String(format: "%.2f", presentation.opacity)) scale=\(String(format: "%.3f", scale))")
        }
    }
}
