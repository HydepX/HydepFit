import Foundation

extension Backup {
    static func read(_ data: Data, plan: TrainingPlan) throws -> Backup {
        guard data.count <= 50 * 1024 * 1024 else { throw StoreError.invalid }
        let header = try JSONDecoder().decode(PrototypeBackup.Header.self, from: data)
        guard let app = header.app else { return try read(data) }
        guard app == "HYDEP Fitness", data.count <= 25 * 1024 * 1024 else { throw StoreError.invalid }
        let prototype = try JSONDecoder().decode(PrototypeBackup.self, from: data)
        return try prototype.migrate(plan: plan)
    }
}

/// Backups exported by the original HTML app reference each exercise by its zero-based position.
private struct PrototypeBackup: Decodable {
    struct Header: Decodable { var app: String? }

    let schemaVersion: Int?
    let exportedAt: String?
    let data: LegacyData

    func migrate(plan: TrainingPlan) throws -> Backup {
        guard (schemaVersion ?? 1) == 1 else { throw StoreError.version }
        let exported = try exportedAt.map(timestamp) ?? .now
        let (settings, meals) = try migrateMeals()
        let customized = try (data.customFoods ?? []).map { raw in
            CustomProduct(value: FoodProduct(id: UUID().uuidString, name: raw.name, category: raw.category,
                                             kcal: raw.kcal, protein: raw.protein, fat: raw.fat, carbs: raw.carbs))
        }
        let productsByName = Dictionary(grouping: customized.map(\.value) + plan.foods, by: \.name)
        let favorites = try Set(data.favorites ?? []).sorted().map { name in
            guard let product = productsByName[name]?.first else { throw StoreError.invalid }
            return Favorite(product: product.id)
        }
        let foods = try data.food.map { food in
            guard food.portion.isFinite, food.portion > 0 else { throw StoreError.invalid }
            let factor = 100 / food.portion
            let product = FoodProduct(id: productsByName[food.name]?.first?.id ?? UUID().uuidString,
                                      name: food.name, category: food.category, kcal: food.kcal * factor,
                                      protein: food.protein.map { $0 * factor },
                                      fat: food.fat.map { $0 * factor }, carbs: food.carbs.map { $0 * factor })
            guard let meal = meals[food.meal] else { throw StoreError.invalid }
            return FoodEntry(date: try timestamp(food.date), meal: meal, product: product, grams: food.portion)
        }
        let weights = try data.weights.map { WeightRecord(date: try timestamp($0.date), value: $0.value) }
        let measurements = try data.measurements.flatMap { entry -> [BodyMeasurement] in
            let date = try timestamp(entry.date)
            let values: [(String, Double?)] = [
                ("Талия", entry.waist), ("Живот", entry.belly), ("Бёдра", entry.hips),
                ("Грудь", entry.chest), ("Бедро", entry.thigh), ("Рука", entry.arm), ("Шея", entry.neck)
            ]
            return values.compactMap { name, value in value.map { BodyMeasurement(date: date, site: name, value: $0) } }
        }
        let (workouts, sets) = try migrateWorkouts(plan: plan, fallback: exported)
        let profile = UserProfile(height: data.profile.height, age: data.profile.age, male: data.profile.sex == "male",
                                  activity: data.profile.activity, deficit: data.profile.rate * 1100, goal: data.profile.goal)
        var backup = Backup(createdAt: exported, records: [])
        try backup.append([settings])
        try backup.append([profile])
        try backup.append(customized)
        try backup.append(favorites)
        try backup.append(foods)
        try backup.append(weights)
        try backup.append(measurements)
        try backup.append(workouts)
        try backup.append(sets)
        try backup.validate()
        return backup
    }

