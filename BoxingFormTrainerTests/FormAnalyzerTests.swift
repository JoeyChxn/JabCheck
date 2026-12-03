import XCTest
@testable import BoxingFormTrainer

/// Builds synthetic side-on poses of an orthodox boxer facing right.
/// Torso length is 0.25 (shoulders at y 0.35, hips at y 0.6).
private struct PoseBuilder {
    var leadWrist = Point2(x: 0.56, y: 0.30)
    var leadElbow = Point2(x: 0.53, y: 0.42)
    var rearWrist = Point2(x: 0.54, y: 0.30)
    var rearElbow = Point2(x: 0.50, y: 0.42)
    var leadKnee = Point2(x: 0.60, y: 0.75)
    var rearKnee = Point2(x: 0.42, y: 0.75)
    var leadAnkle = Point2(x: 0.62, y: 0.90)
    var rearAnkle = Point2(x: 0.38, y: 0.90)
    var nose = Point2(x: 0.53, y: 0.28)

    static let guardLeadWrist = Point2(x: 0.56, y: 0.30)
    static let guardLeadElbow = Point2(x: 0.53, y: 0.42)
    static let jabWrist = Point2(x: 0.77, y: 0.33)
    static let jabElbow = Point2(x: 0.635, y: 0.34)

    func frame(at t: TimeInterval) -> PoseFrame {
        PoseFrame(timestamp: t, joints: [
            .nose: nose,
            .leftShoulder: Point2(x: 0.5, y: 0.35), .rightShoulder: Point2(x: 0.5, y: 0.35),
            .leftHip: Point2(x: 0.5, y: 0.6), .rightHip: Point2(x: 0.5, y: 0.6),
            .leftWrist: leadWrist, .leftElbow: leadElbow,
            .rightWrist: rearWrist, .rightElbow: rearElbow,
            .leftKnee: leadKnee, .rightKnee: rearKnee,
            .leftAnkle: leadAnkle, .rightAnkle: rearAnkle,
        ])
    }
}

private func lerp(_ a: Point2, _ b: Point2, _ f: Double) -> Point2 {
    Point2(x: a.x + (b.x - a.x) * f, y: a.y + (b.y - a.y) * f)
}

private final class Script {
    let analyzer: FormAnalyzer
    var pose = PoseBuilder()
    var time: TimeInterval = 0
    var cues: [FaultCode] = []
    let fps = 30.0

    init(drill: Drill, thresholds: FormThresholds = .standard) {
        var thresholds = thresholds
        thresholds.smoothing = 1 // exact positions in tests
        analyzer = FormAnalyzer(drill: drill, thresholds: thresholds)
    }

    func hold(_ seconds: Double) {
        for _ in 0..<Int(seconds * fps) { step() }
    }

    func step() {
        if let cue = analyzer.process(pose.frame(at: time)).cue { cues.append(cue) }
        time += 1 / fps
    }

    /// Moves the lead hand from guard to `wrist`/`elbow` and back.
    func jab(
        wrist: Point2 = PoseBuilder.jabWrist,
        elbow: Point2 = PoseBuilder.jabElbow,
        holdOut: Double = 0,
        during: ((inout PoseBuilder) -> Void)? = nil
    ) {
        let saved = pose
        during?(&pose)
        for i in 1...5 {
            let f = Double(i) / 5
            pose.leadWrist = lerp(PoseBuilder.guardLeadWrist, wrist, f)
            pose.leadElbow = lerp(PoseBuilder.guardLeadElbow, elbow, f)
            step()
        }
        hold(holdOut)
        for i in 1...6 {
            let f = Double(i) / 6
            pose.leadWrist = lerp(wrist, PoseBuilder.guardLeadWrist, f)
            pose.leadElbow = lerp(elbow, PoseBuilder.guardLeadElbow, f)
            step()
        }
        pose = saved
        hold(0.5)
    }

    func summary() -> SessionSummary {
        analyzer.summary(startedAt: Date(timeIntervalSince1970: 0), duration: time)
    }
}

