import Charts
import SwiftUI

struct ProgressScreen: View {
    @Environment(\.fitnessTheme) private var theme
    let store: FitnessStore
    @State private var history: WorkoutSession?
    @State private var editing: ProgressRecord?
    @State private var showAllWeights = false
    @State private var weightInput = ""
    @State private var weightError: String?

    var body: some View {
        if let history {
            WorkoutHistory(store: store, workout: history) { self.history = nil }
        } else {
            overview
        }
    }

    private var overview: some View {
        let weights = store.all(WeightRecord.self).sorted { $0.date < $1.date }
        let measurements = store.all(BodyMeasurement.self)
        let finished = store.all(WorkoutSession.self).filter { $0.finished != nil }
            .sorted { ($0.finished ?? $0.started) > ($1.finished ?? $1.started) }
        let datesByDay = Dictionary(grouping: finished.filter(\.isCompleted), by: \.day.id)

        return FitnessScroll {
            FitnessHeading(group: "HYDEP / ANALYTICS", title: "Мой прогресс")
            FitnessGrid {
                ProgressMetric(title: "Тренировок завершено", value: "\(datesByDay.count)")
                ProgressMetric(title: "Последний вес", value: (weights.last.map { fitnessNumber($0.value) } ?? "—") + " кг")
            }
            FitnessSectionTitle("Параметры и калории")
            ProfileCard(store: store, profile: store.profile, latestWeight: weights.last?.value, calorieGoal: store.calorieGoal)
            FitnessSectionTitle("История веса")
            weightCard(weights)
            FitnessSectionTitle("Замеры тела")
            MeasurementsCard(store: store)
            measurementHistory(measurements)
            FitnessSectionTitle("Календарь тренировок · месяц \(store.month.rawValue)")
            FitnessCard {
                ProgramCalendar(days: store.days, completed: Set(datesByDay.keys)) { day in
                    history = datesByDay[day]?.first
                }
            }
            FitnessSectionTitle("История занятий")
            if finished.isEmpty {
                FitnessCard { Text("Тренировки появятся после завершения.").foregroundStyle(theme.softText) }
            } else {
                LazyVStack(spacing: 9) {
                    ForEach(finished) { workout in
                        let day = workout.day.id
                        let date = (workout.finished ?? workout.started).formatted(.dateTime.day().month().year().locale(fitnessLocale))
                        ScheduleRow(number: workout.isCompleted ? "✓" : "·", title: "\(workout.day.label) · \(workout.day.title)",
                                    caption: workout.isCompleted ? date : "\(date) · Не завершена") {
                            history = workout
                        }
                        .accessibilityIdentifier("workoutHistory-\(day)")
                    }
                }
            }
        }
        .sheet(item: $editing) { ProgressRecordEditor(store: store, record: $0) }
    }

    private func weightCard(_ weights: [WeightRecord]) -> some View {
        FitnessCard {
            HStack {
                VStack(alignment: .leading, spacing: 8) {
                    FitnessNote("Текущий вес")
                    Text((weights.last.map { fitnessNumber($0.value) } ?? "—") + " кг")
                        .fitnessFont(23, weight: .bold)
                        .accessibilityIdentifier("currentWeight")
                }
                Spacer()
                FitnessPill("Цель " + (store.profile.goal > 0 ? fitnessNumber(store.profile.goal) + " кг" : "—"))
            }
            if weights.count > 1 {
                WeightTrend(weights: Array(weights.suffix(12)))
                    .padding(.vertical, 10)
            } else {
                FitnessNote("После двух записей появится график веса.").padding(.vertical, 13)
            }
            HStack(spacing: 11) {
                FitnessInput(title: "Вес, кг", text: $weightInput, placeholder: "Вес, кг", keyboard: .decimalPad, showLabel: false)
                FitnessButton("＋ Записать", appearance: .primary, wide: true, action: saveWeight)
            }
            if let weightError { InlineError(weightError).padding(.top, 8) }
            ForEach(Array((showAllWeights ? weights[...] : weights.suffix(5)).reversed())) { weight in
                FitnessDivider().padding(.top, 9)
                Button {
                    editing = .weight(weight)
                } label: {
                    HStack {
                        Text(isoDate(weight.date))
                        Spacer()
                        Text(fitnessNumber(weight.value) + " кг").bold()
                        Text("›").foregroundStyle(theme.muted)
                    }
                    .padding(.vertical, 10)
                    .contentShape(Rectangle())
                }
                .buttonStyle(FitnessPressStyle())
                .accessibilityLabel("Изменить вес " + fitnessNumber(weight.value) + " кг")
            }
            if weights.count > 5 {
                FitnessButton(showAllWeights ? "Свернуть историю" : "Вся история веса", wide: true) {
                    showAllWeights.toggle()
                }.padding(.top, 8)
            }
        }
    }

