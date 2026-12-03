import SwiftUI

/// Saved sessions, newest first.
struct HistoryView: View {
    @Environment(APIClient.self) private var api
    @State private var sessions: [SessionRecord] = []
    @State private var nextToken: String?
    @State private var loading = false
    @State private var error: String?

    var body: some View {
        NavigationStack {
            List {
                if let error {
                    Text(error).foregroundStyle(.red)
                }
                ForEach(sessions) { session in
                    NavigationLink(value: session) { SessionRow(session: session) }
                }
                .onDelete { offsets in
                    Task { await delete(offsets) }
                }
                if nextToken != nil {
                    Button("Load more") { Task { await load(more: true) } }
                }
            }
            .overlay {
                if sessions.isEmpty && !loading && error == nil {
                    ContentUnavailableView(
                        "No rounds yet",
                        systemImage: "figure.boxing",
                        description: Text("Finish a drill and it will show up here.")
                    )
                }
            }
            .navigationTitle("History")
            .navigationDestination(for: SessionRecord.self) { SessionDetailView(session: $0) }
            .refreshable { await load(more: false) }
            .task(id: api.sessionsVersion) { await load(more: false) }
        }
    }

    private func load(more: Bool) async {
        loading = true
        defer { loading = false }
        do {
            let page = try await api.sessions(nextToken: more ? nextToken : nil)
            sessions = more ? sessions + page.sessions : page.sessions
            nextToken = page.nextToken
            error = nil
        } catch {
            self.error = error.localizedDescription
        }
    }

    private func delete(_ offsets: IndexSet) async {
        let doomed = offsets.map { sessions[$0] }
        sessions.remove(atOffsets: offsets)
        for session in doomed {
            try? await api.deleteSession(session.sessionId)
        }
    }
}

private struct SessionRow: View {
    let session: SessionRecord

    var body: some View {
        HStack(spacing: 14) {
            ScoreRing(score: session.score, size: 44)
            VStack(alignment: .leading, spacing: 2) {
                Text(session.drill.title).font(.headline)
                Text(session.startedAt, format: .dateTime.month().day().hour().minute())
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            if session.coaching != nil {
                Image(systemName: "sparkles").foregroundStyle(.tint)
            }
        }
    }
}

struct SessionDetailView: View {
    @Environment(APIClient.self) private var api
    let session: SessionRecord
    @State private var player: PlayableVideo?
    @State private var traceURL: URL?
    @State private var videoMessage: String?
    @State private var loadingVideo = false

    struct PlayableVideo: Identifiable {
        let url: URL
        var id: URL { url }
    }

    var body: some View {
        List {
            Section {
                VStack(spacing: 16) {
                    ScoreRing(score: session.score)
                    HStack(spacing: 32) {
                        if session.drill.countsPunches {
                            Stat(value: "\(session.punchCount)", label: "Punches")
                        }
                        Stat(value: "\(session.durationSeconds)s", label: "Duration")
                    }
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 8)
            }
            Section("What to work on") { FaultList(faults: session.faults) }
            CoachingSection(sessionId: session.sessionId, coaching: session.coaching)
            Section("Debug video") {
                Button {
                    Task { await openVideo() }
                } label: {
                    if loadingVideo {
                        ProgressView()
                    } else {
                        Label("Watch round video", systemImage: "play.rectangle")
                    }
                }
                .disabled(loadingVideo)
                if let traceURL {
                    ShareLink(item: traceURL) {
                        Label("Share analysis trace (JSON Lines)", systemImage: "square.and.arrow.up")
                    }
                }
                if let videoMessage {
                    Text(videoMessage).font(.footnote).foregroundStyle(.secondary)
                }
            }
        }
        .navigationTitle(session.drill.title)
        .navigationBarTitleDisplayMode(.inline)
        .fullScreenCover(item: $player) { video in
            VideoPlayerSheet(url: video.url)
        }
    }

    private func openVideo() async {
        loadingVideo = true
        defer { loadingVideo = false }
        do {
            if let playback = try await api.videoPlayback(sessionId: session.sessionId) {
                player = PlayableVideo(url: playback.url)
                traceURL = playback.traceUrl
                videoMessage = nil
            } else {
                videoMessage = "No video for this round. Videos are kept for 30 days."
            }
        } catch {
            videoMessage = error.localizedDescription
        }
    }
}
