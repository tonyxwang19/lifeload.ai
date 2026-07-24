import AppKit
import LifeLoadCore

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private let overlayModel = OverlayViewModel()
    private let calendarService = AppleCalendarService()
    private let stateStore = LocalStateStore()
    private lazy var repository = FeedbackRepository(store: stateStore)
    private lazy var calendarModel = CalendarViewModel(service: calendarService)
    private lazy var feedbackModel = FeedbackViewModel(
        repository: repository
    )
    private lazy var corosModel = CorosConnectionViewModel(
        client: CorosMCPClient(transport: CorosMCPRemoteTransport()),
        repository: repository
    )

    private var panelController: OverlayPanelController?
    private var hotKeyManager: GlobalHotKeyManager?
    private var wakeScheduler: WakeScheduler?
    private var statusItem: NSStatusItem?

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)

        let controller = OverlayPanelController(
            model: overlayModel,
            calendarModel: calendarModel,
            corosModel: corosModel,
            feedbackModel: feedbackModel
        )
        panelController = controller

        overlayModel.onExpansionChanged = { [weak controller] expanded in
            controller?.setExpanded(expanded)
        }
        overlayModel.onHideRequested = { [weak controller] in
            controller?.hide()
        }
        overlayModel.onProposalAccepted = { [weak self] proposal in
            self?.calendarModel.createManagedEvent(from: proposal) ?? false
        }
        feedbackModel.onNewRequests = { [weak self] _ in
            guard let self,
                  !WakeScheduler.hasActiveEvent(self.calendarModel.events),
                  !UserDefaults.standard.bool(forKey: "pauseProactivePrompts")
            else { return }
            for request in self.feedbackModel.pending {
                self.overlayModel.handleEndedEvent(request)
            }
        }

        hotKeyManager = GlobalHotKeyManager { [weak self] in
            self?.togglePanel()
        }
        hotKeyManager?.register()

        wakeScheduler = WakeScheduler { [weak self] reason in
            guard let self else { return }
            switch reason {
            case .calendarChanged, .calendarEventEnded:
                self.calendarModel.refreshFromUI()
                self.wakeScheduler?.scheduleNextEventEnd(events: self.calendarModel.events)
                if reason == .calendarChanged {
                    self.corosModel.refreshIfConnected()
                }
            default:
                if (reason == .morning || reason == .eveningReview),
                   !UserDefaults.standard.bool(forKey: "pauseProactivePrompts") {
                    self.overlayModel.selectedTab = .feedback
                    if !self.overlayModel.isExpanded {
                        self.overlayModel.toggleExpansion()
                    }
                }
            }
        }
        wakeScheduler?.start()
        wakeScheduler?.scheduleDailyPrompts()

        calendarModel.onEventsChanged = { [weak self] events in
            self?.feedbackModel.reconcile(events: events)
            self?.wakeScheduler?.scheduleNextEventEnd(events: events)
        }
        feedbackModel.load()
        corosModel.loadHistory()
        calendarModel.refreshFromUI()

        configureStatusItem()
        controller.show()
    }

    func applicationWillTerminate(_ notification: Notification) {
        hotKeyManager?.unregister()
        wakeScheduler?.stop()
    }

    @objc private func togglePanel() {
        panelController?.toggleVisibility()
    }

    @objc private func quitApplication() {
        NSApp.terminate(nil)
    }

    private func configureStatusItem() {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        item.button?.image = NSImage(
            systemSymbolName: "figure.run.circle.fill",
            accessibilityDescription: "LifeLoad"
        )

        let menu = NSMenu()
        let toggle = NSMenuItem(
            title: "显示或隐藏 LifeLoad",
            action: #selector(togglePanel),
            keyEquivalent: ""
        )
        toggle.target = self
        menu.addItem(toggle)
        menu.addItem(.separator())

        let quit = NSMenuItem(
            title: "退出 LifeLoad",
            action: #selector(quitApplication),
            keyEquivalent: "q"
        )
        quit.target = self
        menu.addItem(quit)

        item.menu = menu
        statusItem = item
    }
}
