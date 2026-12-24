import Foundation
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
        ("💤", "Đi ngủ"),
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
    var isUrgent: Bool = false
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
        var isUrgent = false
        var isBedtime = false

        func strip(_ phrase: String) {
            if text.contains(phrase) {
                text = text.replacingOccurrences(of: phrase, with: " ")
                matched = true
            }
        }

        // Emergency keywords: "khẩn cấp 7h họp", "gấp gọi điện"
        for phrase in ["khẩn cấp", "cực gấp", "gấp", "urgent"] where text.contains(phrase) {
            isUrgent = true
            strip(phrase)
            break
        }
        // Bedtime preset: "đi ngủ" defaults to 22:30 with the zzz cat.
        if text.contains("đi ngủ") || text.contains("giờ ngủ") || text.contains("ngủ ngon") {
            isBedtime = true
            matched = true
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

        if isBedtime && hour == nil {
            hour = 22
            minute = 30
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
        return QuickParse(title: title, date: date, matched: matched, isUrgent: isUrgent)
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
    case catUrgent = "cat-urgent"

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
             .catLazy, .catUrgent:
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
        case .catUrgent: return "Mèo khẩn cấp"
        }
    }
    static func suggested(for title: String) -> Sticker {
        let t = title.lowercased()
        if t.contains("khẩn cấp") || t.contains("gấp") { return .catUrgent }
        if t.contains("nước") { return .water }
        if t.contains("tập") || t.contains("gym") || t.contains("chạy") { return .workout }
        if t.contains("học") || t.contains("bài") || t.contains("thi") { return .study }
        if t.contains("sinh nhật") || t.contains("tiệc") { return .party }
        if t.contains("deadline") || t.contains("hạn chót") { return .catDeadline }
        if t.contains("ăn") || t.contains("cơm") { return .catHungry }
        if t.contains("ngủ") { return .catSleepy }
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
    var resource: String = ""
    var fileURL: URL? = nil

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
        if view.accessibilityIdentifier != (fileURL?.path ?? resource) {
            load(into: view)
        }
    }

    private func load(into view: UIImageView) {
        if let fileURL {
            view.accessibilityIdentifier = fileURL.path
            view.image = Self.animatedImage(fileURL: fileURL)
        } else {
            view.accessibilityIdentifier = resource
            view.image = Self.animatedImage(named: resource)
        }
        view.startAnimating()
    }

    private static let cache = NSCache<NSString, UIImage>()

    static func animatedImage(named name: String) -> UIImage? {
        if let cached = cache.object(forKey: name as NSString) {
            return cached
        }
        guard let url = Bundle.main.url(forResource: name, withExtension: "gif")
        else { return nil }
        return animatedImage(fileURL: url)
    }

    static func animatedImage(fileURL url: URL) -> UIImage? {
        if let cached = cache.object(forKey: url.path as NSString) {
            return cached
        }
        guard let data = try? Data(contentsOf: url),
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
            cache.setObject(image, forKey: url.path as NSString)
        }
        return image
    }
}

// MARK: - User-supplied custom GIFs (downloaded on-device at runtime)

/// Lets the user paste any GIF link (e.g. one they found themselves);
/// the app downloads it to Documents/CustomGIFs on their phone only.
/// Nothing is hardcoded or bundled in the app.
enum CustomGIFStore {
    static let maxBytes = 5 * 1024 * 1024

    static var directory: URL {
        let docs = FileManager.default.urls(for: .documentDirectory,
                                            in: .userDomainMask)[0]
        let dir = docs.appendingPathComponent("CustomGIFs", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir,
                                                 withIntermediateDirectories: true)
        return dir
    }

    static func url(for filename: String?) -> URL? {
        guard let filename, !filename.isEmpty else { return nil }
        let url = directory.appendingPathComponent(filename)
        return FileManager.default.fileExists(atPath: url.path) ? url : nil
    }

    static func list() -> [String] {
        let names = (try? FileManager.default.contentsOfDirectory(
            atPath: directory.path)) ?? []
        return names.filter { $0.lowercased().hasSuffix(".gif") }.sorted()
    }

