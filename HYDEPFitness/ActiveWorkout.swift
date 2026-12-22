import AVFoundation
import SwiftUI
import UIKit

struct ActiveWorkout: View {
    let store: FitnessStore
    let workout: WorkoutSession
    let close: () -> Void
    let didFinish: (WorkoutSession) -> Void
    @State private var audio: AVAudioPlayer?

    var body: some View {
        Group {
            if workout.isResting {
                RestScreen(
                    store: store, workout: workout,
                    skip: { finishRest(expired: false) }, expire: { finishRest(expired: true) }
                )
                .id(workout.index)
            } else if let item = workout.exercise {
                ExerciseScreen(store: store, workout: workout, item: item, close: close, didFinish: didFinish)
                    .id(item.id)
            }
        }
        .onChange(of: store.settings.awake, initial: true) { _, awake in
            UIApplication.shared.isIdleTimerDisabled = awake
        }
        .onDisappear { UIApplication.shared.isIdleTimerDisabled = false }
    }

    private func finishRest(expired: Bool) {
        guard let updated = store.endWorkoutRest(workout, expired: expired) else { return }
        if expired {
            if store.settings.vibration { UINotificationFeedbackGenerator().notificationOccurred(.success) }
            if store.settings.sounds, let url = Bundle.main.url(forResource: "Rest", withExtension: "wav") {
                audio = try? AVAudioPlayer(contentsOf: url)
                audio?.play()
            }
        }
        if updated.finished != nil { didFinish(updated) }
    }
}

private struct ExerciseScreen: View {
    let store: FitnessStore
    let workout: WorkoutSession
    let item: ExercisePrescription
    let close: () -> Void
    let didFinish: (WorkoutSession) -> Void

    @State private var kilograms = ""
    @State private var repetitions = ""
    @State private var editing: CompletedSet?
    @State private var confirmNext = false
    @State private var inputError: String?

