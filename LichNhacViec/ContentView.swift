import SwiftUI

struct ContentView: View {
    @EnvironmentObject private var store: Store
    @State private var showingEditor = false
    @State private var alarmItem: ReminderItem?

    var body: some View {
        ZStack(alignment: .bottomTrailing) {
            TabView {
                TodayView()
                    .tabItem { Label("Hôm nay", systemImage: "sun.max.fill") }
                    .badge(store.overdue.count)
                CalendarView()
                    .tabItem { Label("Lịch", systemImage: "calendar") }
                UnresolvedView()
                    .tabItem { Label("Chưa xử lý", systemImage: "checklist") }
                    .badge(store.unresolved.count)
            }
            .tint(.blue)

            Button {
                showingEditor = true
            } label: {
                Image(systemName: "plus")
                    .font(.title2.weight(.bold))
                    .foregroundStyle(.white)
                    .frame(width: 58, height: 58)
                    .background(Color.blue, in: Circle())
                    .shadow(color: .blue.opacity(0.4), radius: 12, y: 6)
            }
            .buttonStyle(ElasticButtonStyle())
            .padding(.trailing, 20)
            .padding(.bottom, 92)
            .accessibilityLabel("Thêm việc")
        }
        .sheet(isPresented: $showingEditor) {
            ItemEditorView()
                .presentationDetents([.large])
                .presentationDragIndicator(.visible)
        }
        .fullScreenCover(item: $alarmItem) { item in
            AlarmView(item: item)
        }
        .onAppear {
            NotificationManager.shared.onMarkDone = { id in
                Task { @MainActor in store.markDone(id: id) }
            }
            NotificationManager.shared.onAlarmPresented = { id in
                Task { @MainActor in
                    if let item = store.item(id: id), !item.isDone {
                        alarmItem = item
                    }
                }
            }
            // Cold launch from a notification: apply queued actions now.
            let pending = NotificationManager.shared.drainPending()
            pending.done.forEach { store.markDone(id: $0) }
            if let id = pending.alarm, let item = store.item(id: id), !item.isDone {
                alarmItem = item
            }
        }
    }
}
