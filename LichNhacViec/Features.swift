import SwiftUI
import UIKit
import ImageIO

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
    // Original cat-meme set (drawn in scripts/generate_assets.py)
    case catShocked = "cat-shocked"
    case catParty = "cat-party"
    case catStudy = "cat-study"
    case catWorkout = "cat-workout"
    case catWater = "cat-water"
    case catLove = "cat-love"
    case catDeadline = "cat-deadline"
    case catDone = "cat-done"
    case catWaiting = "cat-waiting"
    case catCelebrate = "cat-celebrate"
    case catLazy = "cat-lazy"
    case catHungry = "cat-hungry"

    var isCatMeme: Bool { rawValue.hasPrefix("cat") }
    static var bellStickers: [Sticker] { allCases.filter { !$0.isCatMeme } }
    static var catMemes: [Sticker] { allCases.filter { $0.isCatMeme } }
    var id: String { rawValue }
    var fileName: String { "sticker-\(rawValue)" }
    /// Original animated GIF for this sticker, if one was drawn.
    var gifName: String? {
        switch self {
        case .excited, .party, .sleepy, .love, .catSleepy, .catShocked,
             .catParty, .catLove, .catDeadline, .catDone, .catCelebrate,
             .catLazy:
            return "gif-\(rawValue)"
        default:
            return nil
        }
    }
    var hasGIF: Bool { gifName != nil }
    static var gifStickers: [Sticker] { allCases.filter { $0.hasGIF } }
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
        case .catShocked: return "Mèo sốc"
        case .catParty: return "Mèo tiệc tùng"
        case .catStudy: return "Mèo học bài"
        case .catWorkout: return "Mèo tập gym"
        case .catWater: return "Mèo uống nước"
        case .catLove: return "Mèo yêu"
        case .catDeadline: return "Mèo deadline"
        case .catDone: return "Mèo xong việc"
        case .catWaiting: return "Mèo chờ đợi"
        case .catCelebrate: return "Mèo ăn mừng"
        case .catLazy: return "Mèo lười"
        case .catHungry: return "Mèo đói"
        }
    }
    static func suggested(for title: String) -> Sticker {
        let t = title.lowercased()
        if t.contains("nước") { return .water }
        if t.contains("tập") || t.contains("gym") || t.contains("chạy") { return .workout }
        if t.contains("học") || t.contains("bài") || t.contains("thi") { return .study }
        if t.contains("sinh nhật") || t.contains("tiệc") { return .party }
        if t.contains("deadline") || t.contains("hạn chót") { return .catDeadline }
        if t.contains("ăn") || t.contains("cơm") { return .catHungry }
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


// MARK: - Animated GIF (original GIFs bundled with the app)

/// Plays a bundled .gif in a UIImageView via ImageIO frame extraction.
struct AnimatedGIFView: UIViewRepresentable {
    let resource: String

    func makeUIView(context: Context) -> UIImageView {
        let view = UIImageView()
        view.contentMode = .scaleAspectFit
        view.clipsToBounds = true
        view.setContentHuggingPriority(.defaultLow, for: .horizontal)
        view.setContentHuggingPriority(.defaultLow, for: .vertical)
        load(into: view)
        return view
    }

    func updateUIView(_ view: UIImageView, context: Context) {
        if view.accessibilityIdentifier != resource {
            load(into: view)
        }
    }

    private func load(into view: UIImageView) {
        view.accessibilityIdentifier = resource
        view.image = Self.animatedImage(named: resource)
        view.startAnimating()
    }

    private static let cache = NSCache<NSString, UIImage>()

    static func animatedImage(named name: String) -> UIImage? {
        if let cached = cache.object(forKey: name as NSString) {
            return cached
        }
        guard let url = Bundle.main.url(forResource: name, withExtension: "gif"),
              let data = try? Data(contentsOf: url),
              let source = CGImageSourceCreateWithData(data as CFData, nil)
        else { return nil }
        let count = CGImageSourceGetCount(source)
        var frames: [UIImage] = []
        var duration: Double = 0
        for index in 0..<count {
            guard let cgImage = CGImageSourceCreateImageAtIndex(source, index, nil)
            else { continue }
            frames.append(UIImage(cgImage: cgImage))
            var delay = 0.1
            if let props = CGImageSourceCopyPropertiesAtIndex(source, index, nil)
                as? [CFString: Any],
               let gif = props[kCGImagePropertyGIFDictionary] as? [CFString: Any] {
                if let unclamped = gif[kCGImagePropertyGIFUnclampedDelayTime] as? Double,
                   unclamped > 0 {
                    delay = unclamped
                } else if let clamped = gif[kCGImagePropertyGIFDelayTime] as? Double,
                          clamped > 0 {
                    delay = clamped
                }
            }
            duration += delay
        }
        guard frames.count > 1 else { return frames.first }
        let image = UIImage.animatedImage(with: frames, duration: duration)
        if let image {
            cache.setObject(image, forKey: name as NSString)
        }
        return image
    }
}

/// Sticker that animates when the sticker has a GIF, static PNG otherwise.
struct StickerAnimatedImage: View {
    let sticker: Sticker
    var size: CGFloat = 44
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        if let gifName = sticker.gifName, !reduceMotion {
            AnimatedGIFView(resource: gifName)
                .frame(width: size, height: size)
        } else {
            StickerImage(sticker: sticker, size: size)
        }
    }
}

