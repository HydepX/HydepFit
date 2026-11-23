import Charts
import SwiftUI

struct ProgressScreen: View {
    let store: FitnessStore
    @State private var entry: MetricDraft?
    @State private var month = Date()

    var body: some View {
        let weights = store.all(WeightRecord.self).sorted { $0.date < $1.date }
        let measurements = store.all(BodyMeasurement.self).sorted { $0.date > $1.date }
        let workouts = store.all(WorkoutSession.self).filter { $0.finished != nil }.sorted { $0.started > $1.started }
        List {
            Section("История тренировок") {
                if workouts.isEmpty { Text("Здесь появятся завершённые тренировки.").foregroundStyle(.secondary) }
                ForEach(workouts) { workout in
                    NavigationLink("День \(workout.day.id) · \(workout.started.formatted(date: .abbreviated, time: .omitted))") {
                        WorkoutHistory(store: store, workout: workout)
                    }
                }
            }
            Section("Календарь активности") {
                MonthGrid(month: $month, dates: workouts.map(\.started))
            }
            Section("Вес и цель") {
                if !weights.isEmpty {
                    Chart {
                        ForEach(weights) { weight in
                            LineMark(x: .value("Дата", weight.date), y: .value("Кг", weight.value))
                            PointMark(x: .value("Дата", weight.date), y: .value("Кг", weight.value))
                        }
                        if store.profile.goal > 0 {
                            RuleMark(y: .value("Цель", store.profile.goal)).lineStyle(StrokeStyle(dash: [4]))
                        }
                    }.chartYScale(domain: .automatic(includesZero: false)).frame(height: 150)
                }
                Button("Добавить вес") { entry = MetricDraft(site: nil) }
                ForEach(Array(weights.reversed())) { item in
                    Button("\(item.date.formatted(date: .abbreviated, time: .omitted)) · \(item.value.formatted()) кг") {
                        entry = MetricDraft(id: item.id, date: item.date, value: String(item.value), site: nil)
                    }
                }
            }
            Section("Измерения тела") {
                Button("Добавить замер") { entry = MetricDraft(site: "Талия") }
                ForEach(measurements) { item in
                    Button("\(item.site) · \(item.value.formatted()) см · \(item.date.formatted(date: .abbreviated, time: .omitted))") {
                        entry = MetricDraft(id: item.id, date: item.date, value: String(item.value), site: item.site)
                    }
                }
            }
            Section("Параметры расчёта калорий") {
                Text(store.calorieGoal.map { "\(Int($0.rounded())) ккал в день" } ?? "Добавьте вес и заполните профиль")
                NavigationLink("Профиль и целевой вес") { ProfileEditor(store: store, profile: store.profile) }
            }
        }
        .navigationTitle("Прогресс")
        .sheet(item: $entry) { MetricEditor(store: store, draft: $0) }
    }
}

struct MonthGrid: View {
    @Binding var month: Date
    let dates: [Date]
    private let calendar = Calendar(identifier: .iso8601)

    var body: some View {
        let start = calendar.dateInterval(of: .month, for: month)?.start ?? month
        let count = calendar.range(of: .day, in: .month, for: month)?.count ?? 0
        let offset = (calendar.component(.weekday, from: start) + 5) % 7
        VStack {
            HStack {
                Button { shift(-1) } label: { Image(systemName: "chevron.left") }.accessibilityLabel("Предыдущий месяц")
                Spacer()
                Text(month.formatted(.dateTime.month(.wide).year().locale(Locale(identifier: "ru_RU"))))
                Spacer()
                Button { shift(1) } label: { Image(systemName: "chevron.right") }.accessibilityLabel("Следующий месяц")
            }.buttonStyle(.borderless)
            LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 7)) {
                ForEach(Array(["Пн", "Вт", "Ср", "Чт", "Пт", "Сб", "Вс"].enumerated()), id: \.offset) { item in
                    Text(item.element).foregroundStyle(.secondary)
                }
                ForEach(0..<(offset + count), id: \.self) { index in
                    if index < offset { Color.clear.frame(height: 30) }
                    else {
                        let day = index - offset
                        let date = calendar.date(byAdding: .day, value: day, to: start) ?? start
                        let active = dates.contains { calendar.isDate($0, inSameDayAs: date) }
                        Text("\(day + 1)").frame(width: 30, height: 30)
                            .background(active ? Color.accentColor.opacity(0.35) : .clear, in: Circle())
                            .accessibilityLabel(active ? "\(day + 1), тренировка" : "\(day + 1)")
                    }
                }
            }
        }
    }
    private func shift(_ amount: Int) {
        month = calendar.date(byAdding: .month, value: amount, to: month) ?? month
    }
}

