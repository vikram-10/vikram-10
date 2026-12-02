import Foundation
import SwiftUI

struct NutritionEntry: Identifiable {
    let id: String
    let description: String
    let loggedAt: Date
    var calories: Double?
    var proteinG: Double?
    var carbsG: Double?
    var fatG: Double?
}

@Observable @MainActor
final class NutritionController {
    private(set) var entries: [NutritionEntry] = []
    private(set) var dailyTotals: ConnectivityMessage.DailyNutrition = ConnectivityMessage.DailyNutrition()
    private(set) var isSending = false

    private let connectivity = WatchConnectivityService.shared

    init() {
        NotificationCenter.default.addObserver(
            forName: .nutritionMacrosReceived,
            object: nil,
            queue: .main
        ) { [weak self] note in
            let result = note.object as? ConnectivityMessage.NutritionLogged
            Task { @MainActor [weak self] in
                guard let self, let result else { return }
                self.applyMacros(result)
            }
        }
    }

    func logFood(_ description: String) {
        guard !description.trimmingCharacters(in: .whitespaces).isEmpty else { return }
        isSending = true
        let entry = NutritionEntry(
            id: UUID().uuidString,
            description: description,
            loggedAt: Date()
        )
        entries.append(entry)
        let message = ConnectivityMessage.NutritionLogged(
            uuid: entry.id,
            description: description,
            loggedAt: entry.loggedAt,
            calories: nil, proteinG: nil, carbsG: nil, fatG: nil
        )
        connectivity.send(message)
        isSending = false
    }

    private func applyMacros(_ result: ConnectivityMessage.NutritionLogged) {
        guard let idx = entries.firstIndex(where: { $0.id == result.uuid }) else { return }
        entries[idx].calories = result.calories
        entries[idx].proteinG = result.proteinG
        entries[idx].carbsG = result.carbsG
        entries[idx].fatG = result.fatG
        recomputeTotals()
    }

    private func recomputeTotals() {
        var d = ConnectivityMessage.DailyNutrition()
        let goals = connectivity.watchContext.dailyNutrition
        d.calorieGoal = goals.calorieGoal
        d.proteinGoal = goals.proteinGoal
        for e in entries {
            d.calories += e.calories ?? 0
            d.proteinG += e.proteinG ?? 0
            d.carbsG += e.carbsG ?? 0
            d.fatG += e.fatG ?? 0
        }
        dailyTotals = d
    }

    func syncFromContext() {
        let ctx = connectivity.watchContext.dailyNutrition
        dailyTotals.calorieGoal = ctx.calorieGoal
        dailyTotals.proteinGoal = ctx.proteinGoal
    }
}
