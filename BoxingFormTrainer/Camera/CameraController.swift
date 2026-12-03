@preconcurrency import AVFoundation
import Foundation

/// Owns the capture session and runs pose detection on every frame.
///
/// All capture work happens on `queue`; results are delivered on the main
/// actor through `onPose`.
final class CameraController: NSObject, @unchecked Sendable {
    enum CameraError: LocalizedError {
        case accessDenied
        case unavailable

        var errorDescription: String? {
            switch self {
            case .accessDenied: "Camera access is off. Turn it on in Settings to analyze your form."
            case .unavailable: "No camera is available on this device."
            }
        }
    }

    let session = AVCaptureSession()
    /// Called on the main actor with each detected pose (nil when nobody is
    /// found), the frame's size in pixels, and the analysis result while a
    /// round is running.
    var onPose: (@MainActor (PoseFrame?, CGSize, FrameResult?) -> Void)?

    private let queue = DispatchQueue(label: "camera.capture", qos: .userInitiated)
    private let output = AVCaptureVideoDataOutput()
    private let detector = PoseDetector()
    private var configured = false
    /// The round in progress. Only touched on `queue`.
    private var round: RoundProcessor?

    static func requestAccess() async -> Bool {
        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .authorized: true
        case .notDetermined: await AVCaptureDevice.requestAccess(for: .video)
        default: false
        }
    }

    /// Configures (once) and starts the session.
    func start(position: AVCaptureDevice.Position) async throws {
        guard await Self.requestAccess() else { throw CameraError.accessDenied }
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            queue.async {
                do {
                    try self.configure(position: position)
                    if !self.session.isRunning { self.session.startRunning() }
                    continuation.resume()
                } catch {
                    continuation.resume(throwing: error)
                }
            }
        }
    }

    /// Hands the camera a round to warm up during the countdown.
    func armRound(_ round: RoundProcessor) {
        queue.async { self.round = round }
    }

    /// Starts analyzing (and, if configured, recording) frames.
    func startRound() {
        queue.async { self.round?.start() }
    }

    /// Ends the round and returns its summary and any recorded files.
    func endRound() async -> RoundOutput? {
        await withCheckedContinuation { continuation in
            queue.async {
                guard let round = self.round else {
                    continuation.resume(returning: nil)
                    return
                }
                self.round = nil
                round.finish { continuation.resume(returning: $0) }
            }
        }
    }

    /// Abandons the round in progress, deleting any recorded files.
    func cancelRound() {
        queue.async {
            self.round?.discard()
            self.round = nil
        }
    }

    func stop() {
        queue.async {
            if self.session.isRunning { self.session.stopRunning() }
        }
    }

    private func configure(position: AVCaptureDevice.Position) throws {
        session.beginConfiguration()
        defer { session.commitConfiguration() }

        session.inputs.forEach { session.removeInput($0) }
        guard
            let device = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: position),
            let input = try? AVCaptureDeviceInput(device: device),
            session.canAddInput(input)
        else { throw CameraError.unavailable }
        session.sessionPreset = .hd1280x720
        session.addInput(input)

        if !configured {
            output.alwaysDiscardsLateVideoFrames = true
            output.videoSettings = [kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA]
            output.setSampleBufferDelegate(self, queue: queue)
            guard session.canAddOutput(output) else { throw CameraError.unavailable }
            session.addOutput(output)
            configured = true
        }

        // Portrait frames, mirrored for the front camera so the pose lines
        // up with the (mirrored) preview.
        if let connection = output.connection(with: .video) {
            if connection.isVideoRotationAngleSupported(90) { connection.videoRotationAngle = 90 }
            if connection.isVideoMirroringSupported {
                connection.automaticallyAdjustsVideoMirroring = false
                connection.isVideoMirrored = position == .front
            }
        }
    }
}

extension CameraController: AVCaptureVideoDataOutputSampleBufferDelegate {
    func captureOutput(
        _ output: AVCaptureOutput,
        didOutput sampleBuffer: CMSampleBuffer,
        from connection: AVCaptureConnection
    ) {
        guard let pixelBuffer = CMSampleBufferGetImageBuffer(sampleBuffer) else { return }
        let time = CMSampleBufferGetPresentationTimeStamp(sampleBuffer).seconds
        let size = CGSize(width: CVPixelBufferGetWidth(pixelBuffer), height: CVPixelBufferGetHeight(pixelBuffer))
        let detectStart = DispatchTime.now()
        let pose = detector.detect(in: pixelBuffer, timestamp: time)
        let detectMs = Double(DispatchTime.now().uptimeNanoseconds - detectStart.uptimeNanoseconds) / 1_000_000
        // Analyze (and record) here, before handing off, so the overlay drawn
        // into the video matches this exact frame.
        let result = round?.process(
            pose: pose, sampleBuffer: sampleBuffer, pixelBuffer: pixelBuffer,
            timestamp: time, detectMs: detectMs
        )
        Task { @MainActor [weak self] in
            self?.onPose?(pose, size, result)
        }
    }
}
