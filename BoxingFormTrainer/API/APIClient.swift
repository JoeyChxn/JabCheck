import Foundation
import Observation

/// An API error with a message safe to show the user.
struct APIError: LocalizedError, Sendable {
    let status: Int
    let message: String
    var errorDescription: String? { message }
}

/// Calls the Boxing Form Trainer API with the signed-in user's ID token.
@MainActor
@Observable
final class APIClient {
    private let baseURL: URL
    private let auth: AuthStore

    /// Bumped whenever sessions change, so lists know to reload.
    private(set) var sessionsVersion = 0

    init(baseURL: URL, auth: AuthStore) {
        self.baseURL = baseURL
        self.auth = auth
    }

    // MARK: - Profile

    func profile() async throws -> Profile {
        try await send("GET", "me")
    }

    func updateProfile(_ update: ProfileUpdate) async throws -> Profile {
        try await send("PATCH", "me", body: update)
    }

    /// Deletes the account and all of its data, then signs out.
    func deleteAccount() async throws {
        let _: EmptyResponse = try await send("DELETE", "me")
        auth.clear()
    }

    // MARK: - Sessions

    func saveSession(_ summary: SessionSummary) async throws -> SessionRecord {
        let record: SessionRecord = try await send("POST", "sessions", body: summary)
        sessionsVersion += 1
        return record
    }

    func sessions(drill: Drill? = nil, nextToken: String? = nil) async throws -> SessionPage {
        var query: [URLQueryItem] = []
        if let drill { query.append(URLQueryItem(name: "drill", value: drill.rawValue)) }
        if let nextToken { query.append(URLQueryItem(name: "nextToken", value: nextToken)) }
        return try await send("GET", "sessions", query: query)
    }

    func deleteSession(_ id: String) async throws {
        let _: EmptyResponse = try await send("DELETE", "sessions/\(id)")
        sessionsVersion += 1
    }

    func coaching(for sessionId: String) async throws -> Coaching {
        let response: CoachingResponse = try await send("POST", "sessions/\(sessionId)/coaching")
        sessionsVersion += 1
        return response.coaching
    }

    // MARK: - Debug videos

    /// Uploads a round's video and trace to S3 with presigned POSTs. Each
    /// local file is deleted once uploaded, so a retry only sends what is left.
    func uploadRecording(_ recording: RoundRecording, sessionId: String) async throws {
        let target: VideoUploadTarget = try await send("POST", "sessions/\(sessionId)/video")
        let exists = { (url: URL) in FileManager.default.fileExists(atPath: url.path) }
        if exists(recording.video) {
            try await postToS3(
                recording.video,
                target: UploadTarget(url: target.url, fields: target.fields, contentType: target.contentType)
            )
        }
        if let trace = recording.trace, exists(trace), let traceTarget = target.trace {
            try await postToS3(trace, target: traceTarget)
        }
    }

    private func postToS3(_ fileURL: URL, target: UploadTarget) async throws {
        let boundary = "Boundary-\(UUID().uuidString)"
        var body = Data()
        func append(_ text: String) { body.append(Data(text.utf8)) }
        // S3 requires the file to be the last field.
        for (name, value) in target.fields {
            append("--\(boundary)\r\nContent-Disposition: form-data; name=\"\(name)\"\r\n\r\n\(value)\r\n")
        }
        append("--\(boundary)\r\nContent-Disposition: form-data; name=\"file\"; filename=\"\(fileURL.lastPathComponent)\"\r\n")
        append("Content-Type: \(target.contentType)\r\n\r\n")
        body.append(try Data(contentsOf: fileURL))
        append("\r\n--\(boundary)--\r\n")

        var request = URLRequest(url: target.url)
        request.httpMethod = "POST"
        request.setValue("multipart/form-data; boundary=\(boundary)", forHTTPHeaderField: "Content-Type")
        request.timeoutInterval = 300
        let (_, response) = try await URLSession.shared.upload(for: request, from: body)
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        guard (200..<300).contains(status) else {
            throw APIError(status: status, message: "Upload of \(fileURL.pathExtension) failed (\(status)).")
        }
        try? FileManager.default.removeItem(at: fileURL)
    }

    /// Playback (and trace download) URLs for a session's recording, or nil
    /// if none was uploaded.
    func videoPlayback(sessionId: String) async throws -> VideoPlayback? {
        do {
            return try await send("GET", "sessions/\(sessionId)/video")
        } catch let error as APIError where error.status == 404 {
            return nil
        }
    }

    // MARK: - Transport

    private struct EmptyResponse: Decodable {}

    private func send<Response: Decodable>(
        _ method: String,
        _ path: String,
        query: [URLQueryItem] = [],
        body: (any Encodable)? = nil
    ) async throws -> Response {
        var url = baseURL.appending(path: path)
        if !query.isEmpty { url.append(queryItems: query) }
        var request = URLRequest(url: url)
        request.httpMethod = method
        request.setValue(try await auth.validIdToken(), forHTTPHeaderField: "Authorization")
        if let body {
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
            request.httpBody = try Self.encoder.encode(body)
        }
        request.timeoutInterval = 35

        let (data, response) = try await URLSession.shared.data(for: request)
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        guard (200..<300).contains(status) else {
            let message = (try? JSONDecoder().decode([String: String].self, from: data))?["message"]
            throw APIError(status: status, message: message ?? "Request failed (\(status)). Try again.")
        }
        return try Self.decoder.decode(Response.self, from: data)
    }

    private static let encoder: JSONEncoder = {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        return encoder
    }()

    private static let decoder: JSONDecoder = {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .custom { decoder in
            let text = try decoder.singleValueContainer().decode(String.self)
            if let date = try? Date.ISO8601FormatStyle(includingFractionalSeconds: true).parse(text) {
                return date
            }
            if let date = try? Date(text, strategy: .iso8601) { return date }
            throw DecodingError.dataCorrupted(.init(codingPath: decoder.codingPath, debugDescription: "Bad date \(text)"))
        }
        return decoder
    }()
}
