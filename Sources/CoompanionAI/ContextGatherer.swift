@preconcurrency import EventKit
import Foundation
import CoreGraphics
import CoompanionCore

/// Gathers current user context for the Ollama prompt.
/// All methods are async; none block the main thread.
@MainActor
public final class ContextGatherer {
    private let store = EKEventStore()

    public init() {}

    public func gather(currentState: PetState, trigger: MiniContext.Trigger) async -> MiniContext {
        async let events    = fetchCalendarEvents()
        async let reminders = fetchReminders()
        async let notes     = fetchNotesCount()

        return await MiniContext(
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
        guard (try? await store.requestFullAccessToEvents()) == true else { return [] }
        let now = Date()
        let end = Calendar.current.date(byAdding: .hour, value: 24, to: now)
            ?? now.addingTimeInterval(24 * 3600)
        let pred = store.predicateForEvents(withStart: now, end: end, calendars: nil)
        return await withCheckedContinuation { cont in
            DispatchQueue.global(qos: .userInitiated).async { [store] in
                let events = store.events(matching: pred).prefix(3).map { event in
                    MiniContext.CalendarEvent(
                        title: event.title ?? "Untitled",
                        startsInMinutes: max(0, Int(event.startDate.timeIntervalSince(now) / 60)),
                        durationMinutes: Int(event.endDate.timeIntervalSince(event.startDate) / 60)
                    )
                }
                cont.resume(returning: Array(events))
            }
        }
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
        // Minimum of mouse and keyboard idle — user is "active" if either moved recently
        let mouse = CGEventSource.secondsSinceLastEventType(.hidSystemState, eventType: .mouseMoved)
        let key   = CGEventSource.secondsSinceLastEventType(.hidSystemState, eventType: .keyDown)
        return Int(min(mouse, key))
    }
}