// MARK: - Kho meme (sticker gallery)

struct StickerGalleryView: View {
    @State private var preview: Sticker = .catShocked
    @State private var bounce = false
    private let columns = [GridItem(.adaptive(minimum: 84), spacing: 14)]

    var body: some View {
        ScrollView {
            VStack(spacing: 22) {
                VStack(spacing: 8) {
                    StickerAnimatedImage(sticker: preview, size: 180)
                        .scaleEffect(bounce ? 1.08 : 1)
                        .rotationEffect(.degrees(bounce ? -4 : 0))
                        .shadow(color: .orange.opacity(0.25), radius: 18)
                    Text(preview.label)
                        .font(.headline)
                    Text("Bấm một sticker để xem trước. Sticker có nhãn GIF sẽ chuyển động trong app, màn hình báo thức và thông báo. Chọn sticker cho từng việc ở màn thêm/sửa việc nhé.")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                }
                .padding(.top, 8)

                gallerySection(title: "🐱 Mèo meme", stickers: Sticker.catMemes)
                gallerySection(title: "🔔 Chuông", stickers: Sticker.bellStickers)

                // Link only: no GIPHY content is embedded in the app.
                Link(destination: URL(string: "https://giphy.com/search/cat")!) {
                    Label("Xem thêm meme mèo trên GIPHY", systemImage: "safari")
                        .font(.subheadline.weight(.semibold))
                        .padding(.horizontal, 16)
                        .padding(.vertical, 12)
                        .background(Color.secondary.opacity(0.12), in: Capsule())
                }
                Text("GIF và sticker trong app là bộ vẽ riêng, đã ghép sẵn vào app. Liên kết trên mở GIPHY trong Safari để bạn xem thêm.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
            }
            .padding(16)
        }
        .background(Color(.systemGroupedBackground))
        .navigationTitle("Kho meme")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func gallerySection(title: String, stickers: [Sticker]) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(title).font(.headline)
            LazyVGrid(columns: columns, spacing: 14) {
                ForEach(stickers) { sticker in
                    Button {
                        preview = sticker
                        bounce = false
                        withAnimation(.spring(response: 0.32, dampingFraction: 0.45)) {
                            bounce = true
                        }
                    } label: {
                        VStack(spacing: 5) {
                            StickerAnimatedImage(sticker: sticker, size: 76)
                                .overlay {
                                    if preview == sticker {
                                        Circle().stroke(Color.accentColor, lineWidth: 3)
                                    }
                                }
                                .overlay(alignment: .topTrailing) {
                                    if sticker.hasGIF {
                                        Text("GIF")
                                            .font(.caption2.weight(.bold))
                                            .foregroundStyle(.white)
                                            .padding(.horizontal, 5)
                                            .padding(.vertical, 2)
                                            .background(Color.orange, in: Capsule())
                                    }
                                }
                            Text(sticker.label)
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                        }
                    }
                    .buttonStyle(.plain)
                    .sensoryFeedback(.selection, trigger: preview)
                }
            }
            .padding(14)
            .background(Color(.secondarySystemGroupedBackground),
                        in: RoundedRectangle(cornerRadius: 20))
        }
    }
}
