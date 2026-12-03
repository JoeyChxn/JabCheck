import AVFoundation
import Foundation
import Observation
import UIKit

/// Runs one round: countdown, live analysis, then a summary.
@MainActor
@Observable
final class TrainingViewModel {
    enum Phase: Equatable {
        case starting
        case countdown(Int)
        case running
        case finishing
        case finished(SessionSummary, recording: RoundRecording?)
    }

    let drill: Drill
    let stance: Stance
    let camera = CameraController()

    private(set) var phase = Phase.starting
    private(set) var pose: PoseFrame?
    private(set) var frameSize = CGSize.zero
    private(set) var cue: FaultCode?
    private(set) var bodyVisible = true
    private(set) var secondsLeft: Int
    private(set) var punches = 0
    private(set) var cameraError: String?
    private(set) var cameraPosition = AVCaptureDevice.Position.front

    private var lastSeenBody = Date()
    private var cueClearTask: Task<Void, Never>?
    private var roundTask: Task<Void, Never>?
    private let speaker = CueSpeaker()

    /// Whether to record the round for the debug video upload.
    let recordsVideo: Bool

    init(drill: Drill, stance: Stance, recordsVideo: Bool) {
        self.drill = drill
        self.stance = stance
        self.recordsVideo = recordsVideo
        secondsLeft = drill.roundSeconds
        camera.onPose = { [weak self] pose, size, result in
            self?.handle(pose, size: size, result: result)
        }
    }

    var voiceEnabled = true {
        didSet { speaker.isEnabled = voiceEnabled }
    }

    func start() async {
        UIApplication.shared.isIdleTimerDisabled = true
        do {
            try await camera.start(position: cameraPosition)
        } catch {
            cameraError = error.localizedDescription
            return
        }
        roundTask = Task { await runRound() }
    }

    func flipCamera() async {
        cameraPosition = cameraPosition == .front ? .back : .front
        try? await camera.start(position: cameraPosition)
    }

    /// Ends the round now and shows the results.
    func finish() {
        roundTask?.cancel()
        guard phase == .running else {
            stop()
            return
        }
        phase = .finishing
        speaker.say("Time")
        Task {
            if let output = await camera.endRound() {
                phase = .finished(output.summary, recording: output.recording)
            }
            stop()
        }
    }

    /// Stops the camera. A round still in progress (abandoned) is discarded
    /// along with any recording.
    func stop() {
        roundTask?.cancel()
        if phase != .finishing { camera.cancelRound() }
        camera.stop()
        UIApplication.shared.isIdleTimerDisabled = false
    }

    private func runRound() async {
        // Arm the round now so the recorder warms up during the countdown.
        camera.armRound(RoundProcessor(
            drill: drill,
            stance: stance,
            recording: recordsVideo ? recordingInfo() : nil
        ))
        speaker.say("Get in position")
        for second in stride(from: 5, through: 1, by: -1) {
            phase = .countdown(second)
            if second <= 3 { speaker.say("\(second)") }
            try? await Task.sleep(for: .seconds(1))
            if Task.isCancelled { return }
        }
        camera.startRound()
        phase = .running
        speaker.say("Go")

        while secondsLeft > 0 {
            try? await Task.sleep(for: .seconds(1))
            if Task.isCancelled { return }
            secondsLeft -= 1
            if secondsLeft == 10 { speaker.say("Ten seconds", interrupt: false) }
        }
        finish()
    }

    private func recordingInfo() -> RecordingInfo {
        var system = utsname()
        uname(&system)
        let model = withUnsafeBytes(of: &system.machine) { bytes in
            String(decoding: bytes.prefix { $0 != 0 }, as: UTF8.self)
        }
        let info = Bundle.main.infoDictionary ?? [:]
        let version = "\(info["CFBundleShortVersionString"] ?? "?") (\(info["CFBundleVersion"] ?? "?"))"
        return RecordingInfo(
            camera: cameraPosition == .front ? "front" : "back",
            appVersion: version,
            device: "\(model) iOS \(UIDevice.current.systemVersion)"
        )
    }

    private func handle(_ pose: PoseFrame?, size: CGSize, result: FrameResult?) {
        self.pose = pose
        frameSize = size
        guard phase == .running, let result else { return }
        if let count = result.diagnostics?.punchCount { punches = count }
        updateVisibility(visible: result.status == .tracking)
        if let fault = result.cue { show(fault) }
    }

    private func updateVisibility(visible: Bool) {
        if visible {
            lastSeenBody = Date()
            bodyVisible = true
        } else if Date().timeIntervalSince(lastSeenBody) > 1.5, bodyVisible {
            bodyVisible = false
            speaker.say("Step back so I can see all of you")
        }
    }

    private func show(_ fault: FaultCode) {
        cue = fault
        speaker.say(fault.cue)
        cueClearTask?.cancel()
        cueClearTask = Task {
            try? await Task.sleep(for: .seconds(2.5))
            if !Task.isCancelled { cue = nil }
        }
    }
}
