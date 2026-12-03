import Foundation

/// Backend settings, read from Info.plist (filled in from Config.xcconfig).
struct AppConfig: Sendable {
    let cognitoRegion: String
    let cognitoClientId: String
    let apiBaseURL: URL

    /// Nil when Config.xcconfig still has placeholder values.
    static let current: AppConfig? = {
        let info = Bundle.main.infoDictionary ?? [:]
        guard
            let region = info["CognitoRegion"] as? String, !region.isEmpty,
            let clientId = info["CognitoClientId"] as? String,
            !clientId.isEmpty, clientId != "REPLACE_ME",
            let api = info["ApiBaseUrl"] as? String, !api.contains("REPLACE_ME"),
            let url = URL(string: api.hasSuffix("/") ? api : api + "/")
        else { return nil }
        return AppConfig(cognitoRegion: region, cognitoClientId: clientId, apiBaseURL: url)
    }()
}
