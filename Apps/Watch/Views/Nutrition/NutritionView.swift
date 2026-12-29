import SwiftUI

struct NutritionView: View {
    @Environment(NutritionController.self) private var nutrition
    @State private var showInput = false

    private var totals: ConnectivityMessage.DailyNutrition { nutrition.dailyTotals }

    private var calorieProgress: Double {
        totals.calorieGoal > 0 ? totals.calories / totals.calorieGoal : 0
    }

    var body: some View {
        ScrollView {
            VStack(spacing: DS.Space.sm) {
                ZStack {
                    ProgressRing(progress: calorieProgress, tint: DS.Fill.mint, lineWidth: 6)
                    VStack(spacing: 0) {
                        Text("\(Int(totals.calories))")
                            .font(DS.WatchType.value)
                            .monospacedDigit()
                            .contentTransition(.numericText())
                        Text("kcal")
                            .font(DS.WatchType.caption)
                            .foregroundStyle(.secondary)
                    }
                }
                .frame(width: 92, height: 92)
                .animation(DS.Motion.standard, value: totals.calories)

                macros

                Button {
                    showInput = true
                } label: {
                    Label("Log Food", systemImage: "mic.fill")
                        .font(DS.WatchType.body.weight(.semibold))
                        .frame(maxWidth: .infinity, minHeight: 40)
                }
                .buttonStyle(.borderedProminent)
                .tint(DS.Fill.mint)
                .foregroundStyle(DS.Fill.ink)
                .handGestureShortcut(.primaryAction)

                if !nutrition.entries.isEmpty {
                    VStack(spacing: DS.Space.xs) {
                        ForEach(nutrition.entries.reversed()) { entry in
                            EntryRow(entry: entry)
                                .transition(.move(edge: .top).combined(with: .opacity))
                        }
                    }
                    .animation(DS.Motion.standard, value: nutrition.entries.count)
                }
            }
            .padding(.horizontal, DS.Space.xs)
        }
        .glow(DS.Fill.mint)
        .navigationTitle("Food")
        .navigationBarTitleDisplayMode(.inline)
        .sheet(isPresented: $showInput) {
            FoodInputView { text in
                nutrition.logFood(text)
                showInput = false
            }
        }
    }

    private var macros: some View {
        HStack(spacing: DS.Space.sm) {
            macro("\(Int(totals.proteinG))g", "protein", DS.Palette.suggestion)
            macro("\(Int(totals.carbsG))g", "carbs", DS.Palette.accent)
            macro("\(Int(totals.fatG))g", "fat", DS.Palette.caution)
        }
    }

    private func macro(_ value: String, _ label: String, _ tint: Color) -> some View {
        VStack(spacing: 0) {
            Text(value)
                .font(.system(size: 14, weight: .bold, design: .rounded))
                .monospacedDigit()
                .foregroundStyle(tint)
                .contentTransition(.numericText())
            Text(label)
                .font(DS.WatchType.caption)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
    }
}

private struct EntryRow: View {
    let entry: NutritionEntry

    var body: some View {
        HStack(spacing: DS.Space.xs) {
            VStack(alignment: .leading, spacing: 1) {
                Text(entry.description)
                    .font(DS.WatchType.caption.weight(.semibold))
                    .lineLimit(1)
                if let cal = entry.calories {
                    Text("\(Int(cal)) kcal · \(Int(entry.proteinG ?? 0))g protein")
                        .font(DS.WatchType.caption)
                        .foregroundStyle(.secondary)
                } else {
                    HStack(spacing: 3) {
                        ProgressView().scaleEffect(0.5).frame(width: 10, height: 10)
                        Text("calculating")
                            .font(DS.WatchType.caption)
                            .foregroundStyle(.secondary)
                    }
                }
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, DS.Space.sm)
        .padding(.vertical, DS.Space.xs)
        .background(DS.Surface.card, in: RoundedRectangle(cornerRadius: DS.Radius.sm))
    }
}

/// Dictation entry. Focusing on appear opens the system input sheet straight
/// away, so logging food is one tap plus speaking.
private struct FoodInputView: View {
    let onSubmit: (String) -> Void
    @State private var text = ""
    @FocusState private var focused: Bool

    var body: some View {
        ScrollView {
            VStack(spacing: DS.Space.sm) {
                Image(systemName: "fork.knife")
                    .font(.system(size: 22))
                    .foregroundStyle(DS.Palette.nutrition)

                Text("What did you eat?")
                    .font(DS.WatchType.label)
                    .foregroundStyle(.secondary)

                TextField("chicken and rice, 400g", text: $text)
                    .focused($focused)
                    .submitLabel(.done)
                    .onSubmit(submit)

                Button(action: submit) {
                    Text("Log")
                        .font(DS.WatchType.body.weight(.semibold))
                        .frame(maxWidth: .infinity, minHeight: 40)
                }
                .buttonStyle(.borderedProminent)
                .tint(DS.Fill.mint)
                .foregroundStyle(DS.Fill.ink)
                .disabled(trimmed.isEmpty)
            }
            .padding(.horizontal, DS.Space.xs)
        }
        .onAppear { focused = true }
    }

    private var trimmed: String {
        text.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private func submit() {
        guard !trimmed.isEmpty else { return }
        onSubmit(trimmed)
    }
}
