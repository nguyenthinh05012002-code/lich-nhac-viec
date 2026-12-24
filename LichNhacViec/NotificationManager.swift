import Foundation
import UserNotifications
import UIKit

/// Local notifications: these are scheduled with iOS itself, so they fire
/// automatically even when the app is closed (or the phone is locked).
final class NotificationManager: NSObject, UNUserNotificationCenterDelegate {
    static let shared = NotificationManager()
    private let center = UNUserNotificationCenter.current()
    static let categoryID = "REMINDER_ALARM"

    /// Called when the user taps "Đã xong" on a notification.
    var onMarkDone: ((UUID) -> Void)?
    /// Called when an alarm fires while the app is open, or the user taps
    /// the notification body — the app shows the lively alarm screen.
    var onAlarmPresented: ((UUID) -> Void)?

    /// Actions received before the UI wired its callbacks (cold launch
    /// from a notification). ContentView drains these on appear.
    private(set) var pendingDoneIDs: [UUID] = []
    private(set) var pendingAlarmID: UUID?

    func drainPending() -> (done: [UUID], alarm: UUID?) {
        let result = (pendingDoneIDs, pendingAlarmID)
        pendingDoneIDs = []
        pendingAlarmID = nil
        return result
    }

    func authorizationStatus(_ completion: @escaping (UNAuthorizationStatus) -> Void) {
        center.getNotificationSettings { completion($0.authorizationStatus) }
    }

    func setUp() {
        center.delegate = self
        let done = UNNotificationAction(identifier: "DONE", title: "Đã xong", options: [.foreground])
        let snooze5 = UNNotificationAction(identifier: "SNOOZE_5", title: "Báo lại 5 phút", options: [])
        let snooze10 = UNNotificationAction(identifier: "SNOOZE_10", title: "Báo lại 10 phút", options: [])
        let snooze30 = UNNotificationAction(identifier: "SNOOZE_30", title: "Báo lại 30 phút", options: [])
        let category = UNNotificationCategory(
            identifier: Self.categoryID,
            actions: [done, snooze5, snooze10, snooze30],
            intentIdentifiers: [],
            options: [.customDismissAction]
        )
        center.setNotificationCategories([category])
    }

    func requestPermission() {
        center.requestAuthorization(options: [.alert, .sound, .badge]) { _, _ in }
    }

    /// Rebuild every pending notification from the current data.
    /// iOS keeps at most 64 pending requests per app, so we schedule the
    /// soonest 60, including several future occurrences of repeating items
    /// (so repeats keep notifying even if the app is never opened).
    func reschedule(items: [ReminderItem]) {
        // Remove only our scheduled alarms. Snooze requests the user just
        // set must survive an app reopen, so keep identifiers with the
        // "snooze-" prefix.
        center.getPendingNotificationRequests { [weak self] pending in
            guard let self else { return }
            let stale = pending.map(\.identifier).filter { !$0.hasPrefix("snooze-") }
            self.center.removePendingNotificationRequests(withIdentifiers: stale)
            self.schedule(items: items)
        }
    }

    private var badgeCount = 0

    private func schedule(items: [ReminderItem]) {
        let cal = Calendar.current
        badgeCount = items.filter {
            !$0.isDone && ($0.isOverdue || cal.isDateInToday($0.dueDate))
        }.count
        let now = Date()
        var planned: [(fire: Date, item: ReminderItem, occurrence: Int)] = []

        for item in items where !item.isDone {
            if item.repeatRule == .none {
                if item.fireDate > now {
                    planned.append((item.fireDate, item, 0))
                }
            } else {
                var due = item.nextDueDate(after: now.addingTimeInterval(TimeInterval(item.remindBefore.rawValue)))
                for occurrence in 0..<8 {
                    let fire = due.addingTimeInterval(-TimeInterval(item.remindBefore.rawValue))
                    if fire > now {
                        planned.append((fire, item, occurrence))
                    }
                    due = item.nextDueDate(after: due)
                }
            }
        }

        planned.sort { $0.fire < $1.fire }
        for entry in planned.prefix(60) {
            let content = makeContent(for: entry.item, dueDate: entry.fire.addingTimeInterval(TimeInterval(entry.item.remindBefore.rawValue)))
            let comps = Calendar.current.dateComponents(
                [.year, .month, .day, .hour, .minute, .second], from: entry.fire)
            let trigger = UNCalendarNotificationTrigger(dateMatching: comps, repeats: false)
            let request = UNNotificationRequest(
                identifier: "\(entry.item.id.uuidString)-\(entry.occurrence)",
                content: content,
                trigger: trigger
            )
            center.add(request)
        }
        updateBadge(items: items)
    }

    func snooze(itemID: UUID, title: String, body: String, sound: AlarmSound, minutes: Int) {
        let content = UNMutableNotificationContent()
        content.title = title
        content.subtitle = "Đến giờ rồi nè!"
        content.body = body
        attachBell(to: content)
        content.sound = notificationSound(for: sound)
        content.categoryIdentifier = Self.categoryID
        content.interruptionLevel = .timeSensitive
        content.threadIdentifier = itemID.uuidString
        content.userInfo = ["itemID": itemID.uuidString, "sound": sound.rawValue]
        let trigger = UNTimeIntervalNotificationTrigger(
            timeInterval: TimeInterval(minutes * 60), repeats: false)
        let request = UNNotificationRequest(
            identifier: "snooze-\(itemID.uuidString)-\(Date().timeIntervalSince1970)",
            content: content, trigger: trigger)
        center.add(request)
    }