    private func measurementHistory(_ records: [BodyMeasurement]) -> some View {
        let groups = Dictionary(grouping: records) { Calendar.current.startOfDay(for: $0.date) }
        return ForEach(groups.keys.sorted(by: >), id: \.self) { day in
            if let values = groups[day] {
                FitnessCard {
                    HStack {
                        Text(isoDate(day)).bold()
                        Spacer()
                        FitnessButton("Изменить", compact: true) { editing = .measurements(day, values) }
                            .accessibilityLabel("Изменить замеры за " + isoDate(day))
                    }
                    FitnessNote(values.map { "\($0.site): \(fitnessNumber($0.value)) см" }.joined(separator: " · "))
                        .padding(.top, 8)
                }.padding(.top, 12)
            }
        }
    }

    private func saveWeight() {
        guard let weight = decimal(weightInput), (20...350).contains(weight) else {
            weightError = "Введи вес от 20 до 350 кг."
            return
        }
        if store.write(WeightRecord(value: weight)) {
            weightInput = ""
            weightError = nil
            finishFitnessInput()
        }
    }
}

private struct ProgressMetric: View {
    @Environment(\.fitnessTheme) private var theme
    let title: String
    let value: String

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(value).fitnessFont(25, weight: .bold, tracking: -0.7)
            Text(title).fitnessFont(12).foregroundStyle(theme.muted)
                .lineLimit(1).minimumScaleFactor(0.8)
        }
        .frame(maxWidth: .infinity, minHeight: 45, alignment: .leading)
        .padding(18)
        .background(theme.card, in: RoundedRectangle(cornerRadius: 20))
    }
}

private struct ProfileCard: View {
    @Environment(\.fitnessTheme) private var theme
    let store: FitnessStore
    let latestWeight: Double?
    let calorieGoal: Double?
    @State private var male: Bool
    @State private var age: String
    @State private var height: String
    @State private var goal: String
    @State private var activity: Double
    @State private var deficit: Double
    @State private var error: String?

    init(store: FitnessStore, profile: UserProfile, latestWeight: Double?, calorieGoal: Double?) {
        self.store = store
        self.latestWeight = latestWeight
        self.calorieGoal = calorieGoal
        _male = State(initialValue: profile.male)
        _age = State(initialValue: profile.age > 0 ? String(profile.age) : "")
        _height = State(initialValue: profile.height > 0 ? fitnessNumber(profile.height) : "")
        _goal = State(initialValue: profile.goal > 0 ? fitnessNumber(profile.goal) : "")
        _activity = State(initialValue: profile.activity)
        _deficit = State(initialValue: profile.deficit)
    }

