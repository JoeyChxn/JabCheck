# JabCheck! (iOS)

SwiftUI app for beginner boxers training alone. Film yourself side-on; Apple's
on-device body pose model tracks your joints and the app calls out mistakes
live (spoken + on screen), then scores the round. Saved rounds can get written
coaching from the backend (`../boxing-form-trainer-cdk`).

## Setup

```bash
brew install xcodegen               # once
cp Config.example.xcconfig Config.xcconfig   # fill in the CDK stack outputs
xcodegen generate
open BoxingFormTrainer.xcodeproj
```

Run on a real iPhone for the camera (the simulator has none). Set your team
under Signing & Capabilities.

## Layout

| Folder | What's there |
|---|---|
| `Analysis/` | Pure Swift, unit-tested. `FormAnalyzer` turns pose frames into cues and a scored summary. Thresholds live in `FormThresholds`. |
| `Camera/` | AVFoundation capture, Vision pose detection, preview, skeleton overlay. |
| `Auth/` | Cognito over plain HTTPS (`USER_PASSWORD_AUTH`), tokens in the Keychain. No SDK dependency. |
| `API/` | Calls the CDK API with the ID token. |
| `Features/` | Train, Results, History, Profile, Auth screens. |

## Drills and checks

| Drill | Detects |
|---|---|
| Stance & Guard | Hands low, stance too narrow/wide, locked knees |
| Jab, 1-2 | All of the above, plus guard hand dropping, short punches, slow retraction, low return, leaning past the front knee |

The lead hand is found from which foot is in front, so the front camera's
mirroring does not swap lead and rear.

## Debug videos and traces

Profile → "Save round videos" (on by default in debug builds, off in release)
uploads two files per round, playable/shareable from History:

**Video with the analysis burned in.** Each frame shows:
- Skeleton the analyzer used (lead arm orange, rear arm cyan; turns red on the frame a fault is counted)
- Raw detections: white dots, low-confidence values printed; **red rings** = joints Vision found but the analyzer ignored (below 0.3 confidence)
- Chin and shoulder lines (guard height 1.0 and 0.0) and yellow reach lines from the lead shoulder: `end`, `start`, `count`
- Stats panel: time, frame #, punches/clean, facing, lead side, per-hand phase/reach/guard/elbow, stance width, knee angle, lean — each against its threshold, red when outside it
- Cue banner when a cue fires, and a log of the last 6 faults with timestamps

**Trace (`.trace.jsonl`).** One JSON line per frame with raw joints, confidences,
rejected joints, and everything the analyzer measured and decided; a header with
the exact `FormThresholds`, device, and camera; and the round summary.

**Tuning thresholds against a real round:** download the trace (History → round →
Share analysis trace), then:

```bash
TEST_RUNNER_REPLAY_TRACE=~/Downloads/round.trace.jsonl \
TEST_RUNNER_REPLAY_THRESHOLDS='{"fullExtensionAngle":140,"slowRetraction":0.6}' \
xcodebuild test -scheme BoxingFormTrainer \
  -destination 'platform=iOS Simulator,name=iPhone 17' \
  -only-testing:BoxingFormTrainerTests/TraceReplayTool
```

It prints punches, score, per-fault counts, and cue times before → after. When a
change looks right, copy it into `FormThresholds` in `Analysis/FormAnalyzer.swift`.

Analysis runs on the camera queue (`Camera/RoundProcessor.swift`) so the overlay
and trace match each frame exactly. To remove the feature: delete
`App/DebugSettings.swift`, `Camera/VideoRecorder.swift`,
`Camera/DebugOverlayRenderer.swift`, `Features/History/VideoPlayerSheet.swift`, the
recording branch in `RoundProcessor`, and their call sites.

## Tests

```bash
xcodebuild -scheme BoxingFormTrainer -destination 'platform=iOS Simulator,name=iPhone 17' test
```
