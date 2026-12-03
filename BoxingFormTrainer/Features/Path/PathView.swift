import SwiftUI

/// A lesson being played, and whether passing it moves the user on.
struct LessonRun: Identifiable, Hashable {
    let lesson: Lesson
    /// True for the user's current lesson; false for a replay.
    let isNew: Bool
    var id: String { lesson.id }
}

/// The Train tab: units of lessons laid out as a winding path.
struct PathView: View {
    @Environment(APIClient.self) private var api
    @AppStorage("stance") private var stance = Stance.orthodox
    @AppStorage(DebugSettings.saveVideosKey) private var saveVideos = DebugSettings.saveVideosDefault

    @State private var sessions: [SessionRecord] = []
    @State private var loaded = false
    @State private var error: String?
    @State private var navPath: [Lesson] = []
    @State private var sheetLesson: Lesson?
    @State private var pendingStart: Lesson?
    @State private var running: LessonRun?
    @State private var scrolledToCurrent = false

    private var progress: PathProgress { PathProgress(sessions: sessions) }

    var body: some View {
        NavigationStack(path: $navPath) {
            ScrollViewReader { proxy in
                ScrollView {
                    VStack(spacing: 0) {
                        if let error {
                            errorBanner(error)
                        }
                        ForEach(PathCatalog.units) { unit in
                            UnitSection(unit: unit, progress: progress) { sheetLesson = $0 }
                        }
                        PathEnd(finished: progress.currentIndex >= PathCatalog.lessons.count)
                    }
                    .padding(.horizontal)
                    .padding(.bottom, 40)
                }
                .onChange(of: loaded) { scrollToCurrent(proxy) }
            }
            .overlay { if !loaded && error == nil { ProgressView() } }
            .navigationTitle("JabCheck!")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) { StreakBadge(progress: progress) }
                ToolbarItem(placement: .topBarTrailing) { XPBadge(xp: progress.totalXP) }
            }
            .refreshable { await load() }
            .task(id: api.sessionsVersion) { await load() }
            .sheet(item: $sheetLesson, onDismiss: startPending) { lesson in
                LessonSheet(lesson: lesson, state: progress.state(of: lesson)) {
                    pendingStart = lesson
                    sheetLesson = nil
                }
                .presentationDetents([.height(360)])
                .presentationDragIndicator(.visible)
            }
            .navigationDestination(for: Lesson.self) { lesson in
                DrillSetupView(drill: lesson.drill, lesson: lesson) {
                    running = LessonRun(lesson: lesson, isNew: progress.state(of: lesson) == .current)
                }
            }
            .fullScreenCover(item: $running) { run in
                TrainingView(drill: run.lesson.drill, stance: stance, recordsVideo: saveVideos, lessonRun: run)
            }
        }
    }

    private func startPending() {
        guard let lesson = pendingStart else { return }
        pendingStart = nil
        navPath.append(lesson)
    }

    private func scrollToCurrent(_ proxy: ScrollViewProxy) {
        guard !scrolledToCurrent, progress.currentIndex < PathCatalog.lessons.count else { return }
        scrolledToCurrent = true
        let id = PathCatalog.lessons[progress.currentIndex].id
        withAnimation { proxy.scrollTo(id, anchor: .center) }
    }

    /// Fetches every saved round; progress is worked out from all of them.
    private func load() async {
        do {
            var all: [SessionRecord] = []
            var token: String?
            repeat {
                let page = try await api.sessions(nextToken: token)
                all += page.sessions
                token = page.nextToken
            } while token != nil
            sessions = all
            error = nil
        } catch {
            self.error = "Couldn't load your progress: \(error.localizedDescription)"
        }
        loaded = true
    }

    private func errorBanner(_ message: String) -> some View {
        VStack(spacing: 8) {
            Text(message).font(.footnote).foregroundStyle(.red)
            Button("Try again") { Task { await load() } }.font(.footnote.weight(.semibold))
        }
        .padding()
    }
}

// MARK: - Header badges

private struct StreakBadge: View {
    let progress: PathProgress

    var body: some View {
        Label("\(progress.streak)", systemImage: "flame.fill")
            .labelStyle(BadgeLabelStyle())
            .foregroundStyle(progress.trainedToday ? .orange : .secondary)
            .accessibilityLabel("\(progress.streak) day streak")
    }
}

private struct XPBadge: View {
    let xp: Int

    var body: some View {
        Label("\(xp) XP", systemImage: "bolt.fill")
            .labelStyle(BadgeLabelStyle())
            .foregroundStyle(.yellow)
    }
}

private struct BadgeLabelStyle: LabelStyle {
    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: 4) {
            configuration.icon
            configuration.title.monospacedDigit()
        }
        .font(.headline)
    }
}

// MARK: - Units and nodes

private struct UnitSection: View {
    let unit: PathUnit
    let progress: PathProgress
    let onTap: (Lesson) -> Void

    var body: some View {
        VStack(spacing: 28) {
            UnitBanner(unit: unit)
            ForEach(Array(unit.lessons.enumerated()), id: \.element.id) { index, lesson in
                LessonNode(lesson: lesson, unit: unit, state: progress.state(of: lesson)) { onTap(lesson) }
                    .offset(x: Self.offset(for: index))
                    .id(lesson.id)
            }
        }
        .padding(.bottom, 36)
    }