    var body: some View {
        FitnessCard {
            FitnessGrid {
                FitnessSelect(title: "Пол для формулы", selection: $male, options: [(true, "Мужской"), (false, "Женский")])
                FitnessInput(title: "Возраст, лет", text: $age, keyboard: .numberPad)
                FitnessInput(title: "Рост, см", text: $height, keyboard: .decimalPad)
                FitnessInput(title: "Целевой вес, кг", text: $goal, keyboard: .decimalPad)
                FitnessSelect(title: "Активность вне тренировок", selection: $activity, options: activities)
                FitnessSelect(title: "Снижение веса в неделю", selection: $deficit, options: rates)
            }
            if let error { InlineError(error).padding(.top, 8) }
            FitnessButton("Сохранить параметры", wide: true, action: save).padding(.top, 14)
            if let basal = store.profile.basalCalories(weight: latestWeight), let calorieGoal {
                HStack(alignment: .top, spacing: 8) {
                    estimate(title: "Базовый обмен", value: basal)
                    Spacer(minLength: 0)
                    estimate(title: "Поддержание", value: basal * store.profile.activity)
                    Spacer(minLength: 0)
                    estimate(title: "Цель / день", value: calorieGoal, highlighted: true)
                }
                .padding(.top, 17)
            } else {
                FitnessNote("Добавь текущий вес, чтобы получить расчёт калорий.").padding(.top, 14)
            }
        }
    }

    private var activities: [(Double, String)] {
        let defaults: [(Double, String)] = [(1.2, "Малоподвижная"), (1.375, "Лёгкая"), (1.55, "Умеренная"), (1.725, "Высокая")]
        return defaults.contains { $0.0 == activity } ? defaults : defaults + [(activity, "Коэф. \(fitnessNumber(activity, digits: 3))")]
    }

    private var rates: [(Double, String)] {
        let defaults: [(Double, String)] = [(0, "Поддержание"), (275, "0,25 кг"), (550, "0,5 кг"), (825, "0,75 кг")]
        return defaults.contains { $0.0 == deficit } ? defaults : defaults + [(deficit, "≈ \(fitnessNumber(deficit / 1100, digits: 2)) кг")]
    }

    private func estimate(title: String, value: Double, highlighted: Bool = false) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            FitnessNote(title)
            Text("\(fitnessNumber(value, digits: 0)) ккал").bold().foregroundStyle(highlighted ? theme.eyebrow : theme.text)
        }
    }

    private func save() {
        guard let years = Int(age), (14...110).contains(years),
              let centimeters = decimal(height), (100...250).contains(centimeters),
              let target = decimal(goal), (20...350).contains(target) else {
            error = "Проверь возраст, рост и целевой вес."
            return
        }
        var profile = store.profile
        profile.male = male
        profile.age = years
        profile.height = centimeters
        profile.goal = target
        profile.activity = activity
        profile.deficit = deficit
        if store.write(profile) {
            error = nil
            finishFitnessInput()
        }
    }
}

private struct WeightTrend: View {
    @Environment(\.fitnessTheme) private var theme
    let weights: [WeightRecord]

    var body: some View {
        let values = weights.map(\.value)
        let lower = (values.min() ?? 0) - 1
        let upper = (values.max() ?? 1) + 1
        Chart(Array(weights.enumerated()), id: \.element.id) { pair in
            let index = pair.offset
            let weight = pair.element
            LineMark(x: .value("Запись", Double(index)), y: .value("Вес, кг", weight.value))
                .foregroundStyle(theme.accent)
                .lineStyle(StrokeStyle(lineWidth: 3, lineCap: .round, lineJoin: .round))
            PointMark(x: .value("Запись", Double(index)), y: .value("Вес, кг", weight.value))
                .foregroundStyle(theme.accent)
                .symbolSize(38)
        }
        .chartXAxis(.hidden)
        .chartYAxis(.hidden)
        .chartXScale(domain: -0.2...(Double(weights.count - 1) + 0.2))
        .chartYScale(domain: lower...upper)
        .frame(height: 170)
        .accessibilityLabel("График веса")
    }
}

private struct ProgramCalendar: View {
    @Environment(\.fitnessTheme) private var theme
    let days: [WorkoutDay]
    let completed: Set<Int>
    let open: (Int) -> Void