    private func makeContent(for item: ReminderItem, dueDate: Date) -> UNMutableNotificationContent {
        let content = UNMutableNotificationContent()
        content.title = item.isImportant ? "⭐ \(item.title)" : "🔔 \(item.title)"
        content.subtitle = "Đến giờ rồi nè!"
        attachBell(to: content, sticker: item.sticker)
        let lunar = LunarCalendar.from(dueDate)
        var body = "Hẹn lúc \(DateFmt.time(dueDate)) · \(DateFmt.dayMonth(dueDate)) · \(lunar.text)"
        if !item.note.isEmpty { body += "\n\(item.note)" }
        content.body = body
        content.sound = notificationSound(for: item.sound)
        content.categoryIdentifier = Self.categoryID
        content.interruptionLevel = .timeSensitive
        content.threadIdentifier = item.id.uuidString
        content.relevanceScore = item.isImportant ? 1.0 : 0.5
        // Badge iOS shows when this fires while the app is closed:
        // overdue + due-today items still unresolved at schedule time.
        content.badge = NSNumber(value: max(1, badgeCount))
        content.userInfo = ["itemID": item.id.uuidString, "sound": item.sound.rawValue]
        return content
    }

    /// Attach the cute bell image so the notification shows a friendly
    /// picture (thumbnail on the banner, big when long-pressed).
    /// The system moves the file, so hand it a fresh copy each time.
    private func attachBell(to content: UNMutableNotificationContent, sticker: Sticker? = nil) {
        // Prefer the animated GIF so the notification moves when expanded;
        // fall back to the static sticker PNG, then the bell picture.
        let gifSource = sticker?.gifName.flatMap {
            Bundle.main.url(forResource: $0, withExtension: "gif")
        }
        let source = gifSource ?? sticker.flatMap {
            Bundle.main.url(forResource: $0.fileName, withExtension: "png")
        } ?? Bundle.main.url(forResource: "bell", withExtension: "png")
        guard let source else { return }
        let copy = FileManager.default.temporaryDirectory
            .appendingPathComponent(
                "sticker-\(UUID().uuidString).\(source.pathExtension)")
        do {
            try FileManager.default.copyItem(at: source, to: copy)
            content.attachments = [try UNNotificationAttachment(
                identifier: "bell", url: copy, options: nil)]
        } catch {
            // Notification still works without the picture.
        }
    }

    /// Focus (Pomodoro) end notification; identifier kept across reschedules.
    func scheduleFocusEnd(after seconds: TimeInterval, label: String) {
        center.removePendingNotificationRequests(withIdentifiers: ["snooze-focus"])
        let content = UNMutableNotificationContent()
        content.title = "🎉 \(label)"
        content.subtitle = "Giỏi lắm, nghỉ một chút nhé!"
        content.body = "Phiên tập trung đã kết thúc."
        attachBell(to: content, sticker: .catDone)
        content.sound = notificationSound(for: .chime)
        content.interruptionLevel = .timeSensitive
        let trigger = UNTimeIntervalNotificationTrigger(
            timeInterval: max(1, seconds), repeats: false)
        center.add(UNNotificationRequest(
            identifier: "snooze-focus", content: content, trigger: trigger))
    }

    func cancelFocusEnd() {
        center.removePendingNotificationRequests(withIdentifiers: ["snooze-focus"])
    }

    private func notificationSound(for sound: AlarmSound) -> UNNotificationSound {
        if let file = sound.fileName {
            return UNNotificationSound(named: UNNotificationSoundName(file))
        }
        return .default
    }

    private func updateBadge(items: [ReminderItem]) {
        let cal = Calendar.current
        let count = items.filter {
            !$0.isDone && ($0.isOverdue || cal.isDateInToday($0.dueDate))
        }.count
        center.setBadgeCount(count)
    }

    // MARK: - UNUserNotificationCenterDelegate

    /// Alarm fires while the app is open: show the in-app alarm screen
    /// (animated bell + looping sound + haptics) instead of a banner.
    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification,
        withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void
    ) {
        if let id = itemID(from: notification.request.content.userInfo) {
            DispatchQueue.main.async { self.onAlarmPresented?(id) }
            completionHandler([])
        } else {
            completionHandler([.banner, .sound, .badge])
        }
    }

    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        didReceive response: UNNotificationResponse,
        withCompletionHandler completionHandler: @escaping () -> Void
    ) {
        let content = response.notification.request.content
        let id = itemID(from: content.userInfo)
        let sound = AlarmSound(rawValue: content.userInfo["sound"] as? String ?? "") ?? .chime

        switch response.actionIdentifier {
        case "DONE":
            if let id {
                DispatchQueue.main.async {
                    if let handler = self.onMarkDone { handler(id) }
                    else { self.pendingDoneIDs.append(id) }
                }
            }
        case "SNOOZE_5", "SNOOZE_10", "SNOOZE_30":
            let minutes = Int(response.actionIdentifier.dropFirst("SNOOZE_".count)) ?? 10
            if let id {
                snooze(itemID: id, title: content.title, body: content.body,
                       sound: sound, minutes: minutes)
            }
        case UNNotificationDefaultActionIdentifier:
            if let id {
                DispatchQueue.main.async {
                    if let handler = self.onAlarmPresented { handler(id) }
                    else { self.pendingAlarmID = id }
                }
            }
        default:
            break
        }
        completionHandler()
    }

    private func itemID(from userInfo: [AnyHashable: Any]) -> UUID? {
        guard let raw = userInfo["itemID"] as? String else { return nil }
        return UUID(uuidString: raw)
    }
}
