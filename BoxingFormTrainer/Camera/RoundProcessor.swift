@preconcurrency import AVFoundation
import Foundation

/// Files produced by a recorded round.
struct RoundRecording: Equatable, Sendable {
    var video: URL
    /// Frame-by-frame JSON Lines trace (see `RoundTrace`).
    var trace: URL?
}

/// What a finished round produced.
struct RoundOutput: Sendable {
    var summary: SessionSummary
    var recording: RoundRecording?
}

/// Describes the recording, captured on the main actor before the round.
struct RecordingInfo: Sendable {
    var camera: String
    var appVersion: String
    var device: String
}

/// Runs one round on the camera queue: analysis, and when recording, the
/// debug overlay, the video file, and the trace file, all from the same
/// frame so they line up exactly. Confined to the camera queue.
///
/// It is created *armed* at the start of the countdown: frames are then used
/// only to warm up the encoder, trace file, and overlay fonts, so nothing
/// slow happens on the first frame of the round. `start()` begins the round.
final class RoundProcessor: @unchecked Sendable {
    let drill: Drill
    let stance: Stance
    let thresholds: FormThresholds
    private(set) var startedAt = Date()

    private let analyzer: FormAnalyzer
    private let recordingInfo: RecordingInfo?
    private let overlay: DebugOverlayRenderer?
    private let traceURL: URL?
    private var recorder: VideoRecorder?
    private var trace: RoundTraceWriter?
    private var running = false
    private var firstTimestamp: Double?
    private var lastTimestamp: Double = 0
    private var index = 0

    init(drill: Drill, stance: Stance, thresholds: FormThresholds = .standard, recording: RecordingInfo?) {
        self.drill = drill
        self.stance = stance
        self.thresholds = thresholds
        self.recordingInfo = recording
        analyzer = FormAnalyzer(drill: drill, stance: stance, thresholds: thresholds)
        if recording != nil {
            let base = FileManager.default.temporaryDirectory.appending(path: "round-\(UUID().uuidString)")
            recorder = VideoRecorder(url: base.appendingPathExtension("mp4"))
            traceURL = base.appendingPathExtension("trace.jsonl")
            overlay = DebugOverlayRenderer(drill: drill, thresholds: thresholds)
        } else {
            traceURL = nil
            overlay = nil
        }
    }

    /// Begins the round: frames from now on are analyzed and recorded.
    func start() {
        running = true
        startedAt = Date()
    }

    /// Handles one frame. While armed, it only prepares the recording and
    /// returns nil. While running, it analyzes the frame and, when recording,
    /// draws the overlay onto it and writes it to the video and trace.
    ///
    /// - Parameter detectMs: How long pose detection took for this frame.
    func process(
        pose: PoseFrame?,
        sampleBuffer: CMSampleBuffer,
        pixelBuffer: CVPixelBuffer,
        timestamp: Double,
        detectMs: Double
    ) -> FrameResult? {
        guard running else {
            warmUp(sampleBuffer: sampleBuffer, pixelBuffer: pixelBuffer)
            return nil
        }
        let began = DispatchTime.now()
        let first = firstTimestamp ?? timestamp
        firstTimestamp = first
        lastTimestamp = timestamp
        let t = timestamp - first
        defer { index += 1 }

        let result = pose.map { analyzer.process($0) } ?? FrameResult(status: .bodyNotVisible)

        if let recorder, let overlay {
            warmUp(sampleBuffer: sampleBuffer, pixelBuffer: pixelBuffer)
            overlay.draw(on: pixelBuffer, index: index, t: t, pose: pose, result: result)
            recorder.append(sampleBuffer)
            let processMs = Double(DispatchTime.now().uptimeNanoseconds - began.uptimeNanoseconds) / 1_000_000
            trace?.write(RoundTrace.Frame(
                index: index, t: t, pose: pose, result: result,
                detectMs: (detectMs * 10).rounded() / 10,
                processMs: (processMs * 10).rounded() / 10
            ))
        }
        return result
    }

    /// Creates the trace file, starts the video encoder, and loads the
    /// overlay fonts, once.
    private func warmUp(sampleBuffer: CMSampleBuffer, pixelBuffer: CVPixelBuffer) {
        guard let recorder, let recordingInfo, let traceURL, trace == nil else { return }
        recorder.prepare(for: sampleBuffer)
        overlay?.warmUp()
        trace = RoundTraceWriter(
            url: traceURL,
            header: RoundTrace.Header(
                drill: drill,
                stance: stance,
                thresholds: thresholds,
                frameWidth: CVPixelBufferGetWidth(pixelBuffer),
                frameHeight: CVPixelBufferGetHeight(pixelBuffer),
                camera: recordingInfo.camera,
                recordedAt: startedAt,
                appVersion: recordingInfo.appVersion,
                device: recordingInfo.device
            )
        )
    }

    /// Ends the round: computes the summary and closes the files.
    func finish(_ completion: @escaping @Sendable (RoundOutput) -> Void) {
        let duration = firstTimestamp.map { lastTimestamp - $0 } ?? Date().timeIntervalSince(startedAt)
        let summary = analyzer.summary(startedAt: startedAt, duration: duration)
        trace?.write(RoundTrace.Footer(summary: summary))
        let traceURL = trace?.finish()
        trace = nil

        guard let recorder else {
            completion(RoundOutput(summary: summary, recording: nil))
            return
        }
        self.recorder = nil
        recorder.finish { videoURL in
            completion(RoundOutput(
                summary: summary,
                recording: videoURL.map { RoundRecording(video: $0, trace: traceURL) }
            ))
        }
    }

    /// Abandons the round and deletes any files.
    func discard() {
        let traceURL = trace?.finish()
        trace = nil
        recorder?.finish { url in
            if let url { try? FileManager.default.removeItem(at: url) }
            if let traceURL { try? FileManager.default.removeItem(at: traceURL) }
        }
        recorder = nil
    }
}
