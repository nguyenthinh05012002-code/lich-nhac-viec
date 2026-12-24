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
        let funny = FunnyCopy.enabled
        let done = UNNotificationAction(identifier: "DONE",
                                        title: funny ? "Đã xong 🎉" : "Đã xong",
                                        options: [.foreground])
        let snooze5 = UNNotificationAction(identifier: "SNOOZE_5",
                                           title: funny ? "Báo lại 5 phút 😴" : "Báo lại 5 phút",
                                           options: [])
        let snooze10 = UNNotificationAction(identifier: "SNOOZE_10",
                                            title: funny ? "Báo lại 10 phút 😴" : "Báo lại 10 phút",
                                            options: [])
        let snooze30 = UNNotificationAction(identifier: "SNOOZE_30",
                                            title: funny ? "Báo lại 30 phút 😴" : "Báo lại 30 phút",
                                            options: [])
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
        // repeatIndex 0 = main alarm; 1...3 = urgent follow-ups at +1/+2/+3 min
        var planned: [(fire: Date, item: ReminderItem, occurrence: Int, repeatIndex: Int)] = []

        func plan(fire: Date, item: ReminderItem, occurrence: Int) {
            planned.append((fire, item, occurrence, 0))
            if item.urgent {
                for repeatIndex in 1...3 {
                    planned.append((fire.addingTimeInterval(TimeInterval(repeatIndex * 60)),
                                    item, occurrence, repeatIndex))
                }
            }
        }

        for item in items where !item.isDone {
            if item.repeatRule == .none {
                if item.fireDate > now {
                    plan(fire: item.fireDate, item: item, occurrence: 0)
                }
            } else {
                var due = item.nextDueDate(after: now.addingTimeInterval(TimeInterval(item.remindBefore.rawValue)))
                for occurrence in 0..<8 {
                    let fire = due.addingTimeInterval(-TimeInterval(item.remindBefore.rawValue))
                    if fire > now {
                        plan(fire: fire, item: item, occurrence: occurrence)
                    }
                    due = item.nextDueDate(after: due)
                }
            }
        }

        // Respect the iOS 64-pending cap: schedule at most 60 total,
        // reserving up to 12 slots for urgent follow-ups so they are not
        // crowded out by ordinary alarms.
        let mains = planned.filter { $0.repeatIndex == 0 }.sorted { $0.fire < $1.fire }
        let repeats = planned.filter { $0.repeatIndex > 0 }.sorted { $0.fire < $1.fire }
        let repeatBudget = min(repeats.count, 12)
        let selected = (Array(mains.prefix(60 - repeatBudget))
                        + Array(repeats.prefix(repeatBudget)))
            .sorted { $0.fire < $1.fire }
        for entry in selected {
            let due = entry.fire.addingTimeInterval(
                TimeInterval(entry.item.remindBefore.rawValue)
                - TimeInterval(entry.repeatIndex * 60))
            let content = makeContent(for: entry.item, dueDate: due,
                                      repeatIndex: entry.repeatIndex)
            let comps = Calendar.current.dateComponents(
                [.year, .month, .day, .hour, .minute, .second], from: entry.fire)
            let trigger = UNCalendarNotificationTrigger(dateMatching: comps, repeats: false)
            let identifier = entry.repeatIndex == 0
                ? "\(entry.item.id.uuidString)-\(entry.occurrence)"
                : "\(entry.item.id.uuidString)-\(entry.occurrence)-urgent\(entry.repeatIndex)"
            let request = UNNotificationRequest(
                identifier: identifier,
                content: content,
                trigger: trigger
            )
            center.add(request)
        }
        updateBadge(items: items)
    }

    /// Cancel the +1/+2/+3 minute urgent follow-ups for an item
    /// (user pressed Đã xong or snoozed, so stop nagging).
    func cancelUrgentRepeats(itemID: UUID) {
        center.getPendingNotificationRequests { [weak self] pending in
            let ids = pending.map(\.identifier).filter {
                $0.hasPrefix(itemID.uuidString) && $0.contains("-urgent")
            }
            self?.center.removePendingNotificationRequests(withIdentifiers: ids)
        }
    }

    func snooze(itemID: UUID, title: String, body: String, sound: AlarmSound,
                minutes: Int, urgent: Bool = false,
                customGIFName: String? = nil) {
        cancelUrgentRepeats(itemID: itemID)
        let effectiveSound: AlarmSound = urgent ? .siren : sound
        let content = UNMutableNotificationContent()
        content.title = urgent && !title.contains("KHẨN CẤP")
            ? "🚨 KHẨN CẤP: \(title)" : title
        content.subtitle = urgent ? "Khẩn cấp! Báo lại nè!" : "Đến giờ rồi nè!"
        content.body = body
        attachBell(to: content, sticker: urgent ? .catUrgent : nil,
                   customGIFName: customGIFName)
        content.sound = notificationSound(for: effectiveSound)
        content.categoryIdentifier = Self.categoryID
        content.interruptionLevel = .timeSensitive
        content.relevanceScore = urgent ? 1.0 : 0.5
        content.threadIdentifier = itemID.uuidString
        content.userInfo = ["itemID": itemID.uuidString,
                            "sound": effectiveSound.rawValue,
                            "urgent": urgent,
                            "customGIF": customGIFName ?? ""]
        let trigger = UNTimeIntervalNotificationTrigger(
            timeInterval: TimeInterval(minutes * 60), repeats: false)
        let request = UNNotificationRequest(
            identifier: "snooze-\(itemID.uuidString)-\(Date().timeIntervalSince1970)",
            content: content, trigger: trigger)
        center.add(request)
    }

    private func makeContent(for item: ReminderItem, dueDate: Date,
                             repeatIndex: Int = 0) -> UNMutableNotificationContent {
        let content = UNMutableNotificationContent()
        if item.urgent {
            content.title = "🚨 KHẨN CẤP: \(item.title)"
            content.subtitle = repeatIndex > 0
                ? "Nhắc lại lần \(repeatIndex) — bấm Đã xong để dừng!"
                : "Khẩn cấp! Đến giờ rồi nè!"
        } else {
            content.title = item.isImportant ? "⭐ \(item.title)" : "🔔 \(item.title)"
            content.subtitle = FunnyCopy.notificationSubtitle()
        }
        attachBell(to: content, sticker: item.urgent ? .catUrgent : item.sticker,
                   customGIFName: item.customGIFName)
        let lunar = LunarCalendar.from(dueDate)
        var body = "Hẹn lúc \(DateFmt.time(dueDate)) · \(DateFmt.dayMonth(dueDate)) · \(lunar.text)"
        if !item.note.isEmpty { body += "\n\(item.note)" }
        content.body = body
        let effectiveSound: AlarmSound = item.urgent ? .siren : item.sound
        content.sound = notificationSound(for: effectiveSound)
        content.categoryIdentifier = Self.categoryID
        content.interruptionLevel = .timeSensitive
        content.threadIdentifier = item.id.uuidString
        content.relevanceScore = (item.urgent || item.isImportant) ? 1.0 : 0.5
        // Badge iOS shows when this fires while the app is closed:
        // overdue + due-today items still unresolved at schedule time.
        content.badge = NSNumber(value: max(1, badgeCount))
        content.userInfo = ["itemID": item.id.uuidString,
                            "sound": effectiveSound.rawValue,
                            "urgent": item.urgent,
                            "customGIF": item.customGIFName ?? ""]
        return content
    }

    /// Attach the cute bell image so the notification shows a friendly
    /// picture (thumbnail on the banner, big when long-pressed).
    /// The system moves the file, so hand it a fresh copy each time.
    private func attachBell(to content: UNMutableNotificationContent,
                            sticker: Sticker? = nil,
                            customGIFName: String? = nil) {
        // User's own GIF first, then the animated sticker GIF so the
        // notification moves when expanded; fall back to PNG, then bell.
        let gifSource = CustomGIFStore.url(for: customGIFName)
            ?? sticker?.gifName.flatMap {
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

        let urgent = content.userInfo["urgent"] as? Bool ?? false
        switch response.actionIdentifier {
        case "DONE":
            if let id {
                cancelUrgentRepeats(itemID: id)
                DispatchQueue.main.async {
                    if let handler = self.onMarkDone { handler(id) }
                    else { self.pendingDoneIDs.append(id) }
                }
            }
        case "SNOOZE_5", "SNOOZE_10", "SNOOZE_30":
            let minutes = Int(response.actionIdentifier.dropFirst("SNOOZE_".count)) ?? 10
            if let id {
                let customGIF = content.userInfo["customGIF"] as? String
                snooze(itemID: id, title: content.title, body: content.body,
                       sound: sound, minutes: minutes, urgent: urgent,
                       customGIFName: (customGIF?.isEmpty == false) ? customGIF : nil)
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
