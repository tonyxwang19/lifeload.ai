import Foundation
import LifeLoadCore

@MainActor
final class WakeScheduler {
    private let handler: (WakeReason) -> Void
    private var pollingTimer: Timer?
    private var eventEndTimer: Timer?
    private var morningTimer: Timer?
    private var eveningTimer: Timer?

    init(handler: @escaping (WakeReason) -> Void) {
        self.handler = handler
    }

    func start(interval: TimeInterval = 15 * 60) {
        stop()
        let timer = Timer(timeInterval: interval, repeats: true) { [weak self] _ in
            Task { @MainActor in
                self?.handler(.calendarChanged)
            }
        }
        timer.tolerance = min(60, interval * 0.1)
        RunLoop.main.add(timer, forMode: .common)
        self.pollingTimer = timer
    }

    func scheduleNextEventEnd(events: [CalendarEventSnapshot], now: Date = Date()) {
        eventEndTimer?.invalidate()
        guard let fireDate = Self.nextEventFeedbackDate(events: events, now: now) else { return }
        let timer = Timer(fire: fireDate, interval: 0, repeats: false) { [weak self] _ in
            Task { @MainActor in
                self?.handler(.calendarEventEnded)
            }
        }
        RunLoop.main.add(timer, forMode: .common)
        eventEndTimer = timer
    }

    static func nextEventFeedbackDate(
        events: [CalendarEventSnapshot],
        now: Date,
        gracePeriod: TimeInterval = 5 * 60
    ) -> Date? {
        events
            .map { $0.endDate.addingTimeInterval(gracePeriod) }
            .filter { $0 > now }
            .min()
    }

    static func hasActiveEvent(_ events: [CalendarEventSnapshot], at date: Date = Date()) -> Bool {
        events.contains { $0.startDate <= date && $0.endDate > date }
    }

    func scheduleDailyPrompts(
        wakeHour: Int = UserDefaults.standard.integer(forKey: "wakeHour"),
        now: Date = Date()
    ) {
        morningTimer?.invalidate()
        eveningTimer?.invalidate()
        let normalizedWakeHour = wakeHour == 0 ? 7 : min(23, max(0, wakeHour))
        morningTimer = dailyTimer(hour: normalizedWakeHour, minute: 15, reason: .morning, now: now)
        eveningTimer = dailyTimer(hour: 21, minute: 30, reason: .eveningReview, now: now)
    }

    private func dailyTimer(
        hour: Int,
        minute: Int,
        reason: WakeReason,
        now: Date
    ) -> Timer? {
        guard let fireDate = Calendar.current.nextDate(
            after: now,
            matching: DateComponents(hour: hour, minute: minute),
            matchingPolicy: .nextTime
        ) else { return nil }
        let timer = Timer(fire: fireDate, interval: 0, repeats: false) { [weak self] _ in
            Task { @MainActor in
                self?.handler(reason)
                self?.scheduleDailyPrompts()
            }
        }
        RunLoop.main.add(timer, forMode: .common)
        return timer
    }

    func stop() {
        pollingTimer?.invalidate()
        eventEndTimer?.invalidate()
        morningTimer?.invalidate()
        eveningTimer?.invalidate()
        pollingTimer = nil
        eventEndTimer = nil
        morningTimer = nil
        eveningTimer = nil
    }
}
