import SwiftUI
import UIKit

struct TodayView: View {
    @EnvironmentObject private var store: Store
    @AppStorage("funnyMode") private var funnyMode = true
    @State private var editingItem: ReminderItem?
    @State private var quickText = ""
    @State private var mascotLine: String?
    @State private var mascotTaps = 0
    @FocusState private var quickFocused: Bool

    private var today: Date { Date() }
    private var lunar: LunarDate { LunarCalendar.from(today) }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 22) {
                    header.entrance(0)
                    quickAddBar.entrance(1)
                    progressCard.entrance(2)
                    if store.notificationsDenied {
                        permissionBanner.entrance(1)
                    }
                    if let next = store.nextAlarm {
                        nextAlarmCard(next).entrance(2)
                    }
                    if !store.overdue.isEmpty {
                        section(title: FunnyCopy.overdueTitle, items: store.overdue, color: .red).entrance(3)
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
                                StickerAnimatedImage(sticker: .catCelebrate, size: 124)
                                Text(FunnyCopy.empty(plain: "Không còn việc nào chưa xử lý"))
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
            .overlay { ConfettiView(trigger: store.completionCount) }
            .overlay { CompletionReactionView(trigger: store.completionCount) }
            .sensoryFeedback(.success, trigger: store.completionCount)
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
                .font(.system(size: 36, weight: .bold))
            Text(lunarLine)
                .font(.subheadline)
                .foregroundStyle(.secondary)
            Text(FunnyCopy.greeting())
                .font(.subheadline.weight(.medium))
                .foregroundStyle(Color.accentColor)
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

    private func nextAlarmCard(_ item: ReminderItem) -> some View {
        HStack(spacing: 14) {
            ZStack {
                Circle().fill(Color.orange).frame(width: 46, height: 46)
                Image(systemName: "bell.fill")
                    .foregroundStyle(.white)
                    .font(.title3)
            }
            VStack(alignment: .leading, spacing: 2) {
                Text("Sắp kêu")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(.orange)
                Text(item.title)
                    .font(.headline)
                    .lineLimit(1)
                TimelineView(.periodic(from: .now, by: 30)) { context in
                    Text("Kêu lúc \(DateFmt.short(item.nextFireDate(after: context.date) ?? item.fireDate)) · \(Countdown.text(to: item.nextFireDate(after: context.date) ?? item.fireDate, from: context.date))")
                }
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            Text(DateFmt.time(item.dueDate))
                .font(.system(size: 24, weight: .bold, design: .rounded))
        }
        .padding(16)
        .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 20))
    }

    private var quickAddBar: some View {
        let parsed = QuickAddParser.parse(quickText)
        return VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 10) {
                Image(systemName: "sparkles")
                    .foregroundStyle(Color.accentColor)
                TextField("Nhập nhanh: mai 7h30 họp…", text: $quickText)
                    .focused($quickFocused)
                    .submitLabel(.done)
                    .onSubmit { submitQuickAdd() }
                if !quickText.isEmpty {
                    Button { submitQuickAdd() } label: {
                        Image(systemName: "arrow.up.circle.fill")
                            .font(.title2)
                            .foregroundStyle(Color.accentColor)
                    }
                    .accessibilityLabel("Thêm nhanh")
                }
            }
            .padding(14)
            .background(Color(.secondarySystemGroupedBackground),
                        in: RoundedRectangle(cornerRadius: 18))
            if parsed.matched && !quickText.isEmpty {
                Label("\(parsed.isUrgent ? "🚨 KHẨN CẤP · " : "")\(parsed.title) · \(DateFmt.short(parsed.date))",
                      systemImage: "wand.and.stars")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                    .transition(.opacity.combined(with: .move(edge: .top)))
            }
        }
        .animation(.spring(response: 0.4, dampingFraction: 0.85), value: quickText.isEmpty)
    }

    private func submitQuickAdd() {
        let parsed = QuickAddParser.parse(quickText)
        guard !parsed.title.isEmpty else { return }
        var item = ReminderItem(title: parsed.title, dueDate: parsed.date)
        item.stickerID = Sticker.suggested(for: parsed.title).rawValue
        if parsed.isUrgent {
            item.isUrgent = true
            item.sound = .siren
            item.stickerID = Sticker.catUrgent.rawValue
        }
        withAnimation(.spring(response: 0.45, dampingFraction: 0.85)) {
            store.add(item)
        }
        quickText = ""
        quickFocused = false
    }

    private var progressCard: some View {
        Card {
          VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 16) {
                ProgressRing(fraction: store.todayFraction, size: 68)
                VStack(alignment: .leading, spacing: 4) {
                    Text(store.todayTotal == 0
                         ? "Hôm nay chưa có việc nào"
                         : "Đã xong \(store.todayDone)/\(store.todayTotal) việc hôm nay")
                        .font(.headline)
                    Text(store.streakDays > 0
                         ? "🔥 Chuỗi \(store.streakDays) ngày liên tiếp, giữ phong độ nhé!"
                         : "Hoàn thành một việc để bắt đầu chuỗi ngày 🔥")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Button {
                    mascotTaps += 1
                    withAnimation(.spring(response: 0.4, dampingFraction: 0.55)) {
                        mascotLine = FunnyCopy.mascotTap()
                    }
                } label: {
                    StickerAnimatedImage(sticker: store.todayFraction >= 1 && store.todayTotal > 0
                                         ? .catCelebrate : .happy, size: 58)
                        .scaleEffect(mascotTaps % 2 == 0 ? 1 : 1.18)
                        .rotationEffect(.degrees(mascotTaps % 2 == 0 ? 0 : -6))
                        .animation(.spring(response: 0.35, dampingFraction: 0.45),
                                   value: mascotTaps)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Chạm vào mèo")
                .sensoryFeedback(.impact(weight: .light), trigger: mascotTaps)
            }
            if let mascotLine {
                Text(mascotLine)
                    .font(.caption.weight(.semibold))
                    .padding(.horizontal, 12)
                    .padding(.vertical, 7)
                    .background(Color.accentColor.opacity(0.12), in: Capsule())
                    .transition(.scale(scale: 0.7).combined(with: .opacity))
                    .padding(.top, 10)
            }
          }
        }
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
