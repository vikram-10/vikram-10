import SwiftUI
import SwiftData
import LiftData
import LiftCore

struct SettingsView: View {
    @Query private var allPrefs: [UserPrefs]
    @Environment(\.modelContext) private var context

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

                Section("About") {
                    LabeledContent("Version", value: "0.1.0 (M1)")
                }
            }
            .navigationTitle("Settings")
        }
    }
}
