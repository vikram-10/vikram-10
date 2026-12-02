import SwiftUI

struct TodayView: View {
    var body: some View {
        NavigationStack {
            ContentUnavailableView(
                "No Active Workout",
                systemImage: "figure.strengthtraining.traditional",
                description: Text("Start a workout from your Watch or tap the button below.")
            )
            .navigationTitle("Today")
            .toolbar {
                ToolbarItem(placement: .primaryAction) {
                    Button("Start Workout") {}
                        .disabled(true)
                }
            }
        }
    }
}
