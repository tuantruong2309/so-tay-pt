import SwiftUI
import SwiftData

@main
struct SoTayPTApp: App {
    var body: some Scene {
        WindowGroup {
            RootView()
        }
        .modelContainer(for: [Client.self, Session.self, Workout.self, InBodyRecord.self,
                              ProgressPhoto.self, Reminder.self, DietLog.self])
    }
}

struct RootView: View {
    @AppStorage("accent") private var accent = Theme.accents[0]
    @AppStorage("startTab") private var startTab = 0
    @State private var tab = -1
    @Environment(\.scenePhase) private var phase
    @Environment(\.modelContext) private var ctx

    var body: some View {
        TabView(selection: Binding(get: { tab < 0 ? startTab : tab }, set: { tab = $0 })) {
            TodayView()
                .tabItem { Label("Hôm nay", systemImage: "house.fill") }.tag(0)
            ClientsView()
                .tabItem { Label("Học viên", systemImage: "person.2.fill") }.tag(1)
            CalendarView()
                .tabItem { Label("Lịch", systemImage: "calendar") }.tag(2)
            SettingsView()
                .tabItem { Label("Cài đặt", systemImage: "gearshape.fill") }.tag(3)
        }
        .tint(Color(hex: accent))
        .onAppear { Notifier.requestAuth() }
        .onChange(of: phase) { _, p in
            if p != .active { Notifier.syncAll(ctx) }
        }
    }
}