    var body: some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 7), count: 7), spacing: 7) {
            ForEach(days) { day in
                if completed.contains(day.id) {
                    Button { open(day.id) } label: { cell(day.number, done: true) }
                        .buttonStyle(FitnessPressStyle())
                        .accessibilityLabel(day.label + " · завершён")
                } else {
                    cell(day.number, done: false).accessibilityLabel(day.label)
                }
            }
        }
    }

    private func cell(_ day: Int, done: Bool) -> some View {
        Text("\(day)").fitnessFont(13)
            .frame(maxWidth: .infinity, minHeight: 40)
            .foregroundStyle(done ? theme.onAccent : theme.text)
            .background(done ? theme.accent : theme.secondary, in: RoundedRectangle(cornerRadius: 12))
    }
}

private struct MeasurementsCard: View {
    static let sites = [
        ("Талия", "Талия"), ("Живот", "Живот (пупок)"), ("Бёдра", "Бёдра (обхват)"), ("Грудь", "Грудь"),
        ("Бедро", "Бедро"), ("Рука", "Рука"), ("Шея", "Шея")
    ]
    let store: FitnessStore
    @State private var inputs: [String: String] = [:]
    @State private var error: String?

    var body: some View {
        FitnessCard {
            FitnessNote("В сантиметрах. Можно записывать только те измерения, которые сделал сегодня.")
                .padding(.bottom, 10)
            FitnessGrid {
                ForEach(Self.sites, id: \.0) { site, label in
                    FitnessInput(title: label + ", см", text: Binding(
                        get: { inputs[site, default: ""] }, set: { inputs[site] = $0 }
                    ), placeholder: "—", keyboard: .decimalPad)
                }
            }
            if let error { InlineError(error).padding(.top, 8) }
            FitnessButton("Сохранить замеры", appearance: .primary, wide: true, action: save).padding(.top, 14)
        }
    }

    private func save() {
        let filled = inputs.filter { !$0.value.isEmpty }
        let date = Date()
        let values = filled.compactMap { site, raw -> BodyMeasurement? in
            guard let value = decimal(raw), value > 0 && value <= 300 else { return nil }
            return BodyMeasurement(date: date, site: site, value: value)
        }
        guard !filled.isEmpty, values.count == filled.count else {
            error = "Введи хотя бы один замер от 0 до 300 см."
            return
        }
        if store.writeAll(values) {
            inputs.removeAll()
            error = nil
            finishFitnessInput()
        }
    }
}

private enum ProgressRecord: Identifiable {
    case weight(WeightRecord)
    case measurements(Date, [BodyMeasurement])

    var id: String {
        switch self {
        case .weight(let weight): weight.id.uuidString
        case .measurements(let date, _): String(date.timeIntervalSinceReferenceDate)
        }
    }
}

private struct ProgressRecordEditor: View {
    @Environment(\.dismiss) private var dismiss
    let store: FitnessStore
    let record: ProgressRecord
    @State private var date: Date
    @State private var weightInput: String
    @State private var measurementInputs: [UUID: String]
    @State private var error: String?

    init(store: FitnessStore, record: ProgressRecord) {
        self.store = store
        self.record = record
        switch record {
        case .weight(let weight):
            _date = State(initialValue: weight.date)
            _weightInput = State(initialValue: fitnessNumber(weight.value))
            _measurementInputs = State(initialValue: [:])
        case .measurements(let date, let records):
            _date = State(initialValue: date)
            _weightInput = State(initialValue: "")
            _measurementInputs = State(initialValue: Dictionary(uniqueKeysWithValues: records.map { ($0.id, fitnessNumber($0.value)) }))
        }
    }

