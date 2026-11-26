import UIKit
internal import VAAlertPlatform

/// A custom alert, presented like UIAlertController, with replaceable title, body,
/// and action views. Subclass it to define presets whose initializers take handlers.
@MainActor
open class VAAlertController: UIViewController {
    public enum Content {
        case text(String)
        /// The view must support Auto Layout sizing at a constrained width.
        case view(UIView)
        /// Keeps child-controller containment, including UIHostingController, intact.
        case viewController(UIViewController)
    }

    /// Replacing content updates a visible alert and detaches the previous child controller.
    public var titleContent: Content? {
        didSet {
            super.title = text(in: titleContent)
            replaceContent(oldValue, isTitle: true)
        }
    }
    public var bodyContent: Content? {
        didSet { replaceContent(oldValue, isTitle: false) }
    }

    /// The text title. Assigning a string replaces a custom title; nil removes it.
    open override var title: String? {
        get { text(in: titleContent) }
        set { titleContent = newValue.map(Content.text) }
    }

    /// The text message. Assigning a string replaces a custom body; nil removes it.
    public var message: String? {
        get { text(in: bodyContent) }
        set { bodyContent = newValue.map(Content.text) }
    }
    public let appearance: VAAlertAppearance
    /// Insertion order. Cancel's visual position follows the current action axis.
    public private(set) var actions: [VAAlertAction] = []
    /// Add the action to this alert first. Unattached or foreign actions are ignored.
    public var preferredAction: VAAlertAction? {
        get { storedPreferredAction }
        set {
            guard newValue == nil || newValue?.owner === self else { return }
            storedPreferredAction = newValue
            refreshActions()
        }
    }
    /// When enabled, a background tap invokes the enabled cancel action, if present.
    public var dismissesOnBackgroundTap = false

    private let dimmingView = UIControl()
    private let cardView = UIView()
    private let effectView = UIVisualEffectView()
    private let scrollView = UIScrollView()
    private let contentStack = UIStackView()
    private let actionScrollView = UIScrollView()
    private let actionStack = UIStackView()
    private var actionButtons: [UIButton] = []
    private var storedPreferredAction: VAAlertAction?
    private var installedTitleView: UIView?
    private var installedBodyView: UIView?
    private var textLabels: [(UILabel, Bool)] = []
    private var keyboardScreenFrame: CGRect = .null
    private var keyboardFrame: CGRect {
        guard !keyboardScreenFrame.isNull, let window = viewIfLoaded?.window else { return .null }
        // Reproject on every layout: folds, rotation, and window resizing can change
        // this view's coordinates without sending another keyboard notification.
        return view.convert(keyboardScreenFrame, from: window.screen.coordinateSpace)
    }
    private var keyboardRecoveryScheduled = false
    private var isPerformingAction = false
    private let alertTransition = VAAlertTransition()
    private weak var previousAccessibilityFocus: AnyObject?
    private var hasCapturedAccessibilityFocus = false
    var accessibility = VAAlertAccessibility()

    var transitionCard: UIView { cardView }
    var transitionDimming: UIView { dimmingView }

    public init(
        titleContent: Content? = nil,
        bodyContent: Content? = nil,
        appearance: VAAlertAppearance? = nil
    ) {
        self.titleContent = titleContent
        self.bodyContent = bodyContent
        self.appearance = appearance ?? VAAlertAppearance()
        super.init(nibName: nil, bundle: nil)
        super.title = text(in: titleContent)
        modalPresentationStyle = .custom
        transitioningDelegate = alertTransition
    }

    public convenience init(title: String?, message: String?, appearance: VAAlertAppearance? = nil) {
        self.init(titleContent: title.map(Content.text), bodyContent: message.map(Content.text), appearance: appearance)
    }

    public convenience init(title: String?, bodyView: UIView, appearance: VAAlertAppearance? = nil) {
        self.init(titleContent: title.map(Content.text), bodyContent: .view(bodyView), appearance: appearance)
    }

    public convenience init(titleView: UIView, message: String?, appearance: VAAlertAppearance? = nil) {
        self.init(titleContent: .view(titleView), bodyContent: message.map(Content.text), appearance: appearance)
    }

    public convenience init(titleView: UIView?, bodyView: UIView?, appearance: VAAlertAppearance? = nil) {
        self.init(titleContent: titleView.map(Content.view), bodyContent: bodyView.map(Content.view), appearance: appearance)
    }

