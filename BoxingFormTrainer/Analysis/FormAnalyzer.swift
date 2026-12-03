import Foundation

/// Tunable limits for the analyzer. Distances are in torso lengths
/// (shoulder to hip), so they work at any distance from the camera.
struct FormThresholds: Codable, Equatable, Sendable {
    /// Forward reach at which a hand counts as leaving guard.
    var punchStartReach = 0.55
    /// Minimum peak reach for the movement to count as a punch (not a feint).
    var punchMinPeakReach = 0.7
    /// Reach below which the hand is back in guard.
    var punchEndReach = 0.3
    /// Drop from the peak reach that marks the start of the return.
    var returnDrop = 0.15
    /// Punches held out longer than this are closed out (or dropped if still extending).
    var punchTimeout: TimeInterval = 1.5

    /// Peak elbow angle below which a punch is short.
    var fullExtensionAngle = 150.0

    // Guard height is the estimated fist's height above the shoulder line, in
    // torso lengths: 0 = shoulder level, positive = higher. A held guard
    // measured +0.0 to +0.15 on real footage (a tucked chin sits close to
    // shoulder level from side-on).

    /// Guard height below which the non-punching hand has dropped.
    var guardDropHeight = -0.25
    /// Guard height below which the punching hand came back low.
    var lowReturnHeight = -0.45
    /// Seconds from full extension back to guard above which retraction is slow.
    var slowRetraction: TimeInterval = 0.45
    /// How far the head may travel past the front knee while punching.
    var maxLean = 0.25

    /// Average guard height below which hands are low between punches.
    var handsLowHeight = -0.15
    var stanceNarrow = 0.45
    var stanceWide = 1.4
    var lockedKneeAngle = 170.0

    /// Posture is not judged for this long after the round starts, while
    /// the boxer settles into stance.
    var postureGracePeriod: TimeInterval = 2.0
    /// How long a posture fault must last before it counts.
    var postureFaultDuration: TimeInterval = 0.8
    /// How long a posture fault must clear before it can count again.
    var postureFaultReset: TimeInterval = 0.5

    /// Minimum seconds between any two spoken cues, and between repeats of one cue.
    var cueGap: TimeInterval = 2.5
    var cueRepeatGap: TimeInterval = 5

    /// Smoothing factor for joint positions (1 = no smoothing).
    var smoothing = 0.5

    /// Vision's wrist point is at the joint, not the fist. The fist is
    /// estimated this fraction of the forearm beyond the wrist.
    var fistExtension = 0.35
    /// Shoulders below this confidence are not trusted when the other
    /// shoulder is better (the near shoulder is often misplaced when the arms
    /// cover the torso).
    var trustedShoulderConfidence = 0.7

    static let standard = FormThresholds()

    init() {}

    /// Decodes thresholds saved by any app version: fields missing from older
    /// traces keep their current defaults.
    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        if let value = try container.decodeIfPresent(type(of: punchStartReach), forKey: .punchStartReach) { punchStartReach = value }
        if let value = try container.decodeIfPresent(type(of: punchMinPeakReach), forKey: .punchMinPeakReach) { punchMinPeakReach = value }
        if let value = try container.decodeIfPresent(type(of: punchEndReach), forKey: .punchEndReach) { punchEndReach = value }
        if let value = try container.decodeIfPresent(type(of: returnDrop), forKey: .returnDrop) { returnDrop = value }
        if let value = try container.decodeIfPresent(type(of: punchTimeout), forKey: .punchTimeout) { punchTimeout = value }
        if let value = try container.decodeIfPresent(type(of: fullExtensionAngle), forKey: .fullExtensionAngle) { fullExtensionAngle = value }
        if let value = try container.decodeIfPresent(type(of: guardDropHeight), forKey: .guardDropHeight) { guardDropHeight = value }
        if let value = try container.decodeIfPresent(type(of: lowReturnHeight), forKey: .lowReturnHeight) { lowReturnHeight = value }
        if let value = try container.decodeIfPresent(type(of: slowRetraction), forKey: .slowRetraction) { slowRetraction = value }
        if let value = try container.decodeIfPresent(type(of: maxLean), forKey: .maxLean) { maxLean = value }
        if let value = try container.decodeIfPresent(type(of: handsLowHeight), forKey: .handsLowHeight) { handsLowHeight = value }
        if let value = try container.decodeIfPresent(type(of: stanceNarrow), forKey: .stanceNarrow) { stanceNarrow = value }
        if let value = try container.decodeIfPresent(type(of: stanceWide), forKey: .stanceWide) { stanceWide = value }
        if let value = try container.decodeIfPresent(type(of: lockedKneeAngle), forKey: .lockedKneeAngle) { lockedKneeAngle = value }
        if let value = try container.decodeIfPresent(type(of: postureGracePeriod), forKey: .postureGracePeriod) { postureGracePeriod = value }
        if let value = try container.decodeIfPresent(type(of: postureFaultDuration), forKey: .postureFaultDuration) { postureFaultDuration = value }
        if let value = try container.decodeIfPresent(type(of: postureFaultReset), forKey: .postureFaultReset) { postureFaultReset = value }
        if let value = try container.decodeIfPresent(type(of: cueGap), forKey: .cueGap) { cueGap = value }
        if let value = try container.decodeIfPresent(type(of: cueRepeatGap), forKey: .cueRepeatGap) { cueRepeatGap = value }
        if let value = try container.decodeIfPresent(type(of: smoothing), forKey: .smoothing) { smoothing = value }
        if let value = try container.decodeIfPresent(type(of: fistExtension), forKey: .fistExtension) { fistExtension = value }
        if let value = try container.decodeIfPresent(type(of: trustedShoulderConfidence), forKey: .trustedShoulderConfidence) { trustedShoulderConfidence = value }
    }
}