    private func migrateMeals() throws -> (AppSettings, [String: MealType]) {
        var settings = AppSettings()
        if let legacy = data.settings {
            settings.sounds = legacy.sound ?? settings.sounds
            settings.vibration = legacy.vibrate ?? settings.vibration
            settings.awake = legacy.awake ?? settings.awake
            settings.reminder = legacy.reminders ?? settings.reminder
            settings.manual = legacy.calMode == "manual"
            settings.manualCalories = legacy.manualCal ?? settings.manualCalories
            settings.macros = legacy.macros ?? settings.macros
            settings.light = legacy.theme == "light"
            if let hex = legacy.accent, hex.hasPrefix("#"), let rgb = UInt32(hex.dropFirst(), radix: 16),
               let option = FitnessTheme.accentOptions.first(where: { $0.rgb == rgb }) {
                settings.accent = option.name
            }
            if let time = legacy.reminderTime {
                let parts = time.split(separator: ":")
                guard parts.count == 2, let hour = Int(parts[0]), let minute = Int(parts[1]) else { throw StoreError.invalid }
                settings.reminderHour = hour
                settings.reminderMinute = minute
            }
            if let names = legacy.meals {
                guard !names.isEmpty, Set(names).count == names.count else { throw StoreError.invalid }
                settings.meals = names.map { MealType(name: $0) }
            }
        }
        var meals = Dictionary(uniqueKeysWithValues: settings.meals.map { ($0.name, $0) })
        // A meal removed from the template can still be present in old diary entries.
        for name in Set(data.food.map(\.meal)) where meals[name] == nil {
            meals[name] = MealType(name: name)
        }
        return (settings, meals)
    }

    private func migrateWorkouts(plan: TrainingPlan, fallback: Date) throws -> ([WorkoutSession], [CompletedSet]) {
        var logs: [Int: [Int: [LegacySet]]] = [:]
        var completed: [Int: Date] = [:]
        for (key, value) in data.done {
            guard let day = Int(key), completed[day] == nil else { throw StoreError.invalid }
            completed[day] = try timestamp(value)
        }
        for (key, value) in data.logs {
            let parts = key.split(separator: "-", omittingEmptySubsequences: false)
            guard parts.count == 2, let day = Int(parts[0]), let index = Int(parts[1]),
                  plan.days.first(where: { $0.id == day && $0.canStart })?.items.indices.contains(index) == true,
                  logs[day]?[index] == nil else { throw StoreError.invalid }
            logs[day, default: [:]][index] = value.sets
        }
        var workouts: [WorkoutSession] = []
        var allSets: [CompletedSet] = []
        var lastLogDate: [UUID: Date] = [:]
        for number in Set(completed.keys).union(logs.keys).sorted() {
            guard let day = plan.days.first(where: { $0.id == number && $0.canStart }) else { throw StoreError.invalid }
            let byIndex = logs[number] ?? [:]
            var session = WorkoutSession(day: day)
            for index in byIndex.keys.sorted() {
                let item = day.items[index]
                for (offset, result) in (byIndex[index] ?? []).enumerated() {
                    let quantity = result.reps?.value
                    let reps = quantity.map { $0.rounded() }
                    guard reps.map({ $0 >= 0 && $0 < Double(Int.max) }) ?? true else { throw StoreError.invalid }
                    let date = try result.at.map(timestamp) ?? completed[number] ?? fallback
                    allSets.append(CompletedSet(session: session.id, item: item.id, exercise: item.exerciseID, number: offset + 1,
                                                date: date, kilograms: result.weight?.value, repetitions: reps.map(Int.init)))
                }
            }
            let dates = allSets.filter { $0.session == session.id }.map(\.date)
            session.started = dates.min() ?? completed[number] ?? fallback
            session.finished = completed[number]
            if session.finished == nil {
                let resumeFrom = byIndex.keys.max() ?? 0
                session.index = (byIndex[resumeFrom]?.count ?? 0) >= day.items[resumeFrom].sets
                    ? min(resumeFrom + 1, day.items.count - 1) : resumeFrom
            }
            lastLogDate[session.id] = dates.max() ?? session.started
            workouts.append(session)
        }
        let active = workouts.filter { $0.finished == nil }
            .max { (lastLogDate[$0.id] ?? fallback, $0.day.id) < (lastLogDate[$1.id] ?? fallback, $1.day.id) }
        for index in workouts.indices where workouts[index].finished == nil && workouts[index].id != active?.id {
            workouts[index].endedEarly = true
            workouts[index].finished = lastLogDate[workouts[index].id] ?? fallback
        }
        return (workouts, allSets)
    }

