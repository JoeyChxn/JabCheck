import SwiftUI

/// The summary of a round that just finished. Saves it automatically.
struct ResultsView: View {
    @Environment(APIClient.self) private var api
    let summary: SessionSummary
    /// The round's recording and trace, when debug video saving is on.
    let recording: RoundRecording?
    /// The lesson this round was for, if it was started from the path.
    var lessonRun: LessonRun?
    @State private var saved: SessionRecord?
    @State private var saveError: String?
    @State private var videoStatus = VideoStatus.idle

    enum VideoStatus: Equatable {
        case idle
        case uploading
        case uploaded
        case failed(String)
    }

    var body: some View {
        List {
            if let lessonRun {
                LessonOutcomeSection(run: lessonRun, summary: summary)
            }
            Section {
                VStack(spacing: 16) {
                    ScoreRing(score: summary.score)
                    HStack(spacing: 32) {
                        if summary.drill.countsPunches {
                            Stat(value: "\(summary.punchCount)", label: "Punches")
                        }
                        Stat(value: "\(summary.durationSeconds)s", label: "Duration")
                        Stat(value: "\(summary.faults.reduce(0) { $0 + $1.count })", label: "Mistakes")
                    }
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 8)
            }

            Section("What to work on") {
                FaultList(faults: summary.faults)
            }

            if recording != nil {
                videoSection
            }

            if saved != nil {
                CoachingSection(sessionId: saved?.sessionId)
            } else if let saveError {
                Section {
                    Text(saveError).foregroundStyle(.red)
                    Button("Try saving again") { Task { await save() } }
                }
            } else {
                Section { HStack { ProgressView(); Text("Saving…").foregroundStyle(.secondary) } }
            }
        }
        .navigationTitle(lessonRun?.lesson.title ?? summary.drill.title)
        .task { if saved == nil { await save() } }
    }

    private var videoSection: some View {
        Section {
            switch videoStatus {
            case .idle:
                Label("Video waiting for the round to save", systemImage: "video")
                    .foregroundStyle(.secondary)
            case .uploading:
                HStack(spacing: 12) {
                    ProgressView()
                    Text("Uploading video and analysis trace…").foregroundStyle(.secondary)
                }
            case .uploaded:
                Label("Video saved. Watch it from History.", systemImage: "checkmark.circle.fill")
                    .foregroundStyle(.green)
            case .failed(let message):
                Text(message).foregroundStyle(.red)
                Button("Retry upload") { Task { await uploadVideo() } }
            }
        } header: {
            Text("Debug video")
        }
    }

    private func save() async {
        saveError = nil
        do {
            saved = try await api.saveSession(summary)
            await uploadVideo()
        } catch {
            saveError = "Couldn't save this round: \(error.localizedDescription)"
        }
    }

    private func uploadVideo() async {
        guard let recording, let sessionId = saved?.sessionId else { return }
        videoStatus = .uploading
        do {
            try await api.uploadRecording(recording, sessionId: sessionId)
            videoStatus = .uploaded
        } catch {
            videoStatus = .failed("Couldn't upload the video: \(error.localizedDescription)")
        }
    }
}

/// Whether the round passed its lesson, goal by goal, and the XP earned.
private struct LessonOutcomeSection: View {
    let run: LessonRun
    let summary: SessionSummary
    @State private var appeared = false

    private var lesson: Lesson { run.lesson }
    private var passed: Bool { lesson.isPassed(by: summary) }
    private var xp: Int { XP.forRound(score: summary.score, passedNewLesson: run.isNew && passed) }

    var body: some View {
        Section {
            VStack(spacing: 6) {
                Image(systemName: passed ? "checkmark.seal.fill" : "arrow.clockwise.circle.fill")
                    .font(.system(size: 44))
                    .foregroundStyle(passed ? lesson.unit.color : .secondary)
                    .symbolEffect(.bounce, value: appeared)
                Text(headline).font(.title3.weight(.bold))
                Label("+\(xp) XP", systemImage: "bolt.fill")
                    .font(.headline.monospacedDigit())
                    .foregroundStyle(.yellow)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 8)

            ForEach(lesson.goals(score: summary.score, punchCount: summary.punchCount, faults: summary.faults)) { goal in
                Label {
                    Text(goal.text)
                } icon: {
                    Image(systemName: goal.met ? "checkmark.circle.fill" : "xmark.circle.fill")
                        .foregroundStyle(goal.met ? .green : .red)
                }
            }
        }
        .sensoryFeedback(passed ? .success : .warning, trigger: appeared)
        .onAppear { appeared = true }
    }

    private var headline: String {
        switch (passed, run.isNew) {
        case (true, true): "Lesson complete!"
        case (true, false): "Passed again"
        case (false, _): "Not yet. Go again?"
        }
    }
}

struct Stat: View {
    let value: String
    let label: String

    var body: some View {
        VStack(spacing: 2) {
            Text(value).font(.title2.weight(.bold).monospacedDigit())
            Text(label).font(.caption).foregroundStyle(.secondary).textCase(.uppercase)
        }
    }
}
