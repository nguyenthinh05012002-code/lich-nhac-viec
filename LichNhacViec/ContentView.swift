import SwiftUI

struct ContentView: View {
    @EnvironmentObject private var store: Store
    @State private var showingEditor = false
    @State private var alarmItem: ReminderItem?
    @State private var selectedTab = 0
    @AppStorage("accentTheme") private var accentRaw = AccentTheme.blue.rawValue
    @AppStorage("appearance") private var appearanceRaw = AppearanceMode.system.rawValue

    private var accent: Color {
        (AccentTheme(rawValue: accentRaw) ?? .blue).color
    }

    var body: some View {
        ZStack(alignment: .bottomTrailing) {
            TabView(selection: $selectedTab) {
                TodayView()
                    .tabItem { Label("Hôm nay", systemImage: "sun.max.fill") }
                    .tag(0)
                CalendarView()
                    .tabItem { Label("Lịch", systemImage: "calendar") }
                    .tag(1)
                UnresolvedView()
                    .tabItem { Label("Chưa xử lý", systemImage: "checklist") }
                    .badge(store.unresolved.count)
                    .tag(2)
                FocusView()
                    .tabItem { Label("Tập trung", systemImage: "timer") }
                    .tag(3)
                SettingsView()
                    .tabItem { Label("Cài đặt", systemImage: "gearshape.fill") }
                    .tag(4)
            }
            .tint(accent)
            .animation(.spring(response: 0.4, dampingFraction: 0.85), value: selectedTab)

            if selectedTab < 3 {
            Button {
                showingEditor = true
            } label: {
                Image(systemName: "plus")
                    .font(.title2.weight(.bold))
                    .foregroundStyle(.white)
                    .frame(width: 54, height: 54)
                    .background(accent, in: Circle())
                    .shadow(color: accent.opacity(0.35), radius: 10, y: 5)
            }
            .buttonStyle(ElasticButtonStyle())
            .padding(.trailing, 20)
            .padding(.bottom, 92)
            .accessibilityLabel("Thêm việc")
            .transition(.scale.combined(with: .opacity))
            }
        }
        .preferredColorScheme((AppearanceMode(rawValue: appearanceRaw) ?? .system).colorScheme)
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
