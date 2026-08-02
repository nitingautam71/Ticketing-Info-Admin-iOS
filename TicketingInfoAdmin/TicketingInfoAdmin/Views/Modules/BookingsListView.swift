import SwiftUI

public struct BookingsListView: View {
    @State private var bookings: [Booking] = [
        Booking(PNR: "TI-88921", customerName: "Emma Watson", customerEmail: "emma.w@outlook.com", serviceType: .flight, origin: "San Francisco (SFO)", destination: "Paris (CDG)", departureDate: Date().addingTimeInterval(86400 * 14), totalAmount: 1850.00, commissionAmount: 220.00, status: .confirmed),
        Booking(PNR: "TI-99104", customerName: "Robert Vance", customerEmail: "vance.r@corp.org", serviceType: .vacationPackage, origin: "New York (JFK)", destination: "Honolulu (HNL)", departureDate: Date().addingTimeInterval(86400 * 20), totalAmount: 4200.00, commissionAmount: 510.00, status: .confirmed),
        Booking(PNR: "TI-77182", customerName: "Carlos Santana", customerEmail: "csantana@live.com", serviceType: .amtrakTrain, origin: "Chicago (CHI)", destination: "Seattle (SEA)", departureDate: Date().addingTimeInterval(86400 * 5), totalAmount: 640.00, commissionAmount: 85.00, status: .completed)
    ]

    public init() {}

    public var body: some View {
        List {
            Section(header: Text("Platform Bookings")) {
                ForEach(bookings) { booking in
                    VStack(alignment: .leading, spacing: 10) {
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text("PNR: \(booking.PNR)")
                                    .font(.system(.headline, design: .monospaced))
                                    .foregroundColor(.orange)
                                Text(booking.customerName)
                                    .font(.subheadline)
                                    .fontWeight(.bold)
                            }
                            Spacer()
                            Text(booking.status.rawValue)
                                .font(.caption2)
                                .fontWeight(.bold)
                                .padding(.horizontal, 10)
                                .padding(.vertical, 4)
                                .background(Color.green.opacity(0.15))
                                .foregroundColor(.green)
                                .cornerRadius(8)
                        }
                        
                        Divider()
                        
                        HStack {
                            Label("\(booking.origin) → \(booking.destination)", systemImage: "airplane")
                                .font(.caption)
                                .fontWeight(.semibold)
                            Spacer()
                            Text(String(format: "$%.2f", booking.totalAmount))
                                .font(.subheadline)
                                .fontWeight(.bold)
                                .foregroundColor(.green)
                        }
                    }
                    .padding(.vertical, 4)
                }
            }
        }
        .listStyle(.insetGrouped)
        .navigationTitle("Bookings Directory")
    }
}
