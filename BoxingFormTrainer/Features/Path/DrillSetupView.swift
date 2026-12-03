import SwiftUI

/// Camera setup steps and lesson goals before a round.
struct DrillSetupView: View {
    let drill: Drill
    var lesson: Lesson?
    let onStart: () -> Void

    var body: some View {
        List {
            if let lesson {
                Section("To pass") {
                    ForEach(lesson.goalDescriptions, id: \.self) { goal in
                        Label(goal, systemImage: "target")
                    }
                }
            }
            Section("Set up") {
                ForEach(Array(drill.instructions.enumerated()), id: \.offset) { index, step in
                    Label {
                        Text(step)
                    } icon: {
                        Text("\(index + 1)")
                            .font(.caption.weight(.bold))
                            .frame(width: 24, height: 24)
                            .background(.tint, in: Circle())
                            .foregroundStyle(.white)
                    }
                }
            }
            Section("What I'll watch for") {
                ForEach(watchedFaults) { fault in
                    Text(fault.title)
                }
            }
            Section {
                Text("Turn your volume up. I'll call out corrections so you don't have to look at the screen.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
        }
        .navigationTitle(lesson?.title ?? drill.title)
        .safeAreaInset(edge: .bottom) {
            Button(action: onStart) {
                Text("Start round").font(.headline).frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .tint(lesson?.unit.color)
            .controlSize(.large)
            .padding()
        }
    }

    private var watchedFaults: [FaultCode] {
        let posture: [FaultCode] = [.handsLow, .stanceTooNarrow, .stanceTooWide, .lockedKnees]
        return drill.countsPunches ? FaultCode.allCases : posture
    }
}