    /// Swings nodes left and right so the path winds.
    static func offset(for index: Int) -> CGFloat {
        CGFloat(sin(Double(index) * .pi / 2.5)) * 70
    }
}

private struct UnitBanner: View {
    let unit: PathUnit

    var body: some View {
        HStack(spacing: 14) {
            Image(systemName: unit.drill.symbol)
                .font(.title.weight(.semibold))
            VStack(alignment: .leading, spacing: 2) {
                Text("UNIT \(unit.id)").font(.caption.weight(.heavy)).opacity(0.8)
                Text(unit.title).font(.title3.weight(.bold))
                Text(unit.subtitle).font(.subheadline).opacity(0.9)
            }
            Spacer(minLength: 0)
        }
        .foregroundStyle(.white)
        .padding()
        .background(unit.color.gradient, in: RoundedRectangle(cornerRadius: 18))
        .padding(.top, 20)
        .padding(.bottom, 8)
    }
}

private struct LessonNode: View {
    let lesson: Lesson
    let unit: PathUnit
    let state: PathProgress.LessonState
    let action: () -> Void
    @State private var pulsing = false

    var body: some View {
        VStack(spacing: 6) {
            if state == .current {
                Text("START")
                    .font(.caption.weight(.heavy))
                    .foregroundStyle(unit.color)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 6)
                    .background(.background.secondary, in: Capsule())
            }
            Button(action: action) {
                Image(systemName: icon)
                    .font(.system(size: 30, weight: .bold))
                    .foregroundStyle(state == .locked ? Color.secondary : .white)
            }
            .buttonStyle(NodeButtonStyle(color: fill, size: lesson.isCheckpoint ? 86 : 74))
            .background {
                if state == .current {
                    Circle()
                        .stroke(unit.color.opacity(0.5), lineWidth: 6)
                        .frame(width: 96, height: 96)
                        .scaleEffect(pulsing ? 1.12 : 0.95)
                        .opacity(pulsing ? 0.2 : 1)
                        .offset(y: -3)
                }
            }
            Text(lesson.title)
                .font(.caption.weight(.semibold))
                .foregroundStyle(state == .locked ? .tertiary : .secondary)
        }
        .onAppear {
            guard state == .current else { return }
            withAnimation(.easeInOut(duration: 1.1).repeatForever(autoreverses: true)) { pulsing = true }
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(lesson.title), \(stateLabel)")
    }

    private var fill: Color {
        state == .locked ? Color(.systemGray5) : unit.color
    }

    private var icon: String {
        switch state {
        case .completed: lesson.isCheckpoint ? "trophy.fill" : "checkmark"
        case .current: lesson.isCheckpoint ? "trophy.fill" : "star.fill"
        case .locked: lesson.isCheckpoint ? "trophy.fill" : "lock.fill"
        }
    }

    private var stateLabel: String {
        switch state {
        case .completed: "completed"
        case .current: "current lesson"
        case .locked: "locked"
        }
    }
}

/// A round button with a darker base underneath that it presses down into.
private struct NodeButtonStyle: ButtonStyle {
    let color: Color
    let size: CGFloat
    private let depth: CGFloat = 7

    func makeBody(configuration: Configuration) -> some View {
        let pressed = configuration.isPressed
        ZStack {
            Circle()
                .fill(color)
                .overlay(Circle().fill(.black.opacity(0.3)))
                .offset(y: depth)
            Circle()
                .fill(color)
                .overlay(configuration.label)
                .offset(y: pressed ? depth : 0)
        }
        .frame(width: size, height: size)
        .padding(.bottom, depth)
        .animation(.easeOut(duration: 0.08), value: pressed)
        .sensoryFeedback(.impact(weight: .light), trigger: pressed) { _, new in new }
    }
}

private struct PathEnd: View {
    let finished: Bool

    var body: some View {
        VStack(spacing: 8) {
            Image(systemName: finished ? "medal.fill" : "ellipsis")
                .font(.largeTitle)
                .foregroundStyle(finished ? .yellow : .secondary)
            Text(finished ? "Path complete. Keep your streak going with any lesson." : "More units coming soon")
                .font(.footnote)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
        }
        .padding(.top, 8)
    }
}

// MARK: - Lesson sheet

private struct LessonSheet: View {
    let lesson: Lesson
    let state: PathProgress.LessonState
    let onStart: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            VStack(alignment: .leading, spacing: 4) {
                Text("UNIT \(lesson.unitId) · \(lesson.unit.title.uppercased())")
                    .font(.caption.weight(.heavy))
                    .foregroundStyle(lesson.unit.color)
                Text(lesson.title).font(.title2.weight(.bold))
                Text("\(lesson.drill.title) · \(lesson.drill.roundSeconds)s round")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            VStack(alignment: .leading, spacing: 10) {
                Text("TO PASS").font(.caption.weight(.heavy)).foregroundStyle(.secondary)
                ForEach(lesson.goalDescriptions, id: \.self) { goal in
                    Label(goal, systemImage: "target")
                }
            }
            Spacer(minLength: 0)
            Button(action: onStart) {
                Text(buttonTitle).font(.headline).frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .tint(lesson.unit.color)
            .controlSize(.large)
            .disabled(state == .locked)
        }
        .padding(24)
    }

    private var buttonTitle: String {
        switch state {
        case .current: "Start  +\(XP.perRound + XP.lessonBonus) XP"
        case .completed: "Practice again"
        case .locked: "Finish the lessons before this one"
        }
    }
}
