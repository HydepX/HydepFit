import SwiftUI

struct TrainingView: View {
    let store: FitnessStore
    let showProgress: () -> Void
    @State private var route: Route

    private enum Route: Hashable {
        case schedule, day(Int), exercise, complete(String, endedEarly: Bool, WorkoutDayProgress)
    }

    init(store: FitnessStore, resumeOnLaunch: Bool, showProgress: @escaping () -> Void) {
        self.store = store
        self.showProgress = showProgress
        _route = State(initialValue: resumeOnLaunch && store.active != nil ? .exercise : .schedule)
    }

    var body: some View {
        Group {
            switch route {
            case .schedule:
                WorkoutSchedule(store: store, resume: { route = .exercise }, select: { route = .day($0) })
            case .day(let number):
                if let day = store.days.first(where: { $0.id == number }) {
                    DayDetail(store: store, day: day, goBack: { route = .schedule }, openWorkout: { route = .exercise })
                }
            case .exercise:
                if let active = store.active {
                    ActiveWorkout(
                        store: store, workout: active, close: { route = .day(active.day.id) },
                        didFinish: { finished in
                            let result = WorkoutDayProgress(day: finished.day, sets: store.sets(for: finished))
                            route = .complete(finished.day.label, endedEarly: finished.endedEarly == true, result)
                        }
                    )
                } else {
                    WorkoutSchedule(store: store, resume: { route = .exercise }, select: { route = .day($0) })
                }
            case .complete(let label, let endedEarly, let result):
                WorkoutComplete(day: label, endedEarly: endedEarly, result: result, progress: showProgress, schedule: { route = .schedule })
            }
        }
        .id(route)
    }
}

private struct WorkoutSchedule: View {
    @Environment(\.fitnessTheme) private var theme
    let store: FitnessStore
    let resume: () -> Void
    let select: (Int) -> Void
    @State private var startingMonth = false

    var body: some View {
        let days = store.days
        let active = store.active
        let month = store.month
        let start = store.settings.secondMonthStart
        let completed = Set(store.all(WorkoutSession.self).filter { $0.isCompleted && $0.day.month == month }.map(\.day.id))
        let total = days.filter(\.canStart).count
        FitnessScroll {
            FitnessHeading(group: "HYDEP / FITNESS", title: "Мои тренировки")
            FitnessCard(hero: true) {
                FitnessEyebrow("МЕСЯЦ \(month.rawValue) · 30 ДНЕЙ", overHero: true)
                    .accessibilityIdentifier("currentMonth")
                Text("Сильнее каждый день").fitnessFont(25, weight: .bold)
                    .padding(.top, 12)
                if month == .second, let start {
                    Text("Старт · " + start.formatted(.dateTime.day().month(.wide).year().locale(fitnessLocale)))
                        .foregroundStyle(FitnessTheme.heroText).padding(.top, 12)
                } else {
                    Text("Силовые A / B / C · разминка · заминка").foregroundStyle(FitnessTheme.heroText)
                        .padding(.top, 12)
                }
                HStack {
                    Text("\(completed.count) из \(total) тренировок").bold()
                    Spacer()
                    FitnessPill("\(Int((Double(completed.count) / Double(max(1, total)) * 100).rounded()))%")
                }
                .padding(.top, 12)
            }
            .accessibilityIdentifier("programHero")
            if let active {
                FitnessButton("Продолжить · день \(active.day.number) →", appearance: .primary, wide: true, action: resume)
                    .padding(.top, 12)
                FitnessNote("Сменить месяц можно после завершения текущей тренировки.").padding(.top, 8)
            } else if month == .first && start == nil {
                FitnessButton("Начать месяц 2", wide: true) { startingMonth = true }
                    .accessibilityIdentifier("switchMonth")
                    .padding(.top, 12)
                    .alert("Начать второй месяц сегодня?", isPresented: $startingMonth) {
                        Button("Отмена", role: .cancel) {}
                        Button("Начать") { store.selectMonth(.second) }
                    } message: {
                        Text("Первый месяц и его история сохранятся. Между программами можно переключаться.")
                    }
            } else {
                FitnessButton(month == .first ? "Перейти к месяцу 2" : "Вернуться к месяцу 1", wide: true) {
                    store.selectMonth(month == .first ? .second : .first)
                }
                .accessibilityIdentifier("switchMonth")
                .padding(.top, 12)
            }
            FitnessSectionTitle("Расписание")
            LazyVStack(spacing: 9) {
                ForEach(days) { day in
                    let done = completed.contains(day.id)
                    ScheduleRow(
                        number: done ? "✓" : "\(day.number)", marked: done || active?.day.id == day.id,
                        title: day.title, caption: caption(day, start: start)
                    ) {
                        select(day.id)
                    }
                    .accessibilityIdentifier("planDay-\(day.id)")
                }
            }
            FitnessSectionTitle("Правила программы")
            FitnessCard {
                VStack(alignment: .leading, spacing: 10) {
                    ForEach(store.program.guidance, id: \.self) { FitnessNote($0) }
                }
            }
        }
    }

