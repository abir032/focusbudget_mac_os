import Foundation
import EventKit
import AppKit
import FBCore

/// EventKit adapter (spec 5.9). Read-only apart from the optional "mark done" (W10).
/// Titles are returned for live display and never handed to the store.
@MainActor
final class PlanService {
    enum Access: Equatable { case notDetermined, granted, denied }

    private let store = EKEventStore()
    var onChange: (() -> Void)?
    private var observer: NSObjectProtocol?

    init() {
        observer = NotificationCenter.default.addObserver(forName: .EKEventStoreChanged, object: store, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.onChange?() }
        }
    }

    deinit { if let observer { NotificationCenter.default.removeObserver(observer) } }

    // MARK: Access (Q4: asked when the user turns the feature on)

    func calendarAccess() -> Access { Self.map(EKEventStore.authorizationStatus(for: .event)) }
    func remindersAccess() -> Access { Self.map(EKEventStore.authorizationStatus(for: .reminder)) }

    private static func map(_ s: EKAuthorizationStatus) -> Access {
        switch s {
        case .fullAccess: .granted
        case .notDetermined: .notDetermined
        default: .denied
        }
    }

    func requestCalendar() async -> Bool { (try? await store.requestFullAccessToEvents()) ?? false }
    func requestReminders() async -> Bool { (try? await store.requestFullAccessToReminders()) ?? false }

    static func openPrivacySettings(calendar: Bool) {
        let pane = calendar ? "Privacy_Calendars" : "Privacy_Reminders"
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?\(pane)") { NSWorkspace.shared.open(url) }
    }

    // MARK: Choices (Q6)

    struct Source: Identifiable, Hashable { var id: String; var title: String; var account: String }

    func calendars() -> [Source] {
        guard calendarAccess() == .granted else { return [] }
        return store.calendars(for: .event).map { Source(id: $0.calendarIdentifier, title: $0.title, account: $0.source.title) }
    }

    func reminderLists() -> [Source] {
        guard remindersAccess() == .granted else { return [] }
        return store.calendars(for: .reminder).map { Source(id: $0.calendarIdentifier, title: $0.title, account: $0.source.title) }
    }

    // MARK: Reading

    func events(in interval: DateInterval, calendarIDs: [String]) -> [PlanEvent] {
        guard calendarAccess() == .granted, !calendarIDs.isEmpty else { return [] }
        let cals = store.calendars(for: .event).filter { calendarIDs.contains($0.calendarIdentifier) }
        guard !cals.isEmpty else { return [] }
        let predicate = store.predicateForEvents(withStart: interval.start, end: interval.end, calendars: cals)
        var seen = Set<String>()
        var out: [PlanEvent] = []
        for e in store.events(matching: predicate) {
            let key = e.eventIdentifier ?? UUID().uuidString
            guard seen.insert(key).inserted else { continue }                 // dedupe by event identifier
            let me = e.attendees?.first(where: { $0.isCurrentUser })
            let declined = me?.participantStatus == .declined
            let others = (e.attendees ?? []).filter { !$0.isCurrentUser }.count
            let availability: PlanEvent.Availability = switch e.availability {
            case .free: .free
            case .tentative: .tentative
            default: .busy
            }
            let text = [e.url?.absoluteString, e.location, e.notes].compactMap { $0 }.joined(separator: " ").lowercased()
            let video = ["zoom.us", "meet.google.com", "teams.microsoft.com", "teams.live.com", "webex.com", "whereby.com"].contains { text.contains($0) }
            out.append(PlanEvent(id: key, title: e.title ?? "Untitled", start: e.startDate, end: e.endDate, isAllDay: e.isAllDay,
                                 availability: availability, declined: declined, attendeeCount: others, hasVideoLink: video,
                                 calendarID: e.calendar.calendarIdentifier))
        }
        return out.sorted { $0.start < $1.start }
    }

    func incompleteReminders(listIDs: [String]) async -> [ReminderItem] {
        guard remindersAccess() == .granted, !listIDs.isEmpty else { return [] }
        let lists = store.calendars(for: .reminder).filter { listIDs.contains($0.calendarIdentifier) }
        guard !lists.isEmpty else { return [] }
        let predicate = store.predicateForIncompleteReminders(withDueDateStarting: nil, ending: nil, calendars: lists)
        let cal = Calendar.current
        return await withCheckedContinuation { (cont: CheckedContinuation<[ReminderItem], Never>) in
            store.fetchReminders(matching: predicate) { reminders in
                let items = (reminders ?? []).map { r -> ReminderItem in
                    let due = r.dueDateComponents.flatMap { cal.date(from: $0) }
                    return ReminderItem(id: r.calendarItemIdentifier, title: r.title ?? "Untitled", listName: r.calendar.title,
                                        due: due, flagged: r.priority > 0 && r.priority <= 4)
                }
                cont.resume(returning: items)
            }
        }
    }

    func reminder(id: String) -> ReminderItem? {
        guard remindersAccess() == .granted, let r = store.calendarItem(withIdentifier: id) as? EKReminder, !r.isCompleted else { return nil }
        let due = r.dueDateComponents.flatMap { Calendar.current.date(from: $0) }
        return ReminderItem(id: r.calendarItemIdentifier, title: r.title ?? "Untitled", listName: r.calendar.title, due: due,
                            flagged: r.priority > 0 && r.priority <= 4)
    }

    /// Optional write, behind its own switch (W10).
    func markDone(id: String) -> Bool {
        guard let r = store.calendarItem(withIdentifier: id) as? EKReminder else { return false }
        r.isCompleted = true
        return (try? store.save(r, commit: true)) != nil
    }
}

extension PlanService {
    static func openFocusSettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Focus") { NSWorkspace.shared.open(url) }
    }
    static func openAutomationSettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Automation") { NSWorkspace.shared.open(url) }
    }
}
