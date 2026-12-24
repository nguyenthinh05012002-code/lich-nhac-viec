import SwiftUI
import AVFoundation

struct ItemEditorView: View {
    @EnvironmentObject private var store: Store
    @Environment(\.dismiss) private var dismiss

    /// nil = creating a new item.
    var existing: ReminderItem?
    var prefilledDate: Date?

    @State private var title: String
    @State private var note: String
    @State private var dueDate: Date
    @State private var remindBefore: RemindBefore
    @State private var isImportant: Bool
    @State private var isUrgent: Bool
    @State private var repeatRule: RepeatRule
    @State private var sound: AlarmSound
    @State private var previewPlayer: AVAudioPlayer?
    @State private var stickerRaw: String
    @State private var customGIFName: String?
    @State private var gifLink = ""
    @State private var gifStatus: String?
    @State private var gifDownloading = false
    @State private var savedGIFs: [String] = []
    @AppStorage("defaultSound") private var defaultSoundRaw = AlarmSound.chime.rawValue

    init(existing: ReminderItem? = nil, prefilledDate: Date? = nil) {
        self.existing = existing
        self.prefilledDate = prefilledDate
        _title = State(initialValue: existing?.title ?? "")
        _note = State(initialValue: existing?.note ?? "")
        _dueDate = State(initialValue: existing?.dueDate ?? prefilledDate
            ?? Calendar.current.date(byAdding: .hour, value: 1, to: Date()) ?? Date())
        _remindBefore = State(initialValue: existing?.remindBefore ?? .tenMinutes)
        _isImportant = State(initialValue: existing?.isImportant ?? false)
        _isUrgent = State(initialValue: existing?.urgent ?? false)
        _repeatRule = State(initialValue: existing?.repeatRule ?? .none)
        _sound = State(initialValue: existing?.sound
            ?? AlarmSound(rawValue: UserDefaults.standard.string(forKey: "defaultSound") ?? "")
            ?? .chime)
        _stickerRaw = State(initialValue: existing?.sticker.rawValue ?? Sticker.happy.rawValue)
        _customGIFName = State(initialValue: existing?.customGIFName)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Tên việc, ví dụ: mai 7h30 họp", text: $title)
                        .font(.body.weight(.medium))
                        .onSubmit { applyQuickParse() }
                    if QuickAddParser.parse(title).matched {
                        Button {
                            applyQuickParse()
                        } label: {
                            Label("Tự điền ngày giờ từ tên việc", systemImage: "wand.and.stars")
                                .font(.subheadline.weight(.semibold))
                        }
                    }
                    TextField("Chi tiết (không bắt buộc)", text: $note, axis: .vertical)
                        .lineLimit(2...4)
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            ForEach(ItemCategory.suggestions, id: \.title) { suggestion in
                                Button {
                                    withAnimation(.spring(response: 0.35, dampingFraction: 0.8)) {
                                        title = suggestion.title
                                        stickerRaw = Sticker.suggested(for: suggestion.title).rawValue
                                        if suggestion.title == "Đi ngủ" {
                                            // Bedtime preset: 22:30, zzz cat GIF, gentle chime
                                            let cal = Calendar.current
                                            var bed = cal.date(bySettingHour: 22, minute: 30,
                                                               second: 0, of: Date()) ?? Date()
                                            if bed <= Date() {
                                                bed = cal.date(byAdding: .day, value: 1, to: bed) ?? bed
                                            }
                                            dueDate = bed
                                            remindBefore = .atTime
                                            sound = .chime
                                            isUrgent = false
                                        }
                                    }
                                } label: {
                                    Text("\(suggestion.emoji) \(suggestion.title)")
                                        .font(.subheadline.weight(.medium))
                                        .padding(.horizontal, 12)
                                        .padding(.vertical, 8)
                                        .background(Color.secondary.opacity(0.12), in: Capsule())
                                }
                                .buttonStyle(.plain)
                            }
                        }
                        .padding(.vertical, 2)
                    }
                } header: {
                    Text("Việc cần làm")
                }
                Section {
                    stickerRow(title: "🐱 Mèo meme", stickers: Sticker.catMemes)
                    stickerRow(title: "🔔 Chuông", stickers: Sticker.bellStickers)
                } header: {
                    Text("Sticker dễ thương")
                } footer: {
                    Text("Sticker sẽ hiện trên thông báo và màn hình báo thức của việc này.")
                }
                Section {
                    if let customGIFName,
                       let url = CustomGIFStore.url(for: customGIFName) {
                        HStack(spacing: 14) {
                            AnimatedGIFView(fileURL: url)
                                .frame(width: 84, height: 84)
                                .clipShape(RoundedRectangle(cornerRadius: 16))
                            VStack(alignment: .leading, spacing: 6) {
                                Text("GIF của bạn đang dùng cho việc này 🎞️")
                                    .font(.subheadline.weight(.semibold))
                                Button("Bỏ GIF này", role: .destructive) {
                                    self.customGIFName = nil
                                }
                                .font(.subheadline)
                            }
                        }
                    }
                    if !savedGIFs.isEmpty {
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 12) {
                                ForEach(savedGIFs, id: \.self) { name in
                                    Button {
                                        customGIFName = name
                                    } label: {
                                        if let url = CustomGIFStore.url(for: name) {
                                            AnimatedGIFView(fileURL: url)
                                                .frame(width: 64, height: 64)
                                                .clipShape(RoundedRectangle(cornerRadius: 14))
                                                .overlay {
                                                    if customGIFName == name {
                                                        RoundedRectangle(cornerRadius: 14)
                                                            .stroke(Color.accentColor, lineWidth: 3)
                                                    }
                                                }
                                        }
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                            .padding(.vertical, 4)
                        }
                    }
                    TextField("Dán link GIF của bạn (nhiều link, mỗi dòng một link)",
                              text: $gifLink, axis: .vertical)
                        .lineLimit(1...5)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .keyboardType(.URL)
                    Button {
                        importCustomGIFs()
                    } label: {
                        if gifDownloading {
                            HStack {
                                ProgressView()
                                Text(gifStatus ?? "Đang tải GIF…")
                            }
                        } else {
                            Label("Tải GIF về máy và dùng cho việc này",
                                  systemImage: "arrow.down.circle.fill")
                                .font(.subheadline.weight(.semibold))
                        }
                    }
                    .disabled(gifDownloading
                              || gifLink.trimmingCharacters(in: .whitespaces).isEmpty)
                    if let gifStatus, !gifDownloading {
                        Text(gifStatus)
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.secondary)
                    }
                } header: {
                    Text("🎞️ GIF của tôi")
                } footer: {
                    Text("GIF bạn dán link sẽ tải về máy bạn, hiện động ở màn hình báo thức và thông báo của việc này (kể cả việc khẩn cấp và giờ ngủ).")
                }
                Section {
                    DatePicker("Ngày giờ hẹn", selection: $dueDate)
                        .environment(\.locale, DateFmt.vi)
                    LabeledContent("Ngày âm", value: LunarCalendar.from(dueDate).text
                        + " · năm \(LunarCalendar.from(dueDate).canChi)")
                    Picker("Nhắc trước", selection: $remindBefore) {
                        ForEach(RemindBefore.allCases) { Text($0.label).tag($0) }
                    }
                    Picker("Lặp lại", selection: $repeatRule) {
                        ForEach(RepeatRule.allCases) { Text($0.label).tag($0) }
                    }
                } header: {
                    Text("Thời gian")
                } footer: {
                    if repeatRule == .none
                        && dueDate.addingTimeInterval(-TimeInterval(remindBefore.rawValue)) <= Date() {
                        Text("Giờ nhắc đã qua nên app sẽ không kêu cho việc này. Chọn giờ muộn hơn để báo thức hoạt động.")
                            .foregroundStyle(.red)
                    } else {
                        Text("Báo thức tự kêu đúng giờ kể cả khi đóng app, miễn là bạn đã cho phép thông báo.")
                    }
                }
                Section {
                    Picker("Âm thanh", selection: $sound) {
                        ForEach(AlarmSound.allCases) { Text($0.label).tag($0) }
                    }
                    .onChange(of: sound) { _, newValue in preview(newValue) }
                    Toggle("Đánh dấu quan trọng", isOn: $isImportant)
                        .tint(.orange)
                    Toggle("Khẩn cấp 🚨", isOn: $isUrgent)
                        .tint(.red)
                        .onChange(of: isUrgent) { _, urgent in
                            if urgent {
                                sound = .siren
                                stickerRaw = Sticker.catUrgent.rawValue
                            }
                        }
                } header: {
                    Text("Báo thức")
                } footer: {
                    if isUrgent {
                        Text("Thông báo khẩn cấp kêu còi, kèm GIF mèo khẩn cấp, và tự nhắc lại sau 1, 2, 3 phút cho tới khi bạn bấm Đã xong.")
                            .foregroundStyle(.red)
                    }
                }
                if existing != nil {
                    Section {
                        Button("Xóa việc này", role: .destructive) {
                            if let existing { store.delete(existing) }
                            dismiss()
                        }
                    }
                }
            }
            .onAppear { savedGIFs = CustomGIFStore.list() }
            .navigationTitle(existing == nil ? "Thêm việc" : "Sửa việc")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Hủy") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Lưu") { save() }
                        .fontWeight(.semibold)
                        .disabled(title.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
        }
    }

    private func stickerRow(title: String, stickers: [Sticker]) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title)
                .font(.subheadline.weight(.semibold))
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 12) {
                    ForEach(stickers) { sticker in
                        Button {
                            withAnimation(.spring(response: 0.35, dampingFraction: 0.65)) {
                                stickerRaw = sticker.rawValue
                            }
                        } label: {
                            VStack(spacing: 4) {
                                StickerAnimatedImage(sticker: sticker, size: 62)
                                    .scaleEffect(stickerRaw == sticker.rawValue ? 1.12 : 1)
                                    .overlay {
                                        if stickerRaw == sticker.rawValue {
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
                        .sensoryFeedback(.selection, trigger: stickerRaw)
                    }
                }
                .padding(.vertical, 4)
            }
        }
    }

    private func importCustomGIFs() {
        let links = CustomGIFStore.parseLinks(gifLink)
        guard !links.isEmpty else {
            gifStatus = "Chưa thấy link nào. Dán link trực tiếp .gif nhé."
            return
        }
        gifDownloading = true
        gifStatus = "Đang tải 0/\(links.count) GIF…"
        Task {
            var savedNames: [String] = []
            var errors: [String] = []
            for (index, link) in links.enumerated() {
                await MainActor.run {
                    gifStatus = "Đang tải \(index + 1)/\(links.count) GIF…"
                }
                do {
                    savedNames.append(try await CustomGIFStore.download(from: link))
                } catch {
                    errors.append("Link \(index + 1): \(error.localizedDescription)")
                }
            }
            await MainActor.run {
                if let first = savedNames.first {
                    customGIFName = first
                    gifLink = ""
                }
                var status = "Đã tải \(savedNames.count)/\(links.count) GIF về máy 🎉"
                if !errors.isEmpty {
                    status += "\n" + errors.joined(separator: "\n")
                }
                gifStatus = status
                savedGIFs = CustomGIFStore.list()
                gifDownloading = false
            }
        }
    }

    private func save() {
        var item = existing ?? ReminderItem(title: title, dueDate: dueDate)
        item.title = title.trimmingCharacters(in: .whitespaces)
        item.note = note
        item.dueDate = dueDate
        item.remindBefore = remindBefore
        item.isImportant = isImportant
        item.isUrgent = isUrgent
        item.repeatRule = repeatRule
        item.sound = sound
        item.stickerID = stickerRaw
        item.customGIFName = customGIFName
        if existing == nil {
            store.add(item)
        } else {
            store.update(item)
        }
        dismiss()
    }

    private func applyQuickParse() {
        let parsed = QuickAddParser.parse(title)
        guard parsed.matched else { return }
        withAnimation(.spring(response: 0.4, dampingFraction: 0.85)) {
            title = parsed.title
            dueDate = parsed.date
            stickerRaw = Sticker.suggested(for: parsed.title).rawValue
            if parsed.isUrgent {
                isUrgent = true
                sound = .siren
                stickerRaw = Sticker.catUrgent.rawValue
            }
        }
    }

    private func preview(_ sound: AlarmSound) {
        previewPlayer?.stop()
        guard let file = sound.fileName else { return }
        let name = (file as NSString).deletingPathExtension
        let ext = (file as NSString).pathExtension
        guard let url = Bundle.main.url(forResource: name, withExtension: ext) else { return }
        try? AVAudioSession.sharedInstance().setCategory(.playback, mode: .default)
        try? AVAudioSession.sharedInstance().setActive(true)
        previewPlayer = try? AVAudioPlayer(contentsOf: url)
        previewPlayer?.play()
    }
}
