import SwiftUI

@main
struct ChiefOfStaffApp: App {
    @StateObject private var auth = AuthManager()

    var body: some Scene {
        WindowGroup {
            Group {
                if auth.isSignedIn {
                    MockupNavigator()
                } else {
                    LoginView()
                }
            }
            .environmentObject(auth)
            .preferredColorScheme(.dark)
            .onOpenURL { url in
                Task { await auth.handleCallbackURL(url) }
            }
            .task { await auth.start() }
        }
    }
}