    private func caption(_ day: WorkoutDay, start: Date?) -> String {
        if day.month == .second, let start,
           let date = Calendar.current.date(byAdding: .day, value: day.number - 1, to: start) {
            let label = date.formatted(.dateTime.day().month().locale(fitnessLocale))
            return "День \(day.number) · \(label)" + (day.canStart ? " · 40–50 мин" : "")
        }
        return "Неделя \(day.week) · " + (day.canStart ? "\(day.items.count) упражнений" : "без тренировки")
    }
}

struct ScheduleRow: View {
    @Environment(\.fitnessTheme) private var theme
    let number: String
    var marked = false
    let title: String
    let caption: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(alignment: .center, spacing: 14) {
                Text(number).fitnessFont(15, weight: .heavy)
                    .frame(width: 48, height: 48)
                    .foregroundStyle(marked ? theme.onAccent : theme.text)
                    .background(marked ? theme.accent : theme.number, in: RoundedRectangle(cornerRadius: 15))
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 5) {
                    Text(title).bold().fixedSize(horizontal: false, vertical: true)
                    FitnessNote(caption)
                }
                Spacer(minLength: 0)
                Text("›").fitnessFont(16).accessibilityHidden(true)
            }
            .padding(15)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(theme.card, in: RoundedRectangle(cornerRadius: 21))
        }
        .buttonStyle(FitnessPressStyle())
    }
}

private struct DayDetail: View {
    let store: FitnessStore
    let day: WorkoutDay
    let goBack: () -> Void
    let openWorkout: () -> Void
    @State private var editing = false
    @State private var ending = false

    var body: some View {
        FitnessScroll {
            HStack {
                FitnessBack(label: "К расписанию", action: goBack)
                Spacer()
                FitnessPill("НЕДЕЛЯ \(day.week) / ДЕНЬ \(day.number)")
            }
            FitnessTitle(day.title).padding(.top, 18).padding(.bottom, 22)
            FitnessCard(hero: true) {
                FitnessEyebrow("МЕСЯЦ \(day.month.rawValue) · ПЛАН ДНЯ", overHero: true)
                Text(day.canStart ? "\(day.items.count) упражнений" : (day.month == .second ? day.items.first?.name ?? day.kind : "Восстановление"))
                    .fitnessFont(25, weight: .bold)
                    .padding(.vertical, 10)
                Text(day.focus ?? (day.canStart ? "Разминка, силовая часть и заминка" : "Сегодня нет запланированной тренировки. Шаги учитываются отдельно."))
                    .foregroundStyle(FitnessTheme.heroText)
                    .fixedSize(horizontal: false, vertical: true)
                if day.canStart {
                    dayProgress.padding(.top, 18)
                    startActions.padding(.top, 16)
                }
            }
            if day.canStart {
                if day.month == .second {
                    FitnessNote("40–50 мин · Разминка 8–10 мин · Заминка 5–7 мин. Дыши свободно, работай в комфортной амплитуде с запасом сил. Отдых можно продлить.")
                        .padding(.top, 14)
                }
                ForEach(blocks, id: \.self) { block in
                    FitnessSectionTitle(block)
                    FitnessCard {
                        WorkoutBlock(items: day.items.filter { $0.block == block }, exercises: store.plan.exercises)
                    }
                }
                FitnessNote(day.month == .second ? "Подбирай комфортный вес. Записывай вес одной гантели." : "Рекомендованные веса взяты из расписания. Фактические результаты можно записать при выполнении.")
                    .padding(.top, 14)
                FitnessButton("Изменить план", wide: true) { editing = true }.padding(.top, 14)
            } else {
                FitnessSectionTitle("Активность")
                FitnessCard {
                    if let steps = day.steps {
                        Text("Цель · \(fitnessNumber(Double(steps), digits: 0)) шагов").bold().padding(.bottom, 5)
                    }
                    ForEach(day.items) { item in
                        FitnessNote([item.name, item.reps == "—" ? nil : item.reps, item.instruction]
                            .compactMap { $0 }.joined(separator: " · "))
                    }
                }
            }
        }
        .sheet(isPresented: $editing) { DayEditor(store: store, day: day) }
        .alert("Завершить текущую тренировку?", isPresented: $ending) {
            Button("Оставить тренировку", role: .cancel) {}
            Button("Завершить", role: .destructive) {
                if let active = store.active { _ = store.finishWorkout(active, endedEarly: true) }
            }
        } message: {
            Text("Записанные подходы останутся в истории.")
        }
    }

    private var blocks: [String] {
        var seen = Set<String>()
        return day.items.map(\.block).filter { seen.insert($0).inserted }
    }

