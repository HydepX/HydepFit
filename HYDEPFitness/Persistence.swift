import Foundation
import SwiftData
import SwiftUI
import UniformTypeIdentifiers

enum DataSchema: VersionedSchema {
    static let versionIdentifier = Schema.Version(1, 0, 0)
    static var models: [any PersistentModel.Type] { [StoredRecord.self] }

    @Model final class StoredRecord {
        @Attribute(.unique) var id: UUID
        var kind: String
        var payload: Data
        init(id: UUID, kind: String, payload: Data) {
            self.id = id
            self.kind = kind
            self.payload = payload
        }
    }
}

enum StoreMigration: SchemaMigrationPlan {
    static var schemas: [any VersionedSchema.Type] { [DataSchema.self] }
    static var stages: [MigrationStage] { [] }
}

struct Backup: Codable {
    struct Row: Codable {
        var id: UUID
        var kind: String
        var payload: Data
        init(id: UUID, kind: String, payload: Data) {
            self.id = id
            self.kind = kind
            self.payload = payload
        }

        init<T: Record>(_ record: T) throws {
            self.init(id: record.id, kind: T.kind, payload: try JSONEncoder().encode(record))
        }

        func decode<T: Record>(_ type: T.Type) throws -> T {
            let record = try JSONDecoder().decode(T.self, from: payload)
            guard record.id == id else { throw StoreError.invalid }
            return record
        }
    }
    static let currentVersion = 3
    var schemaVersion = Backup.currentVersion
    var createdAt = Date()
    var appVersion = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "1.0"
    var records: [Row]

    static func read(_ data: Data) throws -> Backup {
        guard data.count <= 50 * 1024 * 1024 else { throw StoreError.invalid }
        var backup = try JSONDecoder().decode(Backup.self, from: data)
        switch backup.schemaVersion {
        case 1, 2, currentVersion: break
        default: throw StoreError.version
        }
        try backup.validate()
        backup.schemaVersion = currentVersion
        return backup
    }

    private func validDay(_ day: WorkoutDay) -> Bool {
        (1...(schemaVersion < 3 ? 30 : 60)).contains(day.id) && !day.items.isEmpty &&
        Set(day.items.map(\.id)).count == day.items.count &&
        day.items.allSatisfy { (1...20).contains($0.sets) && (0...600).contains($0.restSeconds) }
    }

    private static func validProduct(_ product: FoodProduct) -> Bool {
        !product.id.isEmpty && !product.name.isEmpty && !product.category.isEmpty &&
        (0...1000).contains(product.kcal) &&
        [product.protein, product.fat, product.carbs].compactMap { $0 }.allSatisfy { (0...100).contains($0) }
    }

    func validate() throws {
        guard Set(records.map(\.id)).count == records.count else { throw StoreError.invalid }
        var sessions: [UUID: WorkoutSession] = [:]
        var sets: [CompletedSet] = []
        var selectedMonth = TrainingMonth.first
        var secondMonthStart: Date?
        var overriddenDays = Set<Int>()
        var customProducts = Set<String>()
        for row in records {
            switch row.kind {
            case WorkoutSession.kind:
                let value = try row.decode(WorkoutSession.self)
                guard validDay(value.day), (0...value.day.items.count).contains(value.index),
                      value.restPreviousIndex.map({ value.day.items.indices.contains($0) }) ?? true,
                      (value.clockAccumulated ?? 0) >= 0, (value.pausedRest ?? 0) >= 0,
                      value.restUntil == nil || value.pausedRest == nil,
                      value.finished != nil || value.exercise != nil || value.isResting else { throw StoreError.invalid }
                sessions[row.id] = value
            case CompletedSet.kind: sets.append(try row.decode(CompletedSet.self))
            case UserProfile.kind:
                let profile = try row.decode(UserProfile.self)
                guard (0...300).contains(profile.height), (0...130).contains(profile.age),
                      (0...500).contains(profile.goal), (1...2).contains(profile.activity),
                      (0...1100).contains(profile.deficit) else { throw StoreError.invalid }
            case AppSettings.kind:
                let settings = try row.decode(AppSettings.self)
                selectedMonth = settings.selectedMonth ?? .first
                secondMonthStart = settings.secondMonthStart
                guard (0..<24).contains(settings.reminderHour), (0..<60).contains(settings.reminderMinute ?? 0),
                      (500...10000).contains(settings.manualCalories),
                      !settings.meals.isEmpty, Set(settings.meals.map(\.id)).count == settings.meals.count,
                      settings.meals.allSatisfy({ !$0.name.isEmpty }),
                      [settings.proteinGoal, settings.fatGoal, settings.carbGoal].compactMap({ $0 }).allSatisfy({ (1...2000).contains($0) }) else { throw StoreError.invalid }
            case WeightRecord.kind:
                guard try row.decode(WeightRecord.self).value > 0 else { throw StoreError.invalid }
            case BodyMeasurement.kind:
                guard try row.decode(BodyMeasurement.self).value > 0 else { throw StoreError.invalid }
            case FoodEntry.kind:
                let entry = try row.decode(FoodEntry.self)
                guard entry.grams > 0, Self.validProduct(entry.product), !entry.meal.name.isEmpty else { throw StoreError.invalid }
            case CustomProduct.kind:
                let product = try row.decode(CustomProduct.self).value
                guard Self.validProduct(product), customProducts.insert(product.id).inserted else { throw StoreError.invalid }
            case Favorite.kind: _ = try row.decode(Favorite.self)
            case DayOverride.kind:
                let day = try row.decode(DayOverride.self).day
                guard validDay(day), overriddenDays.insert(day.id).inserted else { throw StoreError.invalid }
            default: throw StoreError.invalid
            }
        }
        guard selectedMonth != .second || secondMonthStart != nil,
              sessions.values.allSatisfy({ $0.finished != nil || $0.day.month == selectedMonth }),
              records.filter({ $0.kind == UserProfile.kind }).count <= 1,
              records.filter({ $0.kind == AppSettings.kind }).count <= 1,
              sessions.values.filter({ $0.finished == nil }).count <= 1 else { throw StoreError.invalid }
        var positions = Set<String>()
        for set in sets {
            guard let item = sessions[set.session]?.day.items.first(where: { $0.id == set.item }),
                  item.exerciseID == set.exercise, set.number > 0, set.number < Int.max,
                  (set.kilograms ?? 0) >= 0, (set.repetitions ?? 0) >= 0,
                  positions.insert("\(set.session)/\(set.item)/\(set.number)").inserted else { throw StoreError.invalid }
        }
    }
}