    private func timestamp(_ value: String) throws -> Date {
        if value.count == 10 {
            let format = DateFormatter()
            format.calendar = Calendar(identifier: .gregorian)
            format.locale = Locale(identifier: "en_US_POSIX")
            format.timeZone = .current
            format.dateFormat = "yyyy-MM-dd"
            if let date = format.date(from: value), format.string(from: date) == value { return date }
        }
        let format = ISO8601DateFormatter()
        format.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        if let date = format.date(from: value) { return date }
        format.formatOptions = [.withInternetDateTime]
        guard let date = format.date(from: value) else { throw StoreError.invalid }
        return date
    }

    struct LegacyData: Decodable {
        var done: [String: String]
        var logs: [String: LegacyLog]
        var weights: [LegacyWeight]
        var measurements: [LegacyMeasurement]
        var food: [LegacyFood]
        var profile: LegacyProfile
        var settings: LegacySettings?
        var customFoods: [LegacyProduct]?
        var favorites: [String]?
    }

    struct LegacyLog: Decodable {
        var sets: [LegacySet]
        private struct Wrap: Decodable { var sets: [LegacySet] }

        init(from decoder: Decoder) throws {
            let container = try decoder.singleValueContainer()
            if let values = try? container.decode([LegacySet].self) {
                sets = values
            } else if let wrap = try? container.decode(Wrap.self) {
                sets = wrap.sets
            } else {
                let value = try container.decode(LegacySet.self)
                guard value.weight != nil || value.reps != nil else { throw StoreError.invalid }
                sets = [value]
            }
        }
    }

    struct LegacySet: Decodable {
        var weight: FlexibleNumber?
        var reps: FlexibleNumber?
        var at: String?
    }

    struct FlexibleNumber: Decodable {
        var value: Double?

        init(from decoder: Decoder) throws {
            let container = try decoder.singleValueContainer()
            if let number = try? container.decode(Double.self) {
                value = number
            } else {
                let string = try container.decode(String.self).trimmingCharacters(in: .whitespacesAndNewlines)
                value = decimal(string)
                guard string.isEmpty || value != nil else { throw StoreError.invalid }
            }
        }
    }

    struct LegacyWeight: Decodable {
        var date: String
        var value: Double
    }

    struct LegacyMeasurement: Decodable {
        var date: String
        var waist: Double?
        var belly: Double?
        var hips: Double?
        var chest: Double?
        var thigh: Double?
        var arm: Double?
        var neck: Double?
    }

    struct LegacyFood: Decodable {
        var date: String
        var meal: String
        var category: String
        var name: String
        var portion: Double
        var kcal: Double
        var protein: Double?
        var fat: Double?
        var carbs: Double?
    }

    struct LegacyProduct: Decodable {
        var name: String
        var category: String
        var kcal: Double
        var protein: Double?
        var fat: Double?
        var carbs: Double?
    }

    struct LegacyProfile: Decodable {
        var sex: String
        var age: Int
        var height: Double
        var activity: Double
        var rate: Double
        var goal: Double
    }

    struct LegacySettings: Decodable {
        var sound: Bool?
        var vibrate: Bool?
        var awake: Bool?
        var reminders: Bool?
        var reminderTime: String?
        var calMode: String?
        var manualCal: Double?
        var meals: [String]?
        var macros: Bool?
        var theme: String?
        var accent: String?
    }
}

private extension Backup {
    mutating func append<T: Record>(_ values: [T]) throws {
        records.append(contentsOf: try values.map { try Row($0) })
    }
}