    var body: some View {
        let details = store.plan.exercises.first { $0.id == item.exerciseID }
        let daySets = store.sets(for: workout)
        let sets = daySets.filter { $0.item == item.id }
        let final = workout.index == workout.day.items.count - 1
        FitnessScroll {
            HStack {
                FitnessBack(close: true, label: "К плану дня", action: close)
                Spacer()
                FitnessPill("\(workout.index + 1)/\(workout.day.items.count)")
                Spacer()
                FitnessPill(item.block)
            }

            WorkoutDayProgressView(progress: WorkoutDayProgress(day: workout.day, sets: daySets))
                .padding(.top, 12)

            if let media = details?.animation {
                ExercisePicture(media: media, animated: true)
                    .frame(height: 310)
                    .clipShape(RoundedRectangle(cornerRadius: 25))
                    .padding(.vertical, 18)
            }

            FitnessEyebrow(workout.day.month == .second ? workout.day.label : item.block)
                .padding(.top, details?.media == nil ? 18 : 0)
            Text(item.name).fitnessFont(25, weight: .bold)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 12).padding(.bottom, 15)
                .accessibilityIdentifier("exerciseName")

            HStack {
                FitnessPill("\(item.sets) подх.")
                Spacer(minLength: 4)
                FitnessPill(item.reps)
                Spacer(minLength: 4)
                FitnessPill(item.weight == "—" ? "— кг" : item.plannedWeight)
            }

            if workout.day.month == .second {
                technique(details)
            }

            TimelineView(.periodic(from: .now, by: 0.25)) { context in
                WorkoutClock(seconds: workout.elapsed(at: context.date), size: 68)
                    .accessibilityIdentifier("exerciseClock")
            }
            .padding(.vertical, 22)
            HStack(spacing: 8) {
                FitnessButton(clockAction) { store.toggleWorkoutClock(workout) }
                    .accessibilityIdentifier("toggleExerciseClock")
                Spacer(minLength: 0)
                FitnessButton("↺ Сброс") { store.resetWorkoutClock(workout) }
                    .accessibilityIdentifier("resetExerciseClock")
                Spacer(minLength: 0)
                FitnessButton("Отдых") { store.startManualRest(workout) }
            }
            setCard(sets)
                .padding(.vertical, 12)

            HStack(spacing: 8) {
                FitnessButton("← Назад") { store.moveWorkout(workout, by: -1) }
                    .disabled(workout.index == 0)
                    .accessibilityIdentifier("previousExercise")
                Spacer(minLength: 2)
                FitnessButton(final ? "Завершить тренировку" : "Далее →") {
                    finishFitnessInput()
                    if sets.count < item.sets { confirmNext = true }
                    else { advance(final: final) }
                }
                .accessibilityIdentifier("nextExercise")
            }
            if workout.day.month == .first {
                FitnessNote((details?.tip ?? item.instruction ?? "Следи за техникой выполнения.") +
                            " Каждый подход сохраняется отдельно. После сохранения автоматически запускается отдых, если он предусмотрен.")
                    .padding(.top, 14)
            }
        }
        .onAppear { defaultInputs(sets.last) }
        .sheet(item: $editing) { SetEditor(store: store, set: $0, item: item) }
        .alert(final ? "Завершить тренировку?" : "Перейти дальше?", isPresented: $confirmNext) {
            Button("Отмена", role: .cancel) {}
            Button(final ? "Завершить" : "Перейти дальше") { advance(final: final) }
        } message: {
            Text("Сохранено \(sets.count) из \(item.sets) подходов.")
        }
    }

    private func technique(_ details: Exercise?) -> some View {
        FitnessCard {
            Text(item.instruction ?? details?.tip ?? "Двигайся плавно, дыши свободно.")
                .fixedSize(horizontal: false, vertical: true)
            if item.restSeconds > 0 {
                FitnessNote("Отдых · " + item.rest + " или дольше по самочувствию").padding(.top, 8)
            }
            if let weight = store.lastWorkingWeight(for: item, before: workout) {
                FitnessNote("В прошлый раз · \(weightInputText(weight)) кг. Выбирай вес по самочувствию.")
                    .padding(.top, 8)
            }
            if details?.media == nil, let url = details?.link {
                Link("Посмотреть технику в интернете ↗", destination: url)
                    .padding(.top, 12)
            }
        }
        .padding(.top, 12)
    }

    private var clockAction: String {
        if workout.clockStarted != nil { return "Пауза" }
        if workout.paused { return "▶ Продолжить" }
        return "▶ Таймер"
    }

    private func setCard(_ sets: [CompletedSet]) -> some View {
        let allSaved = sets.count >= item.sets
        return FitnessCard {
            HStack {
                Text("Подходы · \(sets.count)/\(item.sets)").bold()
                Spacer()
                FitnessPill(allSaved ? "Все сохранены" : "Подход \(sets.count + 1)")
            }
            WorkoutSetList(item: item, sets: sets, edit: { editing = $0 })
                .padding(.vertical, 12)

            SetFields(item: item, kilograms: $kilograms, repetitions: $repetitions, identifier: "set")
            if let inputError {
                InlineError(inputError).padding(.top, 8)
            }
            FitnessButton(allSaved ? "＋ Дополнительный подход" : "✓ Сохранить подход \(sets.count + 1)", appearance: .primary, wide: true, action: save)
                .accessibilityIdentifier("saveSet")
                .padding(.top, 14)
        }
    }

    private func defaultInputs(_ previous: CompletedSet?) {
        kilograms = previous?.kilograms.map(weightInputText) ?? ""
        repetitions = previous?.repetitions.map(String.init) ?? ""
    }

    private func save() {
        guard let inputs = SetInputs(kilograms: kilograms, repetitions: repetitions) else {
            inputError = "Укажи вес или \(item.isTimed ? "время в секундах" : "число повторений")."
            return
        }
        inputError = nil
        if store.record(workout, kilograms: inputs.kilograms, repetitions: inputs.repetitions) {
            finishFitnessInput()
        }
    }

    private func advance(final: Bool) {
        if final {
            if let value = store.finishWorkout(workout) { didFinish(value) }
        } else {
            store.moveWorkout(workout, by: 1)
        }
    }
}

private struct RestScreen: View {
    @Environment(\.fitnessTheme) private var theme
    @Environment(\.scenePhase) private var scenePhase
    let store: FitnessStore
    let workout: WorkoutSession
    let skip: () -> Void
    let expire: () -> Void