    var body: some View {
        FitnessPanel(title: weightRecord ? "Изменить вес" : "Изменить замеры") {
            DatePicker("Дата", selection: $date, in: ...Date(), displayedComponents: .date)
                .environment(\.locale, fitnessLocale)
                .modifier(FitnessFieldSurface())
                .padding(.bottom, 10)
            switch record {
            case .weight:
                FitnessInput(title: "Вес, кг", text: $weightInput, keyboard: .decimalPad)
            case .measurements(_, let records):
                FitnessGrid {
                    ForEach(records) { value in
                        FitnessInput(title: value.site + ", см", text: Binding(
                            get: { measurementInputs[value.id, default: ""] }, set: { measurementInputs[value.id] = $0 }
                        ), keyboard: .decimalPad)
                    }
                }
            }
            if let error { InlineError(error).padding(.top, 8) }
            FitnessButton("Сохранить", appearance: .primary, wide: true, action: save).padding(.top, 14)
        }
    }

    private var weightRecord: Bool {
        if case .weight = record { return true }
        return false
    }

    private func save() {
        let saved: Bool
        switch record {
        case .weight(var weight):
            guard let value = decimal(weightInput), (20...350).contains(value) else {
                error = "Введи вес от 20 до 350 кг."
                return
            }
            weight.date = date
            weight.value = value
            saved = store.write(weight)
        case .measurements(_, let records):
            let updated = records.compactMap { previous -> BodyMeasurement? in
                guard let value = decimal(measurementInputs[previous.id, default: ""]), value > 0 && value <= 300 else { return nil }
                return BodyMeasurement(id: previous.id, date: date, site: previous.site, value: value)
            }
            guard updated.count == records.count else {
                error = "Проверь значения замеров."
                return
            }
            saved = store.writeAll(updated)
        }
        if saved { dismiss() }
    }
}

private struct WorkoutHistory: View {
    let store: FitnessStore
    let workout: WorkoutSession
    let goBack: () -> Void
    @State private var editing: CompletedSet?

    var body: some View {
        let sets = store.sets(for: workout)
        let exercises = workout.day.items.map { item in
            ExerciseSession(prescription: item, sets: sets.filter { $0.item == item.id })
        }
        FitnessScroll {
            HStack {
                FitnessBack(label: "К прогрессу", action: goBack)
                Spacer()
                FitnessPill("\(workout.day.label) · \(workout.day.kind)")
            }
            FitnessTitle("История подходов").padding(.top, 18).padding(.bottom, 22)
            FitnessCard {
                FitnessNote(workout.isCompleted ? "Дата завершения" : "Дата записи")
                Text((workout.finished ?? workout.started).formatted(.dateTime.day().month(.wide).year().hour().minute().locale(fitnessLocale)))
                    .fitnessFont(22, weight: .bold)
                    .padding(.vertical, 10)
                Text("\(sets.count) подходов записано").bold()
                WorkoutDayProgressView(progress: WorkoutDayProgress(day: workout.day, sets: sets))
                    .padding(.top, 14)
            }
            LazyVStack(spacing: 12) {
                ForEach(exercises) { exercise in
                    let item = exercise.prescription
                    FitnessCard {
                        HStack(spacing: 12) {
                            ExercisePicture(media: store.plan.exercises.first { $0.id == item.exerciseID }?.animation)
                                .frame(width: 76, height: 76)
                                .clipShape(RoundedRectangle(cornerRadius: 15))
                            VStack(alignment: .leading, spacing: 4) {
                                Text(item.name).bold()
                                FitnessNote("\(item.block) · \(exercise.sets.count)/\(item.sets) подходов")
                            }
                        }.padding(.bottom, 12)
                        WorkoutSetList(item: item, sets: exercise.sets, edit: { editing = $0 })
                    }
                }
            }
            .padding(.top, 12)
        }
        .sheet(item: $editing) { set in
            if let item = workout.day.items.first(where: { $0.id == set.item }) {
                SetEditor(store: store, set: set, item: item)
            }
        }
    }
}

private func isoDate(_ date: Date) -> String {
    let components = Calendar.current.dateComponents([.year, .month, .day], from: date)
    return String(format: "%04d-%02d-%02d", components.year ?? 0, components.month ?? 0, components.day ?? 0)
}
