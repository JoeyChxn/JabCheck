import XCTest
@testable import BoxingFormTrainer

/// Replays a downloaded round trace through the analyzer, optionally with
/// different thresholds, and prints what changes. Skipped unless a trace is
/// given. Run from the repo root:
///
///     TEST_RUNNER_REPLAY_TRACE=~/Downloads/round.trace.jsonl \
///     TEST_RUNNER_REPLAY_THRESHOLDS='{"fullExtensionAngle":140,"slowRetraction":0.6}' \
///     xcodebuild test -scheme BoxingFormTrainer \
///       -destination 'platform=iOS Simulator,name=iPhone 17' \
///       -only-testing:BoxingFormTrainerTests/TraceReplayTool
///
/// Set TEST_RUNNER_REPLAY_BASE=current to start from the app's current
/// defaults instead of the thresholds the round was recorded with (useful
/// after the analyzer itself changed).
///
/// (xcodebuild passes TEST_RUNNER_-prefixed variables to tests without the prefix.)
final class TraceReplayTool: XCTestCase {
    func testReplayTrace() throws {
        let env = ProcessInfo.processInfo.environment
        guard let path = env["REPLAY_TRACE"], !path.isEmpty else {
            throw XCTSkip("Set TEST_RUNNER_REPLAY_TRACE to a .trace.jsonl file to replay it.")
        }
        let contents = try RoundTrace.read(Data(contentsOf: URL(fileURLWithPath: (path as NSString).expandingTildeInPath)))
        let recorded = env["REPLAY_BASE"] == "current" ? FormThresholds.standard : contents.header.thresholds

        // Apply overrides on top of the thresholds the round was recorded with.
        var thresholds = recorded
        if let json = env["REPLAY_THRESHOLDS"], !json.isEmpty {
            var merged = try XCTUnwrap(JSONSerialization.jsonObject(with: JSONEncoder().encode(recorded)) as? [String: Any])
            let overrides = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(json.utf8)) as? [String: Any])
            for key in overrides.keys where merged[key] == nil {
                XCTFail("Unknown threshold \(key). Known: \(merged.keys.sorted().joined(separator: ", "))")
            }
            merged.merge(overrides) { _, new in new }
            thresholds = try JSONDecoder().decode(FormThresholds.self, from: JSONSerialization.data(withJSONObject: merged))
        }

        // "Before" is what the app decided live, from the trace itself.
        let before = (summary: contents.summary ?? RoundTrace.replay(contents).summary, results: contents.frames.map(\.result))
        let after = RoundTrace.replay(contents, thresholds: thresholds)

        func faults(_ summary: SessionSummary) -> [FaultCode: Int] {
            Dictionary(uniqueKeysWithValues: summary.faults.map { ($0.code, $0.count) })
        }
        func cues(_ results: [FrameResult]) -> String {
            zip(contents.frames, results).compactMap { frame, result in
                result.cue.map { String(format: "%.2fs %@", frame.t, $0.rawValue) }
            }.joined(separator: ", ")
        }

        var report = """

        ===== Trace replay: \(contents.header.drill.rawValue), \(contents.frames.count) frames, \(contents.header.device) =====
        punches:  \(before.summary.punchCount) -> \(after.summary.punchCount)
        score:    \(before.summary.score) -> \(after.summary.score)
        faults:

        """
        let before_ = faults(before.summary), after_ = faults(after.summary)
        for code in FaultCode.allCases where before_[code] != nil || after_[code] != nil {
            report += "  \(code.rawValue.padding(toLength: 18, withPad: " ", startingAt: 0)) \(before_[code] ?? 0) -> \(after_[code] ?? 0)\n"
        }
        report += "cues before: \(cues(before.results))\ncues after:  \(cues(after.results))\n"
        print(report)
    }
}
