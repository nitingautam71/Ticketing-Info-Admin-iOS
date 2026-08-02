import SwiftUI

public struct GenericModuleView: View {
    public let title: String
    public let modulePath: String
    @State private var isLoading = false
    @State private var canGoBack = false
    @State private var canGoForward = false

    public init(title: String, modulePath: String) {
        self.title = title
        self.modulePath = modulePath
    }

    public var body: some View {
        VStack(spacing: 0) {
            if isLoading {
                ProgressView()
                    .progressViewStyle(.linear)
                    .tint(.orange)
            }

            if let url = URL(string: "https://www.ticketing-info.org\(modulePath)") {
                SecureWebView(
                    url: url,
                    isLoading: $isLoading,
                    canGoBack: $canGoBack,
                    canGoForward: $canGoForward
                )
            } else {
                VStack(spacing: 12) {
                    Image(systemName: "exclamationmark.triangle")
                        .font(.largeTitle)
                        .foregroundColor(.orange)
                    Text("Module \(title) unavailable offline")
                        .font(.headline)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .navigationTitle(title)
        .navigationBarTitleDisplayMode(.inline)
    }
}