enum StoreError: LocalizedError {
    case invalid, version, missingResource
    var errorDescription: String? {
        switch self {
        case .invalid: "Данные повреждены или содержат некорректные связи."
        case .version: "Эта версия резервной копии пока не поддерживается."
        case .missingResource: "Не удалось загрузить программу тренировок."
        }
    }
}

struct BackupDocument: FileDocument {
    static var readableContentTypes: [UTType] { [.json] }
    var data: Data
    init(data: Data) { self.data = data }
    init(configuration: ReadConfiguration) throws {
        guard let contents = configuration.file.regularFileContents else { throw StoreError.invalid }
        data = contents
    }
    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: data)
    }
}

@MainActor @Observable final class FitnessStore {
    private let container: ModelContainer
    private let context: ModelContext
    let plan: TrainingPlan
    private var revision = 0
    var error: String?
    private var initialSettings = AppSettings()
    private var initialProfile = UserProfile()

    init(container: ModelContainer, plan: TrainingPlan) {
        self.container = container
        self.context = container.mainContext
        self.plan = plan
        context.autosaveEnabled = false
    }
    static func loadPlan() throws -> TrainingPlan {
        guard let url = Bundle.main.url(forResource: "Program", withExtension: "json") else { throw StoreError.missingResource }
        return try JSONDecoder().decode(TrainingPlan.self, from: Data(contentsOf: url))
    }
    var settings: AppSettings { all(AppSettings.self).first ?? initialSettings }
    var profile: UserProfile { all(UserProfile.self).first ?? initialProfile }
    var active: WorkoutSession? { all(WorkoutSession.self).first { $0.finished == nil } }
    var month: TrainingMonth { settings.selectedMonth ?? .first }
    var program: TrainingPlan.Program {
        month == .second ? plan.secondMonth : .init(days: plan.days, guidance: plan.guidance)
    }

    @discardableResult func selectMonth(_ target: TrainingMonth, now: Date = .now) -> Bool {
        guard active == nil else { return false }
        return changeSettings { settings in
            settings.selectedMonth = target
            if target == .second && settings.secondMonthStart == nil {
                settings.secondMonthStart = now
            }
        }
    }

    var days: [WorkoutDay] {
        let changes = all(DayOverride.self)
        return program.days.map { day in changes.first { $0.day.id == day.id }?.day ?? day }
    }
    var products: [FoodProduct] {
        let custom = all(CustomProduct.self).map(\.value)
        return plan.foods.filter { original in !custom.contains { $0.id == original.id } } + custom
    }
    var calorieGoal: Double? {
        if settings.manual { return settings.manualCalories }
        let weight = all(WeightRecord.self).max { $0.date < $1.date }?.value
        return profile.calories(weight: weight)
    }

