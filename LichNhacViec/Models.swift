import Foundation

enum RemindBefore: Int, Codable, CaseIterable, Identifiable {
    case atTime = 0
    case tenMinutes = 600
    case thirtyMinutes = 1800
    case oneHour = 3600
    case oneDay = 86400

    var id: Int { rawValue }
    var label: String {
        switch self {
        case .atTime: return "Đúng giờ"
        case .tenMinutes: return "Trước 10 phút"
        case .thirtyMinutes: return "Trước 30 phút"
        case .oneHour: return "Trước 1 giờ"
        case .oneDay: return "Trước 1 ngày"
        }
    }
}

enum RepeatRule: String, Codable, CaseIterable, Identifiable {
    case none, daily, weekly, monthly
    var id: String { rawValue }
    var label: String {
        switch self {
        case .none: return "Không lặp"
        case .daily: return "Hằng ngày"
        case .weekly: return "Hằng tuần"
        case .monthly: return "Hằng tháng"
        }
    }
    var component: Calendar.Component? {
        switch self {
        case .none: return nil
        case .daily: return .day
        case .weekly: return .weekOfYear
        case .monthly: return .month
        }
    }
}

enum AlarmSound: String, Codable, CaseIterable, Identifiable {
    case system, chime, beeps, marimba, siren
    var id: String { rawValue }
    var label: String {
        switch self {
        case .system: return "Chuông hệ thống"
        case .chime: return "Chuông ngân dịu"
        case .beeps: return "Bíp báo thức cổ điển"
        case .marimba: return "Marimba vui tai"
        case .siren: return "Còi khẩn cấp 🚨"
        }
    }
    /// File bundled in the app (must be < 30 seconds for notification use).
    var fileName: String? {
        switch self {
        case .system: return nil
        case .chime: return "chime.wav"
        case .beeps: return "beeps.wav"
        case .marimba: return "marimba.wav"
        case .siren: return "siren.wav"
        }
    }
}

struct ReminderItem: Identifiable, Codable, Equatable {
    var id: UUID = UUID()
    var title: String
    var note: String = ""
    var dueDate: Date
    var remindBefore: RemindBefore = .atTime
    var isImportant: Bool = false
    var repeatRule: RepeatRule = .none
    var sound: AlarmSound = .chime
    var isDone: Bool = false
    var createdAt: Date = Date()
    /// Optional so old saved JSON (without these keys) still decodes.
    var completedAt: Date? = nil
    var emoji: String? = nil
    var stickerID: String? = nil
    /// Emergency mode; optional so old saved JSON still decodes.
    var isUrgent: Bool? = nil
    /// Filename of a user-supplied GIF in Documents/CustomGIFs (optional,
    /// old JSON safe). The GIF itself is downloaded on-device at runtime.
    var customGIFName: String? = nil

    var urgent: Bool { isUrgent ?? false }

    var sticker: Sticker { stickerID.flatMap(Sticker.init(rawValue:)) ?? Sticker.suggested(for: title) }

    var displayEmoji: String { emoji ?? ItemCategory.emoji(for: title) }

    var fireDate: Date { dueDate.addingTimeInterval(-TimeInterval(remindBefore.rawValue)) }

    /// Next time the alarm will actually ring after `date`
    /// (accounts for the repeat rule), or nil if it never rings again.
    func nextFireDate(after date: Date) -> Date? {
        if repeatRule == .none {
            return fireDate > date ? fireDate : nil
        }
        let due = nextDueDate(after: date.addingTimeInterval(TimeInterval(remindBefore.rawValue)))
        let fire = due.addingTimeInterval(-TimeInterval(remindBefore.rawValue))
        return fire > date ? fire : nil
    }
    var isOverdue: Bool { !isDone && dueDate < Date() }

    /// Next due date strictly after `date`, honouring the repeat rule.
    /// For non-repeating items returns dueDate itself.
    func nextDueDate(after date: Date) -> Date {
        guard let component = repeatRule.component else { return dueDate }
        var next = dueDate
        let cal = Calendar.current
        var guardCount = 0
        while next <= date && guardCount < 1000 {
            next = cal.date(byAdding: component, value: 1, to: next) ?? next
            guardCount += 1
        }
        return next
    }
}

enum DateFmt {
    static let vi = Locale(identifier: "vi_VN")
    static func weekday(_ d: Date) -> String { format(d, "EEEE") }
    static func dayMonth(_ d: Date) -> String { format(d, "d 'tháng' M") }
    static func full(_ d: Date) -> String { format(d, "EEEE, d/M/yyyy") }
    static func time(_ d: Date) -> String { format(d, "HH:mm") }
    static func short(_ d: Date) -> String {
        if Calendar.current.isDateInToday(d) { return "Hôm nay \(time(d))" }
        if Calendar.current.isDateInTomorrow(d) { return "Ngày mai \(time(d))" }
        return format(d, "d/M HH:mm")
    }
    private static func format(_ d: Date, _ pattern: String) -> String {
        let f = DateFormatter()
        f.locale = vi
        f.dateFormat = pattern
        return f.string(from: d)
    }
}
