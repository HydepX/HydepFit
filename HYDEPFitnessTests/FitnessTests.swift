import Foundation
import ImageIO
import SwiftData
import UIKit
import XCTest
@testable import HYDEPFitness

final class FitnessTests: XCTestCase {
    @MainActor private func makeStore() throws -> FitnessStore {
        let schema = Schema(versionedSchema: DataSchema.self)
        let config = ModelConfiguration(schema: schema, isStoredInMemoryOnly: true, cloudKitDatabase: .none)
        let container = try ModelContainer(for: schema, migrationPlan: StoreMigration.self, configurations: [config])
        return FitnessStore(container: container, plan: try FitnessStore.loadPlan())
    }

    @MainActor func testProgramAndMedia() throws {
        let plan = try FitnessStore.loadPlan()
        XCTAssertEqual(plan.days.map(\.id), Array(1...30))
        XCTAssertEqual(plan.days.flatMap(\.items).count, 168)
        XCTAssertEqual(plan.days.filter(\.canStart).count, 13)
        XCTAssertFalse(plan.days[1].canStart)
        for exercise in plan.exercises {
            guard let file = exercise.media else {
                XCTAssertFalse(plan.days.flatMap(\.items).contains { $0.exerciseID == exercise.id })
                if exercise.id != "C10" { XCTAssertEqual(exercise.link?.scheme, "https") }
                continue
            }
            let url = try XCTUnwrap(Bundle.main.url(forResource: file, withExtension: nil, subdirectory: "Media"))
            let source = try XCTUnwrap(CGImageSourceCreateWithURL(url as CFURL, nil), file)
            let frameCount = CGImageSourceGetCount(source)
            if exercise.id == "C05" || exercise.id == "C07" {
                XCTAssertEqual(frameCount, 1, file)
            } else {
                XCTAssertGreaterThan(frameCount, 1, file)
            }
            let options = [kCGImageSourceShouldCache: false] as CFDictionary
            let first = try XCTUnwrap(CGImageSourceCreateImageAtIndex(source, 0, options), file)
            XCTAssertGreaterThanOrEqual(first.height, 1080, file)
            for index in 0..<frameCount {
                autoreleasepool {
                    let frame = CGImageSourceCreateImageAtIndex(source, index, options)
                    XCTAssertEqual(frame?.width, first.width, "\(file) frame \(index)")
                    XCTAssertEqual(frame?.height, first.height, "\(file) frame \(index)")
                }
            }
        }
        XCTAssertTrue(plan.days[0].items.contains { $0.restSeconds == 105 })
    }

    @MainActor func testFullSizeExercisePlaybackAndStaticFallback() async throws {
        let view = ExerciseFrameView(frame: CGRect(x: 0, y: 0, width: 333, height: 286))
        defer { view.clear() }
        XCTAssertEqual(view.contentMode, .scaleAspectFit)
        view.show(filename: "H01.gif", fullSize: true, plays: true)
        let firstFrame = try XCTUnwrap(view.image?.cgImage?.dataProvider?.data) as Data
        XCTAssertEqual(view.image?.cgImage?.height, 1080)
        // The source starts with a 1-second hold, then shows a different pose.
        var advanced = false
        for _ in 0..<24 {
            try await Task.sleep(for: .milliseconds(160))
            if let data = view.image?.cgImage?.dataProvider?.data, data as Data != firstFrame {
                advanced = true
                break
            }
        }
        XCTAssertTrue(advanced, "The looping GIF never advanced from its first frame")

        view.show(filename: "C07.webp", fullSize: true, plays: true)
        let stillImage = try XCTUnwrap(view.image)
        XCTAssertEqual(stillImage.cgImage?.height, 1080)
        try await Task.sleep(for: .milliseconds(200))
        XCTAssertTrue(view.image === stillImage)
    }