    var body: some View {
        let daySets = store.sets(for: workout)
        FitnessScroll {
            HStack {
                FitnessBack(close: true, label: "Закончить отдых", action: skip)
                Spacer()
                FitnessPill("Восстановление")
            }
            WorkoutDayProgressView(progress: WorkoutDayProgress(day: workout.day, sets: daySets))
                .padding(.top, 12)
            VStack(spacing: 0) {
                FitnessEyebrow(workout.manualRest == true ? "ОТДЫХ МЕЖДУ ПОДХОДАМИ" : "АВТОМАТИЧЕСКИЙ ОТДЫХ")
                Text("Отдыхай").fitnessFont(28, weight: .bold)
                    .padding(.top, 20).accessibilityIdentifier("restTitle")
                TimelineView(.periodic(from: .now, by: 0.25)) { context in
                    let remaining = workout.remaining(at: context.date)
                    WorkoutClock(seconds: remaining, size: 90, countsDown: true)
                        .accessibilityIdentifier("restClock")
                        .onChange(of: remaining == 0 && workout.pausedRest == nil, initial: true) { _, finished in
                            if finished { expire() }
                        }
                }
                .padding(.vertical, 22)
                Text(workout.manualRest == true ? "Можно продолжить, когда будешь готов" : "Среднее из интервала отдыха по программе")
                    .multilineTextAlignment(.center).foregroundStyle(theme.softText)
                    .padding(.bottom, 14)
                HStack(spacing: 10) {
                    FitnessButton("+20 сек") { store.extendWorkoutRest(workout) }
                    FitnessButton("Пропустить →", appearance: .primary, action: skip)
                        .accessibilityIdentifier("skipRest")
                }
                FitnessButton(workout.pausedRest == nil ? "Пауза" : "Продолжить", wide: true) {
                    store.toggleWorkoutRest(workout)
                }
                .accessibilityIdentifier("pauseRest")
                .padding(.top, 14)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 24)
            if let upcoming = workout.exercise {
                let sets = daySets.filter { $0.item == upcoming.id }
                let sameExercise = workout.restPreviousIndex == workout.index || workout.manualRest == true ||
                    (workout.restPreviousIndex == nil && !sets.isEmpty)
                FitnessCard {
                    FitnessEyebrow(sameExercise ? "СЛЕДУЮЩИЙ ПОДХОД" : "СЛЕДУЮЩЕЕ УПРАЖНЕНИЕ")
                    Text(upcoming.name).fitnessFont(22, weight: .bold).padding(.vertical, 14)
                    if sameExercise {
                        WorkoutSetList(item: upcoming, sets: sets)
                    } else {
                        HStack {
                            FitnessPill(upcoming.reps)
                            Spacer()
                            FitnessPill(upcoming.plannedWeight)
                        }
                    }
                }
                .padding(.top, 12)
            }
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active, workout.pausedRest == nil, workout.remaining(at: .now) == 0 { expire() }
        }
    }
}

private struct WorkoutClock: View {
    let seconds: TimeInterval
    let size: CGFloat
    var countsDown = false

    var body: some View {
        let bounded = min(max(0, seconds), 359_999)
        let elapsed = Int(countsDown ? bounded.rounded(.up) : bounded.rounded(.down))
        Text(String(format: "%02d:%02d", elapsed / 60, elapsed % 60))
            .fitnessFont(size, weight: .heavy, tracking: -3)
            .monospacedDigit()
            .lineLimit(1).minimumScaleFactor(0.5)
            .frame(maxWidth: .infinity)
            .accessibilityAddTraits(.updatesFrequently)
    }
}

struct WorkoutSetList: View {
    @Environment(\.fitnessTheme) private var theme
    let item: ExercisePrescription
    let sets: [CompletedSet]
    var edit: ((CompletedSet) -> Void)?

    var body: some View {
        let numbers = Array(1...max(1, item.sets)) + sets.filter { $0.number > item.sets }.map(\.number)
        ForEach(numbers, id: \.self) { number in
            let saved = sets.first { $0.number == number }
            FitnessDivider()
            HStack(spacing: 11) {
                Text(saved == nil ? "\(number)" : "✓")
                    .fitnessFont(15, weight: .heavy)
                    .frame(width: 31, height: 31)
                    .background(saved == nil ? theme.number : theme.accent, in: RoundedRectangle(cornerRadius: 10))
                    .foregroundStyle(saved == nil ? theme.text : theme.onAccent)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 3) {
                    Text("Подход \(number)").bold()
                    FitnessNote(saved.map(summary) ?? "Не выполнен")
                        .accessibilityIdentifier("setSummary-\(number)")
                }
                Spacer(minLength: 0)
                if let saved, let edit {
                    FitnessButton("Изменить", compact: true) { edit(saved) }
                        .accessibilityLabel("Изменить подход \(number)")
                }
            }
            .padding(.vertical, 10)
        }
    }

    private func summary(_ set: CompletedSet) -> String {
        let weight = set.kilograms.map { fitnessNumber($0, digits: 2) + " кг" } ?? "Без веса"
        let reps = set.repetitions.map { "\($0) " + (item.isTimed ? "сек" : "повт.") } ?? "—"
        let time = set.date.formatted(.dateTime.hour(.twoDigits(amPM: .omitted)).minute(.twoDigits).locale(fitnessLocale))
        return "\(weight) · \(reps) · \(time)"
    }
}

