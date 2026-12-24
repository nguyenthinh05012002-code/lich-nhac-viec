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
    @State private var repeatRule: RepeatRule
    @State private var sound: AlarmSound
    @State private var previewPlayer: AVAudioPlayer?

    init(existing: ReminderItem? = nil, prefilledDate: Date? = nil) {
        self.existing = existing
        self.prefilledDate = prefilledDate
        _title = State(initialValue: existing?.title ?? "")
        _note = State(initialValue: existing?.note ?? "")
        _dueDate = State(initialValue: existing?.dueDate ?? prefilledDate
            ?? Calendar.current.date(byAdding: .hour, value: 1, to: Date()) ?? Date())
        _remindBefore = State(initialValue: existing?.remindBefore ?? .tenMinutes)
        _isImportant = State(initialValue: existing?.isImportant ?? false)
        _repeatRule = State(initialValue: existing?.repeatRule ?? .none)
        _sound = State(initialValue: existing?.sound ?? .chime)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Tên việc / ghi chú quan trọng", text: $title)
                        .font(.body.weight(.medium))
                    TextField("Chi tiết (không bắt buộc)", text: $note, axis: .vertical)
                        .lineLimit(2...4)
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
                } header: {
                    Text("Báo thức")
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

    private func save() {
        var item = existing ?? ReminderItem(title: title, dueDate: dueDate)
        item.title = title.trimmingCharacters(in: .whitespaces)
        item.note = note
        item.dueDate = dueDate
        item.remindBefore = remindBefore
        item.isImportant = isImportant
        item.repeatRule = repeatRule
        item.sound = sound
        if existing == nil {
            store.add(item)
        } else {
            store.update(item)
        }
        dismiss()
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