    @MainActor func testDayProgressCountsPlannedSetsFromThisWorkout() throws {
        let store = try makeStore()
        let day = store.days[0]
        let empty = WorkoutDayProgress(day: day)
        XCTAssertEqual(empty.completedExercises, 0)
        XCTAssertEqual(empty.remainingExercises, 11)
        XCTAssertEqual(empty.remainingSets, 20)
        let workout = try XCTUnwrap(store.startWorkout(day))
        let first = day.items[0]
        let main = try XCTUnwrap(day.items.first { $0.sets > 1 })
        let records = [
            CompletedSet(session: workout.id, item: first.id, exercise: first.exerciseID, number: 1, repetitions: 120),
            CompletedSet(session: workout.id, item: first.id, exercise: first.exerciseID, number: 2, repetitions: 60),
            CompletedSet(session: workout.id, item: main.id, exercise: main.exerciseID, number: 1, repetitions: 10),
            CompletedSet(session: UUID(), item: day.items[1].id, exercise: day.items[1].exerciseID, number: 1, repetitions: 30)
        ]
        XCTAssertTrue(store.writeAll(records))
        let partial = WorkoutDayProgress(day: day, sets: store.sets(for: workout))
        XCTAssertEqual(partial.completedExercises, 1)
        XCTAssertEqual(partial.remainingExercises, 10)
        XCTAssertEqual(partial.completedSets, 2)
        XCTAssertEqual(partial.remainingSets, 18)
        XCTAssertEqual(partial.fraction, 0.1, accuracy: 0.001)
        let planned = day.items.flatMap { exercise in
            (1...exercise.sets).map {
                CompletedSet(session: workout.id, item: exercise.id, exercise: exercise.exerciseID, number: $0, repetitions: 10)
            }
        }
        let finished = WorkoutDayProgress(day: day, sets: planned)
        XCTAssertEqual(finished.remainingSets, 0)
        XCTAssertEqual(finished.remainingExercises, 0)
        XCTAssertEqual(finished.fraction, 1)
    }

    @MainActor func testSetOptionsFollowWeightRepAndTimePrescriptions() throws {
        let plan = try FitnessStore.loadPlan()
        let day = plan.days[0]
        let timed = day.items[0]
        XCTAssertTrue(timed.weightOptions.isEmpty)
        XCTAssertEqual(timed.repetitionOptions, Array(stride(from: 120, through: 180, by: 5)))
        XCTAssertEqual(day.items[1].repetitionOptions, [30, 35, 40])
        XCTAssertEqual(day.items.last?.repetitionOptions, [30])

        var squat = day.items[4]
        XCTAssertEqual(squat.weightOptions, [4, 4.5, 5, 5.5, 6])
        XCTAssertEqual(squat.repetitionOptions, [8, 9, 10, 11, 12])
        squat.weight = " 0,5 - 1,25 кг"
        squat.reps = "8–10/сторона"
        XCTAssertEqual(squat.weightOptions, [0.5, 1, 1.25])
        XCTAssertEqual(squat.repetitionOptions, [8, 9, 10])
        squat.weight = "вес тела"
        squat.reps = "по желанию"
        XCTAssertTrue(squat.weightOptions.isEmpty)
        XCTAssertTrue(squat.repetitionOptions.isEmpty)
    }

