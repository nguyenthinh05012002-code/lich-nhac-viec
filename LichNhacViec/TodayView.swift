import SwiftUI
import UIKit

struct TodayView: View {
    @EnvironmentObject private var store: Store
    @State private var editingItem: ReminderItem?

    private var today: Date { Date() }
    private var lunar: LunarDate { LunarCalendar.from(today) }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    header.entrance(0)
                    if store.notificationsDenied {
                        permissionBanner.entrance(1)
                    }
                    summary.entrance(1)
                    if let next = store.nextAlarm {
                        nextAlarmCard(next).entrance(2)
                    }
                    if !store.overdue.isEmpty {
                        section(title: "Quá hạn", items: store.overdue, color: .red).entrance(3)
                    }
                    if !store.dueToday.isEmpty {
                        section(title: "Hôm nay", items: store.dueToday, color: .primary).entrance(4)
                    }
                    let upcoming = store.unresolved.filter {
                        !Calendar.current.isDateInToday($0.dueDate) && !$0.isOverdue
                    }
                    if !upcoming.isEmpty {
                        section(title: "Sắp tới", items: Array(upcoming.prefix(10)), color: .primary).entrance(5)
                    }
                    if store.unresolved.isEmpty {
                        Card {
                            VStack(spacing: 8) {
                                Image(systemName: "checkmark.circle.fill")
                                    .font(.largeTitle)
                                    .foregroundStyle(.green)
                                Text("Không còn việc nào chưa xử lý")
                                    .font(.headline)
                                Text("Bấm nút + để thêm việc quan trọng, app sẽ tự nhắc đúng giờ kể cả khi đóng.")
                                    .font(.subheadline)
                                    .foregroundStyle(.secondary)
                                    .multilineTextAlignment(.center)
                            }
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 8)
                        }
                    }
                }
                .padding(16)
            }
            .background(Color(.systemGroupedBackground))
            .navigationTitle("Hôm nay")
            .sheet(item: $editingItem) { item in
                ItemEditorView(existing: item)
                    .presentationDragIndicator(.visible)
            }
        }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(DateFmt.weekday(today))
                .font(.headline)
                .foregroundStyle(.red)
            Text(DateFmt.dayMonth(today))
                .font(.system(size: 44, weight: .bold))
            Text(lunarLine)
                .font(.subheadline)
                .foregroundStyle(.secondary)
        }
    }

    /// One tidy line: "15/11 Bính Ngọ · Ngày rằm · còn 45 ngày tới Tết"
    private var lunarLine: String {
        var parts = ["\(lunar.text) \(lunar.canChi)"]
        if let label = lunar.label { parts.append(label) }
        if let tet = LunarCalendar.daysUntilTet() {
            parts.append(tet == 0 ? "Hôm nay Tết" : "còn \(tet) ngày tới Tết")
        }
        return parts.joined(separator: " · ")
    }

    private var permissionBanner: some View {
        Card {
            VStack(alignment: .leading, spacing: 8) {
                Text("Thông báo đang bị tắt")
                    .font(.headline)
                    .foregroundStyle(.red)
                Text("App không tự kêu được khi đóng. Bật thông báo trong Cài đặt để báo thức hoạt động.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                Button("Mở Cài đặt") {
                    if let url = URL(string: UIApplication.openSettingsURLString) {
                        UIApplication.shared.open(url)
                    }
                }
                .font(.subheadline.weight(.semibold))
            }
        }
    }

    private var summary: some View {
        Card {
            HStack(spacing: 0) {
                summaryCell(value: store.unresolved.count, label: "Chưa xử lý", color: .primary)
                Divider().frame(height: 36)
                summaryCell(value: store.overdue.count, label: "Quá hạn",
                            color: store.overdue.isEmpty ? .primary : .red)
                Divider().frame(height: 36)
                summaryCell(value: store.dueToday.count, label: "Hôm nay", color: .primary)
            }
        }
    }

    private func summaryCell(value: Int, label: String, color: Color) -> some View {
        VStack(spacing: 2) {
            Text("\(value)")
                .font(.system(size: 28, weight: .bold, design: .rounded))
                .foregroundStyle(color)
                .contentTransition(.numericText())
            Text(label)
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
    }

    private func nextAlarmCard(_ item: ReminderItem) -> some View {
        HStack(spacing: 14) {
            ZStack {
                Circle().fill(Color.orange).frame(width: 46, height: 46)
                Image(systemName: "bell.fill")
                    .foregroundStyle(.white)
                    .font(.title3)
            }
            VStack(alignment: .leading, spacing: 2) {
                Text("Báo thức sắp tới")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(.white.opacity(0.65))
                Text(item.title)
                    .font(.headline)
                    .foregroundStyle(.white)
                    .lineLimit(1)
                Text("Kêu lúc \(DateFmt.short(item.nextFireDate(after: Date()) ?? item.fireDate)) · \(item.sound.label)")
                    .font(.subheadline)
                    .foregroundStyle(.white.opacity(0.8))
            }
            Spacer()
            Text(DateFmt.time(item.dueDate))
                .font(.system(size: 26, weight: .bold, design: .rounded))
                .foregroundStyle(.white)
        }
        .padding(16)
        .background(Color.black, in: RoundedRectangle(cornerRadius: 20))
        .shadow(color: .black.opacity(0.25), radius: 12, y: 6)
    }

    private func section(title: String, items: [ReminderItem], color: Color) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title)
                .font(.headline)
                .foregroundStyle(color)
            Card {
                VStack(spacing: 0) {
                    ForEach(Array(items.enumerated()), id: \.element.id) { index, item in
                        ItemRow(item: item)
                            .contentShape(Rectangle())
                            .onTapGesture { editingItem = item }
                        if index < items.count - 1 {
                            Divider().padding(.leading, 40)
                        }
                    }
                }
            }
        }
    }
}