    @available(*, unavailable)
    public required init?(coder: NSCoder) {
        fatalError("Use init(titleContent:bodyContent:appearance:)")
    }

    /// Appends an action. Each action may belong to only one alert, and each alert
    /// may have at most one cancel action, matching UIKit's ownership contract.
    public func addAction(_ action: VAAlertAction) {
        precondition(action.owner == nil, "An action can belong to only one alert")
        precondition(action.style != .cancel || !actions.contains { $0.style == .cancel }, "An alert can have only one cancel action")
        action.owner = self
        actions.append(action)
        if isViewLoaded { installButton(for: action) }
        viewIfLoaded?.setNeedsLayout()
    }

    open override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .clear
        view.accessibilityViewIsModal = true
        dimmingView.backgroundColor = appearance.dimmingColor
        dimmingView.isAccessibilityElement = false
        dimmingView.accessibilityElementsHidden = true
        dimmingView.addTarget(self, action: #selector(backgroundTapped), for: .touchUpInside)
        view.addSubview(dimmingView)
        view.addSubview(cardView)
        cardView.accessibilityIdentifier = "glassAlert.card"
        cardView.layer.cornerRadius = appearance.cornerRadius
        cardView.layer.cornerCurve = .continuous
        cardView.layer.shadowColor = UIColor.black.cgColor
        cardView.layer.shadowOpacity = 0.12
        cardView.layer.shadowRadius = 24
        cardView.layer.shadowOffset = CGSize(width: 0, height: 8)
        effectView.clipsToBounds = true
        effectView.layer.cornerRadius = appearance.cornerRadius
        effectView.layer.cornerCurve = .continuous
        cardView.addSubview(effectView)
        effectView.contentView.addSubview(scrollView)
        effectView.contentView.addSubview(actionScrollView)
        actionScrollView.addSubview(actionStack)
        actionScrollView.contentInsetAdjustmentBehavior = .never
        scrollView.contentInsetAdjustmentBehavior = .never
        scrollView.alwaysBounceVertical = false
        contentStack.axis = .vertical
        contentStack.spacing = appearance.contentSpacing
        contentStack.translatesAutoresizingMaskIntoConstraints = false
        scrollView.addSubview(contentStack)
        NSLayoutConstraint.activate([
            contentStack.leadingAnchor.constraint(equalTo: scrollView.contentLayoutGuide.leadingAnchor),
            contentStack.trailingAnchor.constraint(equalTo: scrollView.contentLayoutGuide.trailingAnchor),
            contentStack.topAnchor.constraint(equalTo: scrollView.contentLayoutGuide.topAnchor),
            contentStack.bottomAnchor.constraint(equalTo: scrollView.contentLayoutGuide.bottomAnchor),
            contentStack.widthAnchor.constraint(equalTo: scrollView.frameLayoutGuide.widthAnchor),
        ])
        install(titleContent, isTitle: true)
        install(bodyContent, isTitle: false)
        actionStack.spacing = appearance.actionSpacing
        actions.forEach(installButton)
        updateMaterial()
        updateFonts()
        let center = NotificationCenter.default
        center.addObserver(self, selector: #selector(accessibilityChanged), name: UIAccessibility.reduceTransparencyStatusDidChangeNotification, object: nil)
        center.addObserver(self, selector: #selector(accessibilityChanged), name: UIContentSizeCategory.didChangeNotification, object: nil)
        center.addObserver(self, selector: #selector(keyboardChanged), name: UIResponder.keyboardWillChangeFrameNotification, object: nil)
        center.addObserver(self, selector: #selector(keyboardChanged), name: UIResponder.keyboardWillHideNotification, object: nil)
    }

    open override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        view.accessibilityViewIsModal = true
        keyboardScreenFrame = .null
        isPerformingAction = false
        refreshActions()
        if !hasCapturedAccessibilityFocus {
            // A nil or deallocated target still counts as captured for this presentation.
            hasCapturedAccessibilityFocus = true
            previousAccessibilityFocus = accessibility.focusedElement()
        }
    }

    open override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        // UIKit can reset this between presentations on older systems.
        view.accessibilityViewIsModal = true
        if !containsFirstResponder(in: view) { becomeFirstResponder() }
        accessibility.screenChanged(firstAccessibleElement(in: contentStack) ?? actionStack.arrangedSubviews.first)
    }

    open override func viewDidDisappear(_ animated: Bool) {
        super.viewDidDisappear(animated)
        if isBeingDismissed || presentingViewController == nil {
            let returnTarget = previousAccessibilityFocus
            previousAccessibilityFocus = nil
            hasCapturedAccessibilityFocus = false
            accessibility.screenChanged(returnTarget)
        }
    }

    open override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        dimmingView.frame = view.bounds
        var region = presentationRegion()
        if !keyboardFrame.isNull {
            let hasContent = !contentStack.arrangedSubviews.isEmpty
            let minimumSize = CGSize(
                width: appearance.contentInsets.left + appearance.contentInsets.right + 44 + appearance.screenMargin * 2,
                height: appearance.contentInsets.top + appearance.contentInsets.bottom + appearance.screenMargin * 2
                    + (actions.isEmpty ? 0 : appearance.minimumActionHeight)
                    + (hasContent ? 44 + (actions.isEmpty ? 0 : appearance.contentToActionSpacing) : 0)
            )
            region = VAAlertLayout.keyboardRegion(
                preferred: region, alternatives: keyboardFallbackRegions(),
                avoiding: keyboardFrame, minimumSize: minimumSize
            )
        }
        let margin = min(appearance.screenMargin, min(region.width, region.height) / 4)
        region = region.insetBy(dx: margin, dy: margin)
        guard region.width > 0, region.height > 0 else {
            // Never leave a stale, interactive card underneath an occluding keyboard.
            cardView.isHidden = true
            recoverKeyboardSpaceIfNeeded()
            return
        }
        cardView.isHidden = false
        let insets = appearance.contentInsets
        let width = min(appearance.preferredWidth, region.width)
        let contentWidth = max(1, width - insets.left - insets.right)
        let textInset = min(appearance.textHorizontalInset, contentWidth / 4)
        let textWidth = max(1, contentWidth - textInset * 2)
        updateActionAxis(width: contentWidth)
        let naturalActionHeight = actions.isEmpty ? 0 : actionStack.systemLayoutSizeFitting(
            CGSize(width: contentWidth, height: UIView.layoutFittingCompressedSize.height),
            withHorizontalFittingPriority: .required, verticalFittingPriority: .fittingSizeLevel
        ).height
        let actionHeight = min(naturalActionHeight, max(0, (region.height - insets.top - insets.bottom) / 2))
        let contentHeight = contentStack.systemLayoutSizeFitting(
            CGSize(width: textWidth, height: UIView.layoutFittingCompressedSize.height),
            withHorizontalFittingPriority: .required, verticalFittingPriority: .fittingSizeLevel
        ).height
        let gap = actions.isEmpty || contentStack.arrangedSubviews.isEmpty ? 0 : appearance.contentToActionSpacing
        let height = min(region.height, insets.top + contentHeight + gap + actionHeight + insets.bottom)
        let frame = CGRect(x: region.midX - width / 2, y: region.midY - height / 2, width: width, height: height)
        // Keep layout valid while the presentation layer animates the card's scale.
        cardView.bounds = CGRect(origin: .zero, size: frame.size)
        cardView.center = CGPoint(x: frame.midX, y: frame.midY)
        effectView.frame = cardView.bounds
        let viewportHeight = max(0, height - insets.top - gap - actionHeight - insets.bottom)
        scrollView.frame = CGRect(x: insets.left + textInset, y: insets.top, width: textWidth, height: viewportHeight)
        actionScrollView.frame = CGRect(x: insets.left, y: height - insets.bottom - actionHeight, width: contentWidth, height: actionHeight)
        actionStack.frame = CGRect(x: 0, y: 0, width: contentWidth, height: naturalActionHeight)
        actionScrollView.contentSize = actionStack.bounds.size
        actionScrollView.isScrollEnabled = naturalActionHeight > actionHeight
        scrollView.isScrollEnabled = contentHeight > viewportHeight
        cardView.layer.shadowPath = UIBezierPath(roundedRect: cardView.bounds, cornerRadius: appearance.cornerRadius).cgPath
    }

    /// Override to supply a different placement policy, e.g. an app-specific pane.
    /// Active division regions already include the system's interactive margins.
    open func presentationRegion() -> CGRect {
        let safeBounds = view.bounds.inset(by: view.safeAreaInsets)
        return VAAlertLayout.usableRegion(in: safeBounds, divisions: divisionFrames())
    }

    /// Used only when the preferred pane cannot fit content and an action above the keyboard.
    /// Override alongside presentationRegion() to restrict fallback placement in your app.
    open func keyboardFallbackRegions() -> [CGRect] {
        VAAlertLayout.unoccludedRegions(in: view.bounds.inset(by: view.safeAreaInsets), excluding: divisionFrames())
    }

    private func divisionFrames() -> [CGRect] {
        VAAlertDivisionFramesForView(view).map(\.cgRectValue)
    }

    /// Override to supply branded or fully custom buttons. The controller wires
    /// touchUpInside and mirrors the action's enabled state automatically.
    open func makeButton(for action: VAAlertAction) -> UIButton {
        let button = UIButton(type: .system)
        var configuration = UIButton.Configuration.filled()
        configuration.title = action.title
        configuration.cornerStyle = .capsule
        configuration.contentInsets = NSDirectionalEdgeInsets(top: 12, leading: 12, bottom: 12, trailing: 12)
        button.configuration = configuration
        return button
    }

    /// Override alongside makeButton to preserve a custom button's styling when
    /// Dynamic Type, preferredAction, tintColor, or isEnabled changes.
    open func updateButton(_ button: UIButton, for action: VAAlertAction) {
        guard var configuration = button.configuration else { return }
        let preferred = action === preferredAction
        let accent = action.tintColor ?? (action.style == .destructive ? .systemRed : appearance.tintColor)
        configuration.baseBackgroundColor = preferred ? accent : action.tintColor?.withAlphaComponent(0.14) ?? .systemFill
        configuration.baseForegroundColor = preferred ? .white : action.tintColor ?? (action.style == .destructive ? .systemRed : .label)
        let baseFont: UIFont
        if preferred {
            let descriptor = appearance.actionFont.fontDescriptor
            var traits = descriptor.object(forKey: .traits) as? [UIFontDescriptor.TraitKey: Any] ?? [:]
            let weight = traits[.weight] as? CGFloat ?? UIFont.Weight.regular.rawValue
            traits[.weight] = max(weight, UIFont.Weight.semibold.rawValue)
            baseFont = UIFont(descriptor: descriptor.addingAttributes([.traits: traits]), size: appearance.actionFont.pointSize)
        } else {
            baseFont = appearance.actionFont
        }
        let font = UIFontMetrics(forTextStyle: .body).scaledFont(for: baseFont, compatibleWith: traitCollection)
        configuration.titleTextAttributesTransformer = UIConfigurationTextAttributesTransformer { attributes in
            var attributes = attributes
            attributes.font = font
            return attributes
        }
        button.configuration = configuration
    }

    open override var keyCommands: [UIKeyCommand]? {
        [
            UIKeyCommand(input: UIKeyCommand.inputEscape, modifierFlags: [], action: #selector(escapePressed)),
            UIKeyCommand(input: "\r", modifierFlags: [], action: #selector(returnPressed)),
        ]
    }

    open override var canBecomeFirstResponder: Bool { true }

    open override var preferredFocusEnvironments: [UIFocusEnvironment] {
        if let index = actions.firstIndex(where: { $0 === preferredAction && $0.isEnabled }), actionButtons.indices.contains(index) {
            return [actionButtons[index]]
        }
        return super.preferredFocusEnvironments
    }

    open override func accessibilityPerformEscape() -> Bool {
        guard let cancel = actions.first(where: { $0.style == .cancel && $0.isEnabled }) else { return false }
        perform(cancel)
        return true
    }

    open override func viewSafeAreaInsetsDidChange() {
        super.viewSafeAreaInsetsDidChange()
        view.setNeedsLayout()
    }

    open override func traitCollectionDidChange(_ previousTraitCollection: UITraitCollection?) {
        super.traitCollectionDidChange(previousTraitCollection)
        updateMaterial()
        updateFonts()
        view.setNeedsLayout()
    }

    private func install(_ content: Content?, isTitle: Bool) {
        guard let content else { return }
        let contentView: UIView
        switch content {
        case let .text(text):
            let label = UILabel()
            label.text = text
            label.numberOfLines = 0
            label.textAlignment = .natural
            label.adjustsFontForContentSizeCategory = true
            label.textColor = isTitle ? appearance.titleColor : appearance.messageColor
            if isTitle { label.accessibilityTraits.insert(.header) }
            textLabels.append((label, isTitle))
            contentView = label
        case let .view(customView):
            contentView = customView
        case let .viewController(controller):
            addChild(controller)
            contentView = controller.view
        }
        if isTitle {
            contentStack.insertArrangedSubview(contentView, at: 0)
            installedTitleView = contentView
        } else {
            contentStack.addArrangedSubview(contentView)
            installedBodyView = contentView
        }
        if case let .viewController(controller) = content { controller.didMove(toParent: self) }
    }

    private func text(in content: Content?) -> String? {
        if case let .text(value) = content { return value }
        return nil
    }

    private func replaceContent(_ oldContent: Content?, isTitle: Bool) {
        guard isViewLoaded else { return }
        if case let .viewController(controller) = oldContent { controller.willMove(toParent: nil) }
        if let oldView = isTitle ? installedTitleView : installedBodyView {
            contentStack.removeArrangedSubview(oldView)
            oldView.removeFromSuperview()
            textLabels.removeAll { $0.0 === oldView }
        }
        if case let .viewController(controller) = oldContent { controller.removeFromParent() }
        if isTitle { installedTitleView = nil } else { installedBodyView = nil }
        install(isTitle ? titleContent : bodyContent, isTitle: isTitle)
        updateFonts()
        view.setNeedsLayout()
    }

    private func installButton(for action: VAAlertAction) {
        let button = makeButton(for: action)
        button.accessibilityIdentifier = action.accessibilityIdentifier
        button.accessibilityLabel = action.title
        button.addAction(UIAction { [weak self, weak action] _ in
            guard let action else { return }
            self?.perform(action)
        }, for: .touchUpInside)
        button.heightAnchor.constraint(greaterThanOrEqualToConstant: appearance.minimumActionHeight).isActive = true
        actionStack.addArrangedSubview(button)
        actionButtons.append(button)
        refreshActions()
    }

    func refreshActions() {
        guard isViewLoaded else { return }
        for (action, button) in zip(actions, actionButtons) {
            button.isEnabled = action.isEnabled && !isPerformingAction
            button.tintColor = action.tintColor ?? (action.style == .destructive ? .systemRed : appearance.tintColor)
            updateButton(button, for: action)
            var traits = button.accessibilityTraits
            traits.insert(.button)
            if button.isEnabled { traits.remove(.notEnabled) } else { traits.insert(.notEnabled) }
            button.accessibilityTraits = traits
        }
        view.setNeedsLayout()
    }

    private func updateActionAxis(width: CGFloat) {
        actionStack.semanticContentAttribute = view.effectiveUserInterfaceLayoutDirection == .rightToLeft ? .forceRightToLeft : .forceLeftToRight
        switch appearance.actionLayout {
        case .horizontal: actionStack.axis = .horizontal
        case .vertical: actionStack.axis = .vertical
        case .automatic:
            let available = (width - appearance.actionSpacing * CGFloat(max(0, actions.count - 1))) / CGFloat(max(1, actions.count))
            let needsVertical = actions.count > 2 || traitCollection.preferredContentSizeCategory.isAccessibilityCategory
                || actionButtons.contains { $0.sizeThatFits(CGSize(width: CGFloat.greatestFiniteMagnitude, height: CGFloat.greatestFiniteMagnitude)).width > available }
            actionStack.axis = needsVertical ? .vertical : .horizontal
        }
        actionStack.distribution = actionStack.axis == .horizontal ? .fillEqually : .fill
        // UIKit gives Cancel a stable location even when it was added in the middle.
        // Keep actions and actionButtons in insertion order for identity and state updates.
        let cancelIndex = actions.firstIndex { $0.style == .cancel }
        var orderedButtons = actionButtons
        if let cancelIndex {
            let cancel = orderedButtons.remove(at: cancelIndex)
            orderedButtons.insert(cancel, at: actionStack.axis == .horizontal ? 0 : orderedButtons.count)
        }
        if actionStack.arrangedSubviews != orderedButtons {
            actionStack.arrangedSubviews.forEach(actionStack.removeArrangedSubview)
            orderedButtons.forEach(actionStack.addArrangedSubview)
        }
        actionStack.accessibilityElements = orderedButtons
    }

    private func perform(_ action: VAAlertAction) {
        guard action.owner === self, action.isEnabled, !isPerformingAction else { return }
        if !action.dismissesAlert {
            action.handler?(action)
            return
        }
        isPerformingAction = true
        refreshActions()
        // Navigation from the handler starts only after the modal is gone.
        dismiss(animated: true) { [weak self] in
            self?.isPerformingAction = false
            self?.refreshActions()
            action.handler?(action)
        }
    }

    private func updateFonts() {
        for (label, isTitle) in textLabels {
            label.font = UIFontMetrics(forTextStyle: isTitle ? .headline : .subheadline).scaledFont(
                for: isTitle ? appearance.titleFont : appearance.messageFont, compatibleWith: traitCollection
            )
        }
        refreshActions()
    }

    private func updateMaterial() {
        effectView.contentView.backgroundColor = .clear
        if UIAccessibility.isReduceTransparencyEnabled {
            effectView.effect = nil
            effectView.backgroundColor = .secondarySystemBackground
        } else if #available(iOS 26.0, *), appearance.material == .automatic {
            let glass = UIGlassEffect(style: .regular)
            glass.tintColor = appearance.glassTintColor
            effectView.backgroundColor = .clear
            effectView.effect = glass
        } else {
            effectView.backgroundColor = .clear
            effectView.effect = UIBlurEffect(style: .systemMaterial)
            effectView.contentView.backgroundColor = appearance.glassTintColor?.withAlphaComponent(0.15)
        }
        effectView.layer.borderWidth = (traitCollection.accessibilityContrast == .high ? 2 : 1) / max(1, traitCollection.displayScale)
        effectView.layer.borderColor = UIColor.label
            .withAlphaComponent(traitCollection.accessibilityContrast == .high ? 0.55 : 0.12)
            .resolvedColor(with: traitCollection).cgColor
    }

    @objc private func accessibilityChanged() {
        updateMaterial()
        updateFonts()
        view.setNeedsLayout()
    }

    private func recoverKeyboardSpaceIfNeeded() {
        guard !keyboardFrame.isNull, !keyboardRecoveryScheduled else { return }
        keyboardRecoveryScheduled = true
        // End editing outside layout: keyboard notifications can synchronously request layout.
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            self.keyboardRecoveryScheduled = false
            guard self.cardView.isHidden, !self.keyboardFrame.isNull,
                  self.presentedViewController == nil, let window = self.viewIfLoaded?.window else { return }
            window.endEditing(true)
            if self.keyboardFrame.isNull { self.view.setNeedsLayout() }
        }
    }

    @objc private func keyboardChanged(_ notification: Notification) {
        guard viewIfLoaded?.window != nil,
              (notification.userInfo?[UIResponder.keyboardIsLocalUserInfoKey] as? Bool) != false else { return }
        if notification.name == UIResponder.keyboardWillHideNotification {
            keyboardScreenFrame = .null
        } else if let frame = notification.userInfo?[UIResponder.keyboardFrameEndUserInfoKey] as? CGRect {
            keyboardScreenFrame = frame
        }
        let duration = notification.userInfo?[UIResponder.keyboardAnimationDurationUserInfoKey] as? Double ?? 0.25
        let curve = notification.userInfo?[UIResponder.keyboardAnimationCurveUserInfoKey] as? UInt ?? 7
        let options: UIView.AnimationOptions = [.beginFromCurrentState, .allowUserInteraction, UIView.AnimationOptions(rawValue: curve << 16)]
        view.setNeedsLayout()
        UIView.animate(withDuration: UIAccessibility.isReduceMotionEnabled ? 0 : duration, delay: 0, options: options) {
            self.view.layoutIfNeeded()
        }
    }

    @objc private func backgroundTapped() {
        if dismissesOnBackgroundTap { _ = accessibilityPerformEscape() }
    }

    @objc private func escapePressed() { _ = accessibilityPerformEscape() }

    @objc private func returnPressed() {
        guard let action = preferredAction, action.isEnabled else { return }
        perform(action)
    }

    private func containsFirstResponder(in view: UIView) -> Bool {
        view.isFirstResponder || view.next?.isFirstResponder == true || view.subviews.contains { containsFirstResponder(in: $0) }
    }

    private func firstAccessibleElement(in view: UIView) -> Any? {
        guard !view.isHidden, view.alpha > 0, !view.accessibilityElementsHidden else { return nil }
        if view.isAccessibilityElement { return view }
        if let elements = view.accessibilityElements, let first = elements.first { return first }
        return view.subviews.lazy.compactMap { self.firstAccessibleElement(in: $0) }.first
    }
}
