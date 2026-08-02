import SwiftUI

/// Root tab container.
///
/// Two structural fixes from the audited version:
///
/// 1. **One navigation container per tab.** Previously `MainTabView` wrapped two
///    tabs in `NavigationView`, and the "Modules" tab contained a
///    `SidebarNavigationView` with *another* `NavigationView` whose links pushed
///    those same views — nested containers producing duplicated navigation bars
///    and broken pushes, especially on iPad. (Audit M-7.)
///
/// 2. **`NavigationStack`, not `NavigationView`.** The latter has been deprecated
///    since iOS 16 and this project targets iOS 17. (Audit M-6.)
public struct MainTabView: View {

    @EnvironmentObject private var authService: AuthenticationService
    @Environment(\.scenePhase) private var scenePhase

    @State private var selectedTab: Tab = .dashboard

    enum Tab: Hashable {
        case dashboard, live, leads, bookings, modules
    }

    public init() {}

    public var body: some View {
        TabView(selection: $selectedTab) {
            DashboardView()
                .tabItem { Label("Dashboard", systemImage: "square.grid.2x2.fill") }
                .tag(Tab.dashboard)

            LiveMonitoringView()
                .tabItem { Label("Live", systemImage: "dot.radiowaves.left.and.right") }
                .tag(Tab.live)

            NavigationStack {
                LeadsListView()
            }
            .tabItem { Label("Leads", systemImage: "person.crop.circle.badge.plus") }
            .tag(Tab.leads)

            NavigationStack {
                BookingsListView()
            }
            .tabItem { Label("Bookings", systemImage: "doc.plaintext.fill") }
            .tag(Tab.bookings)

            ModulesView()
                .tabItem { Label("Modules", systemImage: "list.bullet.indent") }
                .tag(Tab.modules)
        }
        .tint(.orange)
        .task {
            // Drop the session if the operator returns after a long absence.
            await authService.enforceIdleTimeoutIfNeeded()
        }
        .onChange(of: scenePhase) { _, newPhase in
            switch newPhase {
            case .active:
                Task {
                    await authService.enforceIdleTimeoutIfNeeded()
                    await authService.validateSession()
                }
            case .background, .inactive:
                authService.recordActivity()
            @unknown default:
                break
            }
        }
        .onChange(of: selectedTab) { _, _ in
            authService.recordActivity()
        }
    }
}

/// Directory of web-backed admin modules.
///
/// Renamed from `SidebarNavigationView`, which described neither what it was nor
/// where it appeared — it was a tab, not a sidebar.
public struct ModulesView: View {

    public init() {}

    private struct Module: Identifiable {
        let id = UUID()
        let title: String
        let path: String
        let symbol: String
    }

    private let coreOperations: [Module] = [
        .init(title: "Call Clicks Log", path: "/admin/calls", symbol: "phone.fill"),
        .init(title: "Analytics & Funnels", path: "/admin/analytics", symbol: "chart.bar.xaxis")
    ]

    private let travelServices: [Module] = [
        .init(title: "Visa Rules", path: "/admin/visas", symbol: "doc.text.fill"),
        .init(title: "Rail Services", path: "/admin/trains", symbol: "train.side.front.car"),
        .init(title: "Travel Insurance", path: "/admin/insurance", symbol: "shield.checkerboard")
    ]

    private let platform: [Module] = [
        .init(title: "Customers CRM", path: "/admin/customers", symbol: "person.crop.square.fill"),
        .init(title: "Consultants & Agents", path: "/admin/agents", symbol: "person.2.fill"),
        .init(title: "Blog Posts", path: "/admin/blog", symbol: "newspaper.fill"),
        .init(title: "Testimonials", path: "/admin/testimonials", symbol: "star.fill"),
        .init(title: "FAQs", path: "/admin/faqs", symbol: "questionmark.circle.fill"),
        .init(title: "Platform Settings", path: "/admin/settings", symbol: "gearshape.fill")
    ]

    public var body: some View {
        NavigationStack {
            List {
                // Leads and Bookings are no longer duplicated here — they have
                // their own tabs, and listing them twice created the nested
                // navigation problem noted above.
                section("Core Operations", modules: coreOperations)
                section("Travel Services", modules: travelServices)
                section("Content & Platform", modules: platform)
            }
            .listStyle(.insetGrouped)
            .navigationTitle("Admin Modules")
        }
    }

    private func section(_ title: String, modules: [Module]) -> some View {
        Section(title) {
            ForEach(modules) { module in
                NavigationLink {
                    WebModuleView(title: module.title, modulePath: module.path)
                } label: {
                    Label(module.title, systemImage: module.symbol)
                }
                .accessibilityHint("Opens the \(module.title) module")
            }
        }
    }
}
