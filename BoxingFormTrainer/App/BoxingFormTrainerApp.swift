import SwiftUI

@main
struct BoxingFormTrainerApp: App {
    var body: some Scene {
        WindowGroup {
            if let config = AppConfig.current {
                RootView(config: config)
            } else {
                MissingConfigView()
            }
        }
    }
}

private struct MissingConfigView: View {
    var body: some View {
        ContentUnavailableView(
            "Backend not configured",
            systemImage: "wrench.and.screwdriver",
            description: Text("Copy Config.example.xcconfig to Config.xcconfig and fill in the CDK stack outputs, then rebuild.")
        )
    }
}
