import Foundation

/// Settings for the temporary debug video upload. Delete this file, the
/// Profile toggle, and the video calls in APIClient to remove the feature.
enum DebugSettings {
    static let saveVideosKey = "saveDebugVideos"

    /// On in debug builds, off in release builds.
    static let saveVideosDefault: Bool = {
        #if DEBUG
        true
        #else
        false
        #endif
    }()
}
