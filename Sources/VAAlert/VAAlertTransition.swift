import UIKit

/// Uses public transition APIs. Geometry is independent of UIKit's private alert hierarchy.
@MainActor
final class VAAlertTransition: NSObject, UIViewControllerTransitioningDelegate {
    func presentationController(forPresented presented: UIViewController, presenting: UIViewController?, source: UIViewController) -> UIPresentationController? {
        VAAlertPresentationController(presentedViewController: presented, presenting: presenting)
    }

    func animationController(forPresented presented: UIViewController, presenting: UIViewController, source: UIViewController) -> UIViewControllerAnimatedTransitioning? {
        VAAlertAnimator(presenting: true)
    }

    func animationController(forDismissed dismissed: UIViewController) -> UIViewControllerAnimatedTransitioning? {
        VAAlertAnimator(presenting: false)
    }
}

@MainActor
private final class VAAlertPresentationController: UIPresentationController {
    private var previousTintMode: UIView.TintAdjustmentMode = .automatic
    override var shouldRemovePresentersView: Bool { false }
    override var frameOfPresentedViewInContainerView: CGRect { containerView?.bounds ?? .zero }

    override func containerViewWillLayoutSubviews() {
        super.containerViewWillLayoutSubviews()
        presentedView?.frame = frameOfPresentedViewInContainerView
        presentedView?.setNeedsLayout()
    }

    override func presentationTransitionWillBegin() {
        super.presentationTransitionWillBegin()
        previousTintMode = presentingViewController.view.tintAdjustmentMode
        presentingViewController.view.tintAdjustmentMode = .dimmed
    }

    override func presentationTransitionDidEnd(_ completed: Bool) {
        super.presentationTransitionDidEnd(completed)
        if !completed { presentingViewController.view.tintAdjustmentMode = previousTintMode }
    }

    override func dismissalTransitionDidEnd(_ completed: Bool) {
        super.dismissalTransitionDidEnd(completed)
        if completed { presentingViewController.view.tintAdjustmentMode = previousTintMode }
    }
}

@MainActor
final class VAAlertAnimator: NSObject, UIViewControllerAnimatedTransitioning {
    let presenting: Bool
    private var animator: UIViewImplicitlyAnimating?
    init(presenting: Bool) { self.presenting = presenting }

    func transitionDuration(using transitionContext: UIViewControllerContextTransitioning?) -> TimeInterval {
        UIAccessibility.isReduceMotionEnabled ? 0.2 : 0.4
    }

    func animateTransition(using context: UIViewControllerContextTransitioning) {
        interruptibleAnimator(using: context).startAnimation()
    }

    func interruptibleAnimator(using context: UIViewControllerContextTransitioning) -> UIViewImplicitlyAnimating {
        if let animator { return animator }
        guard let alert = context.viewController(forKey: presenting ? .to : .from) as? VAAlertController,
              let view = context.view(forKey: presenting ? .to : .from) else {
            let fallback = UIViewPropertyAnimator(duration: 0, curve: .linear)
            fallback.addCompletion { _ in context.completeTransition(false) }
            animator = fallback
            return fallback
        }
        if presenting {
            view.frame = context.finalFrame(for: alert)
            context.containerView.addSubview(view)
            view.layoutIfNeeded()
        }
        let card = alert.transitionCard
        let backdrop = alert.transitionDimming
        let reducedMotion = UIAccessibility.isReduceMotionEnabled
        let scale: CGFloat = presenting ? 1.15 : 0.95
        if presenting {
            card.alpha = 0
            backdrop.alpha = 0
            card.transform = reducedMotion ? .identity : CGAffineTransform(scaleX: scale, y: scale)
        }
        let animations = {
            card.alpha = self.presenting ? 1 : 0
            backdrop.alpha = self.presenting ? 1 : 0
            card.transform = self.presenting || reducedMotion ? .identity : CGAffineTransform(scaleX: scale, y: scale)
        }
        let propertyAnimator = UIViewPropertyAnimator(duration: transitionDuration(using: context), curve: presenting ? .easeOut : .easeInOut, animations: animations)
        propertyAnimator.addCompletion { position in
            let completed = position == .end && !context.transitionWasCancelled
            context.completeTransition(completed)
            card.transform = .identity
            card.alpha = 1
            backdrop.alpha = 1
        }
        animator = propertyAnimator
        return propertyAnimator
    }

    func animationEnded(_ transitionCompleted: Bool) { animator = nil }
}