    @MainActor func testDeleteSetRenumbersOnlyThatExerciseAndUpdatesProgress() throws {
        let store = try makeStore()
        let day = store.days[0]
        let index = try XCTUnwrap(day.items.firstIndex { $0.sets == 3 })
        let item = day.items[index]
        let session = WorkoutSession(day: day, index: index)
        let earlier = WorkoutSession(day: day, finished: Date())
        XCTAssertTrue(store.writeAll([session, earlier]))
        let marks = (1...4).map {
            CompletedSet(session: session.id, item: item.id, exercise: item.exerciseID, number: $0, repetitions: 7 + $0)
        }
        let otherItem = day.items[0]
        let warmup = CompletedSet(session: session.id, item: otherItem.id, exercise: otherItem.exerciseID, number: 1, repetitions: 120)
        let history = CompletedSet(session: earlier.id, item: item.id, exercise: item.exerciseID, number: 1, repetitions: 8)
        XCTAssertTrue(store.writeAll(marks + [warmup, history]))

        XCTAssertTrue(store.removeSet(marks[3]))
        XCTAssertEqual(WorkoutDayProgress(day: day, sets: store.sets(for: session)).completedSets, 4)
        XCTAssertTrue(store.removeSet(marks[1]))
        XCTAssertFalse(store.removeSet(marks[1]))
        let remaining = store.sets(for: session, item: item.id)
        XCTAssertEqual(remaining.map(\.id), [marks[0].id, marks[2].id])
        XCTAssertEqual(remaining.map(\.number), [1, 2])
        XCTAssertEqual(remaining.map(\.repetitions), [8, 10])
        XCTAssertEqual(store.sets(for: session, item: otherItem.id).map(\.id), [warmup.id])
        XCTAssertEqual(store.sets(for: earlier).map(\.id), [history.id])
        let progress = WorkoutDayProgress(day: day, sets: store.sets(for: session))
        XCTAssertEqual(progress.completedSets, 3)
        XCTAssertEqual(progress.remainingSets, 17)
        XCTAssertEqual(progress.completedExercises, 1)

        XCTAssertTrue(store.record(session, kilograms: 4.5, repetitions: 13))
        XCTAssertEqual(store.sets(for: session, item: item.id).map(\.number), [1, 2, 3])
        XCTAssertEqual(store.active?.index, index + 1)
        XCTAssertEqual(store.active?.isResting, true)
        XCTAssertNoThrow(try Backup.read(store.backup()))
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

    @MainActor func testWorkoutControlsAndAdditionalSets() throws {
        let store = try makeStore()
        XCTAssertNil(store.startWorkout(store.days[1]))
        let initial = try XCTUnwrap(store.startWorkout(store.days[0]))
        let now = Date()
        store.toggleWorkoutClock(initial, now: now)
        let running = try XCTUnwrap(store.active)
        store.toggleWorkoutClock(running, now: now.addingTimeInterval(12))
        let paused = try XCTUnwrap(store.active)
        XCTAssertEqual(paused.elapsed(at: now.addingTimeInterval(40)), 12, accuracy: 0.001)
        store.resetWorkoutClock(paused)
        XCTAssertEqual(store.active?.elapsed(at: now.addingTimeInterval(45)), 0)

        store.startManualRest(initial, now: now)
        let resting = try XCTUnwrap(store.active)
        XCTAssertEqual(resting.remaining(at: now), 60, accuracy: 0.001)
        XCTAssertNil(store.endWorkoutRest(resting, expired: true, now: now))
        store.toggleWorkoutRest(resting, now: now.addingTimeInterval(10))
        let pausedRest = try XCTUnwrap(store.active)
        store.extendWorkoutRest(pausedRest, now: now.addingTimeInterval(20))
        XCTAssertEqual(store.active?.pausedRest, 70)
        XCTAssertEqual(store.endWorkoutRest(resting, expired: false, now: now)?.index, 0)

        XCTAssertTrue(store.record(initial, kilograms: nil, repetitions: 120, now: now))
        let next = try XCTUnwrap(store.active)
        XCTAssertEqual(next.index, 1)
        store.moveWorkout(next, by: -1, now: now)
        XCTAssertTrue(store.record(initial, kilograms: nil, repetitions: 60, now: now))
        XCTAssertEqual(store.sets(for: initial).map(\.number), [1, 2])
        XCTAssertTrue(store.finishWorkout(initial, now: now)?.isCompleted == true)
        XCTAssertNil(store.active)
        XCTAssertNoThrow(try Backup.read(store.backup()))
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

    @MainActor func testLegacyAndTwoMonthRoundTrip() throws {
        for version in [1, 2] {
            let store = try makeStore()
            let original = store.days[0]
            let past = WorkoutSession(day: original, finished: .now)
            let lift = try XCTUnwrap(original.items.first { $0.block == "Основное" && $0.exerciseID == "M01" })
            let set = CompletedSet(session: past.id, item: lift.id, exercise: lift.exerciseID,
                                   number: 1, kilograms: 4.5, repetitions: 9)
            let rehearsal = original.items[3]
            let warmup = CompletedSet(session: past.id, item: rehearsal.id, exercise: rehearsal.exerciseID,
                                      number: 1, kilograms: 1, repetitions: 5)
            let settings = AppSettings(light: true)
            let food = FoodEntry(meal: settings.meals[0], product: store.plan.foods[0], grams: 100)
            var edited = original
            edited.items[0].reps = "90 сек"
            let old = Backup(schemaVersion: version, records: [
                try Backup.Row(settings), try Backup.Row(food), try Backup.Row(past), try Backup.Row(set),
                try Backup.Row(warmup), try Backup.Row(DayOverride(day: edited))
            ])
            XCTAssertTrue(store.restore(try Backup.read(JSONEncoder().encode(old), plan: store.plan)))
            XCTAssertEqual(store.month, .first)
            XCTAssertEqual(store.days[0].items[0].reps, "90 сек")
            XCTAssertNil(store.settings.secondMonthStart)

            let start = Date(timeIntervalSinceReferenceDate: 123456)
            XCTAssertTrue(store.selectMonth(.second, now: start))
            XCTAssertEqual(store.days.map(\.number), Array(1...30))
            XCTAssertEqual(store.days.map(\.id), Array(31...60))
            XCTAssertEqual(store.days.filter(\.canStart).count, 13)
            XCTAssertNil(store.startWorkout(original))
            var second = store.days[0]
            second.items[0].reps = "210 сек"
            XCTAssertTrue(store.write(DayOverride(day: second)))
            let current = try XCTUnwrap(store.startWorkout(store.days[0]))
            let squat = try XCTUnwrap(second.items.first { $0.block == "Основное" && $0.exerciseID == "M01" })
            XCTAssertEqual(store.lastWorkingWeight(for: squat, before: current), 4.5)
            XCTAssertNil(store.lastWorkingWeight(for: second.items[6], before: current))
            XCTAssertTrue(store.record(current, kilograms: nil, repetitions: 210))
            XCTAssertFalse(store.selectMonth(.first))

            let archive = try Backup.read(store.backup(), plan: store.plan)
            XCTAssertEqual(archive.schemaVersion, 3)
            let restored = try makeStore()
            XCTAssertTrue(restored.restore(archive))
            XCTAssertEqual(restored.month, .second)
            XCTAssertEqual(restored.active?.id, current.id)
            XCTAssertEqual(restored.active?.index, 1)
            XCTAssertEqual(restored.sets(for: current).map(\.repetitions), [210])
            XCTAssertEqual(restored.settings.id, settings.id)
            XCTAssertTrue(restored.settings.light)
            XCTAssertEqual(restored.all(FoodEntry.self).first?.id, food.id)
            let prior = try XCTUnwrap(restored.all(WorkoutSession.self).first { $0.id == past.id })
            XCTAssertEqual(prior.day.items[0].reps, original.items[0].reps)
            XCTAssertEqual(prior.finished, past.finished)
            XCTAssertEqual(restored.sets(for: prior, item: lift.id).first?.kilograms, 4.5)
            XCTAssertEqual(restored.sets(for: prior, item: lift.id).first?.repetitions, 9)
            XCTAssertNotNil(restored.finishWorkout(try XCTUnwrap(restored.active)))
            XCTAssertTrue(restored.selectMonth(.first))
            XCTAssertEqual(restored.days[0].items[0].reps, "90 сек")
            XCTAssertTrue(restored.selectMonth(.second))
            XCTAssertEqual(restored.settings.secondMonthStart, start)
            XCTAssertEqual(restored.days[0].items[0].reps, "210 сек")
            XCTAssertEqual(Set(restored.all(WorkoutSession.self).map(\.day.id)), Set([1, 31]))
        }
    }

    @MainActor func testMonthSelectionSurvivesReopeningStore() throws {
        let directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let schema = Schema(versionedSchema: DataSchema.self)
        let config = ModelConfiguration(schema: schema, url: directory.appending(path: "test.store"), cloudKitDatabase: .none)
        let plan = try FitnessStore.loadPlan()
        let start = Date(timeIntervalSinceReferenceDate: 123456)
        do {
            let container = try ModelContainer(for: schema, migrationPlan: StoreMigration.self, configurations: [config])
            let store = FitnessStore(container: container, plan: plan)
            XCTAssertTrue(store.selectMonth(.second, now: start))
            XCTAssertNotNil(store.startWorkout(store.days[0]))
        }
        let reopened = try ModelContainer(for: schema, migrationPlan: StoreMigration.self, configurations: [config])
        let store = FitnessStore(container: reopened, plan: plan)
        XCTAssertEqual(store.month, .second)
        XCTAssertEqual(store.settings.secondMonthStart, start)
        XCTAssertEqual(store.active?.day.id, 31)
    }

    func testMigrateVersionOneBackup() throws {
        let old = Backup(schemaVersion: 1, records: [])
        XCTAssertEqual(try Backup.read(JSONEncoder().encode(old)).schemaVersion, Backup.currentVersion)
    }

    @MainActor func testRestoreHTMLPrototypeBackup() throws {
        let source = #"""
        {
            "app": "HYDEP Fitness", "schemaVersion": 1, "version": 8, "exportedAt": "2026-11-23T12:00:00.000Z",
            "data": {
                "done": {"1": "2026-11-21T19:00:00.000Z"},
                "logs": {
                    "1-0": {"sets": [{"weight": "", "reps": "120"}, {"weight": null, "reps": 50}]},
                    "3-0": [{"weight": "", "reps": "115", "at": "2026-11-22T19:00:00.000Z"}],
                    "5-0": {"weight": "", "reps": 100, "at": "2026-11-23T09:00:00.000Z"}
                },
                "weights": [{"date": "2026-11-23", "value": 81}],
                "measurements": [{"date": "2026-11-23", "waist": 85, "neck": 37}],
                "food": [{"date": "2026-11-23", "name": "Яблоко", "category": "Фрукты и ягоды", "meal": "Стандартный",
                          "portion": 150, "kcal": 78, "protein": null}],
                "profile": {"sex": "female", "age": 30, "height": 170, "activity": 1.375, "rate": 0.5, "goal": 75},
                "settings": {"theme": "light", "accent": "#5a82e8", "reminderTime": "20:45",
                             "calMode": "manual", "manualCal": 1800, "meals": ["Обед"]},
                "customFoods": [{"name": "Домашний суп", "category": "Супы", "kcal": 55, "protein": 3}],
                "favorites": ["Гречка варёная"]
            }
        }
        """#
        let store = try makeStore()
        let backup = try Backup.read(Data(source.utf8), plan: store.plan)
        XCTAssertTrue(store.restore(backup))
        XCTAssertTrue(store.restore(backup))
        let sessions = store.all(WorkoutSession.self)
        XCTAssertEqual(sessions.count, 3)
        XCTAssertEqual(sessions.filter(\.isCompleted).map(\.day.id), [1])
        XCTAssertEqual(sessions.filter { $0.endedEarly == true }.map(\.day.id), [3])
        XCTAssertEqual(store.active?.day.id, 5)
        XCTAssertEqual(store.active?.index, 1)
        XCTAssertEqual(store.all(CompletedSet.self).count, 4)
        XCTAssertEqual(store.all(WeightRecord.self).first?.value, 81)
        XCTAssertEqual(Set(store.all(BodyMeasurement.self).map(\.site)), Set(["Талия", "Шея"]))
        let food = try XCTUnwrap(store.all(FoodEntry.self).first)
        XCTAssertEqual(food.meal.name, "Стандартный")
        XCTAssertEqual(food.portion(food.product.kcal), 78)
        XCTAssertNil(food.product.protein)
        XCTAssertEqual(store.settings.accent, "Синий")
        XCTAssertEqual(store.settings.reminderMinute, 45)
        XCTAssertEqual(store.calorieGoal, 1800)
        XCTAssertEqual(store.all(Favorite.self).count, 1)
        XCTAssertTrue(store.eraseAll())
        XCTAssertNil(store.active)
        XCTAssertTrue(store.all(FoodEntry.self).isEmpty)
        XCTAssertFalse(store.settings.light)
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
