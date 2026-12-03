import SwiftUI

/// Stance and experience settings, sign out, and account deletion.
struct ProfileView: View {
    @Environment(APIClient.self) private var api
    @Environment(AuthStore.self) private var auth
    @AppStorage("stance") private var stance = Stance.orthodox
    @AppStorage(DebugSettings.saveVideosKey) private var saveVideos = DebugSettings.saveVideosDefault
    @State private var profile: Profile?
    @State private var experience = ExperienceLevel.brandNew
    @State private var error: String?
    @State private var confirmingDelete = false
    @State private var deleting = false

    var body: some View {
        NavigationStack {
            Form {
                if let email = profile?.email {
                    Section("Account") { Text(email) }
                }
                Section {
                    Picker("Stance", selection: $stance) {
                        ForEach(Stance.allCases) { Text($0.title).tag($0) }
                    }
                    Picker("Experience", selection: $experience) {
                        ForEach(ExperienceLevel.allCases) { Text($0.title).tag($0) }
                    }
                } header: {
                    Text("Your boxing")
                } footer: {
                    Text("Your coach uses these to pitch feedback at the right level.")
                }
                Section {
                    Toggle("Save round videos", isOn: $saveVideos)
                } header: {
                    Text("Testing")
                } footer: {
                    Text("Uploads each round's video so it can be watched back from History. Videos are private to your account and deleted after 30 days.")
                }
                if let error {
                    Section { Text(error).foregroundStyle(.red) }
                }
                Section {
                    Button("Sign out") { Task { await auth.signOut() } }
                    Button("Delete account", role: .destructive) { confirmingDelete = true }
                        .disabled(deleting)
                }
            }
            .navigationTitle("Profile")
            .task { await load() }
            .onChange(of: stance) { _, value in Task { await save(ProfileUpdate(stance: value)) } }
            .onChange(of: experience) { _, value in Task { await save(ProfileUpdate(experience: value)) } }
            .confirmationDialog(
                "Delete your account?",
                isPresented: $confirmingDelete,
                titleVisibility: .visible
            ) {
                Button("Delete account and all sessions", role: .destructive) {
                    Task { await deleteAccount() }
                }
            } message: {
                Text("This permanently removes your account and every saved session. It can't be undone.")
            }
        }
    }

    private func load() async {
        do {
            let loaded = try await api.profile()
            profile = loaded
            if let value = loaded.stance { stance = value }
            if let value = loaded.experience { experience = value }
            error = nil
        } catch {
            self.error = error.localizedDescription
        }
    }

    private func save(_ update: ProfileUpdate) async {
        // Skip the echo of values that just came from the server.
        guard profile != nil,
              update.stance.map({ $0 != profile?.stance }) ?? true,
              update.experience.map({ $0 != profile?.experience }) ?? true
        else { return }
        do {
            profile = try await api.updateProfile(update)
            error = nil
        } catch {
            self.error = error.localizedDescription
        }
    }

    private func deleteAccount() async {
        deleting = true
        defer { deleting = false }
        do {
            try await api.deleteAccount()
        } catch {
            self.error = error.localizedDescription
        }
    }
}
