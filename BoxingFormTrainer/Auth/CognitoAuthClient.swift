import Foundation

/// Tokens returned by Cognito.
struct AuthTokens: Codable, Sendable {
    var idToken: String
    var accessToken: String
    var refreshToken: String
    var expiresAt: Date
}

/// An error from Cognito with a message safe to show the user.
struct CognitoError: LocalizedError, Sendable {
    /// Cognito's exception name, e.g. `UserNotConfirmedException`.
    let type: String
    let message: String

    var errorDescription: String? { message }
    var isUserNotConfirmed: Bool { type == "UserNotConfirmedException" }
}

/// Calls the Cognito user pool API directly over HTTPS, with no SDK.
///
/// These operations are public (the app client has no secret), so no AWS
/// credentials are needed.
struct CognitoAuthClient: Sendable {
    let config: AppConfig

    private var endpoint: URL {
        URL(string: "https://cognito-idp.\(config.cognitoRegion).amazonaws.com/")!
    }

    func signUp(email: String, password: String) async throws {
        _ = try await call("SignUp", [
            "ClientId": config.cognitoClientId,
            "Username": email,
            "Password": password,
            "UserAttributes": [["Name": "email", "Value": email]],
        ])
    }

    func confirmSignUp(email: String, code: String) async throws {
        _ = try await call("ConfirmSignUp", [
            "ClientId": config.cognitoClientId,
            "Username": email,
            "ConfirmationCode": code,
        ])
    }

    func resendCode(email: String) async throws {
        _ = try await call("ResendConfirmationCode", [
            "ClientId": config.cognitoClientId,
            "Username": email,
        ])
    }

    func signIn(email: String, password: String) async throws -> AuthTokens {
        let response = try await call("InitiateAuth", [
            "ClientId": config.cognitoClientId,
            "AuthFlow": "USER_PASSWORD_AUTH",
            "AuthParameters": ["USERNAME": email, "PASSWORD": password],
        ])
        return try tokens(from: response, refreshToken: nil)
    }

    func refresh(_ refreshToken: String) async throws -> AuthTokens {
        let response = try await call("InitiateAuth", [
            "ClientId": config.cognitoClientId,
            "AuthFlow": "REFRESH_TOKEN_AUTH",
            "AuthParameters": ["REFRESH_TOKEN": refreshToken],
        ])
        return try tokens(from: response, refreshToken: refreshToken)
    }

    func forgotPassword(email: String) async throws {
        _ = try await call("ForgotPassword", [
            "ClientId": config.cognitoClientId,
            "Username": email,
        ])
    }

    func confirmForgotPassword(email: String, code: String, newPassword: String) async throws {
        _ = try await call("ConfirmForgotPassword", [
            "ClientId": config.cognitoClientId,
            "Username": email,
            "ConfirmationCode": code,
            "Password": newPassword,
        ])
    }

    func revoke(_ refreshToken: String) async throws {
        _ = try await call("RevokeToken", [
            "ClientId": config.cognitoClientId,
            "Token": refreshToken,
        ])
    }

    // MARK: - Private

    private func tokens(from response: [String: Any], refreshToken: String?) throws -> AuthTokens {
        guard
            let result = response["AuthenticationResult"] as? [String: Any],
            let idToken = result["IdToken"] as? String,
            let accessToken = result["AccessToken"] as? String,
            let expiresIn = result["ExpiresIn"] as? Double,
            let refresh = (result["RefreshToken"] as? String) ?? refreshToken
        else {
            // A challenge (such as MFA) is not configured for this pool.
            throw CognitoError(type: "UnsupportedChallenge", message: "Sign-in needs a step this app does not support yet.")
        }
        return AuthTokens(
            idToken: idToken,
            accessToken: accessToken,
            refreshToken: refresh,
            expiresAt: Date().addingTimeInterval(expiresIn)
        )
    }

    private func call(_ operation: String, _ body: [String: Any]) async throws -> [String: Any] {
        var request = URLRequest(url: endpoint)
        request.httpMethod = "POST"
        request.setValue("application/x-amz-json-1.1", forHTTPHeaderField: "Content-Type")
        request.setValue("AWSCognitoIdentityProviderService.\(operation)", forHTTPHeaderField: "X-Amz-Target")
        request.httpBody = try JSONSerialization.data(withJSONObject: body)

        let (data, response) = try await URLSession.shared.data(for: request)
        let json = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] ?? [:]
        guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
            let type = (json["__type"] as? String)?.components(separatedBy: "#").last ?? "UnknownError"
            let message = json["message"] as? String ?? json["Message"] as? String ?? "Something went wrong. Try again."
            throw CognitoError(type: type, message: message)
        }
        return json
    }
}
