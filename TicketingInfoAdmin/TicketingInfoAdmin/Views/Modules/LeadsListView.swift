import SwiftUI

public struct LeadsListView: View {
    @State private var leads: [Lead] = [
        Lead(customerName: "Sarah Jenkins", email: "s.jenkins@gmail.com", phone: "+1 (415) 892-1044", serviceType: .flight, destination: "London Heathrow (LHR)", travelDates: "Oct 12 - Oct 24", paxCount: 2, estimatedBudget: 2400.00, status: .new),
        Lead(customerName: "Michael Chang", email: "m.chang@techcorp.com", phone: "+1 (650) 321-9981", serviceType: .hotel, destination: "Tokyo Disney Resort", travelDates: "Nov 01 - Nov 08", paxCount: 4, estimatedBudget: 4800.00, status: .quoteSent),
        Lead(customerName: "David Miller", email: "dmiller@yahoo.com", phone: "+1 (707) 554-1234", serviceType: .cruise, destination: "Caribbean Royal Excursion", travelDates: "Dec 15 - Dec 22", paxCount: 2, estimatedBudget: 3500.00, status: .booked),
        Lead(customerName: "Amanda Clark", email: "amanda.c@gmail.com", phone: "+1 (303) 918-2231", serviceType: .vacationPackage, destination: "Hawaii Maui Escape", travelDates: "Jan 10 - Jan 18", paxCount: 3, estimatedBudget: 6200.00, status: .contactAttempted)
    ]
    @State private var selectedFilter: LeadStatus? = nil

    public init() {}

    public var body: some View {
        List {
            Section(header: Text("Active Customer Inquiries")) {
                ForEach(leads) { lead in
                    VStack(alignment: .leading, spacing: 10) {
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(lead.customerName)
                                    .font(.headline)
                                Text("\(lead.serviceType.rawValue) Inquiry")
                                    .font(.caption)
                                    .foregroundColor(.secondary)
                            }
                            Spacer()
                            Text(lead.status.rawValue)
                                .font(.caption2)
                                .fontWeight(.bold)
                                .padding(.horizontal, 10)
                                .padding(.vertical, 4)
                                .background(Color.orange.opacity(0.15))
                                .foregroundColor(.orange)
                                .cornerRadius(8)
                        }
                        
                        Divider()
                        
                        Grid(alignment: .leading, horizontalSpacing: 16, verticalSpacing: 6) {
                            GridRow {
                                Label("Destination", systemImage: "mappin.and.ellipse")
                                    .font(.caption)
                                    .foregroundColor(.secondary)
                                Text(lead.destination)
                                    .font(.caption)
                                    .fontWeight(.semibold)
                            }
                            GridRow {
                                Label("Travel Dates", systemImage: "calendar")
                                    .font(.caption)
                                    .foregroundColor(.secondary)
                                Text(lead.travelDates)
                                    .font(.caption)
                                    .fontWeight(.semibold)
                            }
                            GridRow {
                                Label("Est. Budget", systemImage: "dollarsign.circle")
                                    .font(.caption)
                                    .foregroundColor(.secondary)
                                Text(String(format: "$%.2f", lead.estimatedBudget))
                                    .font(.caption)
                                    .fontWeight(.bold)
                                    .foregroundColor(.green)
                            }
                        }
                        
                        HStack(spacing: 12) {
                            Button {
                                if let url = URL(string: "tel:\(lead.phone)") {
                                    UIApplication.shared.open(url)
                                }
                            } label: {
                                Label("Call", systemImage: "phone.fill")
                                    .font(.caption)
                                    .fontWeight(.bold)
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 8)
                                    .background(Color.green)
                                    .foregroundColor(.white)
                                    .cornerRadius(10)
                            }
                            
                            Button {
                                if let url = URL(string: "mailto:\(lead.email)") {
                                    UIApplication.shared.open(url)
                                }
                            } label: {
                                Label("Email", systemImage: "envelope.fill")
                                    .font(.caption)
                                    .fontWeight(.bold)
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 8)
                                    .background(Color.blue)
                                    .foregroundColor(.white)
                                    .cornerRadius(10)
                            }
                        }
                    }
                    .padding(.vertical, 6)
                }
            }
        }
        .listStyle(.insetGrouped)
        .navigationTitle("Leads & Inquiries")
    }
}