    private var dayProgress: some View {
        let active = store.active
        let session = active?.day.id == day.id ? active : store.all(WorkoutSession.self)
            .filter { $0.day.id == day.id && $0.finished != nil }
            .max { ($0.finished ?? $0.started) < ($1.finished ?? $1.started) }
        let progress = session.map { WorkoutDayProgress(day: $0.day, sets: store.sets(for: $0)) }
            ?? WorkoutDayProgress(day: day)
        return WorkoutDayProgressView(progress: progress, title: session?.finished == nil ? "ПРОГРЕСС ДНЯ" : "ПОСЛЕДНЯЯ ТРЕНИРОВКА", overHero: true)
    }

    @ViewBuilder private var startActions: some View {
        if let active = store.active {
            FitnessButton("Продолжить тренировку →", appearance: .primary, wide: true, action: openWorkout)
                .accessibilityIdentifier("startWorkout")
            if active.day.id != day.id {
                Text("В процессе · день \(active.day.number)").font(.footnote)
                    .foregroundStyle(FitnessTheme.heroText).padding(.top, 8)
                FitnessButton("Завершить текущую", wide: true) { ending = true }.padding(.top, 8)
            }
        } else {
            FitnessButton("Начать тренировку →", appearance: .primary, wide: true) {
                if store.startWorkout(day) != nil { openWorkout() }
            }
            .accessibilityIdentifier("startWorkout")
        }
    }
}

private struct WorkoutBlock: View {
    let items: [ExercisePrescription]
    let exercises: [Exercise]

    var body: some View {
        ForEach(items) { item in
            let exercise = exercises.first { $0.id == item.exerciseID }
            HStack(spacing: 12) {
                if let media = exercise?.animation {
                    ExercisePicture(media: media)
                        .frame(width: 76, height: 76)
                        .clipShape(RoundedRectangle(cornerRadius: 15))
                }
                VStack(alignment: .leading, spacing: 4) {
                    Text(item.name).bold()
                    FitnessNote("\(item.sets) подх. · \(item.reps)" + (item.weight == "—" ? "" : " · \(item.plannedWeight)"))
                    if let exercise { FitnessNote(exercise.english) }
                    if exercise?.media == nil, let instruction = item.instruction { FitnessNote(instruction) }
                }
                .fixedSize(horizontal: false, vertical: true)
            }
            .padding(.vertical, 10)
            if item.id != items.last?.id { FitnessDivider() }
        }
    }
}

private struct DayEditor: View {
    let store: FitnessStore
    @State var day: WorkoutDay
    @State private var selection = 0
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        FitnessPanel(title: "План дня") {
            FitnessSelect(title: "Упражнение", selection: $selection,
                          options: day.items.indices.map { ($0, "\($0 + 1). \(day.items[$0].name)") })
            VStack(alignment: .leading, spacing: 10) {
                Stepper("Подходы · \(day.items[selection].sets)", value: $day.items[selection].sets, in: 1...20)
                FitnessInput(title: "Повторения / время", text: $day.items[selection].reps)
                FitnessInput(title: "Рекомендуемый вес", text: $day.items[selection].weight)
                Stepper("Отдых · \(day.items[selection].restSeconds) сек", value: $day.items[selection].restSeconds, in: 0...600, step: 5)
                FitnessInput(title: "Инструкция", text: Binding(
                    get: { day.items[selection].instruction ?? "" }, set: { day.items[selection].instruction = $0 }
                ))
            }
            .padding(.top, 12)
            FitnessButton("Сохранить", appearance: .primary, wide: true, action: save).padding(.top, 14)
        }
    }

    private func save() {
        var updated = day
        let existing = store.all(DayOverride.self).first { $0.day.id == day.id }
        let original = existing?.day ?? store.program.days.first { $0.id == day.id }
        for index in updated.items.indices {
            let seconds = updated.items[index].restSeconds
            if seconds != original?.items.first(where: { $0.id == updated.items[index].id })?.restSeconds {
                updated.items[index].rest = seconds == 0 ? "—" : "\(seconds) сек"
            }
        }
        if store.write(DayOverride(id: existing?.id ?? UUID(), day: updated)) { dismiss() }
    }
}

private struct WorkoutComplete: View {
    @Environment(\.fitnessTheme) private var theme
    let day: String
    let endedEarly: Bool
    let result: WorkoutDayProgress
    let progress: () -> Void
    let schedule: () -> Void

    var body: some View {
        FitnessScroll {
            VStack(spacing: 0) {
                Text("✓").fitnessFont(75).foregroundStyle(theme.accent).accessibilityHidden(true)
                FitnessTitle(endedEarly ? "Тренировка сохранена" : "Тренировка завершена!")
                    .multilineTextAlignment(.center).padding(.top, 16)
                Text("\(day) · запись в истории").foregroundStyle(theme.softText).padding(.top, 12)
                FitnessCard { WorkoutDayProgressView(progress: result) }
                    .padding(.top, 22)
                FitnessButton("К прогрессу", appearance: .primary, wide: true, action: progress).padding(.top, 26)
                FitnessButton("К расписанию", wide: true, action: schedule).padding(.top, 14)
            }
            .padding(.top, 62)
        }
    }
}
