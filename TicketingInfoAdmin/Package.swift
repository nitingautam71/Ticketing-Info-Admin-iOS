// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "TicketingInfoAdmin",
    platforms: [
        .macOS(.v14),
        .iOS(.v17)
    ],
    products: [
        .library(
            name: "TicketingInfoAdmin",
            targets: ["TicketingInfoAdmin"]
        )
    ],
    targets: [
        .target(
            name: "TicketingInfoAdmin",
            path: "TicketingInfoAdmin"
        ),
        .testTarget(
            name: "TicketingInfoAdminTests",
            dependencies: ["TicketingInfoAdmin"],
            path: "TicketingInfoAdminTests"
        )
    ]
)
