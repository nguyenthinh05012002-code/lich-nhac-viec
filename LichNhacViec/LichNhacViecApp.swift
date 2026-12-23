import SwiftUI

@main
struct LichNhacViecApp: App {
    @StateObject private var store = Store()
    @Environment(\.scenePhase) private var scenePhase

    init() {
        NotificationManager.shared.setUp()
    }

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environmentObject(store)
                .task {
                    NotificationManager.shared.requestPermission()
                    store.refreshNotifications()
                }
                .onChange(of: scenePhase) { _, phase in
                    if phase == .active {
                        // Keep the pending-notification window fresh so
                        // alarms keep firing even after long absences.
                        store.refreshNotifications()
                    }
                }
        }
    }
}