/// Whether the analyzer can see enough of the body.
enum TrackingStatus: String, Codable, Equatable, Sendable {
    case tracking
    case bodyNotVisible
}

/// What the analyzer concluded from one frame.
struct FrameResult: Codable, Equatable, Sendable {
    var status: TrackingStatus
    /// A correction to show and speak now, if any.
    var cue: FaultCode?
    /// Everything the analyzer measured this frame. Nil when the body is not visible.
    var diagnostics: FrameDiagnostics?
}

/// One hand's measurements in a frame.
struct HandDiagnostics: Codable, Equatable, Sendable {
    /// Forward distance of the wrist from the shoulder, in torso lengths.
    var reach: Double
    /// Estimated fist height above the shoulder line, in torso lengths.
    var guardHeight: Double
    var elbowAngle: Double?
    /// Estimated fist position (wrist extended along the forearm).
    var fist: Point2?
    /// Punch tracker phase: idle, out, or back.
    var phase: String
}

/// Everything the analyzer measured and decided in one frame, for the debug
/// video overlay and the trace file.
struct FrameDiagnostics: Codable, Equatable, Sendable {
    /// Smoothed joint positions the analyzer actually used.
    var joints: [Joint: Point2]
    var torso: Double
    /// Height (y) of the shoulder line guard heights are measured from.
    /// Optional so traces recorded before it existed still load.
    var shoulderLine: Double?
    /// 1 when the boxer faces +x (right of frame), -1 when facing left.
    var facing: Int
    /// Which Vision side is the lead (front-foot) side: "left" or "right".
    var leadSide: String
    var lead: HandDiagnostics?
    var rear: HandDiagnostics?
    var stanceWidth: Double?
    var kneeAngle: Double?
    /// Head distance past the front knee, in torso lengths.
    var lean: Double?
    /// Whether posture was judged this frame (it is skipped mid-punch).
    var postureJudged: Bool
    /// Posture conditions true this frame (they count once they last long enough).
    var postureConditions: [FaultCode]
    /// Faults counted on this frame.
    var newFaults: [FaultCode]
    var punchCount: Int
    var cleanPunchCount: Int
}

/// How often one fault occurred in a session.
struct FaultCount: Codable, Hashable, Sendable {
    var code: FaultCode
    var count: Int
}

/// The result of a finished round, in the shape the API stores.
struct SessionSummary: Codable, Equatable, Sendable {
    var drill: Drill
    var startedAt: Date
    var durationSeconds: Int
    var punchCount: Int
    var score: Int
    var faults: [FaultCount]
    var metrics: [String: Double]
}

/// Turns a stream of pose frames into live cues and a scored session summary.
///
/// Expects the camera to see the boxer side-on. The lead hand is the one on
/// the same side as the front foot, worked out from the frames, so the
/// analyzer does not depend on Vision's left/right labels matching the
/// boxer's real sides (they flip with a mirrored front camera).
final class FormAnalyzer {
    let drill: Drill
    let thresholds: FormThresholds

