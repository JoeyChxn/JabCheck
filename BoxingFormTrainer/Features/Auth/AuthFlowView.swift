import SwiftUI

/// Sign in, sign up, email confirmation, and password reset.
struct AuthFlowView: View {
    enum Mode: Equatable {
        case signIn
        case signUp
        case confirm
        case forgot
        case reset
    }

    @Environment(AuthStore.self) private var auth
    @State private var mode = Mode.signIn
    @State private var email = ""
    @State private var password = ""
    @State private var code = ""
    @State private var busy = false
    @State private var message: String?
    @State private var error: String?

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    VStack(alignment: .leading, spacing: 6) {
                        Image(systemName: "figure.boxing")
                            .font(.system(size: 44, weight: .bold))
                            .foregroundStyle(.tint)
                        Text("JabCheck!").font(.largeTitle.weight(.black))
                        Text("Build clean habits from day one.").foregroundStyle(.secondary)
                    }
                    .padding(.vertical, 8)
                }
                .listRowBackground(Color.clear)

                Section {
                    TextField("Email", text: $email)
                        .textContentType(.username)
                        .keyboardType(.emailAddress)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .disabled(mode == .confirm || mode == .reset)
                    if mode == .confirm || mode == .reset {
                        TextField("6-digit code from your email", text: $code)
                            .textContentType(.oneTimeCode)
                            .keyboardType(.numberPad)
                    }
                    if mode == .signIn || mode == .signUp || mode == .reset {
                        SecureField(mode == .reset ? "New password" : "Password", text: $password)
                            .textContentType(mode == .signIn ? .password : .newPassword)
                    }
                } footer: {
                    if mode == .signUp || mode == .reset {
                        Text("At least 8 characters with upper and lower case letters and a number.")
                    }
                }

                if let message {
                    Section { Text(message).foregroundStyle(.secondary) }
                }
                if let error {
                    Section { Text(error).foregroundStyle(.red) }
                }

                Section {
                    Button(action: { Task { await submit() } }) {
                        HStack {
                            Spacer()
                            if busy { ProgressView() } else { Text(primaryTitle).font(.headline) }
                            Spacer()
                        }
                    }
                    .disabled(busy || !canSubmit)
                }

                Section {
                    switch mode {
                    case .signIn:
                        Button("New here? Create an account") { switchTo(.signUp) }
                        Button("Forgot password?") { switchTo(.forgot) }
                    case .signUp:
                        Button("Have an account? Sign in") { switchTo(.signIn) }
                    case .confirm:
                        Button("Resend code") { Task { await resend() } }
                        Button("Back to sign in") { switchTo(.signIn) }
                    case .forgot, .reset:
                        Button("Back to sign in") { switchTo(.signIn) }
                    }
                }
            }
        }
    }

    private var primaryTitle: String {
        switch mode {
        case .signIn: "Sign in"
        case .signUp: "Create account"
        case .confirm: "Confirm email"
        case .forgot: "Send reset code"
        case .reset: "Set new password"
        }
    }

    private var canSubmit: Bool {
        let hasEmail = email.contains("@")
        switch mode {
        case .signIn, .signUp: return hasEmail && password.count >= 8
        case .confirm: return code.count >= 6
        case .forgot: return hasEmail
        case .reset: return code.count >= 6 && password.count >= 8
        }
    }

    private func switchTo(_ next: Mode) {
        mode = next
        error = nil
        message = nil
        code = ""
    }

    private func submit() async {
        busy = true
        error = nil
        defer { busy = false }
        let client = auth.authClient
        let email = email.trimmingCharacters(in: .whitespaces).lowercased()
        do {
            switch mode {
            case .signIn:
                try await auth.signIn(email: email, password: password)
            case .signUp:
                try await client.signUp(email: email, password: password)
                switchTo(.confirm)
                message = "We emailed a code to \(email)."
            case .confirm:
                try await client.confirmSignUp(email: email, code: code)
                if password.isEmpty {
                    switchTo(.signIn)
                    message = "Email confirmed. Sign in to continue."
                } else {
                    try await auth.signIn(email: email, password: password)
                }
            case .forgot:
                try await client.forgotPassword(email: email)
                switchTo(.reset)
                password = ""
                message = "If that email has an account, we sent it a reset code."
            case .reset:
                try await client.confirmForgotPassword(email: email, code: code, newPassword: password)
                try await auth.signIn(email: email, password: password)
            }
        } catch let cognitoError as CognitoError where cognitoError.isUserNotConfirmed {
            switchTo(.confirm)
            try? await client.resendCode(email: email)
            message = "Confirm your email first. We sent a new code to \(email)."
        } catch {
            self.error = error.localizedDescription
        }
    }

    private func resend() async {
        do {
            try await auth.authClient.resendCode(email: email.lowercased())
            message = "New code sent."
        } catch {
            self.error = error.localizedDescription
        }
    }
}
