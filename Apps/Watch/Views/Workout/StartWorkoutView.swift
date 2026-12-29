import SwiftUI
import LiftCore

struct StartWorkoutView: View {
    @Environment(WorkoutController.self) private var controller

    var body: some View {
        @Bindable var controller = controller
        ScrollView {
            VStack(spacing: DS.Space.sm) {
                VStack(spacing: 2) {
                    Text("Say a lift to start").font(DS.WatchType.title)
                    Text("“bench 185”").font(DS.WatchType.body).foregroundStyle(.secondary)
                }
                .multilineTextAlignment(.center)
                .padding(.vertical, DS.Space.sm)

                MicButton("Speak") { controller.wantsMic = true }
                    .handGestureShortcut(.primaryAction)

                ForEach(controller.flow.routines) { routine in
                    Button { controller.start(routine: routine) } label: {
                        VStack(alignment: .leading, spacing: 1) {
                            Text(routine.name).font(DS.WatchType.body.weight(.semibold))
                            Text("\(routine.items.count) \(routine.items.count == 1 ? "exercise" : "exercises")")
                                .font(DS.WatchType.caption)
                                .foregroundStyle(.secondary)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal, DS.Space.sm)
                    }
                    .buttonStyle(.bordered)
                }

                Button { controller.start() } label: {
                    Text("Start without a plan")
                        .font(DS.WatchType.label)
                        .frame(maxWidth: .infinity, minHeight: 28)
                }
                .buttonStyle(.bordered)
            }
            .padding(.horizontal, DS.Space.xs)
        }
        .glow(DS.Fill.coral)
        .navigationTitle("Spotter")
        .navigationBarTitleDisplayMode(.inline)
        .sheet(isPresented: $controller.wantsMic) {
            NavigationStack { VoiceSetEntryView() }
        }
    }
}
