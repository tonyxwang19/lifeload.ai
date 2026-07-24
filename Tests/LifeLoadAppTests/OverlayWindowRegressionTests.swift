import AppKit
import Foundation
import LifeLoadCore
import Testing
@testable import LifeLoadApp

@MainActor
private final class StubCalendarService: CalendarProviding {
    var permission: CalendarPermission = .fullAccess
    var events: [CalendarEventSnapshot] = []

    func requestAccess() async throws -> Bool { true }

    func fetchEvents(from startDate: Date, to endDate: Date) throws -> [CalendarEventSnapshot] {
        events
    }

    func ensureLifeLoadCalendar() throws -> String { "lifeload-calendar" }

    func createManagedEvent(
        title: String,
        startDate: Date,
        endDate: Date,
        kind: ManagedEventKind,
        notes: String?
    ) throws -> String {
        "event"
    }
}

@MainActor
@Test("calendar month grid contains six complete weeks")
func calendarMonthGridIsComplete() {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(secondsFromGMT: 0)!
    calendar.firstWeekday = 2
    let date = calendar.date(from: DateComponents(year: 2026, month: 7, day: 20))!

    let days = CalendarViewModel.monthGridDays(containing: date, calendar: calendar)

    #expect(days.count == 42)
    #expect(calendar.component(.weekday, from: days[0]) == 2)
    #expect(calendar.dateComponents([.year, .month, .day], from: days[0]) == DateComponents(year: 2026, month: 6, day: 29))
    #expect(calendar.dateComponents([.year, .month, .day], from: days[41]) == DateComponents(year: 2026, month: 8, day: 9))
}

@MainActor
@Test("calendar model filters events for a selected day")
func calendarEventsForSelectedDay() {
    let service = StubCalendarService()
    let target = Calendar.current.startOfDay(for: Date())
    service.events = [
        CalendarEventSnapshot(
            id: "today",
            title: "Project Work",
            startDate: target.addingTimeInterval(3_600),
            endDate: target.addingTimeInterval(7_200),
            calendarTitle: "Work",
            isAllDay: false,
            isLifeLoadManaged: false
        ),
        CalendarEventSnapshot(
            id: "tomorrow",
            title: "Run",
            startDate: target.addingTimeInterval(90_000),
            endDate: target.addingTimeInterval(93_600),
            calendarTitle: "LifeLoad",
            isAllDay: false,
            isLifeLoadManaged: true
        )
    ]
    let model = CalendarViewModel(service: service)
    model.refreshFromUI()

    #expect(model.events(on: target).map(\.id) == ["today"])
}

@MainActor
@Test("calendar detects overlaps and missing transition buffers")
func calendarConflictDetection() {
    let service = StubCalendarService()
    let now = Date()
    let first = CalendarEventSnapshot(
        id: "first",
        title: "Focus",
        startDate: now,
        endDate: now.addingTimeInterval(3_600),
        calendarTitle: "Work",
        isAllDay: false,
        isLifeLoadManaged: false
    )
    let overlap = CalendarEventSnapshot(
        id: "overlap",
        title: "Meeting",
        startDate: now.addingTimeInterval(3_000),
        endDate: now.addingTimeInterval(4_000),
        calendarTitle: "Work",
        isAllDay: false,
        isLifeLoadManaged: false
    )
    let tight = CalendarEventSnapshot(
        id: "tight",
        title: "Next",
        startDate: now.addingTimeInterval(4_300),
        endDate: now.addingTimeInterval(5_000),
        calendarTitle: "Work",
        isAllDay: false,
        isLifeLoadManaged: false
    )
    service.events = [first, overlap, tight]
    let model = CalendarViewModel(service: service)
    model.refreshFromUI()

    #expect(model.hasOverlap(first))
    #expect(model.hasTightTransition(tight))
}

private actor StubCorosTransport: CorosMCPTransport {
    func connect() async throws {}
    func disconnect() async {}
    func clearAuthorization() async {}
    func listTools() async throws -> [CorosToolDefinition] { [] }
    func callTool(name: String, arguments: [String: CorosValue]) async throws -> CorosToolResult {
        CorosToolResult(textBlocks: [])
    }
}

@MainActor
private func makeCorosModel() -> CorosConnectionViewModel {
    CorosConnectionViewModel(
        client: CorosMCPClient(transport: StubCorosTransport())
    )
}

@MainActor
private func makeFeedbackModel() -> FeedbackViewModel {
    let url = FileManager.default.temporaryDirectory
        .appendingPathComponent("lifeload-ui-tests-\(UUID().uuidString).json")
    return FeedbackViewModel(
        repository: FeedbackRepository(store: LocalStateStore(fileURL: url))
    )
}

