import SwiftUI

struct LoginView: View {
    @EnvironmentObject var auth: AuthManager

    var body: some View {
        ZStack {
            Color.appBackground.ignoresSafeArea()

            VStack(spacing: 48) {
                Spacer()

                VStack(spacing: 12) {
                    Text("Chief of Staff")
                        .font(.system(size: 32, weight: .bold, design: .rounded))
                        .foregroundColor(.white)

                    Text("Your calendar, under control.")
                        .font(.system(size: 16))
                        .foregroundColor(.white.opacity(0.5))
                }

                Spacer()

                Button {
                    Task { await auth.signInWithGoogle() }
                } label: {
                    HStack(spacing: 12) {
                        if auth.isLoading {
                            ProgressView()
                                .tint(.black)
                        } else {
                            Image(systemName: "globe")
                            Text("Sign in with Google")
                                .font(.system(size: 16, weight: .semibold))
                        }
                    }
                    .frame(maxWidth: .infinity)
                    .frame(height: 52)
                    .background(Color.white)
                    .foregroundColor(.black)
                    .cornerRadius(14)
                }
                .disabled(auth.isLoading)
                .padding(.horizontal, 32)
                .padding(.bottom, 48)
            }
        }
    }
}
