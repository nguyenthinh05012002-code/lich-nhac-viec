import SwiftUI

struct UnresolvedView: View {
    @EnvironmentObject private var store: Store
    @AppStorage("funnyMode") private var funnyMode = true
    @State private var filter: Filter = .all
    @State private var search = ""
    @State private var editingItem: ReminderItem?

    enum Filter: String, CaseIterable, Identifiable {
        case all = "Chưa xử lý"
        case important = "Quan trọng"
        case withAlarm = "Có báo thức"
        case done = "Đã xong"
        var id: String { rawValue }
    }

    private var filtered: [ReminderItem] {
        var base: [ReminderItem]
        switch filter {
        case .all:
            base = store.unresolved
        case .important:
            base = store.unresolved.filter { $0.isImportant }
        case .withAlarm:
            base = store.unresolved.filter { $0.fireDate > Date() }
        case .done:
            base = store.items.filter { $0.isDone }.sorted { $0.dueDate > $1.dueDate }
        }
        if !search.isEmpty {
            base = base.filter {
                $0.title.localizedCaseInsensitiveContains(search)
                    || $0.note.localizedCaseInsensitiveContains(search)
            }
        }
        return base
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                Picker("Lọc", selection: $filter) {
                    ForEach(Filter.allCases) { Text($0.rawValue).tag($0) }
                }
                .pickerStyle(.segmented)
                .padding(.horizontal, 16)
                .padding(.vertical, 10)

                if filtered.isEmpty {
                    Spacer()
                    VStack(spacing: 10) {
                        StickerAnimatedImage(sticker: .catLazy, size: 124)
                        Text(emptyText)
                            .font(.headline)
                        Text("Bấm nút + để thêm việc quan trọng.")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                } else {
                    List {
                        ForEach(Array(filtered.enumerated()), id: \.element.id) { index, item in
                            ItemRow(item: item)
                                .entrance(index)
                                .contentShape(Rectangle())
                                .onTapGesture { editingItem = item }
                                .swipeActions(edge: .trailing) {
                                    Button(role: .destructive) {
                                        store.delete(item)
                                    } label: {
                                        Label("Xóa", systemImage: "trash")
                                    }
                                }
                                .swipeActions(edge: .leading) {
                                    Button {
                                        store.toggleDone(item)
                                    } label: {
                                        Label(item.isDone ? "Chưa xong" : "Đã xong",
                                              systemImage: "checkmark")
                                    }
                                    .tint(.green)
                                    if !item.isDone {
                                        Button {
                                            store.snooze(item, minutes: 30)
                                        } label: {
                                            Label(FunnyCopy.snoozeLabel(minutes: 30), systemImage: "clock.arrow.circlepath")
                                        }
                                        .tint(.orange)
                                    }
                                }
                        }
                    }
                    .listStyle(.insetGrouped)
                    .animation(.spring(response: 0.45, dampingFraction: 0.85),
                               value: filtered.map(\.id))
                }
            }
            .background(Color(.systemGroupedBackground))
            .overlay { ConfettiView(trigger: store.completionCount) }
            .overlay { CompletionReactionView(trigger: store.completionCount) }
            .sensoryFeedback(.success, trigger: store.completionCount)
            .navigationTitle("Chưa xử lý")
            .searchable(text: $search, prompt: "Tìm việc")
            .sheet(item: $editingItem) { item in
                ItemEditorView(existing: item)
                    .presentationDragIndicator(.visible)
            }
        }
    }

    private var emptyText: String {
        switch filter {
        case .all: return FunnyCopy.empty(plain: "Không còn việc chưa xử lý")
        case .important: return funnyMode ? "Chưa có việc quan trọng, mèo thong thả 🐱" : "Chưa có việc quan trọng"
        case .withAlarm: return funnyMode ? "Chưa có báo thức, chuông đang ngủ 😴" : "Chưa có báo thức sắp kêu"
        case .done: return funnyMode ? "Chưa xong việc nào, mèo chờ tin vui 👀" : "Chưa có việc đã xong"
        }
    }
}
