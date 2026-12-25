import SwiftUI

@main
struct JudgyApp: App {
    @StateObject private var store: DataStore
    @StateObject private var ring: RingManager
    @Environment(\.scenePhase) private var scenePhase

    init() {
        AppSettings.register()
        let s = DataStore()
        _store = StateObject(wrappedValue: s)
        _ring = StateObject(wrappedValue: RingManager(store: s))
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(store)
                .environmentObject(ring)
                .tint(Theme.ink)
        }
        .onChange(of: scenePhase) { _, phase in
            switch phase {
            case .active:
                ring.reconnectSaved()
                if ring.isReady,
                   (ring.lastSync.map { Date().timeIntervalSince($0) } ?? .infinity) > 5 * 60 {
                    Task { await ring.sync() }
                }
            case .background:
                store.saveNow()
            default:
                break
            }
        }
    }
}

struct RootView: View {
    var body: some View {
        TabView {
            TodayView()
                .tabItem { Label("Verdict", systemImage: "face.smiling.inverse") }
            HeartView()
                .tabItem { Label("Ticker", systemImage: "heart.fill") }
            SleepView()
                .tabItem { Label("Naps", systemImage: "moon.zzz.fill") }
            MovesView()
                .tabItem { Label("Shuffle", systemImage: "figure.walk") }
            RingSettingsView()
                .tabItem { Label("Ring", systemImage: "circle.circle") }
        }
    }
}
