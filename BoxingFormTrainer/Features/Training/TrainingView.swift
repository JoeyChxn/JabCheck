import SwiftUI

/// Full-screen camera view for one round, followed by the results.
struct TrainingView: View {
    @Environment(\.dismiss) private var dismiss
    @State private var model: TrainingViewModel
    private let lessonRun: LessonRun?

    init(drill: Drill, stance: Stance, recordsVideo: Bool, lessonRun: LessonRun? = nil) {
        _model = State(initialValue: TrainingViewModel(drill: drill, stance: stance, recordsVideo: recordsVideo))
        self.lessonRun = lessonRun
    }

    var body: some View {
        Group {
            if case .finished(let summary, let recording) = model.phase {
                NavigationStack {
                    ResultsView(summary: summary, recording: recording, lessonRun: lessonRun)
                        .toolbar {
                            ToolbarItem(placement: .confirmationAction) {
                                Button("Done") { dismiss() }
                            }
                        }
                }
            } else {
                camera
            }
        }
        .task { await model.start() }
        .onDisappear { model.stop() }
    }

    private var camera: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            CameraPreview(session: model.camera.session).ignoresSafeArea()
            SkeletonOverlay(
                pose: model.pose,
                frameSize: model.frameSize,
                color: model.cue == nil ? .green : .red
            )
            .ignoresSafeArea()

            VStack {
                topBar
                Spacer()
                center
                Spacer()
                bottomBar
            }
            .padding()

            if let error = model.cameraError {
                cameraErrorView(error)
            }
        }
        .statusBarHidden()
    }

    private var topBar: some View {
        HStack {
            CircleButton(systemImage: "xmark") {
                model.stop()
                dismiss()
            }
            Spacer()
            Text(timeText)
                .font(.system(size: 34, weight: .heavy, design: .rounded).monospacedDigit())
                .foregroundStyle(.white)
                .padding(.horizontal, 16)
                .padding(.vertical, 6)
                .background(.black.opacity(0.5), in: Capsule())
            Spacer()
            CircleButton(systemImage: model.voiceEnabled ? "speaker.wave.2.fill" : "speaker.slash.fill") {
                model.voiceEnabled.toggle()
            }
            CircleButton(systemImage: "arrow.triangle.2.circlepath.camera") {
                Task { await model.flipCamera() }
            }
        }
    }

    @ViewBuilder
    private var center: some View {
        switch model.phase {
        case .starting:
            ProgressView().tint(.white)
        case .countdown(let second):
            VStack(spacing: 8) {
                Text("\(second)")
                    .font(.system(size: 120, weight: .black, design: .rounded))
                Text("Side-on, whole body in frame")
                    .font(.headline)
            }
            .foregroundStyle(.white)
            .shadow(radius: 8)
        case .running:
            if !model.bodyVisible {
                Banner(text: "Step back so your whole body is in frame", systemImage: "person.fill.viewfinder", tint: .orange)
            } else if let cue = model.cue {
                Banner(text: cue.cue, systemImage: "exclamationmark.triangle.fill", tint: .red)
                    .transition(.scale.combined(with: .opacity))
            }
        case .finishing:
            ProgressView().tint(.white)
        case .finished:
            EmptyView()
        }
    }

    private var bottomBar: some View {
        HStack {
            if model.drill.countsPunches {
                VStack(alignment: .leading) {
                    Text("\(model.punches)")
                        .font(.system(size: 40, weight: .heavy, design: .rounded).monospacedDigit())
                    Text("punches").font(.caption.weight(.semibold)).textCase(.uppercase)
                }
                .foregroundStyle(.white)
            }
            Spacer()
            if model.recordsVideo && model.phase == .running {
                Label("REC", systemImage: "record.circle")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(.red)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(.black.opacity(0.5), in: Capsule())
            }
            if model.phase == .running {
                Button("End round") { model.finish() }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.large)
            }
        }
        .animation(.default, value: model.cue)
    }

    private var timeText: String {
        let seconds = model.secondsLeft
        return String(format: "%d:%02d", seconds / 60, seconds % 60)
    }

    private func cameraErrorView(_ message: String) -> some View {
        ContentUnavailableView {
            Label("Camera unavailable", systemImage: "video.slash")
        } description: {
            Text(message)
        } actions: {
            Button("Open Settings") {
                if let url = URL(string: UIApplication.openSettingsURLString) {
                    UIApplication.shared.open(url)
                }
            }
            .buttonStyle(.borderedProminent)
        }
        .background(.black)
    }
}

private struct CircleButton: View {
    let systemImage: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: systemImage)
                .font(.headline)
                .foregroundStyle(.white)
                .frame(width: 44, height: 44)
                .background(.black.opacity(0.5), in: Circle())
        }
    }
}

private struct Banner: View {
    let text: String
    let systemImage: String
    let tint: Color

    var body: some View {
        Label(text, systemImage: systemImage)
            .font(.title2.weight(.bold))
            .foregroundStyle(.white)
            .padding(.horizontal, 20)
            .padding(.vertical, 14)
            .background(tint.opacity(0.9), in: RoundedRectangle(cornerRadius: 16))
            .shadow(radius: 10)
    }
}
