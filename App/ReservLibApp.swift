import ReservLibCore
import SwiftUI

@main
struct ReservLibApp: App {
    @State private var store = AppStore()
    @Environment(\.scenePhase) private var scenePhase

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(store)
                .environment(\.locale, Locale(identifier: "tr_TR"))
                .tint(Theme.primary)
                .onChange(of: scenePhase) { _, phase in store.scenePhaseChanged(phase) }
        }
    }
}

struct RootView: View {
    @Environment(AppStore.self) private var store

    var body: some View {
        Group {
            if let user = store.currentUser {
                if user.isLibraryStaff { StaffTabs() } else { StudentTabs() }
            } else {
                LoginView()
            }
        }
        .overlay(alignment: .top) { FlashBanner() }
    }
}

struct StudentTabs: View {
    @State private var tab = 0
    var body: some View {
        TabView(selection: $tab) {
            NavigationStack { RoomListView(openMyReservations: { tab = 1 }) }
                .tabItem { Label("Odalar", systemImage: "books.vertical") }.tag(0)
            NavigationStack { MyReservationsView(findRoom: { tab = 0 }) }
                .tabItem { Label("Rezervasyonlarım", systemImage: "calendar") }.tag(1)
            NavigationStack { ProfileView(goTo: { tab = $0 }) }
                .tabItem { Label("Profil", systemImage: "person.crop.circle") }.tag(2)
        }
    }
}

struct StaffTabs: View {
    @State private var tab = 0
    var body: some View {
        TabView(selection: $tab) {
            NavigationStack { DashboardView() }
                .tabItem { Label("Doluluk", systemImage: "square.grid.3x3.fill") }.tag(0)
            NavigationStack { RoomManageView() }
                .tabItem { Label("Oda yönetimi", systemImage: "door.left.hand.open") }.tag(1)
            NavigationStack { ProfileView(goTo: { tab = $0 }) }
                .tabItem { Label("Profil", systemImage: "person.crop.circle") }.tag(2)
        }
    }
}

/// Web'deki bildirim kutularının karşılığı: üstte birkaç saniye görünen şerit.
struct FlashBanner: View {
    @Environment(AppStore.self) private var store

    var body: some View {
        if let f = store.flash {
            let (bg, fg, icon): (Color, Color, String) = switch f.kind {
            case .success: (Theme.primarySoft, Theme.primary, "checkmark.circle.fill")
            case .error: (Theme.dangerSoft, Theme.danger, "exclamationmark.triangle.fill")
            case .warning: (Theme.accentSoft, Color(hex: 0x7A5200), "info.circle.fill")
            }
            HStack(alignment: .top, spacing: 10) {
                Image(systemName: icon).foregroundStyle(fg)
                Text(f.text).font(.subheadline.weight(.medium)).foregroundStyle(Theme.ink)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
            }
            .padding(14)
            .background(bg, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(fg.opacity(0.25)))
            .shadow(color: Theme.ink.opacity(0.15), radius: 12, y: 6)
            .padding(.horizontal, 16)
            .transition(.move(edge: .top).combined(with: .opacity))
            .onTapGesture { withAnimation { store.flash = nil } }
            .accessibilityIdentifier("flash")
            .accessibilityAddTraits(.isStaticText)
        }
    }
}
