import SwiftUI

public struct LoginView: View {

    @StateObject private var viewModel = AuthViewModel()
    @FocusState private var isPasswordFocused: Bool

    public init() {}

    public var body: some View {
        ZStack {
            backgroundGradient

            ScrollView {
                VStack(spacing: 24) {
                    Spacer(minLength: 40)
                    brandHeader
                    loginCard
                    Spacer(minLength: 24)
                    footer
                }
                .frame(maxWidth: 480)
                .frame(maxWidth: .infinity)
                .padding(.horizontal, 24)
            }
            // ScrollView so the form remains reachable when the keyboard is up
            // and at large Dynamic Type sizes. The audited layout was a fixed
            // VStack with Spacers and would clip.
            .scrollDismissesKeyboard(.interactively)
        }
        .preferredColorScheme(.dark)
        .onAppear { viewModel.refreshBiometricState() }
    }

    // MARK: - Pieces

    private var backgroundGradient: some View {
        LinearGradient(
            colors: [
                Color(red: 0.05, green: 0.08, blue: 0.15),
                Color(red: 0.02, green: 0.04, blue: 0.08)
            ],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )
        .ignoresSafeArea()
        .accessibilityHidden(true)
    }

    private var brandHeader: some View {
        VStack(spacing: 12) {
            ZStack {
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: [.orange, Color(red: 0.95, green: 0.55, blue: 0.10)],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                    .frame(width: 80, height: 80)
                    .shadow(color: .orange.opacity(0.4), radius: 16, y: 8)

                Image(systemName: "shield.lefthalf.filled")
                    .font(.system(size: 36, weight: .bold))
                    .foregroundStyle(.white)
            }
            .accessibilityHidden(true)

            VStack(spacing: 4) {
                HStack(spacing: 0) {
                    Text("Ticketing-")
                        .foregroundStyle(.white)
                    Text("info")
                        .foregroundStyle(.orange)
                }
                .font(.title)
                .fontWeight(.black)
                .fontDesign(.rounded)

                Text("ADMIN CONSOLE")
                    .font(.caption2)
                    .fontWeight(.bold)
                    .tracking(2.5)
                    // `.gray` on near-black failed contrast. `.secondary` adapts
                    // and meets the 4.5:1 minimum. (Audit §9.)
                    .foregroundStyle(.secondary)
            }
            .accessibilityElement(children: .combine)
            .accessibilityLabel("Ticketing-Info Admin Console")
            .accessibilityAddTraits(.isHeader)
        }
        .padding(.bottom, 8)
    }

    private var loginCard: some View {
        VStack(spacing: 20) {
            HStack {
                Image(systemName: "lock.shield.fill")
                    .foregroundStyle(.orange)
                    .accessibilityHidden(true)
                Text("Administrator Sign In")
                    .font(.headline)
                    .foregroundStyle(.white)
                Spacer()
            }

            passwordField

            if let errorMessage = viewModel.errorMessage {
                errorBanner(errorMessage)
            }

            signInButton

            if viewModel.canOfferBiometricUnlock {
                biometricButton
            } else if let message = viewModel.biometricAvailability.message,
                      viewModel.hasStoredSession {
                // Explain why biometric unlock is missing instead of silently
                // hiding the button, as the audited UI did.
                Text(message)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(24)
        .background(
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .fill(.ultraThinMaterial)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .stroke(Color.white.opacity(0.12), lineWidth: 1)
        )
    }

    private var passwordField: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Admin Password")
                .font(.caption)
                .fontWeight(.semibold)
                .foregroundStyle(.secondary)

            SecureField("Enter your password", text: $viewModel.passwordInput)
                .textContentType(.password)          // Enables password managers. (Audit L-4.)
                .textInputAutocapitalization(.never) // Replaces deprecated .autocapitalization. (Audit L-3.)
                .autocorrectionDisabled()
                .submitLabel(.go)
                .focused($isPasswordFocused)
                .onSubmit { Task { await viewModel.login() } }
                .padding()
                .frame(minHeight: 44)
                .background(Color.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 12))
                .overlay(
                    RoundedRectangle(cornerRadius: 12)
                        .stroke(Color.white.opacity(0.15), lineWidth: 1)
                )
                .foregroundStyle(.white)
                .accessibilityLabel("Admin password")
        }
    }

    private func errorBanner(_ message: String) -> some View {
        HStack(alignment: .top, spacing: 8) {
            Image(systemName: "exclamationmark.triangle.fill")
                .accessibilityHidden(true)
            Text(message)
                .font(.caption)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .foregroundStyle(.red)
        .padding(.vertical, 4)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Sign-in error. \(message)")
    }

    private var signInButton: some View {
        Button {
            isPasswordFocused = false
            Task { await viewModel.login() }
        } label: {
            HStack {
                if viewModel.isLoading {
                    ProgressView().tint(.white)
                } else {
                    Text("Sign In")
                        .fontWeight(.bold)
                    Image(systemName: "arrow.right.circle.fill")
                }
            }
            .frame(maxWidth: .infinity)
            .frame(minHeight: 50)
            .background(
                LinearGradient(
                    colors: [.orange, .orange.opacity(0.85)],
                    startPoint: .leading,
                    endPoint: .trailing
                ),
                in: RoundedRectangle(cornerRadius: 14)
            )
            .foregroundStyle(.white)
        }
        .disabled(viewModel.isLoading || viewModel.passwordInput.isEmpty)
        .accessibilityLabel("Sign in to dashboard")
        .accessibilityHint(viewModel.isLoading ? "Signing in" : "")
    }

    private var biometricButton: some View {
        Button {
            Task { await viewModel.unlockWithBiometrics() }
        } label: {
            HStack {
                Image(systemName: viewModel.biometricSymbolName)
                    .font(.title3)
                Text(viewModel.biometricButtonTitle)
                    .fontWeight(.semibold)
            }
            .frame(maxWidth: .infinity)
            .frame(minHeight: 48)
            .background(Color.white.opacity(0.10), in: RoundedRectangle(cornerRadius: 14))
            .foregroundStyle(.white)
            .overlay(
                RoundedRectangle(cornerRadius: 14)
                    .stroke(Color.white.opacity(0.2), lineWidth: 1)
            )
        }
        .disabled(viewModel.isLoading)
        .accessibilityHint("Unlocks your saved session")
    }

    /// The audited footer showed a green dot beside "SSL 256-Bit Encrypted
    /// Connection". Nothing measured that, and given the pinning finding (C-5) it
    /// was an unfounded security assurance. Removed rather than reworded — a
    /// claim the app cannot substantiate should not be on the login screen.
    /// (Audit L-5.)
    private var footer: some View {
        Text(AppConfiguration.companyAddress)
            .font(.caption2)
            .foregroundStyle(.secondary)
            .multilineTextAlignment(.center)
            .padding(.bottom, 20)
    }
}
