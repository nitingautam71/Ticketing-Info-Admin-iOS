import SwiftUI

public struct DashboardView: View {
    @StateObject private var viewModel = DashboardViewModel()
    @EnvironmentObject var authService: AuthenticationService
    @State private var showScanDocument = false
    @State private var selectedModuleURL: URL? = nil
    
    public init() {}
    
    public var body: some View {
        NavigationView {
            ScrollView(.vertical, showsIndicators: false) {
                VStack(spacing: 20) {
                    // Real-Time Live Status Banner
                    HStack {
                        HStack(spacing: 8) {
                            Circle()
                                .fill(Color.green)
                                .frame(width: 8, height: 8)
                                .scaleEffect(1.2)
                            Text("\(viewModel.metrics.currentLiveVisitors) Live Visitors Active")
                                .font(.subheadline)
                                .fontWeight(.bold)
                                .foregroundColor(.green)
                        }
                        .padding(.horizontal, 12)
                        .padding(.vertical, 6)
                        .background(Color.green.opacity(0.12))
                        .cornerRadius(20)
                        
                        Spacer()
                        
                        Text("Updated \(viewModel.lastUpdatedText)")
                            .font(.caption2)
                            .foregroundColor(.secondary)
                    }
                    .padding(.horizontal, 16)
                    .padding(.top, 8)
                    
                    // Main KPI Metrics Grid
                    LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 14) {
                        MetricCardView(
                            title: "Today's Visitors",
                            value: "\(viewModel.metrics.todayVisitors)",
                            subtitle: "Unique IP sessions",
                            iconName: "person.3.fill",
                            accentColor: .blue,
                            trendPercentage: 12.4
                        )
                        
                        MetricCardView(
                            title: "Total Revenue",
                            value: String(format: "$%.2f", viewModel.metrics.totalRevenue),
                            subtitle: "Confirmed bookings today",
                            iconName: "dollarsign.circle.fill",
                            accentColor: .green,
                            trendPercentage: 8.7
                        )
                        
                        MetricCardView(
                            title: "Leads Generated",
                            value: "\(viewModel.metrics.leadsCount)",
                            subtitle: "Flight, Hotel & Package inquiries",
                            iconName: "person.crop.circle.badge.plus",
                            accentColor: .orange,
                            trendPercentage: 15.2
                        )
                        
                        MetricCardView(
                            title: "Call Desk Clicks",
                            value: "\(viewModel.metrics.phoneCallsCount)",
                            subtitle: "+1 (707) 781-5595 direct taps",
                            iconName: "phone.bubble.left.fill",
                            accentColor: .purple,
                            trendPercentage: 5.1
                        )
                    }
                    .padding(.horizontal, 16)
                    
                    // Server & Infrastructure Health Card
                    ServerHealthCardView(metrics: viewModel.metrics)
                        .padding(.horizontal, 16)
                    
                    // Quick Action Buttons Sheet
                    VStack(alignment: .leading, spacing: 12) {
                        Text("Native Admin Tools")
                            .font(.headline)
                            .padding(.horizontal, 16)
                        
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 12) {
                                Button {
                                    showScanDocument = true
                                } label: {
                                    HStack(spacing: 8) {
                                        Image(systemName: "doc.viewfinder.fill")
                                            .foregroundColor(.orange)
                                        Text("Scan Passport / Ticket")
                                            .font(.subheadline)
                                            .fontWeight(.bold)
                                            .foregroundColor(.primary)
                                    }
                                    .padding(.horizontal, 16)
                                    .padding(.vertical, 12)
                                    .background(Color(UIColor.secondarySystemGroupedBackground))
                                    .cornerRadius(14)
                                    .shadow(color: Color.black.opacity(0.04), radius: 6, x: 0, y: 2)
                                }
                                
                                Button {
                                    if let url = URL(string: "tel:+17077815595") {
                                        UIApplication.shared.open(url)
                                    }
                                } label: {
                                    HStack(spacing: 8) {
                                        Image(systemName: "phone.fill")
                                            .foregroundColor(.green)
                                        Text("Call Desk Desk (+1 707-781-5595)")
                                            .font(.subheadline)
                                            .fontWeight(.bold)
                                            .foregroundColor(.primary)
                                    }
                                    .padding(.horizontal, 16)
                                    .padding(.vertical, 12)
                                    .background(Color(UIColor.secondarySystemGroupedBackground))
                                    .cornerRadius(14)
                                    .shadow(color: Color.black.opacity(0.04), radius: 6, x: 0, y: 2)
                                }
                            }
                            .padding(.horizontal, 16)
                        }
                    }
                    
                    // Recent Leads List Preview
                    VStack(alignment: .leading, spacing: 12) {
                        HStack {
                            Text("Recent Customer Inquiries")
                                .font(.headline)
                            Spacer()
                            NavigationLink(destination: LeadsListView()) {
                                Text("See All (\(viewModel.metrics.leadsCount))")
                                    .font(.caption)
                                    .fontWeight(.bold)
                                    .foregroundColor(.orange)
                            }
                        }
                        .padding(.horizontal, 16)
                        
                        VStack(spacing: 10) {
                            ForEach(viewModel.recentLeads) { lead in
                                HStack {
                                    VStack(alignment: .leading, spacing: 4) {
                                        Text(lead.customerName)
                                            .font(.subheadline)
                                            .fontWeight(.bold)
                                        Text("\(lead.serviceType.rawValue) • \(lead.destination)")
                                            .font(.caption)
                                            .foregroundColor(.secondary)
                                    }
                                    Spacer()
                                    VStack(alignment: .trailing, spacing: 4) {
                                        Text(String(format: "$%.2f", lead.estimatedBudget))
                                            .font(.subheadline)
                                            .fontWeight(.bold)
                                            .foregroundColor(.green)
                                        Text(lead.status.rawValue)
                                            .font(.caption2)
                                            .fontWeight(.semibold)
                                            .padding(.horizontal, 8)
                                            .padding(.vertical, 2)
                                            .background(Color.orange.opacity(0.15))
                                            .foregroundColor(.orange)
                                            .cornerRadius(6)
                                    }
                                }
                                .padding(14)
                                .background(Color(UIColor.secondarySystemGroupedBackground))
                                .cornerRadius(16)
                            }
                        }
                        .padding(.horizontal, 16)
                    }
                    .padding(.bottom, 20)
                }
            }
            .navigationTitle("Admin Dashboard")
            .navigationBarTitleDisplayMode(.large)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button {
                        authService.logout()
                    } label: {
                        Image(systemName: "rectangle.portrait.and.arrow.right")
                            .foregroundColor(.red)
                    }
                }
            }
            .refreshable {
                viewModel.fetchDashboardData()
            }
        }
    }
}