    static func delete(_ filename: String) {
        try? FileManager.default.removeItem(
            at: directory.appendingPathComponent(filename))
    }

    enum ImportError: LocalizedError {
        case badLink, tooBig, notGIF, network
        var errorDescription: String? {
            switch self {
            case .badLink: return "Link chưa đúng. Dán link trực tiếp tới file .gif nhé."
            case .tooBig: return "GIF nặng quá 5MB, chọn GIF nhẹ hơn nhé."
            case .notGIF: return "Link này không phải file GIF. Thử link .gif trực tiếp nhé."
            case .network: return "Không tải được, kiểm tra mạng rồi thử lại nhé."
            }
        }
    }

    /// Split a bulk paste (one link per line, or space/comma separated).
    static func parseLinks(_ text: String) -> [String] {
        text.split(whereSeparator: { $0.isWhitespace || $0 == "," })
            .map(String.init)
            .filter { $0.lowercased().hasPrefix("http") }
    }

    /// Download + validate (GIF header, <= 5MB) + save. Returns filename.
    static func download(from link: String) async throws -> String {
        let trimmed = link.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let url = URL(string: trimmed),
              let scheme = url.scheme?.lowercased(),
              scheme == "https" || scheme == "http" else {
            throw ImportError.badLink
        }
        let data: Data
        do {
            let (downloaded, response) = try await URLSession.shared.data(from: url)
            if let http = response as? HTTPURLResponse,
               !(200..<300).contains(http.statusCode) {
                throw ImportError.network
            }
            data = downloaded
        } catch let error as ImportError {
            throw error
        } catch {
            throw ImportError.network
        }
        guard data.count <= maxBytes else { throw ImportError.tooBig }
        let header = String(bytes: data.prefix(6), encoding: .ascii) ?? ""
        guard header == "GIF87a" || header == "GIF89a" else {
            throw ImportError.notGIF
        }
        let filename = "custom-\(UUID().uuidString).gif"
        do {
            try data.write(to: directory.appendingPathComponent(filename),
                           options: .atomic)
        } catch {
            throw ImportError.network
        }
        return filename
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
    @State private var customGIFs: [String] = []
    @State private var gifLink = ""
    @State private var gifStatus: String?
    @State private var gifDownloading = false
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

                customGIFSection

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
        .onAppear { customGIFs = CustomGIFStore.list() }
        .navigationTitle("Kho meme")
        .navigationBarTitleDisplayMode(.inline)
    }

