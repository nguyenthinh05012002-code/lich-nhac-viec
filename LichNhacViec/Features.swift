import SwiftUI
import UIKit

// MARK: - Theme

enum AccentTheme: String, CaseIterable, Identifiable {
    case blue, orange, green, red, teal, indigo
    var id: String { rawValue }
    var label: String {
        switch self {
        case .blue: return "Xanh dương"
        case .orange: return "Cam"
        case .green: return "Xanh lá"
        case .red: return "Đỏ"
        case .teal: return "Xanh ngọc"
        case .indigo: return "Chàm"
        }
    }
    var color: Color {
        switch self {
        case .blue: return .blue
        case .orange: return .orange
        case .green: return .green
        case .red: return .red
        case .teal: return .teal
        case .indigo: return .indigo
        }
    }
}

enum AppearanceMode: String, CaseIterable, Identifiable {
    case system, light, dark
    var id: String { rawValue }
    var label: String {
        switch self {
        case .system: return "Theo hệ thống"
        case .light: return "Sáng"
        case .dark: return "Tối"
        }
    }
    var colorScheme: ColorScheme? {
        switch self {
        case .system: return nil
        case .light: return .light
        case .dark: return .dark
        }
    }
}

// MARK: - Category emoji (auto-detected from title keywords)

enum ItemCategory {
    static func emoji(for title: String) -> String {
        let t = title.lowercased()
        let rules: [([String], String)] = [
            (["uống nước", "nước"], "💧"),
            (["tập", "gym", "chạy", "thể dục", "yoga"], "🏃"),
            (["học", "bài", "thi", "ôn"], "📚"),
            (["gọi", "điện thoại", "nhắn tin"], "📞"),
            (["họp", "làm việc", "deadline", "báo cáo"], "💼"),
            (["ăn", "cơm", "uống thuốc", "thuốc"], "🍚"),
            (["mua", "chợ", "siêu thị", "shopping"], "🛒"),
            (["sinh nhật", "tiệc", "party"], "🎂"),
            (["ngủ", "dậy", "báo thức"], "⏰"),
            (["tiền", "trả", "hóa đơn", "ngân hàng"], "💸"),
            (["đi", "bay", "xe", "du lịch"], "✈️"),
            (["chó", "mèo", "thú"], "🐶"),
        ]
        for (keys, emoji) in rules where keys.contains(where: { t.contains($0) }) {
            return emoji
        }
        return "🔔"
    }

    static let suggestions: [(emoji: String, title: String)] = [
        ("💧", "Uống nước"),
        ("🏃", "Tập thể dục"),
        ("📚", "Học bài"),
        ("📞", "Gọi điện"),
        ("💼", "Họp"),
        ("💊", "Uống thuốc"),
        ("🛒", "Đi chợ"),
        ("🧘", "Thư giãn"),
    ]
}

// MARK: - Quick-add natural language (Vietnamese)

struct QuickParse {
    var title: String
    var date: Date
    var matched: Bool
}

enum QuickAddParser {
    /// Parses things like "mai 7h30 họp", "tối nay 20h học bài",
    /// "15/1 9h sinh nhật", "chiều nay 15h30 gọi điện".
    static func parse(_ raw: String, now: Date = Date()) -> QuickParse {
        let cal = Calendar.current
        var text = " " + raw.lowercased() + " "
        var dayOffset: Int? = nil
        var explicitDay: (Int, Int)? = nil
        var hour: Int? = nil
        var minute = 0
        var matched = false

        func strip(_ phrase: String) {
            if text.contains(phrase) {
                text = text.replacingOccurrences(of: phrase, with: " ")
                matched = true
            }
        }

        if text.contains("ngày kia") { dayOffset = 2; strip("ngày kia") }
        else if text.contains("ngày mai") { dayOffset = 1; strip("ngày mai") }
        else if text.contains(" mai ") { dayOffset = 1; strip(" mai ") }
        else if text.contains("hôm nay") { dayOffset = 0; strip("hôm nay") }
        else if text.contains("tối nay") { dayOffset = 0; strip("tối nay") }
        else if text.contains("chiều nay") { dayOffset = 0; strip("chiều nay") }
        else if text.contains("sáng nay") { dayOffset = 0; strip("sáng nay") }

        var period: String? = nil
        for p in ["sáng", "trưa", "chiều", "tối", "đêm"] where text.contains(" \(p) ") {
            period = p
            strip(" \(p) ")
            break
        }

        // Explicit date d/M
        if let regex = try? NSRegularExpression(pattern: #"\b(\d{1,2})/(\d{1,2})\b"#),
           let m = regex.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)),
           let r0 = Range(m.range, in: text),
           let r1 = Range(m.range(at: 1), in: text),
           let r2 = Range(m.range(at: 2), in: text),
           let d = Int(text[r1]), let mo = Int(text[r2]), (1...31).contains(d), (1...12).contains(mo) {
            explicitDay = (d, mo)
            text.replaceSubrange(r0, with: " ")
            matched = true
        }