    private var smoothed: [Joint: Point2] = [:]
    /// This frame's Vision confidences. Joints without one count as certain.
    private var confidence: [Joint: Double] = [:]
    private var facing: Double = 1
    /// Positive when the left foot is in front. Clamped running vote.
    private var leadVote: Int
    private var punchTrackers: [Side: PunchTracker] = [.left: PunchTracker(), .right: PunchTracker()]
    private var postureTrackers: [FaultCode: EpisodeTracker] = [:]

    private var faultCounts: [FaultCode: Int] = [:]
    private var punchCount = 0
    private var cleanPunchCount = 0
    private var postureFrames = 0
    private var postureFaultFrames = 0
    private var activePostureConditions: [FaultCode] = []
    private var firstFrameTime: TimeInterval?
    private var lastCueTime: TimeInterval = -.infinity
    private var lastCueTimeByFault: [FaultCode: TimeInterval] = [:]

    private var guardHeights = RunningMean()
    private var stanceWidths = RunningMean()
    private var kneeAngles = RunningMean()
    private var extensionAngles = RunningMean()
    private var retractionTimes = RunningMean()

    init(drill: Drill, stance: Stance = .orthodox, thresholds: FormThresholds = .standard) {
        self.drill = drill
        self.thresholds = thresholds
        // Orthodox boxers lead with the left; start the vote there.
        leadVote = stance == .orthodox ? 5 : -5
        for code in [FaultCode.handsLow, .stanceTooNarrow, .stanceTooWide, .lockedKnees] {
            postureTrackers[code] = EpisodeTracker(
                minDuration: thresholds.postureFaultDuration,
                resetDuration: thresholds.postureFaultReset
            )
        }
    }

    /// Punches counted so far this round.
    var punchesThrown: Int { punchCount }

    // MARK: - Frame processing

    func process(_ frame: PoseFrame) -> FrameResult {
        smooth(frame)
        let t = frame.timestamp
        let roundStart = firstFrameTime ?? t
        firstFrameTime = roundStart

        confidence = frame.confidence
        guard let shoulder = referenceShoulder(),
              let hip = mean(.leftHip, .rightHip),
              shoulder.distance(to: hip) > 0.03
        else {
            punchTrackers = [.left: PunchTracker(), .right: PunchTracker()]
            return FrameResult(status: .bodyNotVisible)
        }
        let torso = shoulder.distance(to: hip)

        if let nose = smoothed[.nose], abs(nose.x - hip.x) > 0.1 * torso {
            facing = nose.x > hip.x ? 1 : -1
        }
        updateLeadSide()
        let lead: Side = leadVote >= 0 ? .left : .right

        let body = Body(
            joints: smoothed,
            shoulder: shoulder,
            hip: hip,
            torso: torso,
            facing: facing,
            trustedShoulders: Set([Joint.leftShoulder, .rightShoulder].filter { isTrusted($0) }),
            fistExtension: thresholds.fistExtension
        )
        let lean = body.lean(lead: lead)
        var newFaults: [FaultCode] = []

        // Punches
        let samples: [Side: HandSample] = [
            .left: body.hand(.left), .right: body.hand(.right),
        ].compactMapValues { $0 }
        for side in [Side.left, .right] {
            guard let sample = samples[side] else { continue }
            let otherGuard = samples[side.opposite]?.guardHeight
            if let punch = punchTrackers[side]!.update(
                sample, otherGuard: otherGuard, lean: lean, time: t, thresholds: thresholds
            ) {
                let counts = drill.countsPunches && (drill == .oneTwo || side == lead)
                if counts { newFaults += score(punch) }
            }
        }

        // Posture, only judged between punches.
        let punching = punchTrackers.values.contains { $0.isActive }
        activePostureConditions = []
        let settled = t - roundStart >= thresholds.postureGracePeriod
        if !punching && settled {
            newFaults += checkPosture(body: body, samples: samples, lead: lead, time: t)
        }

        for code in newFaults { faultCounts[code, default: 0] += 1 }

        func handDiagnostics(_ side: Side) -> HandDiagnostics? {
            samples[side].map {
                HandDiagnostics(
                    reach: $0.reach,
                    guardHeight: $0.guardHeight,
                    elbowAngle: $0.elbowAngle,
                    fist: $0.fist,
                    phase: "\(punchTrackers[side]!.phase)"
                )
            }
        }
        let diagnostics = FrameDiagnostics(
            joints: smoothed,
            torso: torso,
            shoulderLine: shoulder.y,
            facing: Int(facing),
            leadSide: lead == .left ? "left" : "right",
            lead: handDiagnostics(lead),
            rear: handDiagnostics(lead.opposite),
            stanceWidth: body.stanceWidth(),
            kneeAngle: body.kneeAngle(),
            lean: lean,
            postureJudged: !punching && settled,
            postureConditions: activePostureConditions,
            newFaults: newFaults,
            punchCount: punchCount,
            cleanPunchCount: cleanPunchCount
        )
        return FrameResult(status: .tracking, cue: pickCue(from: newFaults, time: t), diagnostics: diagnostics)
    }

