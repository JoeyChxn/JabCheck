import XCTest
@testable import BoxingFormTrainer

final class RoundTraceTests: XCTestCase {
    /// Builds a side-on boxer throwing one short jab (elbow never straightens).
    private func shortJabFrames() -> [PoseFrame] {
        func frame(_ t: Double, wrist: Point2, elbow: Point2) -> PoseFrame {
            PoseFrame(
                timestamp: t,
                joints: [
                    .nose: Point2(x: 0.53, y: 0.28),
                    .leftShoulder: Point2(x: 0.5, y: 0.35), .rightShoulder: Point2(x: 0.5, y: 0.35),
                    .leftHip: Point2(x: 0.5, y: 0.6), .rightHip: Point2(x: 0.5, y: 0.6),
                    .leftWrist: wrist, .leftElbow: elbow,
                    .rightWrist: Point2(x: 0.54, y: 0.30), .rightElbow: Point2(x: 0.50, y: 0.42),
                    .leftKnee: Point2(x: 0.60, y: 0.75), .rightKnee: Point2(x: 0.42, y: 0.75),
                    .leftAnkle: Point2(x: 0.62, y: 0.90), .rightAnkle: Point2(x: 0.38, y: 0.90),
                ],
                confidence: [.nose: 0.9],
                rejected: [.rightWrist: Point2(x: 0.1, y: 0.1)]
            )
        }
        let guardWrist = Point2(x: 0.56, y: 0.30), guardElbow = Point2(x: 0.53, y: 0.42)
        let outWrist = Point2(x: 0.70, y: 0.33), outElbow = Point2(x: 0.58, y: 0.42)
        var frames: [PoseFrame] = []
        var t = 0.0
        func add(_ wrist: Point2, _ elbow: Point2) {
            frames.append(frame(t, wrist: wrist, elbow: elbow))
            t += 1.0 / 30
        }
        for _ in 0..<30 { add(guardWrist, guardElbow) }
        for i in 1...5 {
            let f = Double(i) / 5
            add(Point2(x: guardWrist.x + (outWrist.x - guardWrist.x) * f, y: guardWrist.y + (outWrist.y - guardWrist.y) * f),
                Point2(x: guardElbow.x + (outElbow.x - guardElbow.x) * f, y: guardElbow.y + (outElbow.y - guardElbow.y) * f))
        }
        for i in 1...6 {
            let f = Double(i) / 6
            add(Point2(x: outWrist.x + (guardWrist.x - outWrist.x) * f, y: outWrist.y + (guardWrist.y - outWrist.y) * f),
                Point2(x: outElbow.x + (guardElbow.x - outElbow.x) * f, y: outElbow.y + (guardElbow.y - outElbow.y) * f))
        }
        for _ in 0..<15 { add(guardWrist, guardElbow) }
        return frames
    }

    private func writeTrace(thresholds: FormThresholds) throws -> (URL, SessionSummary) {
        let url = FileManager.default.temporaryDirectory.appending(path: "trace-\(UUID().uuidString).jsonl")
        let header = RoundTrace.Header(
            drill: .jab, stance: .orthodox, thresholds: thresholds,
            frameWidth: 720, frameHeight: 1280, camera: "front",
            recordedAt: Date(timeIntervalSince1970: 1_700_000_000),
            appVersion: "test", device: "test"
        )
        let writer = RoundTraceWriter(url: url, header: header)
        let analyzer = FormAnalyzer(drill: .jab, thresholds: thresholds)
        let frames = shortJabFrames()
        for (index, pose) in frames.enumerated() {
            let result = analyzer.process(pose)
            writer.write(RoundTrace.Frame(index: index, t: pose.timestamp, pose: pose, result: result))
        }
        writer.write(RoundTrace.Frame(index: frames.count, t: 2.0, pose: nil, result: FrameResult(status: .bodyNotVisible)))
        let summary = analyzer.summary(startedAt: header.recordedAt, duration: frames.last!.timestamp)
        writer.write(RoundTrace.Footer(summary: summary))
        return (writer.finish(), summary)
    }

    func testTraceRoundTripsEveryField() throws {
        var thresholds = FormThresholds.standard
        thresholds.smoothing = 1
        let (url, summary) = try writeTrace(thresholds: thresholds)
        let contents = try RoundTrace.read(Data(contentsOf: url))

        XCTAssertEqual(contents.header.drill, .jab)
        XCTAssertEqual(contents.header.thresholds, thresholds)
        XCTAssertEqual(contents.frames.count, 57)
        XCTAssertEqual(contents.frames.first?.pose?.rejected[.rightWrist], Point2(x: 0.1, y: 0.1))
        XCTAssertEqual(contents.frames.first?.pose?.confidence[.nose], 0.9)
        XCTAssertNotNil(contents.frames.first?.result.diagnostics?.lead)
        XCTAssertNil(contents.frames.last?.pose)
        XCTAssertEqual(contents.summary, summary)
        XCTAssertEqual(summary.faults.map(\.code), [.noFullExtension])
    }

    func testReplayReproducesTheRoundAndTestsNewThresholds() throws {
        var thresholds = FormThresholds.standard
        thresholds.smoothing = 1
        let (url, recorded) = try writeTrace(thresholds: thresholds)
        let contents = try RoundTrace.read(Data(contentsOf: url))

        let same = RoundTrace.replay(contents)
        XCTAssertEqual(same.summary.faults, recorded.faults)
        XCTAssertEqual(same.summary.punchCount, recorded.punchCount)
        XCTAssertEqual(same.results.map(\.cue), contents.frames.map(\.result.cue))

        var looser = thresholds
        looser.fullExtensionAngle = 95
        let tuned = RoundTrace.replay(contents, thresholds: looser)
        XCTAssertEqual(tuned.summary.punchCount, 1)
        XCTAssertEqual(tuned.summary.faults, [])
    }
}
