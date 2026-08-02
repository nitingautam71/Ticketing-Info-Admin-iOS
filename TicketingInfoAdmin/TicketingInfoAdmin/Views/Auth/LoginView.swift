import SwiftUI

public struct LoginView: View {
    @StateObject private var viewModel = AuthViewModel()
    @Environment(\.colorScheme) var colorScheme
    
    public init() {}
    
    public var body: some View {
        ZStack {
            // Background gradient matching Ticketing-Info luxury branding
            LinearGradient(
                colors: [
                    Color(red: 0.05, green: 0.08, blue: 0.15),
                    Color(red: 0.02, green: 0.04, blue: 0.08)
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
            .ignoresSafeArea()
            
            VStack(spacing: 24) {
                Spacer()
                
                // Brand Header & Logo
                VStack(spacing: 12) {
                    ZStack {
                        RoundedRectangle(cornerRadius: 20, style: .continuous)
                            .fill(LinearGradient(colors: [Color.orange, Color.amberGradientEnd], startPoint: .topLeading, endPoint: .bottomTrailing))
                            .frame(width: 80, height: 80)
                            .shadow(color: Color.orange.opacity(0.4), radius: 16, x: 0, y: 8)
                        
                        Image(systemName: "shield.text.fill")
                            .font(.system(size: 38, weight: .bold))
                            .foregroundColor(.white)
                    }
                    
                    VStack(spacing: 4) {
                        HStack(spacing: 0) {
                            Text("Ticketing-")
                                .font(.system(size: 28, weight: .black, design: .rounded))
                                .foregroundColor(.white)
                            Text("info")
                                .font(.system(size: 28, weight: .black, design: .rounded))
                                .foregroundColor(Color.orange)
                        }
                        
                        Text("PRODUCTION ADMIN CONSOLE")
                            .font(.system(size: 11, weight: .bold))
                            .tracking(2.5)
                            .foregroundColor(.gray)
                    }
                }
                .padding(.bottom, 20)
                
                // Login Form Card with Glassmorphism
                VStack(spacing: 20) {
                    HStack {
                        Image(systemName: "lock.shield.fill")
                            .foregroundColor(.orange)
                        Text("Secure Administrator Access")
                            .font(.headline)
                            .foregroundColor(.white)
                        Spacer()
                    }
                    
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Admin Password")
                            .font(.caption)
                            .fontWeight(.semibold)
                            .foregroundColor(.gray)
                        
                        SecureField("Enter master password", text: $viewModel.passwordInput)
                            .padding()
                            .background(Color.white.opacity(0.08))
                            .cornerRadius(12)
                            .overlay(
                                RoundedRectangle(cornerRadius: 12)
                                    .stroke(Color.white.opacity(0.15), lineWidth: 1)
                            )
                            .foregroundColor(.white)
                            .autocapitalization(.none)
                    }
                    
                    Toggle(isOn: $viewModel.rememberMe) {
                        Text("Remember Session & Enable Biometrics")
                            .font(.footnote)
                            .foregroundColor(.white.opacity(0.8))
                    }
                    .tint(.orange)
                    
                    if let errorMessage = viewModel.errorMessage {
                        HStack {
                            Image(systemName: "exclamationmark.triangle.fill")
                            Text(errorMessage)
                                .font(.caption)
                        }
                        .foregroundColor(.red)
                        .padding(.vertical, 4)
                    }
                    
                    Button {
                        Task {
                            await viewModel.login()
                        }
                    } label: {
                        HStack {
                            if viewModel.isLoading {
                                ProgressView()
                                    .tint(.white)
                            } else {
                                Text("Sign In to Dashboard")
                                    .fontWeight(.bold)
                                Image(systemName: "arrow.right.circle.fill")
                            }
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 16)
                        .background(LinearGradient(colors: [Color.orange, Color.orange.opacity(0.85)], startPoint: .leading, endPoint: .trailing))
                        .cornerRadius(14)
                        .foregroundColor(.white)
                        .shadow(color: Color.orange.opacity(0.3), radius: 10, x: 0, y: 5)
                    }
                    .disabled(viewModel.isLoading)
                    
                    if viewModel.isBiometricsAvailable {
                        Button {
                            Task {
                                await viewModel.loginWithBiometrics()
                            }
                        } label: {
                            HStack {
                                Image(systemName: viewModel.biometricName == "Face ID" ? "faceid" : "touchid")
                                    .font(.title3)
                                Text("Unlock with \(viewModel.biometricName)")
                                    .fontWeight(.semibold)
                            }
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 14)
                            .background(Color.white.opacity(0.1))
                            .cornerRadius(14)
                            .foregroundColor(.white)
                            .overlay(
                                RoundedRectangle(cornerRadius: 14)
                                    .stroke(Color.white.opacity(0.2), lineWidth: 1)
                            )
                        }
                    }
                }
                .padding(24)
                .background(
                    RoundedRectangle(cornerRadius: 24, style: .continuous)
                        .fill(Color.white.opacity(0.05))
                        .background(BlurView(style: .systemThinMaterialDark))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 24, style: .continuous)
                        .stroke(Color.white.opacity(0.12), lineWidth: 1)
                )
                .padding(.horizontal, 24)
                
                Spacer()
                
                // Footer
                VStack(spacing: 4) {
                    HStack(spacing: 6) {
                        Circle()
                            .fill(Color.green)
                            .frame(width: 8, height: 8)
                        Text("SSL 256-Bit Encrypted Connection")
                            .font(.caption2)
                            .foregroundColor(.gray)
                    }
                    Text("Ticketing-Info LLC • Sheridan, WY 82801 USA")
                        .font(.caption2)
                        .foregroundColor(.gray.opacity(0.6))
                }
                .padding(.bottom, 20)
            }
        }
    }
}

// Custom Glassmorphism Blur Helper
struct BlurView: UIViewRepresentable {
    var style: UIBlurEffect.Style
    func makeUIView(context: Context) -> UIVisualEffectView {
        UIVisualEffectView(effect: UIBlurEffect(style: style))
    }
    func updateUIView(_ uiView: UIVisualEffectView, context: Context) {}
}

extension Color {
    static let amberGradientEnd = Color(red: 0.95, green: 0.55, blue: 0.1)
}
