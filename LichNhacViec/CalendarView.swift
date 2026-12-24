import SwiftUI

struct CalendarView: View {
    @EnvironmentObject private var store: Store
    @State private var displayedMonth: Date = Calendar.current.date(
        from: Calendar.current.dateComponents([.year, .month], from: Date())) ?? Date()
    @State private var selectedDay: Date = Calendar.current.startOfDay(for: Date())
    @State private var editingItem: ReminderItem?
    @State private var addingForDay: IdentifiableDate?

    private let cal = Calendar.current
    private let weekdayLabels = ["T2", "T3", "T4", "T5", "T6", "T7", "CN"]

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 20) {
                    monthHeader.entrance(0)
                    Card {
                        VStack(spacing: 10) {
                            HStack {
                                ForEach(weekdayLabels, id: \.self) { label in
                                    Text(label)
                                        .font(.caption.weight(.bold))
                                        .foregroundStyle(label == "CN" ? Color.red : Color.secondary)
                                        .frame(maxWidth: .infinity)
                                }
                            }
                            LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 7),
                                      spacing: 6) {
                                ForEach(Array(cells.enumerated()), id: \.offset) { index, day in
                                    if let day {
                                        dayCell(day)
                                    } else {
                                        Color.clear.frame(height: 52)
                                    }
                                }
                            }
                        }
                    }
                    .id(displayedMonth)
                    dayDetail.entrance(2)
                }
                .padding(16)
            }
            .background(Color(.systemGroupedBackground))
            .navigationTitle("Lịch")
            .sheet(item: $editingItem) { item in
                ItemEditorView(existing: item)
                    .presentationDragIndicator(.visible)
            }
            .sheet(item: $addingForDay) { day in
                ItemEditorView(prefilledDate: defaultTime(on: day.date))
                    .presentationDragIndicator(.visible)
            }
        }
    }

    private var monthHeader: some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text(monthTitle)
                    .font(.title2.weight(.bold))
            }
            Spacer()
            Button { shiftMonth(-1) } label: {
                Image(systemName: "chevron.left").font(.headline)
            }
            Button("Hôm nay") {
                withAnimation(.spring(response: 0.4, dampingFraction: 0.85)) {
                    displayedMonth = cal.date(
                        from: cal.dateComponents([.year, .month], from: Date())) ?? Date()
                    selectedDay = cal.startOfDay(for: Date())
                }
            }
            .font(.subheadline.weight(.semibold))
            Button { shiftMonth(1) } label: {
                Image(systemName: "chevron.right").font(.headline)
            }
        }
    }

    private var monthTitle: String {
        let f = DateFormatter()
        f.locale = DateFmt.vi
        f.dateFormat = "'Tháng' M yyyy"
        return f.string(from: displayedMonth)
    }

    private var cells: [Date?] {
        guard let range = cal.range(of: .day, in: .month, for: displayedMonth),
              let first = cal.date(from: cal.dateComponents([.year, .month], from: displayedMonth))
        else { return [] }
        // Monday-first offset: weekday 1 = Sunday.
        let offset = (cal.component(.weekday, from: first) + 5) % 7
        var result: [Date?] = Array(repeating: nil, count: offset)
        for day in range {
            result.append(cal.date(byAdding: .day, value: day - 1, to: first))
        }
        return result
    }

    private func dayCell(_ day: Date) -> some View {
        let lunar = LunarCalendar.from(day)
        let isToday = cal.isDateInToday(day)
        let isSelected = cal.isDate(day, inSameDayAs: selectedDay)
        let dayCount = store.items(on: day).count
        let special = lunar.day == 1 || lunar.day == 15
        return Button {
            withAnimation(.spring(response: 0.3, dampingFraction: 0.8)) {
                selectedDay = cal.startOfDay(for: day)
            }
        } label: {
            VStack(spacing: 1) {
                Text("\(cal.component(.day, from: day))")
                    .font(.body.weight(isToday || isSelected ? .bold : .medium))
                    .foregroundStyle(isSelected ? Color.white : (isToday ? Color.accentColor : Color.primary))
                    .frame(width: 34, height: 34)
                    .background(
                        Circle().fill(isSelected ? Color.accentColor : Color.clear))
                Text(lunar.day == 1 ? "1/\(lunar.month)" : "\(lunar.day)")
                    .font(.caption2.weight(special ? .bold : .regular))
                    .foregroundStyle(special ? Color.red : Color.secondary)
                HStack(spacing: 3) {
                    ForEach(0..<3, id: \.self) { i in
                        Circle()
                            .fill(i < dayCount ? Color.orange : Color.clear)
                            .frame(width: 5, height: 5)
                    }
                }
                .frame(height: 5)
            }
            .frame(height: 52)
        }
        .buttonStyle(.plain)
    }

    private var dayDetail: some View {
        let lunar = LunarCalendar.from(selectedDay)
        let dayItems = store.items(on: selectedDay)
        return VStack(alignment: .leading, spacing: 8) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(DateFmt.full(selectedDay))
                        .font(.headline)
                    Text("\(lunar.text) · năm \(lunar.canChi)\(lunar.label.map { " · \($0)" } ?? "")")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Button {
                    addingForDay = IdentifiableDate(date: selectedDay)
                } label: {
                    Label("Thêm việc", systemImage: "plus.circle.fill")
                        .font(.subheadline.weight(.semibold))
                }
            }
            if dayItems.isEmpty {
                Card {
                    HStack(spacing: 12) {
                        StickerImage(sticker: .catWaiting, size: 56)
                        Text("Ngày này chưa có việc nào. Thêm một việc xinh xinh nhé!")
                            .foregroundStyle(.secondary)
                    }
                }
            } else {
                Card {
                    VStack(spacing: 0) {
                        ForEach(Array(dayItems.enumerated()), id: \.element.id) { index, item in
                            ItemRow(item: item)
                                .contentShape(Rectangle())
                                .onTapGesture { editingItem = item }
                            if index < dayItems.count - 1 {
                                Divider().padding(.leading, 40)
                            }
                        }
                    }
                }
            }
        }
    }

    private func shiftMonth(_ value: Int) {
        withAnimation(.spring(response: 0.4, dampingFraction: 0.85)) {
            displayedMonth = cal.date(byAdding: .month, value: value, to: displayedMonth) ?? displayedMonth
        }
    }

    private func defaultTime(on day: Date) -> Date {
        cal.date(bySettingHour: 9, minute: 0, second: 0, of: day) ?? day
    }
}

struct IdentifiableDate: Identifiable {
    let date: Date
    var id: TimeInterval { date.timeIntervalSince1970 }
}