    func all<T: Record>(_ type: T.Type) -> [T] {
        _ = revision
        do {
            let kind = T.kind
            let rows = try context.fetch(FetchDescriptor<DataSchema.StoredRecord>(predicate: #Predicate { $0.kind == kind }))
            return try rows.map { try JSONDecoder().decode(type, from: $0.payload) }
        } catch {
            let message = error.localizedDescription
            Task { self.error = message }
            return []
        }
    }
    private func upsert<T: Record>(_ value: T) throws {
        let id = value.id
        let payload = try JSONEncoder().encode(value)
        let query = FetchDescriptor<DataSchema.StoredRecord>(predicate: #Predicate { $0.id == id })
        if let row = try context.fetch(query).first {
            row.kind = T.kind
            row.payload = payload
        } else {
            context.insert(DataSchema.StoredRecord(id: id, kind: T.kind, payload: payload))
        }
    }
    @discardableResult func write<T: Record>(_ value: T, set: CompletedSet? = nil) -> Bool {
        transaction {
            try upsert(value)
            if let set { try upsert(set) }
        }
    }

    @discardableResult func writeAll<T: Record>(_ values: [T]) -> Bool {
        transaction {
            for value in values { try upsert(value) }
        }
    }

    @discardableResult func changeSettings(_ change: (inout AppSettings) -> Void) -> Bool {
        var updated = settings
        change(&updated)
        return write(updated)
    }

    @discardableResult func remove<T: Record>(_ value: T) -> Bool {
        transaction { try deleteRecord(id: value.id) }
    }

    @discardableResult func removeSet(_ set: CompletedSet) -> Bool {
        let saved = all(CompletedSet.self).filter { $0.session == set.session && $0.item == set.item }
        guard saved.contains(where: { $0.id == set.id }) else { return false }
        let remaining = saved.filter { $0.id != set.id }.sorted { $0.number < $1.number }
        return transaction {
            try deleteRecord(id: set.id)
            for (index, value) in remaining.enumerated() where value.number != index + 1 {
                var renumbered = value
                renumbered.number = index + 1
                try upsert(renumbered)
            }
        }
    }

    @discardableResult func removeProduct(_ custom: CustomProduct) -> Bool {
        transaction {
            if !plan.foods.contains(where: { $0.id == custom.value.id }) {
                for favorite in all(Favorite.self) where favorite.product == custom.value.id {
                    try deleteRecord(id: favorite.id)
                }
            }
            try deleteRecord(id: custom.id)
        }
    }

    private func deleteRecord(id: UUID) throws {
        for row in try context.fetch(FetchDescriptor<DataSchema.StoredRecord>(predicate: #Predicate { $0.id == id })) {
            context.delete(row)
        }
    }

    @discardableResult func eraseAll() -> Bool {
        let saved = transaction {
            let rows = try context.fetch(FetchDescriptor<DataSchema.StoredRecord>())
            for row in rows { context.delete(row) }
        }
        guard saved else { return false }
        if !container.configurations.contains(where: \.isStoredInMemoryOnly) {
            do {
                let directory = try FileManager.default.url(for: .applicationSupportDirectory, in: .userDomainMask, appropriateFor: nil, create: false)
                let files = try FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil)
                for file in files where file.lastPathComponent.hasPrefix("HYDEP-before-restore-") && file.pathExtension == "json" {
                    try FileManager.default.removeItem(at: file)
                }
            } catch { self.error = error.localizedDescription }
        }
        return true
    }
    @discardableResult private func transaction(_ changes: () throws -> Void) -> Bool {
        do {
            try changes()
            try context.save()
            revision += 1
            return true
        } catch {
            context.rollback()
            self.error = error.localizedDescription
            return false
        }
    }
    func backup() throws -> Data {
        let rows = try context.fetch(FetchDescriptor<DataSchema.StoredRecord>())
        let archive = Backup(records: rows.map { .init(id: $0.id, kind: $0.kind, payload: $0.payload) })
        try archive.validate()
        return try JSONEncoder().encode(archive)
    }
    @discardableResult func restore(_ archive: Backup) -> Bool {
        transaction {
            try archive.validate()
            let safety = try backup()
            let directory = try FileManager.default.url(for: .applicationSupportDirectory, in: .userDomainMask, appropriateFor: nil, create: true)
            try safety.write(to: directory.appending(path: "HYDEP-before-restore-\(UUID()).json"), options: .atomic)
            let allowedProducts = Set(plan.foods.map(\.id) + (try archive.records.filter { $0.kind == CustomProduct.kind }.map { try $0.decode(CustomProduct.self).value.id }))
            let favorites = try archive.records.filter { $0.kind == Favorite.kind }.map { try $0.decode(Favorite.self).product }
            guard Set(favorites).count == favorites.count, Set(favorites).isSubset(of: allowedProducts) else { throw StoreError.invalid }
            let incoming = Dictionary(uniqueKeysWithValues: archive.records.map { ($0.id, $0) })
            let existing = try context.fetch(FetchDescriptor<DataSchema.StoredRecord>())
            let existingIDs = Set(existing.map(\.id))
            for row in existing {
                if let replacement = incoming[row.id] {
                    row.kind = replacement.kind
                    row.payload = replacement.payload
                } else {
                    context.delete(row)
                }
            }
            for row in archive.records where !existingIDs.contains(row.id) {
                context.insert(DataSchema.StoredRecord(id: row.id, kind: row.kind, payload: row.payload))
            }
        }
    }
}