    // MARK: - Summary

    func summary(startedAt: Date, duration: TimeInterval) -> SessionSummary {
        let postureScore = postureFrames > 0
            ? 1 - Double(postureFaultFrames) / Double(postureFrames)
            : 0
        let total: Double
        if drill.countsPunches && punchCount > 0 {
            let punchScore = Double(cleanPunchCount) / Double(punchCount)
            total = 0.6 * punchScore + 0.4 * postureScore
        } else {
            total = postureScore
        }

        var metrics: [String: Double] = [:]
        metrics[MetricName.fistHeight.rawValue] = guardHeights.value
        metrics[MetricName.stanceWidth.rawValue] = stanceWidths.value
        metrics[MetricName.kneeAngle.rawValue] = kneeAngles.value
        if drill.countsPunches {
            metrics[MetricName.extensionAngle.rawValue] = extensionAngles.value
            metrics[MetricName.retractionMs.rawValue] = retractionTimes.value.map { $0 * 1000 }
            if duration > 0 {
                metrics[MetricName.punchesPerMinute.rawValue] = Double(punchCount) * 60 / duration
            }
        }

        let faults = FaultCode.allCases.compactMap { code in
            faultCounts[code].map { FaultCount(code: code, count: $0) }
        }
        return SessionSummary(
            drill: drill,
            startedAt: startedAt,
            durationSeconds: max(1, Int(duration.rounded())),
            punchCount: punchCount,
            score: Int((max(0, min(1, total)) * 100).rounded()),
            faults: faults,
            metrics: metrics.mapValues { ($0 * 1000).rounded() / 1000 }
        )
    }

    // MARK: - Helpers

    private func smooth(_ frame: PoseFrame) {
        let alpha = thresholds.smoothing
        var next: [Joint: Point2] = [:]
        for (joint, point) in frame.joints {
            if let previous = smoothed[joint] {
                next[joint] = Point2(
                    x: previous.x + alpha * (point.x - previous.x),
                    y: previous.y + alpha * (point.y - previous.y)
                )
            } else {
                next[joint] = point
            }
        }
        smoothed = next
    }

    private func isTrusted(_ joint: Joint) -> Bool {
        smoothed[joint] != nil && (confidence[joint] ?? 1) >= thresholds.trustedShoulderConfidence
    }

    /// The shoulder point to measure from: both shoulders' midpoint when both
    /// are trusted, otherwise the more confident one. From side-on the near
    /// shoulder is often detected low on the arm when the guard covers it.
    private func referenceShoulder() -> Point2? {
        let left = smoothed[.leftShoulder], right = smoothed[.rightShoulder]
        switch (left, right) {
        case let (l?, r?):
            if isTrusted(.leftShoulder) && isTrusted(.rightShoulder) { return Point2.midpoint(l, r) }
            return (confidence[.leftShoulder] ?? 1) >= (confidence[.rightShoulder] ?? 1) ? l : r
        case let (l?, nil): return l
        case let (nil, r?): return r
        default: return nil
        }
    }

    private func mean(_ a: Joint, _ b: Joint) -> Point2? {
        switch (smoothed[a], smoothed[b]) {
        case let (p?, q?): Point2.midpoint(p, q)
        case let (p?, nil), let (nil, p?): p
        default: nil
        }
    }

    private func updateLeadSide() {
        guard let left = smoothed[.leftAnkle], let right = smoothed[.rightAnkle] else { return }
        let leftInFront = facing * (left.x - right.x) > 0
        leadVote = max(-30, min(30, leadVote + (leftInFront ? 1 : -1)))
    }

    /// Records a completed punch and returns its faults.
    private func score(_ punch: CompletedPunch) -> [FaultCode] {
        punchCount += 1
        var faults: [FaultCode] = []
        if let angle = punch.peakElbowAngle {
            extensionAngles.add(angle)
            if angle < thresholds.fullExtensionAngle { faults.append(.noFullExtension) }
        } else if punch.peakReach < 0.85 {
            faults.append(.noFullExtension)
        }
        if let guardMin = punch.otherGuardMin, guardMin < thresholds.guardDropHeight {
            faults.append(.rearHandDrop)
        }
        retractionTimes.add(punch.retraction)
        if punch.retraction > thresholds.slowRetraction { faults.append(.slowRetraction) }
        if punch.returnGuardMin < thresholds.lowReturnHeight { faults.append(.lowReturn) }
        if let lean = punch.maxLean, lean > thresholds.maxLean { faults.append(.overreaching) }
        if faults.isEmpty { cleanPunchCount += 1 }
        return faults
    }

