import SwiftUI

/// Shows sign-in until the user is authenticated, then the main tabs.
struct RootView: View {
    @State private var auth: AuthStore
    @State private var api: APIClient

    init(config: AppConfig) {
        let auth = AuthStore(client: CognitoAuthClient(config: config))
        _auth = State(initialValue: auth)
        _api = State(initialValue: APIClient(baseURL: config.apiBaseURL, auth: auth))
    }

    var body: some View {
        Group {
            switch auth.state {
            case .loading:
                ProgressView()
            case .signedOut:
                AuthFlowView()
            case .signedIn:
                MainTabView()
            }
        }
        .environment(auth)
        .environment(api)
        .task { await auth.restore() }
    }
}

private struct MainTabView: View {
    var body: some View {
        TabView {
            Tab("Train", systemImage: "figure.boxing") { PathView() }
            Tab("History", systemImage: "chart.line.uptrend.xyaxis") { HistoryView() }
            Tab("Profile", systemImage: "person.crop.circle") { ProfileView() }
        }
    }
}
