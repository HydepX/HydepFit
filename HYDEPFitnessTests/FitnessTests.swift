import Foundation
import SwiftData
import XCTest
@testable import HYDEPFitness

final class FitnessTests: XCTestCase {
    @MainActor private func makeStore() throws -> FitnessStore {
        let schema = Schema(versionedSchema: DataSchema.self)
        let config = ModelConfiguration(schema: schema, isStoredInMemoryOnly: true, cloudKitDatabase: .none)
        let container = try ModelContainer(for: schema, migrationPlan: StoreMigration.self, configurations: [config])
        return FitnessStore(context: container.mainContext, plan: try FitnessStore.loadPlan())
    }

    @MainActor func testProgramAndMedia() throws {
        let plan = try FitnessStore.loadPlan()
        XCTAssertEqual(plan.days.map(\.id), Array(1...30))
        XCTAssertEqual(plan.days.flatMap(\.items).count, 168)
        XCTAssertEqual(plan.days.filter(\.canStart).count, 13)
        XCTAssertFalse(plan.days[1].canStart)
        for exercise in plan.exercises {
            let file = try XCTUnwrap(exercise.media)
            XCTAssertNotNil(Bundle.main.url(forResource: file, withExtension: nil, subdirectory: "Media"))
        }
        XCTAssertTrue(plan.days[0].items.contains { $0.restSeconds == 105 })
    }

    @MainActor func testRecordEditAndRestoreActiveWorkout() throws {
        let store = try makeStore()
        let day = store.days[0]
        let index = try XCTUnwrap(day.items.firstIndex { $0.sets > 1 && $0.restSeconds == 105 })
        let session = WorkoutSession(day: day, index: index)
        XCTAssertTrue(store.write(session))
        let now = Date()
        store.record(session, kilograms: 4, repetitions: 10, now: now)
        let active = try XCTUnwrap(store.active)
        XCTAssertEqual(active.remaining(at: now.addingTimeInterval(60)), 45, accuracy: 0.001)
        XCTAssertEqual(active.remaining(at: now.addingTimeInterval(120)), 0)
        var set = try XCTUnwrap(store.sets(for: active).first)
        set.repetitions = 11
        XCTAssertTrue(store.write(set))
        let backup = try Backup.read(store.backup())
        let restored = try makeStore()
        restored.restore(backup)
        restored.restore(backup)
        XCTAssertEqual(restored.active?.id, session.id)
        XCTAssertEqual(restored.all(CompletedSet.self).count, 1)
        XCTAssertEqual(restored.all(CompletedSet.self).first?.repetitions, 11)
        XCTAssertEqual(restored.active?.restUntil, active.restUntil)
    }

    @MainActor func testProfilesFoodsAndMeasurements() throws {
        let store = try makeStore()
        let profile = UserProfile(height: 180, age: 30, male: true, activity: 1.2, deficit: 300)
        XCTAssertEqual(try XCTUnwrap(profile.calories(weight: 80)), 1836, accuracy: 0.001)
        let product = FoodProduct(id: "test", name: "Тест", category: "Мои", kcal: 100, protein: 10)
        let food = FoodEntry(meal: MealType(name: "Обед"), product: product, grams: 150)
        XCTAssertEqual(food.portion(product.protein), 15)
        XCTAssertNil(food.portion(product.carbs))
        let measurement = BodyMeasurement(site: "Талия", value: 80)
        let weight = WeightRecord(value: 80)
        XCTAssertTrue(store.write(CustomProduct(value: product)))
        XCTAssertTrue(store.write(food))
        XCTAssertTrue(store.write(measurement))
        XCTAssertTrue(store.write(weight))
        let settings = AppSettings(light: true)
        XCTAssertTrue(store.write(settings))
        let restored = try makeStore()
        restored.restore(try Backup.read(store.backup()))
        XCTAssertEqual(restored.all(BodyMeasurement.self).first?.id, measurement.id)
        XCTAssertEqual(restored.all(WeightRecord.self).first?.value, 80)
        XCTAssertTrue(restored.settings.light)
        XCTAssertEqual(restored.products.first(where: { $0.id == product.id })?.protein, 10)
    }

    func testMigrateVersionOneBackup() throws {
        let old = Backup(schemaVersion: 1, records: [])
        XCTAssertEqual(try Backup.read(JSONEncoder().encode(old)).schemaVersion, Backup.currentVersion)
    }

    func testRejectMalformedFutureAndOrphanedBackups() throws {
        XCTAssertThrowsError(try Backup.read(Data("{}".utf8)))
        let future = Backup(schemaVersion: 99, records: [])
        XCTAssertThrowsError(try Backup.read(JSONEncoder().encode(future)))
        let orphan = CompletedSet(session: UUID(), item: 1, exercise: "H01", number: 1)
        let row = Backup.Row(id: orphan.id, kind: CompletedSet.kind, payload: try JSONEncoder().encode(orphan))
        XCTAssertThrowsError(try Backup(records: [row]).validate())
    }
}
