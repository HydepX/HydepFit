import Foundation

struct TrainingPlan: Codable {
    var days: [WorkoutDay]
    var exercises: [Exercise]
    var foods: [FoodProduct]
    var guidance: [String]
}

struct WorkoutDay: Codable, Identifiable {
    var id: Int
    var week: Int
    var kind: String
    var steps: Int
    var items: [ExercisePrescription]
    var canStart: Bool { kind.hasPrefix("СИЛОВАЯ") }
}

struct ExercisePrescription: Codable, Identifiable {
    var id: Int
    var block: String
    var exerciseID: String
    var name: String
    var sets: Int
    var reps: String
    var weight: String
    var goal: String
    var rest: String
    var restSeconds: Int
    var rir: String
    var instruction: String?
}

struct Exercise: Codable, Identifiable {
    var id: String
    var name: String
    var english: String
    var tip: String?
    var media: String?
    var animation: ExerciseMedia? {
        media.map { ExerciseMedia(exerciseID: id, filename: $0) }
    }
}

struct ExerciseMedia: Identifiable {
    var id: String { exerciseID }
    var exerciseID: String
    var filename: String
}

struct ExerciseSession: Identifiable {
    var id: Int { prescription.id }
    var prescription: ExercisePrescription
    var sets: [CompletedSet]
}

protocol Record: Codable, Identifiable where ID == UUID {
    static var kind: String { get }
}

struct WorkoutSession: Record {
    static let kind = "workout"
    var id = UUID()
    var day: WorkoutDay
    var started = Date()
    var finished: Date?
    var index = 0
    var paused = false
    var restUntil: Date?
    var pausedRest: TimeInterval?

    func remaining(at date: Date) -> TimeInterval {
        pausedRest ?? max(0, restUntil?.timeIntervalSince(date) ?? 0)
    }
}

struct CompletedSet: Record {
    static let kind = "set"
    var id = UUID()
    var session: UUID
    var item: Int
    var exercise: String
    var number: Int
    var date = Date()
    var kilograms: Double?
    var repetitions: Int?
}

struct WeightRecord: Record {
    static let kind = "weight"
    var id = UUID()
    var date = Date()
    var value: Double
}

struct BodyMeasurement: Record {
    static let kind = "measurement"
    var id = UUID()
    var date = Date()
    var site: String
    var value: Double
}

struct UserProfile: Record {
    static let kind = "profile"
    var id = UUID()
    var height = 0.0
    var age = 0
    var male = true
    var activity = 1.2
    var deficit = 300.0
    var goal = 0.0

    func calories(weight: Double?) -> Double? {
        guard let weight, weight > 0, height > 0, age > 0 else { return nil }
        let bmr = 10 * weight + 6.25 * height - 5 * Double(age) + (male ? 5 : -161)
        return max(0, bmr * activity - deficit)
    }
}

struct MealType: Record {
    static let kind = "meal"
    var id = UUID()
    var name: String
}

struct AppSettings: Record {
    static let kind = "settings"
    var id = UUID()
    var sounds = true
    var vibration = true
    var awake = true
    var light = false
    var macros = true
    var accent = "Бирюзовый"
    var manual = false
    var manualCalories = 2000.0
    var proteinGoal: Double?
    var fatGoal: Double?
    var carbGoal: Double?
    var reminder = false
    var reminderHour = 19
    var meals = ["Завтрак", "Обед", "Ужин", "Перекус"].map { MealType(name: $0) }
}

struct FoodProduct: Codable, Identifiable {
    var id: String
    var name: String
    var category: String
    var kcal: Double
    var protein: Double?
    var fat: Double?
    var carbs: Double?
    var english: String?
}

struct CustomProduct: Record {
    static let kind = "product"
    var id = UUID()
    var value: FoodProduct
}

struct Favorite: Record {
    static let kind = "favorite"
    var id = UUID()
    var product: String
}

struct FoodEntry: Record {
    static let kind = "food"
    var id = UUID()
    var date = Date()
    var meal: MealType
    var product: FoodProduct
    var grams: Double
    func portion(_ nutrient: Double?) -> Double? { nutrient.map { $0 * grams / 100 } }
}

struct DayOverride: Record {
    static let kind = "dayOverride"
    var id = UUID()
    var day: WorkoutDay
}