    private func checkPosture(body: Body, samples: [Side: HandSample], lead: Side, time: TimeInterval) -> [FaultCode] {
        var conditions: [FaultCode: Bool] = [:]

        let heights = samples.values.map(\.guardHeight)
        if !heights.isEmpty {
            let average = heights.reduce(0, +) / Double(heights.count)
            guardHeights.add(average)
            conditions[.handsLow] = average < thresholds.handsLowHeight
        }
        if let width = body.stanceWidth() {
            stanceWidths.add(width)
            conditions[.stanceTooNarrow] = width < thresholds.stanceNarrow
            conditions[.stanceTooWide] = width > thresholds.stanceWide
        }
        if let knee = body.kneeAngle() {
            kneeAngles.add(knee)
            conditions[.lockedKnees] = knee > thresholds.lockedKneeAngle
        }

        guard !conditions.isEmpty else { return [] }
        activePostureConditions = FaultCode.allCases.filter { conditions[$0] == true }
        postureFrames += 1
        if conditions.values.contains(true) { postureFaultFrames += 1 }

        var faults: [FaultCode] = []
        for (code, active) in conditions where postureTrackers[code]!.update(active: active, time: time) {
            faults.append(code)
        }
        return faults
    }

    private func pickCue(from faults: [FaultCode], time: TimeInterval) -> FaultCode? {
        guard time - lastCueTime >= thresholds.cueGap else { return nil }
        // FaultCode order puts defensive faults first, which matter most.
        let candidate = FaultCode.allCases.first { code in
            faults.contains(code) && time - (lastCueTimeByFault[code] ?? -.infinity) >= thresholds.cueRepeatGap
        }
        if let candidate {
            lastCueTime = time
            lastCueTimeByFault[candidate] = time
        }
        return candidate
    }
}

// MARK: - Supporting types

/// Joint positions for one frame plus derived reference points.
private struct Body {
    let joints: [Joint: Point2]
    /// Reference shoulder (see FormAnalyzer.referenceShoulder).
    let shoulder: Point2
    let hip: Point2
    let torso: Double
    let facing: Double
    /// Shoulders confident enough to measure their own arm from.
    let trustedShoulders: Set<Joint>
    let fistExtension: Double

    /// The arm's own shoulder when trusted, otherwise the reference shoulder.
    private func shoulder(for side: Side) -> Point2 {
        trustedShoulders.contains(side.shoulder) ? joints[side.shoulder] ?? shoulder : shoulder
    }

    func hand(_ side: Side) -> HandSample? {
        guard let wrist = joints[side.wrist] else { return nil }
        let sideShoulder = shoulder(for: side)
        let elbow = joints[side.elbow]
        // Extend past the wrist along the forearm to approximate the fist.
        let fist = elbow.map {
            Point2(x: wrist.x + fistExtension * (wrist.x - $0.x), y: wrist.y + fistExtension * (wrist.y - $0.y))
        } ?? wrist
        return HandSample(
            // Reach stays wrist-based: the punch thresholds are tuned for it.
            reach: facing * (wrist.x - sideShoulder.x) / torso,
            guardHeight: (shoulder.y - fist.y) / torso,
            elbowAngle: elbow.map { Geometry.angle(sideShoulder, $0, wrist) },
            fist: fist
        )
    }

    /// How far the head is past the front knee, in torso lengths. Skipped
    /// when the nose is not clearly above the shoulders: in a high guard the
    /// gloves cover the face and Vision places the nose at the fists.
    func lean(lead: Side) -> Double? {
        guard let nose = joints[.nose], let knee = joints[lead.knee],
              nose.y < shoulder.y - 0.1 * torso
        else { return nil }
        return facing * (nose.x - knee.x) / torso
    }

    func stanceWidth() -> Double? {
        guard let left = joints[.leftAnkle], let right = joints[.rightAnkle] else { return nil }
        return abs(left.x - right.x) / torso
    }

