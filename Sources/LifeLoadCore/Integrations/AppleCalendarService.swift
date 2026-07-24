@preconcurrency import EventKit
import Foundation

public enum AppleCalendarError: Error, LocalizedError, Sendable {
    case accessDenied
    case noWritableSource
    case lifeLoadCalendarUnavailable
    case eventIdentifierUnavailable

    public var errorDescription: String? {
        switch self {
        case .accessDenied:
            "没有 Apple Calendar 完整访问权限。"
        case .noWritableSource:
            "找不到可写入的 Apple Calendar 来源。"
        case .lifeLoadCalendarUnavailable:
            "无法创建或读取 LifeLoad 日历。"
        case .eventIdentifierUnavailable:
            "日历事件已保存，但没有返回事件标识。"
        }
    }
}

@MainActor
public final class AppleCalendarService: CalendarProviding {
    public static let managedCalendarTitle = "LifeLoad"

    private let eventStore: EKEventStore

    public init(eventStore: EKEventStore = EKEventStore()) {
        self.eventStore = eventStore
    }

    public var permission: CalendarPermission {
        switch EKEventStore.authorizationStatus(for: .event) {
        case .notDetermined:
            .notDetermined
        case .restricted:
            .restricted
        case .denied:
            .denied
        case .writeOnly:
            .writeOnly
        case .fullAccess, .authorized:
            .fullAccess
        @unknown default:
            .denied
        }
    }

    public func requestAccess() async throws -> Bool {
        let granted = try await eventStore.requestFullAccessToEvents()
        if granted {
            _ = try ensureLifeLoadCalendar()
        }
        return granted
    }

    public func fetchEvents(from startDate: Date, to endDate: Date) throws -> [CalendarEventSnapshot] {
        guard permission == .fullAccess else {
            throw AppleCalendarError.accessDenied
        }

        let predicate = eventStore.predicateForEvents(
            withStart: startDate,
            end: endDate,
            calendars: nil
        )

        return eventStore.events(matching: predicate)
            .sorted { $0.startDate < $1.startDate }
            .map { event in
                let baseID = event.eventIdentifier ?? event.calendarItemIdentifier
                let occurrenceID = "\(baseID)#\(Int(event.startDate.timeIntervalSince1970))"
                return CalendarEventSnapshot(
                    id: occurrenceID,
                    title: event.title ?? "未命名事件",
                    startDate: event.startDate,
                    endDate: event.endDate,
                    calendarTitle: event.calendar.title,
                    isAllDay: event.isAllDay,
                    isLifeLoadManaged: event.calendar.title == Self.managedCalendarTitle
                )
            }
    }

    @discardableResult
    public func ensureLifeLoadCalendar() throws -> String {
        if let existing = eventStore.calendars(for: .event)
            .first(where: { $0.title == Self.managedCalendarTitle }) {
            return existing.calendarIdentifier
        }

        guard permission == .fullAccess else {
            throw AppleCalendarError.accessDenied
        }

        guard let source = preferredWritableSource() else {
            throw AppleCalendarError.noWritableSource
        }

        let calendar = EKCalendar(for: .event, eventStore: eventStore)
        calendar.title = Self.managedCalendarTitle
        calendar.source = source
        calendar.cgColor = CGColor(red: 0.18, green: 0.80, blue: 0.60, alpha: 1)
        try eventStore.saveCalendar(calendar, commit: true)
        return calendar.calendarIdentifier
    }

    @discardableResult
    public func createManagedEvent(
        title: String,
        startDate: Date,
        endDate: Date,
        kind: ManagedEventKind,
        notes: String? = nil
    ) throws -> String {
        let calendarID = try ensureLifeLoadCalendar()
        guard let calendar = eventStore.calendar(withIdentifier: calendarID) else {
            throw AppleCalendarError.lifeLoadCalendarUnavailable
        }

        let event = EKEvent(eventStore: eventStore)
        event.calendar = calendar
        event.title = title
        event.startDate = startDate
        event.endDate = max(startDate.addingTimeInterval(60), endDate)
        event.notes = ["lifeload.kind=\(kind.rawValue)", notes]
            .compactMap { $0 }
            .joined(separator: "\n\n")
        try eventStore.save(event, span: .thisEvent, commit: true)

        guard let identifier = event.eventIdentifier else {
            throw AppleCalendarError.eventIdentifierUnavailable
        }
        return identifier
    }

    private func preferredWritableSource() -> EKSource? {
        if let defaultSource = eventStore.defaultCalendarForNewEvents?.source {
            return defaultSource
        }

        return eventStore.sources.first { source in
            source.sourceType == .calDAV || source.sourceType == .local
        }
    }
}