final class FormAnalyzerTests: XCTestCase {
    func testCleanJabsScoreWellWithNoFaults() {
        let script = Script(drill: .jab)
        script.hold(1)
        for _ in 0..<5 { script.jab() }
        let summary = script.summary()

        XCTAssertEqual(summary.punchCount, 5)
        XCTAssertEqual(summary.faults, [])
        XCTAssertGreaterThanOrEqual(summary.score, 95)
        XCTAssertGreaterThan(summary.metrics["extensionAngle"] ?? 0, 170)
        XCTAssertTrue(script.cues.isEmpty)
    }

    func testDroppingTheRearHandDuringAJab() {
        let script = Script(drill: .jab)
        script.hold(1)
        script.jab(during: { $0.rearWrist = Point2(x: 0.52, y: 0.5) })
        let summary = script.summary()

        XCTAssertEqual(summary.faults, [FaultCount(code: .rearHandDrop, count: 1)])
        XCTAssertEqual(script.cues, [.rearHandDrop])
        XCTAssertLessThan(summary.score, 70)
    }

    func testShortJabIsFlagged() {
        let script = Script(drill: .jab)
        script.hold(1)
        script.jab(wrist: Point2(x: 0.70, y: 0.33), elbow: Point2(x: 0.58, y: 0.42))
        XCTAssertEqual(script.summary().faults.map(\.code), [.noFullExtension])
    }

    func testLeavingTheJabOutIsSlowRetraction() {
        let script = Script(drill: .jab)
        script.hold(1)
        script.jab(holdOut: 0.6)
        XCTAssertEqual(script.summary().faults.map(\.code), [.slowRetraction])
    }

    func testSmallFeintIsNotAPunch() {
        let script = Script(drill: .jab)
        script.hold(1)
        script.jab(wrist: Point2(x: 0.66, y: 0.31), elbow: Point2(x: 0.58, y: 0.38))
        XCTAssertEqual(script.summary().punchCount, 0)
    }

    func testRearHandPunchesDoNotCountInJabDrill() {
        let script = Script(drill: .jab)
        script.hold(1)
        script.pose.rearWrist = Point2(x: 0.77, y: 0.33)
        script.pose.rearElbow = Point2(x: 0.635, y: 0.34)
        script.hold(0.2)
        script.pose.rearWrist = Point2(x: 0.54, y: 0.30)
        script.pose.rearElbow = Point2(x: 0.50, y: 0.42)
        script.hold(0.5)
        XCTAssertEqual(script.summary().punchCount, 0)
    }

    func testHandsLowBetweenPunchesIsOneEpisode() {
        let script = Script(drill: .stanceGuard)
        script.hold(1)
        script.pose.leadWrist = Point2(x: 0.53, y: 0.45)
        script.pose.rearWrist = Point2(x: 0.51, y: 0.45)
        script.hold(3)
        let summary = script.summary()

        XCTAssertEqual(summary.faults, [FaultCount(code: .handsLow, count: 1)])
        XCTAssertEqual(script.cues, [.handsLow])
        XCTAssertLessThan(summary.score, 50)
    }

    func testLockedKneesAndNarrowStance() {
        let script = Script(drill: .stanceGuard)
        script.pose.leadAnkle = Point2(x: 0.53, y: 0.90)
        script.pose.rearAnkle = Point2(x: 0.47, y: 0.90)
        script.pose.leadKnee = Point2(x: 0.515, y: 0.75)
        script.pose.rearKnee = Point2(x: 0.485, y: 0.75)
        script.hold(3.5) // 2 s grace period, then long enough to count
        let codes = Set(script.summary().faults.map(\.code))
        XCTAssertEqual(codes, [.stanceTooNarrow, .lockedKnees])
    }