    func kneeAngle() -> Double? {
        let angles = [Side.left, .right].compactMap { side -> Double? in
            guard let knee = joints[side.knee], let ankle = joints[side.ankle] else { return nil }
            return Geometry.angle(joints[side.hip] ?? hip, knee, ankle)
        }
        return angles.isEmpty ? nil : angles.reduce(0, +) / Double(angles.count)
    }
}

/// One hand's position relative to the body.
private struct HandSample {
    /// Forward distance of the wrist from the shoulder, in torso lengths.
    var reach: Double
    /// Estimated fist height above the shoulder line, in torso lengths.
    var guardHeight: Double
    var elbowAngle: Double?
    var fist: Point2
}

private struct CompletedPunch {
    var peakReach: Double
    var peakElbowAngle: Double?
    var otherGuardMin: Double?
    var returnGuardMin: Double
    var retraction: TimeInterval
    var maxLean: Double?
}

/// Follows one hand through out, back, and complete.
private struct PunchTracker {
    enum Phase { case idle, out, back }

    private(set) var phase = Phase.idle
    private var startTime: TimeInterval = 0
    private var peakTime: TimeInterval = 0
    private var peakReach = 0.0
    private var peakElbowAngle: Double?
    private var otherGuardMin: Double?
    private var returnGuardMin = Double.infinity
    private var maxLean: Double?

    var isActive: Bool { phase != .idle }

    mutating func update(
        _ sample: HandSample,
        otherGuard: Double?,
        lean: Double?,
        time: TimeInterval,
        thresholds: FormThresholds
    ) -> CompletedPunch? {
        switch phase {
        case .idle:
            guard sample.reach > thresholds.punchStartReach else { return nil }
            self = PunchTracker()
            phase = .out
            startTime = time
            peakTime = time
            peakReach = sample.reach
            track(sample, otherGuard: otherGuard, lean: lean)
            return nil

        case .out:
            track(sample, otherGuard: otherGuard, lean: lean)
            if sample.reach > peakReach {
                peakReach = sample.reach
                peakTime = time
            }
            if sample.reach < peakReach - thresholds.returnDrop {
                phase = .back
                returnGuardMin = sample.guardHeight
            } else if time - startTime > thresholds.punchTimeout {
                phase = .back
                returnGuardMin = sample.guardHeight
            }
            return nil

        case .back:
            if let otherGuard { otherGuardMin = min(otherGuardMin ?? otherGuard, otherGuard) }
            returnGuardMin = min(returnGuardMin, sample.guardHeight)
            let returned = sample.reach < thresholds.punchEndReach
            let timedOut = time - peakTime > thresholds.punchTimeout
            guard returned || timedOut else { return nil }
            phase = .idle
            guard peakReach >= thresholds.punchMinPeakReach else { return nil }
            return CompletedPunch(
                peakReach: peakReach,
                peakElbowAngle: peakElbowAngle,
                otherGuardMin: otherGuardMin,
                returnGuardMin: returnGuardMin,
                retraction: time - peakTime,
                maxLean: maxLean
            )
        }
    }

    private mutating func track(_ sample: HandSample, otherGuard: Double?, lean: Double?) {
        if let angle = sample.elbowAngle { peakElbowAngle = max(peakElbowAngle ?? angle, angle) }
        if let otherGuard { otherGuardMin = min(otherGuardMin ?? otherGuard, otherGuard) }
        if let lean { maxLean = max(maxLean ?? lean, lean) }
    }
}

/// Counts a condition once it has held for `minDuration`, then waits for it
/// to clear for `resetDuration` before it can count again.
private struct EpisodeTracker {
    let minDuration: TimeInterval
    let resetDuration: TimeInterval
    private var activeSince: TimeInterval?
    private var clearSince: TimeInterval?
    private var counted = false

    init(minDuration: TimeInterval, resetDuration: TimeInterval) {
        self.minDuration = minDuration
        self.resetDuration = resetDuration
    }

    /// Returns true on the frame the condition first counts as an occurrence.
    mutating func update(active: Bool, time: TimeInterval) -> Bool {
        if active {
            clearSince = nil
            let since = activeSince ?? time
            activeSince = since
            if !counted && time - since >= minDuration {
                counted = true
                return true
            }
        } else {
            activeSince = nil
            let since = clearSince ?? time
            clearSince = since
            if counted && time - since >= resetDuration { counted = false }
        }
        return false
    }
}

private struct RunningMean {
    private var sum = 0.0
    private var count = 0

    mutating func add(_ value: Double) {
        sum += value
        count += 1
    }

    var value: Double? { count > 0 ? sum / Double(count) : nil }
}
