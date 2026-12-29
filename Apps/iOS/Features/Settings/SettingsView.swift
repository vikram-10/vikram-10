import SwiftUI
import SwiftData
import LiftData
import LiftCore

struct SettingsView: View {
    @Query private var allPrefs: [UserPrefs]
    @Environment(\.modelContext) private var context
    @Environment(StepReminderService.self) private var stepService
    @Environment(GymMonitor.self) private var gymMonitor

    @State private var backend: AIBackend = AI.backend
    @State private var testState: TestState = .idle
    @State private var testMessage: String?

    private enum TestState { case idle, running, ok, failed }

    private var aiFooter: String {
        switch backend {
        case .anthropic:
            "Estimates macros, and names machines you describe when the guesser is set to Cloud. The key is stored in the Keychain. Your weights, reps and health data are never sent."
        case .bedrock:
            "Uses your AWS account for the same two jobs. Credentials are stored in the Keychain. Requires Anthropic model access to be enabled on the account."
        case .off:
            "Macro estimates are off. Nothing leaves your phone."
        }
    }

    private var appVersion: String {
        let v = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "?"
        let b = Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "?"
        return "\(v) (\(b))"
    }

    private func testConnection() async {
        testState = .running
        testMessage = nil
        guard let provider = AI.current else {
            testState = .failed; testMessage = "No provider selected."; return
        }
        guard provider.isConfigured else {
            testState = .failed; testMessage = "Add a key first."; return
        }
        do {
            let reply = try await provider.invoke(
                prompt: "Reply with exactly: ok",
                systemPrompt: "You are a connectivity probe. Reply with one word."
            )
            testState = reply.isEmpty ? .failed : .ok
            if reply.isEmpty { testMessage = "Empty response." }
        } catch {
            testState = .failed
            testMessage = error.localizedDescription
        }
    }

    private var prefs: UserPrefs {
        if let p = allPrefs.first { return p }
        let p = UserPrefs()
        context.insert(p)
        return p
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Units") {
                    Picker("Weight Units", selection: Binding(
                        get: { prefs.unitsEnum },
                        set: { prefs.unitsEnum = $0; prefs.modifiedAt = Date() }
                    )) {
                        ForEach(Units.allCases, id: \.self) { u in
                            Text(u.symbol.uppercased()).tag(u)
                        }
                    }
                    .pickerStyle(.segmented)
                }

                Section("Rest Timer") {
                    Stepper("Default Rest: \(prefs.defaultRestSeconds)s",
                            value: Binding(
                                get: { prefs.defaultRestSeconds },
                                set: { prefs.defaultRestSeconds = $0; prefs.modifiedAt = Date() }
                            ),
                            in: 30...300, step: 15)
                }

                Section("Machine Guesser") {
                    Picker("Mode", selection: Binding(
                        get: { prefs.guesserModeEnum },
                        set: { prefs.guesserModeEnum = $0; prefs.modifiedAt = Date() }
                    )) {
                        Text("On-device (Apple Intelligence)").tag(UserPrefs.GuesserMode.ondevice)
                        Text("Cloud (Claude API)").tag(UserPrefs.GuesserMode.cloud)
                        Text("Off").tag(UserPrefs.GuesserMode.off)
                    }
                }

                Section(header: Text("Steps"), footer: Text("Spotter nudges you only when you're behind pace, at most once every two hours, and never before noon.")) {
                    Stepper("Daily Goal: \(stepService.dailyGoal)",
                            value: Binding(get: { stepService.dailyGoal },
                                           set: { stepService.dailyGoal = $0 }),
                            in: 2000...25000, step: 500)
                    Toggle("Walk Reminders", isOn: Binding(
                        get: { stepService.remindersEnabled },
                        set: { stepService.remindersEnabled = $0 }))
                    LabeledContent("Today", value: "\(stepService.todaySteps) steps")
                }

                Section(header: Text("Gym"), footer: Text("Spotter offers to start a workout when you arrive. Only the gym coordinate is stored, on this device.")) {
                    Toggle("Arrival Prompt", isOn: Binding(
                        get: { gymMonitor.isEnabled },
                        set: { gymMonitor.isEnabled = $0 }))
                    Button("Set Current Location as Gym") {
                        gymMonitor.setCurrentLocationAsGym()
                    }
                    .disabled(!gymMonitor.isEnabled || gymMonitor.isLocating)
                    if gymMonitor.isLocating { ProgressView() }
                    if let problem = gymMonitor.problem {
                        Text(problem).font(.caption).foregroundStyle(DS.Palette.destructive)
                    }
                    if GymMonitor.saved != nil {
                        LabeledContent("Status", value: gymMonitor.isMonitoring ? "Monitoring" : "Saved")
                    }
                }

                Section(header: Text("AI"),
                        footer: Text(aiFooter)) {
                    Picker("Provider", selection: $backend) {
                        ForEach(AIBackend.allCases) { b in Text(b.label).tag(b) }
                    }
                    .onChange(of: backend) { _, b in AI.backend = b }

                    switch backend {
                    case .anthropic:
                        SecureCredentialField(label: "API Key", key: .anthropicAPIKey)
                    case .bedrock:
                        SecureCredentialField(label: "Access Key ID", key: .awsAccessKeyID)
                        SecureCredentialField(label: "Secret Access Key", key: .awsSecretAccessKey)
                        SecureCredentialField(label: "Session Token", key: .awsSessionToken)
                    case .off:
                        EmptyView()
                    }

                    if backend != .off {
                        Button {
                            Task { await testConnection() }
                        } label: {
                            HStack {
                                Text("Test Connection")
                                Spacer()
                                switch testState {
                                case .idle: EmptyView()
                                case .running: ProgressView()
                                case .ok:
                                    Image(systemName: "checkmark.circle.fill")
                                        .foregroundStyle(DS.Palette.accent)
                                case .failed:
                                    Image(systemName: "xmark.circle.fill")
                                        .foregroundStyle(DS.Palette.destructive)
                                }
                            }
                        }
                        if case .failed = testState, let msg = testMessage {
                            Text(msg)
                                .font(.caption)
                                .foregroundStyle(DS.Palette.destructive)
                        }
                    }
                }

                ExportSection()

                Section("About") {
                    LabeledContent("Version", value: appVersion)
                }
            }
            .warmBackground()
            .navigationTitle("Settings")
        }
    }
}

/// Writes straight to the Keychain. Shows a masked form of an existing key
/// so you can tell one is set without it being readable over your shoulder.
private struct SecureCredentialField: View {
    let label: String
    let key: KeychainStore.Key

    @State private var value = ""
    @State private var editing = false

    var body: some View {
        HStack {
            Text(label).foregroundStyle(.secondary)
            Spacer()
            if editing || KeychainStore.get(key) == nil {
                SecureField("Not set", text: $value)
                    .multilineTextAlignment(.trailing)
                    .submitLabel(.done)
                    .onSubmit(save)
                    .onChange(of: value) { _, v in KeychainStore.set(v, for: key) }
            } else {
                Button {
                    value = ""
                    editing = true
                } label: {
                    Text(KeychainStore.masked(key) ?? "••••")
                        .foregroundStyle(.secondary)
                        .monospaced()
                }
            }
        }
    }

    private func save() {
        KeychainStore.set(value, for: key)
        editing = false
    }
}