    func testPostureIsNotJudgedWhileSettlingIn() {
        let script = Script(drill: .stanceGuard)
        script.pose.leadWrist = Point2(x: 0.53, y: 0.45)
        script.pose.rearWrist = Point2(x: 0.51, y: 0.45)
        script.hold(1.5) // hands low, but inside the 2 s grace period
        script.pose = PoseBuilder()
        script.hold(2)
        XCTAssertEqual(script.summary().faults, [])
        XCTAssertTrue(script.cues.isEmpty)
    }

    func testGuardIsMeasuredFromTheFistAndTheTrustedShoulder() {
        // Wrists just below the shoulders (forearms angled up, fists at chin
        // height) and a low-confidence near shoulder detected down the arm:
        // a real guard that the old wrist-and-nose measure called low.
        let analyzer = FormAnalyzer(drill: .stanceGuard, thresholds: {
            var t = FormThresholds.standard
            t.smoothing = 1
            return t
        }())
        var frame = PoseBuilder().frame(at: 0)
        frame.joints[.leftShoulder] = Point2(x: 0.5, y: 0.35)
        frame.joints[.rightShoulder] = Point2(x: 0.48, y: 0.42) // misplaced
        frame.confidence = [.leftShoulder: 0.8, .rightShoulder: 0.46]
        frame.joints[.leftWrist] = Point2(x: 0.56, y: 0.37)
        frame.joints[.leftElbow] = Point2(x: 0.53, y: 0.47)
        frame.joints[.nose] = Point2(x: 0.55, y: 0.36) // hidden behind the gloves
        let lead = analyzer.process(frame).diagnostics?.lead
        XCTAssertEqual(lead?.guardHeight ?? -9, 0.06, accuracy: 0.02)
        XCTAssertGreaterThan(lead?.guardHeight ?? -9, FormThresholds.standard.handsLowHeight)
    }

    func testLosingTheBodyReportsNotVisible() {
        let analyzer = FormAnalyzer(drill: .jab)
        let result = analyzer.process(PoseFrame(timestamp: 0, joints: [.nose: Point2(x: 0.5, y: 0.3)]))
        XCTAssertEqual(result.status, .bodyNotVisible)
    }

    func testMirroredBoxerFacingLeftStillFindsLeadHand() {
        // Same clean jab, mirrored horizontally and with swapped left/right labels.
        let script = Script(drill: .jab)
        let mirror: (PoseFrame) -> PoseFrame = { frame in
            var joints: [Joint: Point2] = [:]
            for (joint, point) in frame.joints {
                let swapped: Joint = switch joint {
                case .leftWrist: .rightWrist
                case .rightWrist: .leftWrist
                case .leftElbow: .rightElbow
                case .rightElbow: .leftElbow
                case .leftKnee: .rightKnee
                case .rightKnee: .leftKnee
                case .leftAnkle: .rightAnkle
                case .rightAnkle: .leftAnkle
                default: joint
                }
                joints[swapped] = Point2(x: 1 - point.x, y: point.y)
            }
            return PoseFrame(timestamp: frame.timestamp, joints: joints)
        }
        var pose = PoseBuilder()
        var t = 0.0
        func step() {
            _ = script.analyzer.process(mirror(pose.frame(at: t)))
            t += 1.0 / 30
        }
        for _ in 0..<30 { step() }
        for i in 1...5 {
            pose.leadWrist = lerp(PoseBuilder.guardLeadWrist, PoseBuilder.jabWrist, Double(i) / 5)
            pose.leadElbow = lerp(PoseBuilder.guardLeadElbow, PoseBuilder.jabElbow, Double(i) / 5)
            step()
        }
        for i in 1...6 {
            pose.leadWrist = lerp(PoseBuilder.jabWrist, PoseBuilder.guardLeadWrist, Double(i) / 6)
            pose.leadElbow = lerp(PoseBuilder.jabElbow, PoseBuilder.guardLeadElbow, Double(i) / 6)
            step()
        }
        for _ in 0..<15 { step() }

        let summary = script.analyzer.summary(startedAt: Date(), duration: t)
        XCTAssertEqual(summary.punchCount, 1)
        XCTAssertEqual(summary.faults, [])
    }
}
