import Foundation

struct Profile: Codable, Sendable {
    var userId: String
    var email: String?
    var stance: Stance?
    var experience: ExperienceLevel?
}

struct Coaching: Codable, Hashable, Sendable {
    var text: String
    var model: String
    var createdAt: String
}

/// A saved session as returned by the API.
struct SessionRecord: Codable, Identifiable, Hashable, Sendable {
    var sessionId: String
    var drill: Drill
    var startedAt: Date
    var durationSeconds: Int
    var punchCount: Int
    var score: Int
    var faults: [FaultCount]
    var metrics: [String: Double]
    var coaching: Coaching?

    var id: String { sessionId }
}

struct SessionPage: Decodable, Sendable {
    var sessions: [SessionRecord]
    var nextToken: String?
}

struct CoachingResponse: Decodable, Sendable {
    var coaching: Coaching
}

struct ProfileUpdate: Encodable, Sendable {
    var stance: Stance?
    var experience: ExperienceLevel?
}

/// A presigned S3 POST.
struct UploadTarget: Decodable, Sendable {
    var url: URL
    var fields: [String: String]
    var contentType: String
}

/// Presigned POSTs for a round's debug video and its analysis trace.
struct VideoUploadTarget: Decodable, Sendable {
    var url: URL
    var fields: [String: String]
    var contentType: String
    var trace: UploadTarget?
}

struct VideoPlayback: Decodable, Sendable {
    var url: URL
    /// Download link for the frame-by-frame trace, when one was uploaded.
    var traceUrl: URL?
}
