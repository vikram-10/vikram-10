import SwiftUI
import LiftCore

struct StartWorkoutView: View {
    @Environment(WorkoutController.self) private var controller
    @State private var showVoice = false

    private var context: ConnectivityMessage.WatchContext { controller.connectivity.watchContext }

    var body: some View {
        ScrollView {
            VStack(spacing: DS.Space.sm) {
                Text("Spotter")
                    .font(DS.WatchType.title)

                Text(context.suggestions.isEmpty ? "Say a lift to begin" : "\(context.suggestions.count) lifts ready")
                    .font(DS.WatchType.caption)
                    .foregroundStyle(context.suggestions.isEmpty ? AnyShapeStyle(.secondary) : AnyShapeStyle(DS.Palette.suggestion))

                MicButton { showVoice = true }
                    .handGestureShortcut(.primaryAction)

                Button { controller.start() } label: {
                    Text("Start")
                        .font(DS.WatchType.body.weight(.semibold))
                        .frame(maxWidth: .infinity, minHeight: 38)
                }
                .buttonStyle(.bordered)

                ForEach(context.routines) { routine in
                    Button { controller.start(routine: routine) } label: {
                        VStack(alignment: .leading, spacing: 1) {
                            Text(routine.name).font(DS.WatchType.body.weight(.semibold))
                            Text("\(routine.items.count) exercises")
                                .font(DS.WatchType.caption)
                                .foregroundStyle(.secondary)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .buttonStyle(.bordered)
                }
            }
            .padding(.horizontal, DS.Space.xs)
        }
        .sheet(isPresented: $showVoice) {
            NavigationStack { VoiceSetEntryView() }
        }
    }
}
