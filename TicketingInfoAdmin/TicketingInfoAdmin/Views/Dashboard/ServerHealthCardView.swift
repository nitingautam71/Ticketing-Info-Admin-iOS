import SwiftUI

public struct ServerHealthCardView: View {
    public let metrics: DashboardMetrics
    
    public init(metrics: DashboardMetrics) {
        self.metrics = metrics
    }
    
    public var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                HStack(spacing: 8) {
                    Circle()
                        .fill(Color.green)
                        .frame(width: 10, height: 10)
                    Text("Server & Website Health")
                        .font(.headline)
                        .foregroundColor(.primary)
                }
                
                Spacer()
                
                Text(metrics.websiteStatus.rawValue)
                    .font(.caption)
                    .fontWeight(.bold)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .background(Color.green.opacity(0.15))
                    .foregroundColor(.green)
                    .cornerRadius(10)
            }
            
            Divider()
            
            HStack(spacing: 20) {
                VStack(alignment: .leading, spacing: 6) {
                    Text("CPU Load")
                        .font(.caption)
                        .foregroundColor(.secondary)
                    
                    ProgressView(value: metrics.serverCPUUsage, total: 100.0)
                        .tint(.orange)
                    
                    Text(String(format: "%.1f%%", metrics.serverCPUUsage))
                        .font(.footnote)
                        .fontWeight(.bold)
                }
                
                VStack(alignment: .leading, spacing: 6) {
                    Text("Memory Usage")
                        .font(.caption)
                        .foregroundColor(.secondary)
                    
                    ProgressView(value: metrics.serverMemoryUsage, total: 100.0)
                        .tint(.blue)
                    
                    Text(String(format: "%.1f%%", metrics.serverMemoryUsage))
                        .font(.footnote)
                        .fontWeight(.bold)
                }
                
                VStack(alignment: .leading, spacing: 6) {
                    Text("Core Uptime")
                        .font(.caption)
                        .foregroundColor(.secondary)
                    
                    ProgressView(value: metrics.serverUptimePercentage, total: 100.0)
                        .tint(.green)
                    
                    Text(String(format: "%.2f%%", metrics.serverUptimePercentage))
                        .font(.footnote)
                        .fontWeight(.bold)
                }
            }
        }
        .padding(16)
        .background(
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .fill(Color(UIColor.secondarySystemGroupedBackground))
                .shadow(color: Color.black.opacity(0.04), radius: 10, x: 0, y: 4)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .stroke(Color.primary.opacity(0.06), lineWidth: 1)
        )
    }
}
