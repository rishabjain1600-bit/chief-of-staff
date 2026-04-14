import Foundation
import Supabase

// Replace these with your own Supabase project URL and anon key.
// Find them in your Supabase dashboard under Project Settings → API.
let supabase = SupabaseClient(
    supabaseURL: URL(string: "YOUR_SUPABASE_URL")!,
    supabaseKey: "YOUR_SUPABASE_ANON_KEY"
)

@MainActor
class AuthManager: ObservableObject {
    @Published var isSignedIn = false
    @Published var isLoading = false

    func start() async {
        if let _ = try? await supabase.auth.session {
            isSignedIn = true
            await setupGmailWatch()
        }
        for await (event, session) in supabase.auth.authStateChanges {
            switch event {
            case .signedIn:
                isSignedIn = true
                if let session {
                    await storeGoogleTokens(session: session)
                }
            case .signedOut, .userDeleted:
                isSignedIn = false
            default:
                break
            }
        }
    }

    private func storeGoogleTokens(session: Session) async {
        guard
            let providerToken = session.providerToken,
            let providerRefreshToken = session.providerRefreshToken
        else { return }

        struct ProfileUpsert: Encodable {
            let id: UUID
            let email: String
            let google_access_token: String
            let google_refresh_token: String
            let google_token_expires_at: String
        }

        let payload = ProfileUpsert(
            id: session.user.id,
            email: session.user.email ?? "",
            google_access_token: providerToken,
            google_refresh_token: providerRefreshToken,
            google_token_expires_at: ISO8601DateFormatter().string(from: Date().addingTimeInterval(3600))
        )

        do {
            try await supabase
                .from("profiles")
                .upsert(payload, onConflict: "id")
                .execute()
            print("Google tokens stored to profiles")
            await setupGmailWatch()
        } catch {
            print("Failed to store Google tokens: \(error)")
        }
    }

    private func setupGmailWatch() async {
        print("setup-gmail-watch: attempting...")
        do {
            _ = try await supabase.functions.invoke("setup-gmail-watch")
            print("setup-gmail-watch: success")
        } catch {
            print("setup-gmail-watch error: \(error)")
        }
    }

    func signInWithGoogle() async {
        isLoading = true
        defer { isLoading = false }
        do {
            try await supabase.auth.signInWithOAuth(
                provider: .google,
                redirectTo: URL(string: "chiefofstaff://auth/callback"),
                scopes: "email profile https://www.googleapis.com/auth/gmail.readonly https://www.googleapis.com/auth/calendar",
                queryParams: [("access_type", "offline"), ("prompt", "consent")]
            )
        } catch {
            print("Sign in error: \(error)")
        }
    }

    func handleCallbackURL(_ url: URL) async {
        do {
            try await supabase.auth.session(from: url)
        } catch {
            print("Callback URL error: \(error)")
        }
    }

    func signOut() async {
        try? await supabase.auth.signOut()
    }
}
