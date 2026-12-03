import Foundation
import Observation

/// Holds the signed-in state and hands out fresh ID tokens.
@MainActor
@Observable
final class AuthStore {
    enum State: Equatable {
        case loading
        case signedOut
        case signedIn
    }

    private(set) var state = State.loading
    private let client: CognitoAuthClient
    private var tokens: AuthTokens?
    private var refreshTask: Task<AuthTokens, Error>?
    private static let tokensKey = "tokens"

    init(client: CognitoAuthClient) {
        self.client = client
    }

    var authClient: CognitoAuthClient { client }

    /// Loads saved tokens on launch.
    func restore() async {
        guard state == .loading else { return }
        if let data = KeychainStore.load(Self.tokensKey),
           let saved = try? JSONDecoder().decode(AuthTokens.self, from: data) {
            tokens = saved
            state = .signedIn
        } else {
            state = .signedOut
        }
    }

    func signIn(email: String, password: String) async throws {
        let tokens = try await client.signIn(email: email, password: password)
        store(tokens)
        state = .signedIn
    }

    /// Signs out locally and revokes the refresh token (best effort).
    func signOut() async {
        if let refreshToken = tokens?.refreshToken {
            try? await client.revoke(refreshToken)
        }
        clear()
    }

    /// Forgets the session without calling Cognito (after account deletion).
    func clear() {
        tokens = nil
        refreshTask = nil
        KeychainStore.delete(Self.tokensKey)
        state = .signedOut
    }

    /// An ID token valid for at least another minute, refreshing if needed.
    func validIdToken() async throws -> String {
        guard let current = tokens else { throw CognitoError(type: "NotSignedIn", message: "Please sign in again.") }
        if current.expiresAt.timeIntervalSinceNow > 60 { return current.idToken }

        if let refreshTask { return try await refreshTask.value.idToken }
        let task = Task { try await client.refresh(current.refreshToken) }
        refreshTask = task
        defer { refreshTask = nil }
        do {
            let refreshed = try await task.value
            store(refreshed)
            return refreshed.idToken
        } catch let error as CognitoError where error.type == "NotAuthorizedException" {
            // Refresh token expired or revoked.
            clear()
            throw error
        }
    }

    private func store(_ tokens: AuthTokens) {
        self.tokens = tokens
        if let data = try? JSONEncoder().encode(tokens) {
            KeychainStore.save(data, for: Self.tokensKey)
        }
    }
}