        // Time: 7h30 / 7h / 7:30 / 20 giờ 15
        let patterns = [#"\b(\d{1,2})h(\d{1,2})?\b"#, #"\b(\d{1,2}):(\d{2})\b"#,
                        #"\b(\d{1,2})\s*giờ(?:\s*(\d{1,2}))?\b"#]
        for pattern in patterns {
            guard hour == nil,
                  let regex = try? NSRegularExpression(pattern: pattern),
                  let m = regex.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)),
                  let r0 = Range(m.range, in: text),
                  let r1 = Range(m.range(at: 1), in: text),
                  let h = Int(text[r1]), (0...23).contains(h) else { continue }
            hour = h
            if m.range(at: 2).location != NSNotFound,
               let r2 = Range(m.range(at: 2), in: text),
               let mi = Int(text[r2]), (0...59).contains(mi) {
                minute = mi
            }
            text.replaceSubrange(r0, with: " ")
            matched = true
        }

        if var h = hour {
            if let period {
                if (period == "chiều" || period == "tối" || period == "đêm"), h < 12 { h += 12 }
                if period == "trưa", h < 11 { h += 12 }
            }
            hour = h
        } else if let period {
            hour = ["sáng": 8, "trưa": 12, "chiều": 15, "tối": 20, "đêm": 22][period]
            matched = true
        }

        var base = cal.startOfDay(for: now)
        if let explicitDay {
            var comps = cal.dateComponents([.year], from: now)
            comps.day = explicitDay.0
            comps.month = explicitDay.1
            if let d = cal.date(from: comps) {
                base = d
                if base < cal.startOfDay(for: now),
                   let next = cal.date(byAdding: .year, value: 1, to: base) {
                    base = next
                }
            }
        } else if let dayOffset {
            base = cal.date(byAdding: .day, value: dayOffset, to: base) ?? base
        }

        var date = cal.date(bySettingHour: hour ?? 9, minute: minute, second: 0, of: base) ?? base
        if explicitDay == nil, dayOffset == nil, date <= now {
            date = cal.date(byAdding: .day, value: 1, to: date) ?? date
        }

        // Rebuild title from the original text minus matched fragments:
        // fall back to cleaned lowercase text, capitalized.
        var title = text.split(separator: " ").joined(separator: " ")
        if title.isEmpty { title = raw.trimmingCharacters(in: .whitespaces) }
        if let first = title.first {
            title = first.uppercased() + title.dropFirst()
        }
        return QuickParse(title: title, date: date, matched: matched)
    }
}

// MARK: - Confetti burst (pure SwiftUI, GIF-like celebration)

struct ConfettiView: View {
    let trigger: Int
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var progress: CGFloat = 1

    private let colors: [Color] = [.red, .orange, .yellow, .green, .blue, .teal]
    private let pieces = 42

