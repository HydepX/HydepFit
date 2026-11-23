import SwiftUI

struct WorkoutDayProgressView: View {
    @Environment(\.fitnessTheme) private var theme
    let progress: WorkoutDayProgress
    var title = "ПРОГРЕСС ДНЯ"
    var overHero = false

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            FitnessEyebrow(title, overHero: overHero)
            Meter(fraction: progress.fraction, height: 5, isHero: overHero)
                .accessibilityHidden(true)
            HStack(alignment: .top, spacing: 12) {
                tally("Выполнено", exercises: progress.completedExercises, sets: progress.completedSets, id: "workoutCompleted")
                tally("Осталось", exercises: progress.remainingExercises, sets: progress.remainingSets, id: "workoutRemaining")
            }
        }
    }

    private func tally(_ title: String, exercises: Int, sets: Int, id: String) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(title).fitnessFont(12).foregroundStyle(overHero ? FitnessTheme.heroLabel : theme.softText)
            Text(verbatim: "\(exercises) упр. · \(sets) подх.")
                .fitnessFont(14, weight: .semibold)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityIdentifier(id)
                .accessibilityLabel("\(title): \(exercises) упражнений, \(sets) подходов")
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