    private var customGIFSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("🎞️ GIF của tôi").font(.headline)
            Text("Dán một hoặc nhiều link GIF bạn thích (mỗi link một dòng, link trực tiếp .gif), app tải hết về máy bạn. Chọn GIF cho từng việc ở màn thêm/sửa việc.")
                .font(.subheadline)
                .foregroundStyle(.secondary)
            HStack(spacing: 10) {
                TextField("Dán link GIF của bạn (nhiều link, mỗi dòng một link)",
                          text: $gifLink, axis: .vertical)
                    .lineLimit(1...5)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .keyboardType(.URL)
                    .padding(12)
                    .background(Color(.systemGroupedBackground),
                                in: RoundedRectangle(cornerRadius: 12))
                Button {
                    importCustomGIF()
                } label: {
                    if gifDownloading {
                        ProgressView()
                    } else {
                        Text("Tải tất cả").font(.subheadline.weight(.bold))
                    }
                }
                .disabled(gifDownloading
                          || gifLink.trimmingCharacters(in: .whitespaces).isEmpty)
            }
            if let gifStatus {
                Text(gifStatus)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
            }
            if customGIFs.isEmpty {
                Text("Chưa có GIF nào của bạn.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            } else {
                LazyVGrid(columns: columns, spacing: 14) {
                    ForEach(customGIFs, id: \.self) { name in
                        VStack(spacing: 5) {
                            if let url = CustomGIFStore.url(for: name) {
                                AnimatedGIFView(fileURL: url)
                                    .frame(width: 76, height: 76)
                                    .clipShape(RoundedRectangle(cornerRadius: 14))
                            }
                            Button(role: .destructive) {
                                CustomGIFStore.delete(name)
                                customGIFs = CustomGIFStore.list()
                            } label: {
                                Label("Xóa", systemImage: "trash")
                                    .font(.caption2.weight(.semibold))
                            }
                        }
                    }
                }
            }
        }
        .padding(14)
        .background(Color(.secondarySystemGroupedBackground),
                    in: RoundedRectangle(cornerRadius: 20))
    }

    private func importCustomGIF() {
        let links = CustomGIFStore.parseLinks(gifLink)
        guard !links.isEmpty else {
            gifStatus = "Chưa thấy link nào. Dán link trực tiếp .gif nhé."
            return
        }
        gifDownloading = true
        gifStatus = "Đang tải 0/\(links.count) GIF…"
        Task {
            var saved = 0
            var errors: [String] = []
            for (index, link) in links.enumerated() {
                await MainActor.run {
                    gifStatus = "Đang tải \(index + 1)/\(links.count) GIF…"
                }
                do {
                    _ = try await CustomGIFStore.download(from: link)
                    saved += 1
                } catch {
                    errors.append("Link \(index + 1): \(error.localizedDescription)")
                }
            }
            await MainActor.run {
                if saved > 0 { gifLink = "" }
                var status = "Đã tải \(saved)/\(links.count) GIF về máy 🎉"
                if !errors.isEmpty {
                    status += "\n" + errors.joined(separator: "\n")
                }
                gifStatus = status
                customGIFs = CustomGIFStore.list()
                gifDownloading = false
            }
        }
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

// MARK: - Chế độ hài bựa (funny microcopy, toggle in Settings)

enum FunnyCopy {
    static var enabled: Bool {
        UserDefaults.standard.object(forKey: "funnyMode") as? Bool ?? true
    }

    /// Rotates once per day so lines feel fresh but don't flicker on redraw.
    private static func daily(_ lines: [String]) -> String {
        let day = Calendar.current.ordinality(of: .day, in: .year, for: Date()) ?? 1
        return lines[day % lines.count]
    }

    static func empty(plain: String) -> String {
        guard enabled else { return plain }
        return daily([
            "Trống trơn, mèo cũng đang ngủ 😴",
            "Không có việc nào, mèo duyệt rồi 🐱",
            "Rảnh rang như mèo phơi nắng ☀️",
            "Sạch việc! Mèo đang vỗ tay nè 👏",
        ])
    }

    static func completion() -> String {
        guard enabled else { return "Đã xong" }
        return [
            "Xong rồi, đỉnh của chóp 🎉",
            "Quá dữ, mèo bái phục 🙀",
            "Một việc nữa bay màu, giỏi ghê ✨",
            "Xong! Cho mèo xin miếng cá ăn mừng 🐟",
            "Chốt đơn! Việc này không làm khó được bạn 💪",
        ].randomElement() ?? "Đã xong"
    }

    static var overdueTitle: String {
        guard enabled else { return "Quá hạn" }
        return daily([
            "Quá hạn rồi kìa, mèo nhìn bạn đó 👀",
            "Quá hạn nè, mèo chờ hơi lâu rồi 🐱",
            "Mấy việc này đang dỗi vì bị quên đó 😾",
        ])
    }

    static func snoozeLabel(minutes: Int) -> String {
        enabled ? "Lùi \(minutes) phút 😴" : "Lùi \(minutes) phút"
    }

    static var snoozeCaption: String {
        enabled ? "Ngủ nướng thêm ít phút, mèo canh cho 😴" : "Báo lại sau ít phút"
    }

    static func greeting(now: Date = Date()) -> String {
        let hour = Calendar.current.component(.hour, from: now)
        if !enabled {
            switch hour {
            case 5..<11: return "Chào buổi sáng"
            case 11..<14: return "Chào buổi trưa"
            case 14..<18: return "Chào buổi chiều"
            case 18..<23: return "Chào buổi tối"
            default: return "Đã khuya rồi"
            }
        }
        switch hour {
        case 5..<11: return daily(["Sáng rồi, mèo dậy trước bạn đó 🌤️",
                                    "Chào buổi sáng, cà phê đâu rồi? ☕"])
        case 11..<14: return daily(["Trưa rồi, ăn gì chưa bạn ơi 🍚",
                                     "Giờ cơm trưa, mèo cũng đói rồi 🐟"])
        case 14..<18: return daily(["Chiều rồi, cố thêm chút nữa thôi 💪",
                                     "Buổi chiều buồn ngủ, mèo hiểu mà 😴"])
        case 18..<23: return daily(["Tối rồi, xong việc là được nghỉ 🌙",
                                     "Buổi tối chill thôi, đừng quên việc nhé ✨"])
        default: return daily(["Khuya rồi, mèo giục đi ngủ đó 🦉",
                               "Giờ này còn thức, mèo nể luôn 😴"])
        }
    }

    static func alarmLine(urgent: Bool) -> String {
        if urgent {
            return enabled ? "Việc gấp đó, xử lý xong mèo thưởng cá 🐟"
                           : "Việc khẩn cấp, cần xử lý ngay"
        }
        guard enabled else { return "Đến giờ rồi" }
        return [
            "Dậy đi, việc đang chờ, mèo không làm hộ đâu 🐱",
            "Đến giờ rồi nè, mèo gõ chuông mỏi tay rồi 🔔",
            "Việc gọi bạn đó, mèo chỉ đưa thư thôi 📩",
            "Bắt đầu thôi, xong sớm nghỉ sớm 🎉",
        ].randomElement() ?? "Đến giờ rồi"
    }

    static func notificationSubtitle() -> String {
        guard enabled else { return "Đến giờ rồi" }
        return daily([
            "Đến giờ rồi nè, mèo gõ chuông đó 🔔",
            "Việc gọi bạn kìa, mèo đưa thư thôi 📩",
            "Tới giờ rồi, đừng để mèo chờ 👀",
        ])
    }

    static func mascotTap() -> String {
        guard enabled else { return "Meo!" }
        return [
            "Meo! Chạm nữa là mèo tính phí đó 🐱",
            "Đừng chọc mèo, mèo đang canh việc cho bạn 👀",
            "Mèo tin bạn làm được, cố lên 💪",
            "Uống miếng nước đi, mèo nhắc đó 💧",
            "Xong việc sớm, mèo cho ngủ nướng 😴",
            "Mèo đẹp trai nhất kho meme này đó 😎",
        ].randomElement() ?? "Meo!"
    }
}

/// Random meme sticker + funny line that pops when an item is completed.
struct CompletionReactionView: View {
    let trigger: Int
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var visible = false
    @State private var sticker: Sticker = .catCelebrate
    @State private var line = ""
    @State private var hideTask: Task<Void, Never>?

    var body: some View {
        Group {
            if visible {
                VStack(spacing: 6) {
                    StickerAnimatedImage(sticker: sticker, size: 110)
                    Text(line)
                        .font(.subheadline.weight(.bold))
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 8)
                        .background(Color(.secondarySystemGroupedBackground),
                                    in: Capsule())
                        .shadow(radius: 8, y: 3)
                }
                .transition(.scale(scale: 0.6).combined(with: .opacity))
            }
        }
        .allowsHitTesting(false)
        .onChange(of: trigger) { _, _ in
            guard trigger > 0 else { return }
            sticker = [.catCelebrate, .catParty, .party, .catDone, .excited, .catLove]
                .randomElement() ?? .catCelebrate
            line = FunnyCopy.completion()
            hideTask?.cancel()
            withAnimation(reduceMotion ? .easeOut(duration: 0.2)
                                       : .spring(response: 0.45, dampingFraction: 0.55)) {
                visible = true
            }
            hideTask = Task {
                try? await Task.sleep(nanoseconds: 1_900_000_000)
                guard !Task.isCancelled else { return }
                withAnimation(.easeOut(duration: 0.3)) { visible = false }
            }
        }
    }
}
