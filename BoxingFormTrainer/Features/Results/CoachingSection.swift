import SwiftUI

/// Shows AI coaching for a saved session, fetching it on request.
struct CoachingSection: View {
    @Environment(APIClient.self) private var api
    let sessionId: String?
    @State var coaching: Coaching?
    @State private var loading = false
    @State private var error: String?

    var body: some View {
        Section {
            if let coaching {
                Text(coaching.text)
                    .font(.body)
                    .textSelection(.enabled)
            } else if loading {
                HStack(spacing: 12) {
                    ProgressView()
                    Text("Your coach is reviewing the round…").foregroundStyle(.secondary)
                }
            } else {
                Button {
                    Task { await load() }
                } label: {
                    Label("Get coaching on this round", systemImage: "sparkles")
                }
                .disabled(sessionId == nil)
                if let error {
                    Text(error).font(.footnote).foregroundStyle(.red)
                }
            }
        } header: {
            Text("Coach's notes")
        } footer: {
            if coaching == nil {
                Text("Uses your measurements and recent sessions. The coach never sees video.")
            }
        }
    }

    private func load() async {
        guard let sessionId else { return }
        loading = true
        error = nil
        defer { loading = false }
        do {
            coaching = try await api.coaching(for: sessionId)
        } catch {
            self.error = error.localizedDescription
        }
    }
}
