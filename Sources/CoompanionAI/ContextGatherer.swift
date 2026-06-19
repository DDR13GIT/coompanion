@preconcurrency import EventKit
import Foundation
import CoreGraphics
import OSLog
import CoompanionCore

/// Gathers current user context for the Ollama prompt.
/// All methods are async; none block the main thread.
public final class ContextGatherer: @unchecked Sendable {
    private let store = EKEventStore()
    private let logger = Logger(subsystem: "com.mini.coompanion", category: "ContextGatherer")

    public init() {}

    public func gather(currentState: PetState, trigger: MiniContext.Trigger) async -> MiniContext {
        let events = await fetchCalendarEvents()
        let reminders = await fetchReminders()
        let notes = await fetchNotesCount()

        return MiniContext(
            currentTime: ISO8601DateFormatter().string(from: Date()),
            userIdleSeconds: idleSeconds(),
            nextEvents: events,
            activeReminders: reminders,
            recentNotesCount: notes,
            currentMiniState: currentState.rawValue,
            trigger: trigger
        )
    }

    // MARK: - Calendar

    private func fetchCalendarEvents() async -> [MiniContext.CalendarEvent] {
        logger.info("Calendar authorization before request — \(Self.eventAuthorizationStatusName(EKEventStore.authorizationStatus(for: .event)), privacy: .public)")
        do {
            let granted = try await store.requestFullAccessToEvents()
            logger.info("Calendar access requested — granted: \(granted, privacy: .public), statusAfter: \(Self.eventAuthorizationStatusName(EKEventStore.authorizationStatus(for: .event)), privacy: .public)")
            guard granted else { return [] }
        } catch {
            logger.error("Calendar access request failed — \(error.localizedDescription, privacy: .public), statusAfter: \(Self.eventAuthorizationStatusName(EKEventStore.authorizationStatus(for: .event)), privacy: .public)")
            return []
        }

        let now = Date()
        let end = Calendar.current.date(byAdding: .hour, value: 24, to: now)
            ?? now.addingTimeInterval(24 * 3600)
        logVisibleCalendars()
        logger.info("Calendar query window — start: \(Self.logDate(now), privacy: .public), end: \(Self.logDate(end), privacy: .public), calendars: all EventKit calendars")

        let pred = store.predicateForEvents(withStart: now, end: end, calendars: nil)
        return await withCheckedContinuation { cont in
            DispatchQueue.global(qos: .userInitiated).async { [store, logger] in
                let matchedEvents = store.events(matching: pred)
                    .sorted { $0.startDate < $1.startDate }
                logger.info("Calendar query matched \(matchedEvents.count, privacy: .public) events in next 24h")

                let events = matchedEvents.map { event in
                    let calendarTitle = event.calendar?.title ?? "Unknown calendar"
                    let sourceTitle = event.calendar?.source?.title ?? "Unknown source"
                    let mapped = MiniContext.CalendarEvent(
                        title: event.title ?? "Untitled",
                        startsInMinutes: max(0, Int(event.startDate.timeIntervalSince(now) / 60)),
                        durationMinutes: Int(event.endDate.timeIntervalSince(event.startDate) / 60),
                        calendarTitle: calendarTitle,
                        calendarSource: sourceTitle
                    )
                    logger.info("Calendar event fetched — title: \(mapped.title, privacy: .public), start: \(Self.logDate(event.startDate), privacy: .public), end: \(Self.logDate(event.endDate), privacy: .public), calendar: \(calendarTitle, privacy: .public), source: \(sourceTitle, privacy: .public), allDay: \(event.isAllDay, privacy: .public)")
                    return mapped
                }
                cont.resume(returning: events)
            }
        }
    }

    private func logVisibleCalendars() {
        let sources = store.sources.sorted { $0.title < $1.title }
        logger.info("EventKit visible sources — count: \(sources.count, privacy: .public)")
        for source in sources {
            let calendars = source.calendars(for: .event).sorted { $0.title < $1.title }
            logger.info("EventKit source — title: \(source.title, privacy: .public), type: \(Self.sourceTypeName(source.sourceType), privacy: .public), id: \(source.sourceIdentifier, privacy: .public), eventCalendars: \(calendars.count, privacy: .public)")
            for calendar in calendars {
                logger.info("EventKit calendar included — title: \(calendar.title, privacy: .public), source: \(source.title, privacy: .public), id: \(calendar.calendarIdentifier, privacy: .public), type: \(calendar.type.rawValue, privacy: .public), allowsWrite: \(calendar.allowsContentModifications, privacy: .public)")
            }
        }
    }

    private static func sourceTypeName(_ type: EKSourceType) -> String {
        switch type {
        case .local: return "local"
        case .exchange: return "exchange"
        case .calDAV: return "calDAV"
        case .mobileMe: return "mobileMe"
        case .subscribed: return "subscribed"
        case .birthdays: return "birthdays"
        @unknown default: return "unknown(\(type.rawValue))"
        }
    }

    private static func eventAuthorizationStatusName(_ status: EKAuthorizationStatus) -> String {
        switch status {
        case .notDetermined: return "notDetermined"
        case .restricted: return "restricted"
        case .denied: return "denied"
        case .authorized: return "authorized"
        case .fullAccess: return "fullAccess"
        case .writeOnly: return "writeOnly"
        @unknown default: return "unknown(\(status.rawValue))"
        }
    }

    private nonisolated static func logDate(_ date: Date) -> String {
        ISO8601DateFormatter().string(from: date)
    }

    // MARK: - Reminders

    private func fetchReminders() async -> [String] {
        guard (try? await store.requestFullAccessToReminders()) == true else { return [] }
        let pred = store.predicateForIncompleteReminders(
            withDueDateStarting: nil, ending: nil, calendars: nil)
        return await withCheckedContinuation { cont in
            store.fetchReminders(matching: pred) { reminders in
                let titles = (reminders ?? []).prefix(5).compactMap { $0.title }
                cont.resume(returning: Array(titles))
            }
        }
    }

    // MARK: - Notes (AppleScript)

    private func fetchNotesCount() async -> Int {
        await withCheckedContinuation { cont in
            DispatchQueue.global(qos: .utility).async {
                let task = Process()
                task.executableURL = URL(fileURLWithPath: "/usr/bin/osascript")
                task.arguments = ["-e", "tell application \"Notes\" to count of notes"]
                let pipe = Pipe()
                task.standardOutput = pipe
                task.standardError = Pipe()
                do {
                    try task.run()
                    task.waitUntilExit()
                    let raw = pipe.fileHandleForReading.readDataToEndOfFile()
                    let str = String(data: raw, encoding: .utf8)?
                        .trimmingCharacters(in: .whitespacesAndNewlines) ?? "0"
                    cont.resume(returning: Int(str) ?? 0)
                } catch {
                    cont.resume(returning: 0)
                }
            }
        }
    }

    // MARK: - Idle time

    // Fast syscall — no dispatch needed; takes <1 µs
    private func idleSeconds() -> Int {
        Int(CGEventSource.secondsSinceLastEventType(.hidSystemState, eventType: .keyDown))
    }
}
