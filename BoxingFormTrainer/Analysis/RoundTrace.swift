import Foundation

/// The frame-by-frame record of one round, written as JSON Lines next to the
/// debug video: one `header` line, one `frame` line per camera frame, and a
/// final `summary` line.
///
/// Holds everything needed to replay the round through `FormAnalyzer` with
/// different thresholds (see `RoundTrace.replay`).
enum RoundTrace {
    struct Header: Codable, Equatable, Sendable {
        var type = "header"
        var version = 1
        var drill: Drill
        var stance: Stance
        var thresholds: FormThresholds
        /// Camera frame size in pixels.
        var frameWidth: Int
        var frameHeight: Int
        var camera: String
        var recordedAt: Date
        var appVersion: String
        var device: String
    }

    struct Frame: Codable, Equatable, Sendable {
        var type = "frame"
        var index: Int
        /// Seconds since the round started; matches the video timeline.
        var t: Double
        /// What the detector saw. Nil when no person was found.
        var pose: PoseFrame?
        var result: FrameResult
        /// Milliseconds spent on pose detection for this frame.
        var detectMs: Double? = nil
        /// Milliseconds spent on analysis, overlay drawing, and encoding.
        var processMs: Double? = nil
    }

    struct Footer: Codable, Equatable, Sendable {
        var type = "summary"
        var summary: SessionSummary
    }

    /// The parts of a trace file.
    struct Contents: Sendable {
        var header: Header
        var frames: [Frame]
        var summary: SessionSummary?
    }

    static let encoder: JSONEncoder = {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.sortedKeys]
        return encoder
    }()

    static let decoder: JSONDecoder = {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return decoder
    }()

    private struct Kind: Decodable {
        var type: String
    }

    /// Parses a trace file.
    static func read(_ data: Data) throws -> Contents {
        var header: Header?
        var frames: [Frame] = []
        var summary: SessionSummary?
        for line in data.split(separator: UInt8(ascii: "\n")) where !line.isEmpty {
            let lineData = Data(line)
            switch try decoder.decode(Kind.self, from: lineData).type {
            case "header": header = try decoder.decode(Header.self, from: lineData)
            case "frame": frames.append(try decoder.decode(Frame.self, from: lineData))
            case "summary": summary = try decoder.decode(Footer.self, from: lineData).summary
            default: continue
            }
        }
        guard let header else {
            throw DecodingError.dataCorrupted(.init(codingPath: [], debugDescription: "Trace has no header line"))
        }
        return Contents(header: header, frames: frames, summary: summary)
    }

    /// Re-runs a recorded round through the analyzer, for tuning thresholds
    /// against real footage. Pass nil to reuse the recorded thresholds.
    static func replay(_ contents: Contents, thresholds: FormThresholds? = nil) -> (summary: SessionSummary, results: [FrameResult]) {
        let analyzer = FormAnalyzer(
            drill: contents.header.drill,
            stance: contents.header.stance,
            thresholds: thresholds ?? contents.header.thresholds
        )
        var results: [FrameResult] = []
        for frame in contents.frames {
            guard let pose = frame.pose else {
                results.append(FrameResult(status: .bodyNotVisible))
                continue
            }
            results.append(analyzer.process(pose))
        }
        let duration = (contents.frames.last?.t ?? 0) - (contents.frames.first?.t ?? 0)
        return (analyzer.summary(startedAt: contents.header.recordedAt, duration: duration), results)
    }
}

/// Appends trace lines to a file. Confined to the camera queue.
final class RoundTraceWriter: @unchecked Sendable {
    let url: URL
    private let handle: FileHandle?

    init(url: URL, header: RoundTrace.Header) {
        self.url = url
        FileManager.default.createFile(atPath: url.path, contents: nil)
        handle = try? FileHandle(forWritingTo: url)
        write(header)
    }

    func write(_ value: some Encodable) {
        guard let handle, var data = try? RoundTrace.encoder.encode(value) else { return }
        data.append(UInt8(ascii: "\n"))
        handle.write(data)
    }

    /// Closes the file and returns its URL.
    func finish() -> URL {
        try? handle?.close()
        return url
    }
}
