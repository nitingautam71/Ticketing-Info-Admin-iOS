import SwiftUI

public struct LiveMonitoringView: View {
    @StateObject private var viewModel = LiveMonitoringViewModel()
    
    public init() {}
    
    public var body: some View {
        NavigationView {
            VStack(spacing: 0) {
                // Header Stats Bar
                HStack(spacing: 16) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("\(viewModel.totalActiveCount)")
                            .font(.system(size: 28, weight: .bold, design: .rounded))
                            .foregroundColor(.green)
                        Text("Active Now")
                            .font(.caption)
                            .foregroundColor(.secondary)
                    }
                    
                    Divider()
                        .frame(height: 36)
                    
                    VStack(alignment: .leading, spacing: 2) {
                        Text("\(viewModel.topLocations.count)")
                            .font(.system(size: 20, weight: .bold))
                        Text("Cities")
                            .font(.caption)
                            .foregroundColor(.secondary)
                    }
                    
                    Spacer()
                    
                    Picker("Filter", selection: $viewModel.selectedFilter) {
                        ForEach(LiveMonitoringViewModel.VisitorFilter.allCases) { filter in
                            Text(filter.rawValue).tag(filter)
                        }
                    }
                    .pickerStyle(.menu)
                }
                .padding()
                .background(Color(UIColor.secondarySystemGroupedBackground))
                
                // Search Bar
                HStack {
                    Image(systemName: "magnifyingglass")
                        .foregroundColor(.gray)
                    TextField("Search IP, City, Page URL...", text: $viewModel.searchQuery)
                        .textFieldStyle(.plain)
                    if !viewModel.searchQuery.isEmpty {
                        Button {
                            viewModel.searchQuery = ""
                        } label: {
                            Image(systemName: "xmark.circle.fill")
                                .foregroundColor(.gray)
                        }
                    }
                }
                .padding(10)
                .background(Color(UIColor.tertiarySystemGroupedBackground))
                .cornerRadius(12)
                .padding(.horizontal)
                .padding(.vertical, 8)
                
                // Active Visitor Stream List
                List {
                    Section(header: Text("Live Visitor Telemetry")) {
                        ForEach(viewModel.filteredVisitors) { visitor in
                            VisitorRowView(visitor: visitor)
                        }
                    }
                }
                .listStyle(.insetGrouped)
            }
            .navigationTitle("Live Telemetry")
            .navigationBarTitleDisplayMode(.inline)
        }
    }
}

public struct VisitorRowView: View {
    public let visitor: LiveVisitor
    
    public init(visitor: LiveVisitor) {
        self.visitor = visitor
    }
    
    public var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                HStack(spacing: 6) {
                    Text(flagEmoji(for: visitor.countryCode))
                        .font(.title3)
                    Text("\(visitor.city), \(visitor.state)")
                        .font(.subheadline)
                        .fontWeight(.bold)
                }
                
                Spacer()
                
                Text("\(visitor.timeOnPageSeconds)s on page")
                    .font(.caption2)
                    .fontWeight(.semibold)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(Color.blue.opacity(0.12))
                    .foregroundColor(.blue)
                    .cornerRadius(8)
            }
            
            HStack(spacing: 12) {
                Label(visitor.currentPage, systemImage: "link")
                    .font(.caption)
                    .foregroundColor(.secondary)
                    .lineLimit(1)
                
                Spacer()
                
                Label(visitor.device, systemImage: "iphone")
                    .font(.caption2)
                    .foregroundColor(.secondary)
            }
            
            if let action = visitor.activeAction {
                HStack {
                    Image(systemName: "bolt.fill")
                        .foregroundColor(.orange)
                    Text(action.rawValue)
                        .font(.caption2)
                        .fontWeight(.bold)
                        .foregroundColor(.orange)
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 3)
                .background(Color.orange.opacity(0.12))
                .cornerRadius(6)
            }
        }
        .padding(.vertical, 4)
    }
    
    private func flagEmoji(for code: String) -> String {
        let base : UInt32 = 127397
        var s = ""
        for v in code.unicodeScalars {
            s.unicodeScalars.append(UnicodeScalar(base + v.value)!)
        }
        return s
    }
}
