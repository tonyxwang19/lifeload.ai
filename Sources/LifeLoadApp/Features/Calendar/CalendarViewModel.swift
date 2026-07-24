import Foundation
import LifeLoadCore

@MainActor
final class CalendarViewModel: ObservableObject {
    @Published private(set) var permission: CalendarPermission
    @Published private(set) var events: [CalendarEventSnapshot] = []
    @Published private(set) var isLoading = false
    @Published var errorMessage: String?
    @Published private(set) var displayedMonth: Date
    @Published var selectedDate: Date

    private let service: any CalendarProviding
    var onEventsChanged: (([CalendarEventSnapshot]) -> Void)?

    init(service: any CalendarProviding) {
        self.service = service
        self.permission = service.permission
        let today = Calendar.current.startOfDay(for: Date())
        self.displayedMonth = Self.startOfMonth(containing: today)
        self.selectedDate = today
    }

    func connect() {
        Task {
            isLoading = true
            defer { isLoading = false }
            do {
                _ = try await service.requestAccess()
                permission = service.permission
                try refresh()
            } catch {
                permission = service.permission
                errorMessage = error.localizedDescription
            }
        }
    }

    func refresh() throws {
        permission = service.permission
        guard permission == .fullAccess else { return }
        let grid = monthGridDays
        let today = Calendar.current.startOfDay(for: Date())
        let historyStart = Calendar.current.date(byAdding: .day, value: -28, to: today) ?? today
        let upcomingEnd = Calendar.current.date(byAdding: .day, value: 14, to: today) ?? today
        let start = min(grid.first ?? today, historyStart)
        let gridEnd = Calendar.current.date(byAdding: .day, value: 1, to: grid.last ?? today) ?? today
        let end = max(gridEnd, upcomingEnd)
        events = try service.fetchEvents(from: start, to: end)
        onEventsChanged?(events)
    }

    func changeMonth(by offset: Int) {
        guard let month = Calendar.current.date(byAdding: .month, value: offset, to: displayedMonth) else {
            return
        }
        displayedMonth = Self.startOfMonth(containing: month)
        selectedDate = displayedMonth
        refreshFromUI()
    }

    func showToday() {
        let today = Calendar.current.startOfDay(for: Date())
        displayedMonth = Self.startOfMonth(containing: today)
        selectedDate = today
        refreshFromUI()
    }

    var monthGridDays: [Date] {
        Self.monthGridDays(containing: displayedMonth)
    }

    func events(on date: Date) -> [CalendarEventSnapshot] {
        let dayStart = Calendar.current.startOfDay(for: date)
        let dayEnd = Calendar.current.date(byAdding: .day, value: 1, to: dayStart) ?? dayStart
        return events.filter { event in
            event.startDate < dayEnd && event.endDate > dayStart
        }
    }

    func hasOverlap(_ event: CalendarEventSnapshot) -> Bool {
        events.contains { other in
            other.id != event.id
                && other.startDate < event.endDate
                && other.endDate > event.startDate
        }
    }

    func hasTightTransition(_ event: CalendarEventSnapshot, bufferMinutes: Int = 15) -> Bool {
        let threshold = TimeInterval(bufferMinutes * 60)
        return events.contains { other in
            guard other.id != event.id else { return false }
            let gapAfter = other.startDate.timeIntervalSince(event.endDate)
            let gapBefore = event.startDate.timeIntervalSince(other.endDate)
            return (gapAfter >= 0 && gapAfter < threshold)
                || (gapBefore >= 0 && gapBefore < threshold)
        }
    }

    static func monthGridDays(containing date: Date, calendar: Calendar = .current) -> [Date] {
        let month = startOfMonth(containing: date, calendar: calendar)
        let weekday = calendar.component(.weekday, from: month)
        let leadingDays = (weekday - calendar.firstWeekday + 7) % 7
        guard let gridStart = calendar.date(byAdding: .day, value: -leadingDays, to: month) else {
            return []
        }
        return (0..<42).compactMap { calendar.date(byAdding: .day, value: $0, to: gridStart) }
    }

    private static func startOfMonth(
        containing date: Date,
        calendar: Calendar = .current
    ) -> Date {
        calendar.date(from: calendar.dateComponents([.year, .month], from: date)) ?? date
    }

    func refreshFromUI() {
        do {
            try refresh()
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    @discardableResult
    func createManagedEvent(from proposal: AgentScheduleProposal) -> Bool {
        do {
            _ = try service.ensureLifeLoadCalendar()
            _ = try service.createManagedEvent(
                title: proposal.title,
                startDate: proposal.startAt,
                endDate: proposal.endAt,
                kind: proposal.kind,
                notes: "由 LifeLoad Agent 提议并经用户确认。\n\n\(proposal.reason)"
            )
            try refresh()
            errorMessage = nil
            return true
        } catch {
            errorMessage = error.localizedDescription
            return false
        }
    }

}
