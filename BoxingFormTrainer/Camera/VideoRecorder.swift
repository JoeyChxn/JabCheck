@preconcurrency import AVFoundation
import Foundation

/// Writes camera frames to an H.264 MP4 file (video only, no audio).
///
/// Only touched on the camera queue, which serializes all access.
final class VideoRecorder: @unchecked Sendable {
    let url: URL
    private var writer: AVAssetWriter?
    private var input: AVAssetWriterInput?
    private var started = false
    private var failed = false

    /// About 19 MB for a 60-second 720p round.
    private static let bitRate = 2_500_000

    init(url: URL) {
        self.url = url
    }

    /// Creates the writer and starts the encoder ahead of the first recorded
    /// frame. Encoder start-up is slow, so this runs during the countdown.
    func prepare(for sampleBuffer: CMSampleBuffer) {
        guard !failed, writer == nil else { return }
        setUp(for: sampleBuffer)
        if let writer, !writer.startWriting() { failed = true }
    }

    func append(_ sampleBuffer: CMSampleBuffer) {
        guard !failed else { return }
        if writer == nil { prepare(for: sampleBuffer) }
        guard let writer, let input, !failed else { return }
        if !started {
            writer.startSession(atSourceTime: CMSampleBufferGetPresentationTimeStamp(sampleBuffer))
            started = true
        }
        if input.isReadyForMoreMediaData {
            input.append(sampleBuffer)
        }
    }

    /// Finishes the file. Calls back with its URL, or nil if nothing was written.
    func finish(_ completion: @escaping @Sendable (URL?) -> Void) {
        guard let writer, started, !failed else {
            if writer?.status == .writing { writer?.cancelWriting() }
            try? FileManager.default.removeItem(at: url)
            completion(nil)
            return
        }
        input?.markAsFinished()
        let url = url
        writer.finishWriting { [self] in
            completion(self.writer?.status == .completed ? url : nil)
        }
    }

    private func setUp(for sampleBuffer: CMSampleBuffer) {
        guard let format = CMSampleBufferGetFormatDescription(sampleBuffer) else { return }
        let dimensions = CMVideoFormatDescriptionGetDimensions(format)
        do {
            try? FileManager.default.removeItem(at: url)
            let writer = try AVAssetWriter(outputURL: url, fileType: .mp4)
            let input = AVAssetWriterInput(mediaType: .video, outputSettings: [
                AVVideoCodecKey: AVVideoCodecType.h264,
                AVVideoWidthKey: Int(dimensions.width),
                AVVideoHeightKey: Int(dimensions.height),
                AVVideoCompressionPropertiesKey: [AVVideoAverageBitRateKey: Self.bitRate],
            ])
            input.expectsMediaDataInRealTime = true
            guard writer.canAdd(input) else {
                failed = true
                return
            }
            writer.add(input)
            self.writer = writer
            self.input = input
        } catch {
            failed = true
        }
    }
}