private struct SetInputs {
    let kilograms: Double?
    let repetitions: Int?

    init?(kilograms: String, repetitions: String) {
        let weight = decimal(kilograms)
        let count = Int(repetitions.trimmingCharacters(in: .whitespaces))
        guard (kilograms.isEmpty || (weight ?? -1) >= 0),
              (repetitions.isEmpty || (count ?? -1) >= 0),
              weight != nil || count != nil else { return nil }
        self.kilograms = weight
        self.repetitions = count
    }
}

private struct SetFields: View {
    let item: ExercisePrescription
    @Binding var kilograms: String
    @Binding var repetitions: String
    let identifier: String

    var body: some View {
        FitnessGrid {
            SetValueField(title: "Вес гантели, кг", text: $kilograms, presets: item.weightOptions.map(weightInputText),
                          keyboard: .decimalPad, identifier: identifier + "Weight")
            SetValueField(title: item.isTimed ? "Время, сек" : "Повторения", text: $repetitions,
                          presets: item.repetitionOptions.map(String.init), keyboard: .numberPad, identifier: identifier + "Reps")
        }
    }
}

private struct SetValueField: View {
    let title: String
    @Binding var text: String
    let presets: [String]
    let keyboard: UIKeyboardType
    let identifier: String
    @State private var manual = false

    private enum Choice: Hashable { case preset(String), manual }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            if !presets.isEmpty {
                FitnessSelect(title: title, selection: selection, options: options)
                    .menuOrder(.fixed)
                    .accessibilityIdentifier(identifier + "Choices")
            }
            if presets.isEmpty || usesManualEntry {
                FitnessInput(title: title, text: $text, placeholder: "0", keyboard: keyboard, showLabel: presets.isEmpty)
                    .accessibilityIdentifier(identifier)
            }
        }
    }

    private var usesManualEntry: Bool { manual || (!text.isEmpty && !presets.contains(text)) }

    private var options: [(value: Choice?, label: String)] {
        var choices: [(Choice?, String)] = [(.manual, "Ввести вручную")]
        choices += presets.map { (.preset($0), $0) }
        if usesManualEntry || !text.isEmpty { choices.append((nil, "Очистить")) }
        return choices
    }

    private var selection: Binding<Choice?> {
        Binding(get: {
            if usesManualEntry { return .manual }
            return text.isEmpty ? nil : .preset(text)
        }, set: { choice in
            switch choice {
            case .preset(let value):
                text = value
                manual = false
            case .manual:
                manual = true
            case nil:
                text = ""
                manual = false
            }
        })
    }
}

private func weightInputText(_ weight: Double) -> String {
    let value = String(weight)
    return value.hasSuffix(".0") ? String(value.dropLast(2)) : value.replacingOccurrences(of: ".", with: ",")
}

struct SetEditor: View {
    let store: FitnessStore
    let set: CompletedSet
    let item: ExercisePrescription

    @State private var kilograms = ""
    @State private var repetitions = ""
    @State private var inputError: String?
    @State private var confirmingRemoval = false
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        FitnessPanel(title: "Подход \(set.number)") {
            SetFields(item: item, kilograms: $kilograms, repetitions: $repetitions, identifier: "editSet")
            if let inputError { InlineError(inputError).padding(.top, 8) }
            FitnessButton("Сохранить", appearance: .primary, wide: true, action: save).padding(.top, 14)
            FitnessButton("Удалить подход", appearance: .danger, wide: true) {
                finishFitnessInput()
                confirmingRemoval = true
            }
            .padding(.top, 8)
        }
        .onAppear {
            kilograms = set.kilograms.map(weightInputText) ?? ""
            repetitions = set.repetitions.map(String.init) ?? ""
        }
        .alert("Удалить подход \(set.number)?", isPresented: $confirmingRemoval) {
            Button("Отмена", role: .cancel) {}
            Button("Удалить", role: .destructive) {
                if store.removeSet(set) { dismiss() }
            }
        }
    }

    private func save() {
        guard let inputs = SetInputs(kilograms: kilograms, repetitions: repetitions) else {
            inputError = "Укажи вес или \(item.isTimed ? "время в секундах" : "число повторений")."
            return
        }
        var updated = set
        updated.kilograms = inputs.kilograms
        updated.repetitions = inputs.repetitions
        if store.write(updated) { dismiss() }
    }
}
