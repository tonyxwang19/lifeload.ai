import Foundation

public enum CalendarPermission: String, Sendable {
    case notDetermined
    case denied
    case restricted
    case writeOnly
    case fullAccess
}

public enum ManagedEventKind: String, Codable, Sendable {
    case running
    case recovery
    case task
}

@MainActor
public protocol CalendarProviding: AnyObject {
    var permission: CalendarPermission { get }
    func requestAccess() async throws -> Bool
    func fetchEvents(from startDate: Date, to endDate: Date) throws -> [CalendarEventSnapshot]
    @discardableResult func ensureLifeLoadCalendar() throws -> String
    @discardableResult func createManagedEvent(
        title: String,
        startDate: Date,
        endDate: Date,
        kind: ManagedEventKind,
        notes: String?
    ) throws -> String
}
