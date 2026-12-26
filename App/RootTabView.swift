import SwiftUI

struct RootTabView: View {
    @State private var tab = RootTabView.launchTab
    @AppStorage(Look.storageKey) private var lookName = Look.iron.rawValue
    @State private var showLook = false
    @Bindable private var router = NotificationRouter.shared
    @Environment(\.horizontalSizeClass) private var sizeClass
    /// Wide screens (iPhone Duo unfolded): a sidebar instead of tabs. Off in Look settings.
    @AppStorage(RootTabView.sidebarKey) private var sidebarOn = true
    static let sidebarKey = "layout.sidebar"

    var body: some View {
        let look = Look(rawValue: lookName) ?? .iron
        Group {
            if sizeClass == .regular && sidebarOn { sidebar } else { tabs }
        }
            .environment(\.openLook, { showLook = true })
            // A new look rebuilds every screen with its colors and fonts.
            .id(look)
            // Outside the rebuilt screens, so it stays open while you try looks.
            .sheet(isPresented: $showLook) { LookSettingsView() }
            .sheet(isPresented: $router.showWeeklyReview) { WeeklyReviewView() }
            .onAppear { Self.styleBars(look) }
            .preferredColorScheme(look.scheme)
            .tint(look.accent)
            // Fold or unfold: sideways is allowed only on the big screen.
            .background(GeometryReader { g in
                Color.clear.onChange(of: g.size) { _, _ in Orientation.refresh() }
            })
    }

    /// Navigation and tab bars in the look's colors and title font.
    static func styleBars(_ look: Look) {
        let nav = UINavigationBarAppearance()
        nav.configureWithOpaqueBackground()
        nav.backgroundColor = UIColor(look.background)
        nav.shadowColor = .clear
        nav.titleTextAttributes = [.foregroundColor: UIColor(look.text), .font: look.uiTitleFont(17)]
        nav.largeTitleTextAttributes = [.foregroundColor: UIColor(look.text), .font: look.uiTitleFont(36)]
        UINavigationBar.appearance().standardAppearance = nav
        UINavigationBar.appearance().scrollEdgeAppearance = nav
        UINavigationBar.appearance().compactAppearance = nav

        let tab = UITabBarAppearance()
        tab.configureWithOpaqueBackground()
        tab.backgroundColor = UIColor(look.background)
        tab.shadowColor = UIColor(look.line)
        for item in [tab.stackedLayoutAppearance, tab.inlineLayoutAppearance, tab.compactInlineLayoutAppearance] {
            item.normal.iconColor = UIColor(look.secondary)
            item.normal.titleTextAttributes = [.foregroundColor: UIColor(look.secondary)]
            item.selected.iconColor = UIColor(look.accent)
            item.selected.titleTextAttributes = [.foregroundColor: UIColor(look.accent)]
        }
        UITabBar.appearance().standardAppearance = tab
        UITabBar.appearance().scrollEdgeAppearance = tab
    }

    private var tabs: some View {
        TabView(selection: $tab) {
            HomeView(go: { tab = 1 })
                .tabItem { Label("Home", systemImage: "house.fill") }
                .tag(0)
            TodayView()
                .tabItem { Label("Today", systemImage: "dumbbell") }
                .tag(1)
            ProgressTab()
                .tabItem { Label("Progress", systemImage: "chart.line.uptrend.xyaxis") }
                .tag(2)
            PlanTab()
                .tabItem { Label("Plan", systemImage: "calendar") }
                .tag(3)
        }
    }
}

extension RootTabView {
    /// Debug builds: `-tab 1` opens Today, `-tab 2` Progress, `-tab 3` Plan (for simulator screenshots). Home is 0.
    static var launchTab: Int {
        #if DEBUG
        return UserDefaults.standard.integer(forKey: "tab")
        #else
        return 0
        #endif
    }
}

private struct OpenLookKey: EnvironmentKey {
    static let defaultValue: () -> Void = {}
}

extension EnvironmentValues {
    /// Opens the Look settings sheet.
    var openLook: () -> Void {
        get { self[OpenLookKey.self] }
        set { self[OpenLookKey.self] = newValue }
    }
}

// MARK: - Wide-screen sidebar (Dec 26)

extension RootTabView {
    struct Destination: Identifiable {
        let tag: Int
        let name: String
        let icon: String
        var id: Int { tag }
    }

    static let destinations = [
        Destination(tag: 0, name: "Home", icon: "house.fill"),
        Destination(tag: 1, name: "Today", icon: "dumbbell"),
        Destination(tag: 2, name: "Progress", icon: "chart.line.uptrend.xyaxis"),
        Destination(tag: 3, name: "Plan", icon: "calendar"),
        Destination(tag: 4, name: "Coach", icon: "bubble.left.and.text.bubble.right"),
    ]

    var sidebar: some View {
        let look = Look(rawValue: lookName) ?? .iron
        return NavigationSplitView {
            List(selection: Binding<Int?>(get: { tab }, set: { if let t = $0 { tab = t } })) {
                ForEach(Self.destinations) { d in
                    Label(d.name, systemImage: d.icon).font(.headline).tag(d.tag)
                }
            }
            .scrollContentBackground(.hidden)
            .background(look.background)
            .navigationTitle("Hybrid 12")
            .navigationSplitViewColumnWidth(min: 180, ideal: 210, max: 260)
        } detail: {
            switch tab {
            case 0: HomeView(go: { tab = 1 })
            case 1: WideToday()
            case 2: ProgressTab()
            case 3: PlanTab()
            default: CoachChatView()
            }
        }
    }
}

/// Today on a wide screen: the exercise list, and the current set big beside it.
struct WideToday: View {
    var body: some View {
        GeometryReader { g in
            if g.size.width >= 820 {
                HStack(spacing: 0) {
                    TodayView()
                    Divider()
                    // Scrolls when the big screen is sideways and shorter.
                    ScrollView { FocusView(embedded: true).frame(minHeight: g.size.height) }
                        .frame(width: min(520, g.size.width * 0.42))
                }
            } else {
                TodayView()
            }
        }
    }
}
