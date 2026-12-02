import SwiftUI

struct NutritionView: View {
    @Environment(NutritionController.self) private var nutrition
    @State private var inputText = ""
    @State private var showInput = false

    var body: some View {
        ScrollView {
            VStack(spacing: 14) {
                // Summary ring
                NutritionRingView(
                    calories: nutrition.dailyTotals.calories,
                    goal: nutrition.dailyTotals.calorieGoal,
                    protein: nutrition.dailyTotals.proteinG,
                    proteinGoal: nutrition.dailyTotals.proteinGoal
                )

                // Log food button
                Button {
                    showInput = true
                } label: {
                    Label("Log Food", systemImage: "mic.fill")
                        .font(.subheadline)
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .tint(.orange)

                // Today's log
                if !nutrition.entries.isEmpty {
                    VStack(spacing: 6) {
                        ForEach(nutrition.entries.reversed()) { entry in
                            EntryRow(entry: entry)
                        }
                    }
                }
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
        }
        .navigationTitle("Nutrition")
        .sheet(isPresented: $showInput) {
            FoodInputView { text in
                nutrition.logFood(text)
                showInput = false
            }
        }
    }
}

private struct NutritionRingView: View {
    let calories: Double
    let goal: Double
    let protein: Double
    let proteinGoal: Double

    var calorieProgress: Double { goal > 0 ? min(1, calories / goal) : 0 }

    var body: some View {
        VStack(spacing: 4) {
            ZStack {
                Circle()
                    .stroke(Color.orange.opacity(0.2), lineWidth: 6)
                Circle()
                    .trim(from: 0, to: calorieProgress)
                    .stroke(Color.orange, style: StrokeStyle(lineWidth: 6, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                    .animation(.easeOut, value: calorieProgress)
                VStack(spacing: 0) {
                    Text("\(Int(calories))")
                        .font(.system(size: 22, weight: .bold, design: .rounded))
                    Text("kcal")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
            }
            .frame(width: 70, height: 70)

            HStack(spacing: 12) {
                MacroChip(label: "Protein", value: protein, color: .blue)
            }
        }
    }
}

private struct MacroChip: View {
    let label: String
    let value: Double
    let color: Color
    var body: some View {
        VStack(spacing: 1) {
            Text("\(Int(value))g")
                .font(.system(size: 13, weight: .bold, design: .rounded))
                .foregroundStyle(color)
            Text(label).font(.caption2).foregroundStyle(.secondary)
        }
    }
}

private struct EntryRow: View {
    let entry: NutritionEntry
    var body: some View {
        HStack {
            VStack(alignment: .leading, spacing: 1) {
                Text(entry.description)
                    .font(.caption.bold())
                    .lineLimit(1)
                if let cal = entry.calories {
                    Text("\(Int(cal)) kcal · \(Int(entry.proteinG ?? 0))g protein")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                } else {
                    Text("Calculating…")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
            }
            Spacer()
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 5)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 8))
    }
}

private struct FoodInputView: View {
    let onSubmit: (String) -> Void
    @State private var text = ""

    var body: some View {
        VStack(spacing: 12) {
            Text("What did you eat?")
                .font(.headline)

            TextField("e.g. chicken and rice", text: $text)
                .submitLabel(.done)
                .onSubmit { submit() }

            Button("Log") { submit() }
                .buttonStyle(.borderedProminent)
                .tint(.orange)
                .disabled(text.trimmingCharacters(in: .whitespaces).isEmpty)
        }
        .padding()
    }

    private func submit() {
        let trimmed = text.trimmingCharacters(in: .whitespaces)
        guard !trimmed.isEmpty else { return }
        onSubmit(trimmed)
    }
}
