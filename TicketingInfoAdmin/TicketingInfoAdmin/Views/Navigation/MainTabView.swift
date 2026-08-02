import SwiftUI

public struct MainTabView: View {
    @State private var selectedTab = 0

    public init() {}

    public var body: some View {
        TabView(selection: $selectedTab) {
            DashboardView()
                .tabItem {
                    Label("Dashboard", systemImage: "square.grid.2x2.fill")
                }
                .tag(0)

            LiveMonitoringView()
                .tabItem {
                    Label("Live Telemetry", systemImage: "dot.radiowaves.left.and.right")
                }
                .tag(1)

            NavigationView {
                LeadsListView()
            }
            .tabItem {
                Label("Leads", systemImage: "person.crop.circle.badge.plus")
            }
            .tag(2)

            NavigationView {
                BookingsListView()
            }
            .tabItem {
                Label("Bookings", systemImage: "doc.plaintext.fill")
            }
            .tag(3)

            SidebarNavigationView()
                .tabItem {
                    Label("Modules", systemImage: "list.bullet.indent")
                }
                .tag(4)
        }
        .accentColor(.orange)
    }
}

public struct SidebarNavigationView: View {
    public init() {}

    public var body: some View {
        NavigationView {
            List {
                Section(header: Text("Core Operations")) {
                    NavigationLink(destination: LeadsListView()) {
                        Label("Leads & Inquiries", systemImage: "person.3.fill")
                    }
                    NavigationLink(destination: BookingsListView()) {
                        Label("Bookings & Tickets", systemImage: "ticket.fill")
                    }
                    NavigationLink(destination: GenericModuleView(title: "Call Clicks Log", modulePath: "/admin/calls")) {
                        Label("Call Clicks Log", systemImage: "phone.fill")
                    }
                    NavigationLink(destination: GenericModuleView(title: "Analytics & Funnels", modulePath: "/admin/analytics")) {
                        Label("Analytics & Funnels", systemImage: "chart.bar.xaxis")
                    }
                }

                Section(header: Text("Travel Services")) {
                    NavigationLink(destination: GenericModuleView(title: "Visa Rules & Applications", modulePath: "/admin/visas")) {
                        Label("Visa Rules", systemImage: "passport.fill")
                    }
                    NavigationLink(destination: GenericModuleView(title: "Rail Services (Amtrak)", modulePath: "/admin/trains")) {
                        Label("Rail Services", systemImage: "train.side.front.car")
                    }
                    NavigationLink(destination: GenericModuleView(title: "Travel Insurance Policies", modulePath: "/admin/insurance")) {
                        Label("Travel Insurance", systemImage: "shield.checkerboard")
                    }
                }

                Section(header: Text("Content & Platform")) {
                    NavigationLink(destination: GenericModuleView(title: "Customers Directory", modulePath: "/admin/customers")) {
                        Label("Customers CRM", systemImage: "person.crop.square.fill")
                    }
                    NavigationLink(destination: GenericModuleView(title: "Travel Consultants", modulePath: "/admin/agents")) {
                        Label("Consultants & Agents", systemImage: "person.2.fill")
                    }
                    NavigationLink(destination: GenericModuleView(title: "Blog & Content", modulePath: "/admin/blog")) {
                        Label("Blog Posts", systemImage: "newspaper.fill")
                    }
                    NavigationLink(destination: GenericModuleView(title: "Testimonials", modulePath: "/admin/testimonials")) {
                        Label("Testimonials", systemImage: "star.fill")
                    }
                    NavigationLink(destination: GenericModuleView(title: "FAQs Management", modulePath: "/admin/faqs")) {
                        Label("FAQs", systemImage: "questionmark.circle.fill")
                    }
                    NavigationLink(destination: GenericModuleView(title: "System Settings", modulePath: "/admin/settings")) {
                        Label("Platform Settings", systemImage: "gearshape.fill")
                    }
                }
            }
            .listStyle(.insetGrouped)
            .navigationTitle("Admin Modules")
        }
    }
}