@MainActor
private func makePanelController() -> OverlayPanelController {
    let model = OverlayViewModel()
    let calendar = CalendarViewModel(service: StubCalendarService())
    return OverlayPanelController(
        model: model,
        calendarModel: calendar,
        corosModel: makeCorosModel(),
        feedbackModel: makeFeedbackModel()
    )
}

@MainActor
@Test("hosting surface is explicitly transparent behind rounded SwiftUI content")
func hostingSurfaceIsTransparent() {
    let controller = makePanelController()
    let hostingView = controller.testingPanel.contentViewController?.view

    #expect(hostingView?.wantsLayer == true)
    #expect(hostingView?.layer?.isOpaque == false)
    #expect(hostingView?.layer?.backgroundColor?.alpha == 0)
}

@MainActor
@Test("rendered collapsed window has transparent pixels outside the capsule")
func renderedCollapsedCornersAreTransparent() throws {
    let controller = makePanelController()
    let alpha = try renderedCornerAlpha(of: controller.testingPanel)

    #expect(alpha < 0.03)
}

@MainActor
@Test("rendered expanded window has transparent pixels outside rounded panel")
func renderedExpandedCornersAreTransparent() throws {
    let model = OverlayViewModel()
    model.isExpanded = true
    let calendar = CalendarViewModel(service: StubCalendarService())
    let controller = OverlayPanelController(
        model: model,
        calendarModel: calendar,
        corosModel: makeCorosModel(),
        feedbackModel: makeFeedbackModel()
    )
    controller.setExpanded(true)
    RunLoop.main.run(until: Date().addingTimeInterval(0.6))

    let alpha = try renderedCornerAlpha(of: controller.testingPanel)
    #expect(alpha < 0.03)
}

@MainActor
@Test("expanded overlay cannot be moved by dragging its background")
func expandedOverlayIsFixed() {
    let controller = makePanelController()
    controller.setExpanded(true)

    #expect(controller.testingPanel.isMovableByWindowBackground == false)
}

@Test("expanded overlay provides enough room for dashboard content")
func expandedOverlayIsLargeEnough() {
    #expect(OverlayWindowPolicy.expandedWidth >= 840)
    #expect(OverlayWindowPolicy.expandedHeight >= 600)
}

@Test("collapse animation is deliberately slower than expansion")
func collapseAnimationIsSlower() {
    #expect(OverlayWindowPolicy.collapseDuration >= 0.45)
    #expect(OverlayWindowPolicy.collapseDuration > OverlayWindowPolicy.expansionDuration)
}

@MainActor
@Test("event feedback timer fires five minutes after the next event ends")
func eventFeedbackTimerDate() {
    let now = Date(timeIntervalSince1970: 1_720_080_000)
    let event = CalendarEventSnapshot(
        id: "event",
        title: "Work",
        startDate: now,
        endDate: now.addingTimeInterval(1_800),
        calendarTitle: "Calendar",
        isAllDay: false,
        isLifeLoadManaged: false
    )

    #expect(WakeScheduler.nextEventFeedbackDate(events: [event], now: now) == now.addingTimeInterval(2_100))
    #expect(WakeScheduler.hasActiveEvent([event], at: now.addingTimeInterval(60)))
}

@MainActor
private func renderedCornerAlpha(of panel: NSPanel) throws -> CGFloat {
    guard let view = panel.contentViewController?.view else {
        throw OverlayRenderTestError.missingView
    }

    view.frame = NSRect(origin: .zero, size: panel.frame.size)
    view.layoutSubtreeIfNeeded()

    guard let representation = view.bitmapImageRepForCachingDisplay(in: view.bounds) else {
        throw OverlayRenderTestError.missingBitmap
    }
    view.cacheDisplay(in: view.bounds, to: representation)

    return representation.colorAt(x: 1, y: 1)?.alphaComponent ?? 1
}

private enum OverlayRenderTestError: Error {
    case missingView
    case missingBitmap
}

@Test("COROS gateway metadata pins MCP calls to the selected regional issuer")
func corosGatewayPinsRegionalEndpoint() throws {
    let metadata = Data(#"{"issuer":"https://mcpcn.coros.com"}"#.utf8)
    let gateway = URL(string: "https://mcp.coros.com/mcp")!

    let endpoint = try CorosGatewayResolver.regionalMCPEndpoint(
        from: metadata,
        gatewayEndpoint: gateway
    )

    #expect(endpoint == URL(string: "https://mcpcn.coros.com/mcp")!)
}

@Test("COROS gateway resolver rejects an issuer outside official regional hosts")
func corosGatewayRejectsUntrustedIssuer() {
    let metadata = Data(#"{"issuer":"https://example.com"}"#.utf8)
    let gateway = URL(string: "https://mcp.coros.com/mcp")!

    #expect(throws: CorosGatewayResolver.ResolverError.untrustedIssuer("https://example.com")) {
        try CorosGatewayResolver.regionalMCPEndpoint(
            from: metadata,
            gatewayEndpoint: gateway
        )
    }
}