struct WorkoutHistory: View {
    let store: FitnessStore
    let workout: WorkoutSession
    @State private var edit: CompletedSet?
    var body: some View {
        List {
            ForEach(exercises) { exercise in
                Section(exercise.prescription.name) {
                    if exercise.sets.isEmpty { Text("Подходы не записаны").foregroundStyle(.secondary) }
                    ForEach(exercise.sets) { set in Button(set.label) { edit = set } }
                }
            }
        }
        .navigationTitle("День \(workout.day.id)")
        .sheet(item: $edit) { SetEditor(store: store, set: $0) }
    }
    private var exercises: [ExerciseSession] {
        let groups = Dictionary(grouping: store.sets(for: workout), by: \.item)
        return workout.day.items.map { ExerciseSession(prescription: $0, sets: groups[$0.id] ?? []) }
    }
}

struct MetricDraft: Identifiable {
    var id = UUID()
    var date = Date()
    var value = ""
    var site: String?
}

struct MetricEditor: View {
    let store: FitnessStore
    @State var draft: MetricDraft
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            Form {
                DatePicker("Дата", selection: $draft.date, in: ...Date(), displayedComponents: .date)
                if draft.site != nil {
                    Picker("Замер", selection: Binding(get: { draft.site ?? "Талия" }, set: { draft.site = $0 })) {
                        ForEach(["Талия", "Живот", "Грудь", "Бёдра", "Бедро", "Рука", "Шея"], id: \.self) { Text($0) }
                    }
                }
                TextField(draft.site == nil ? "Вес, кг" : "Обхват, см", text: $draft.value).keyboardType(.decimalPad)
            }
            .navigationTitle(draft.site == nil ? "Вес" : "Измерение")
            .toolbar {
                Button("Сохранить") {
                    guard let value = decimal(draft.value), value > 0 else { return }
                    let saved: Bool
                    if let site = draft.site {
                        saved = store.write(BodyMeasurement(id: draft.id, date: draft.date, site: site, value: value))
                    } else {
                        saved = store.write(WeightRecord(id: draft.id, date: draft.date, value: value))
                    }
                    if saved { dismiss() }
                }.disabled((decimal(draft.value) ?? 0) <= 0)
            }
        }
    }
}

struct ProfileEditor: View {
    let store: FitnessStore
    @State var profile: UserProfile
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        Form {
            Picker("Пол для расчёта", selection: $profile.male) {
                Text("Мужской").tag(true)
                Text("Женский").tag(false)
            }
            LabeledContent("Рост, см") { TextField("Рост", value: $profile.height, format: .number).keyboardType(.decimalPad) }
            LabeledContent("Возраст") { TextField("Возраст", value: $profile.age, format: .number).keyboardType(.numberPad) }
            LabeledContent("Целевой вес, кг") { TextField("Цель", value: $profile.goal, format: .number).keyboardType(.decimalPad) }
            Picker("Активность", selection: $profile.activity) {
                Text("Низкая").tag(1.2)
                Text("Лёгкая").tag(1.375)
                Text("Умеренная").tag(1.55)
                Text("Высокая").tag(1.725)
                Text("Очень высокая").tag(1.9)
            }
            Picker("Дефицит в сутки", selection: $profile.deficit) {
                ForEach([0.0, 250, 300, 500], id: \.self) { Text("\(Int($0)) ккал").tag($0) }
            }
        }
        .navigationTitle("Профиль")
        .toolbar {
            Button("Сохранить") { if store.write(profile) { dismiss() } }
                .disabled(!(0...300).contains(profile.height) || !(0...130).contains(profile.age) || !(0...500).contains(profile.goal))
        }
    }
}
