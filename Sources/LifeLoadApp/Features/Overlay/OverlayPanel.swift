import AppKit
import QuartzCore
import SwiftUI

private final class LifeLoadPanel: NSPanel {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }
}

@MainActor
final class OverlayPanelController {
    private enum Layout {
        static let collapsedSize = NSSize(width: 286, height: 50)
        static let expandedSize = NSSize(
            width: OverlayWindowPolicy.expandedWidth,
            height: OverlayWindowPolicy.expandedHeight
        )
        static let topInset: CGFloat = 12
    }

    private let panel: LifeLoadPanel
    private let model: OverlayViewModel

    var testingPanel: NSPanel { panel }

    init(
        model: OverlayViewModel,
        calendarModel: CalendarViewModel,
        corosModel: CorosConnectionViewModel,
        feedbackModel: FeedbackViewModel
    ) {
        self.model = model
        panel = LifeLoadPanel(
            contentRect: NSRect(origin: .zero, size: Layout.collapsedSize),
            styleMask: [.borderless, .nonactivatingPanel, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )

        panel.level = .floating
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.isMovableByWindowBackground = true
        panel.hidesOnDeactivate = false
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary]
        let hostingController = NSHostingController(
            rootView: OverlayRootView(
                model: model,
                calendarModel: calendarModel,
                corosModel: corosModel,
                feedbackModel: feedbackModel
            )
        )
        hostingController.view.wantsLayer = true
        hostingController.view.layer?.isOpaque = false
        hostingController.view.layer?.backgroundColor = NSColor.clear.cgColor
        panel.contentViewController = hostingController
        position(size: Layout.collapsedSize, animated: false)
    }

    func show() {
        position(size: panel.frame.size, animated: false)
        panel.orderFrontRegardless()
    }

    func hide() {
        panel.orderOut(nil)
    }

    func toggleVisibility() {
        panel.isVisible ? hide() : show()
    }

    func setExpanded(_ expanded: Bool) {
        panel.isMovableByWindowBackground = !expanded
        position(
            size: expanded ? Layout.expandedSize : Layout.collapsedSize,
            animationDuration: expanded
                ? OverlayWindowPolicy.expansionDuration
                : OverlayWindowPolicy.collapseDuration
        )
        if expanded {
            NSApp.activate(ignoringOtherApps: true)
            panel.makeKeyAndOrderFront(nil)
        }
    }

    private func position(
        size: NSSize,
        animated: Bool = false,
        animationDuration: TimeInterval? = nil
    ) {
        let screen = panel.screen ?? NSScreen.main
        guard let visibleFrame = screen?.visibleFrame else { return }
        let origin = NSPoint(
            x: visibleFrame.midX - (size.width / 2),
            y: visibleFrame.maxY - size.height - Layout.topInset
        )
        let targetFrame = NSRect(origin: origin, size: size)

        if let animationDuration {
            NSAnimationContext.runAnimationGroup { context in
                context.duration = animationDuration
                context.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
                panel.animator().setFrame(targetFrame, display: true)
            }
        } else {
            panel.setFrame(targetFrame, display: true, animate: animated)
        }
    }
}