    var body: some View {
        GeometryReader { geo in
            ZStack {
                ForEach(0..<pieces, id: \.self) { i in
                    let angle = Double(i) / Double(pieces) * 2 * .pi
                    let distance = 90 + CGFloat((i * 37) % 110)
                    let x = geo.size.width / 2 + cos(angle) * distance * progress
                    let y = geo.size.height * 0.38 + sin(angle) * distance * progress
                        + progress * progress * 130
                    RoundedRectangle(cornerRadius: 2)
                        .fill(colors[i % colors.count])
                        .frame(width: 8, height: 13)
                        .rotationEffect(.degrees(Double(i * 53) + Double(progress) * 260))
                        .position(x: x, y: y)
                        .opacity(Double(1 - progress))
                }
            }
        }
        .allowsHitTesting(false)
        .onChange(of: trigger) { _, _ in
            guard trigger > 0, !reduceMotion else { return }
            progress = 0
            withAnimation(.easeOut(duration: 1.15)) { progress = 1 }
        }
    }
}

// MARK: - Progress ring

struct ProgressRing: View {
    var fraction: Double
    var size: CGFloat = 64
    var lineWidth: CGFloat = 8
    var showLabel: Bool = true

    var body: some View {
        ZStack {
            Circle()
                .stroke(Color.secondary.opacity(0.18), lineWidth: lineWidth)
            Circle()
                .trim(from: 0, to: max(0.001, min(1, fraction)))
                .stroke(Color.accentColor,
                        style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
                .rotationEffect(.degrees(-90))
                .animation(.spring(response: 0.6, dampingFraction: 0.85), value: fraction)
            if showLabel {
            Text("\(Int((fraction * 100).rounded()))%")
                .font(.caption.weight(.bold))
                .contentTransition(.numericText())
            }
        }
        .frame(width: size, height: size)
    }
}

// MARK: - Countdown text

enum Countdown {
    static func text(to date: Date, from now: Date) -> String {
        let s = Int(date.timeIntervalSince(now))
        if s <= 0 { return "đến giờ rồi" }
        if s < 60 { return "còn \(s) giây" }
        if s < 3600 { return "còn \(s / 60) phút" }
        if s < 86400 {
            let h = s / 3600, m = (s % 3600) / 60
            return m == 0 ? "còn \(h) giờ" : "còn \(h) giờ \(m) phút"
        }
        return "còn \(s / 86400) ngày"
    }
}

// MARK: - Original cute sticker set (generated by scripts/generate_assets.py)

enum Sticker: String, CaseIterable, Identifiable {
    case happy, sleepy, excited, love, party, study, workout, water, cat
    case catSleepy = "cat-sleepy"
    var id: String { rawValue }
    var fileName: String { "sticker-\(rawValue)" }
    var label: String {
        switch self {
        case .happy: return "Vui vẻ"
        case .sleepy: return "Buồn ngủ"
        case .excited: return "Hào hứng"
        case .love: return "Yêu thương"
        case .party: return "Tiệc tùng"
        case .study: return "Học bài"
        case .workout: return "Tập luyện"
        case .water: return "Uống nước"
        case .cat: return "Mèo lịch"
        case .catSleepy: return "Mèo ngủ"
        }
    }
    static func suggested(for title: String) -> Sticker {
        let t = title.lowercased()
        if t.contains("nước") { return .water }
        if t.contains("tập") || t.contains("gym") || t.contains("chạy") { return .workout }
        if t.contains("học") || t.contains("bài") || t.contains("thi") { return .study }
        if t.contains("sinh nhật") || t.contains("tiệc") { return .party }
        if t.contains("ngủ") { return .sleepy }
        if t.contains("chó") || t.contains("mèo") { return .cat }
        return .happy
    }
}

struct StickerImage: View {
    let sticker: Sticker
    var size: CGFloat = 44
    var body: some View {
        if let url = Bundle.main.url(forResource: sticker.fileName, withExtension: "png"),
           let image = UIImage(contentsOfFile: url.path) {
            Image(uiImage: image)
                .resizable()
                .scaledToFit()
                .frame(width: size, height: size)
        } else {
            Text("🔔").font(.system(size: size * 0.7))
                .frame(width: size, height: size)
        }
    }
}
