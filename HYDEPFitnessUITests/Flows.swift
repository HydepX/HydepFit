import XCTest

final class Flows: XCTestCase {
    @MainActor private func launch() -> XCUIApplication {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-ui-testing", "-AppleLanguages", "(ru)"]
        app.launch()
        XCTAssertTrue(app.buttons["tab-training"].waitForExistence(timeout: 10))
        return app
    }

    @MainActor func testHomeScreenAppIconOpensFitness() {
        let app = launch()
        XCUIDevice.shared.press(.home)
        let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        let icon = springboard.descendants(matching: .any).matching(NSPredicate(
            format: "label == %@ OR identifier == %@", "HYDEP Fitness", "com.hydepx.hydepfitness"
        )).firstMatch
        for _ in 0..<3 {
            if icon.wait(for: \.isHittable, toEqual: true, timeout: 2) { break }
            springboard.swipeLeft()
        }
        XCTAssertTrue(icon.isHittable, springboard.debugDescription)
        capture("29-Иконка на домашнем экране")
        icon.tap()
        XCTAssertTrue(app.wait(for: .runningForeground, timeout: 5))
        XCTAssertTrue(app.buttons["tab-training"].waitForExistence(timeout: 10))
    }

    @MainActor func testStartSecondMonthAndReturnToFirst() {
        let app = launch()
        let change = app.buttons["switchMonth"]
        change.tap()
        app.alerts.buttons["Начать"].tap()
        let firstDay = app.buttons["planDay-31"]
        XCTAssertTrue(firstDay.waitForExistence(timeout: 5))
        change.tap()
        XCTAssertTrue(app.buttons["planDay-1"].waitForExistence(timeout: 5))
        change.tap()
        XCTAssertTrue(firstDay.waitForExistence(timeout: 5))
        app.buttons["tab-progress"].tap()
        app.buttons["tab-training"].tap()
        XCTAssertTrue(firstDay.waitForExistence(timeout: 5))
        firstDay.tap()
        let start = app.buttons["startWorkout"]
        reveal(start, in: app)
        start.tap()
        XCTAssertTrue(app.staticTexts["Спокойный шаг на месте"].waitForExistence(timeout: 5))
        app.buttons["К плану дня"].tap()
        app.buttons["К расписанию"].tap()
        XCTAssertFalse(change.exists)
        XCTAssertTrue(app.buttons["Продолжить · день 1 →"].waitForExistence(timeout: 5))
    }

    @MainActor func testScheduleExerciseAndRest() {
        let app = launch()
        XCTAssertTrue(app.staticTexts["Мои тренировки"].exists)
        for tab in ["training", "food", "progress", "settings"] {
            XCTAssertTrue(app.buttons["tab-\(tab)"].exists)
        }
        capture("01-Расписание")

        app.buttons["planDay-2"].tap()
        XCTAssertTrue(app.staticTexts["Цель · 6000 шагов"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["startWorkout"].exists)
        app.buttons["К расписанию"].tap()
        app.buttons["planDay-1"].tap()
        XCTAssertTrue(app.staticTexts["11 упражнений"].exists)
        checkDayProgress(app, exercises: 0, sets: 0)
        capture("02-План")
        app.buttons["startWorkout"].tap()
        XCTAssertTrue(app.staticTexts["Бег на месте"].waitForExistence(timeout: 5))
        capture("03-Упражнение")

        let toggle = app.buttons["toggleExerciseClock"]
        reveal(toggle, in: app)
        toggle.tap()
        XCTAssertEqual(toggle.label, "Пауза")
        toggle.tap()
        XCTAssertEqual(toggle.label, "▶ Продолжить")
        app.buttons["resetExerciseClock"].tap()
        XCTAssertEqual(app.staticTexts["exerciseClock"].label, "00:00")

        app.buttons["Отдых"].tap()
        XCTAssertTrue(app.staticTexts["Отдыхай"].waitForExistence(timeout: 5))
        app.buttons["pauseRest"].tap()
        XCTAssertEqual(app.buttons["pauseRest"].label, "Продолжить")
        let before = seconds(app.staticTexts["restClock"].label)
        app.buttons["+20 сек"].tap()
        XCTAssertEqual(seconds(app.staticTexts["restClock"].label), before + 20)
        capture("04-Отдых")
        app.buttons["skipRest"].tap()
        XCTAssertTrue(app.staticTexts["Бег на месте"].exists)

        let save = app.buttons["saveSet"]
        reveal(save, in: app)
        let timeChoices = app.buttons["setRepsChoices"]
        timeChoices.tap()
        let twoMinutes = app.buttons["120"]
        XCTAssertTrue(twoMinutes.waitForExistence(timeout: 5))
        capture("30-Время из списка")
        twoMinutes.tap()
        reveal(save, in: app)
        save.tap()
        XCTAssertTrue(app.staticTexts["Круги руками"].waitForExistence(timeout: 5))
        checkDayProgress(app, exercises: 1, sets: 1)
        capture("16-Прогресс дня после подхода")
        let previous = app.buttons["previousExercise"]
        reveal(previous, in: app)
        previous.tap()
        XCTAssertTrue(app.staticTexts["Бег на месте"].exists)
        let edit = app.buttons["Изменить подход 1"]
        reveal(edit, in: app)
        edit.tap()
        let editTimeChoices = app.buttons["editSetRepsChoices"]
        XCTAssertTrue(editTimeChoices.waitForExistence(timeout: 5))
        editTimeChoices.tap()
        app.buttons["Ввести вручную"].tap()
        let edited = app.textFields["editSetReps"]
        XCTAssertTrue(edited.waitForExistence(timeout: 5))
        capture("17-Редактирование подхода")
        replace(edited, from: "120", to: "131", in: app)
        reveal(app.buttons["Сохранить"], in: app)
        app.buttons["Сохранить"].tap()
        let summary = app.staticTexts["setSummary-1"]
        XCTAssertTrue(summary.waitForExistence(timeout: 5))
        XCTAssertTrue(summary.label.contains("131 сек"))
        XCTAssertTrue(app.buttons["saveSet"].label.contains("Дополнительный подход"))

        let back = app.buttons["К плану дня"]
        reveal(back, in: app, direction: .down)
        back.tap()
        XCTAssertTrue(app.buttons["startWorkout"].label.contains("Продолжить тренировку"))
        checkDayProgress(app, exercises: 1, sets: 1)
        app.buttons["startWorkout"].tap()
        XCTAssertTrue(app.staticTexts["Бег на месте"].exists)

        let manualTime = app.textFields["setReps"]
        replace(manualTime, from: "131", to: "197", in: app)
        reveal(save, in: app)
        save.tap()
        let extra = app.buttons["Изменить подход 2"]
        reveal(extra, in: app, direction: .down)
        XCTAssertTrue(app.staticTexts["setSummary-2"].label.contains("197 сек"))
        extra.tap()
        let remove = app.buttons["Удалить подход"]
        XCTAssertTrue(remove.waitForExistence(timeout: 5))
        remove.tap()
        let confirm = app.alerts["Удалить подход 2?"]
        XCTAssertTrue(confirm.waitForExistence(timeout: 5))
        capture("32-Удаление подхода")
        confirm.buttons["Отмена"].tap()
        remove.tap()
        confirm.buttons["Удалить"].tap()
        XCTAssertTrue(extra.waitForNonExistence(timeout: 5))
        checkDayProgress(app, exercises: 1, sets: 1)
    }

    @MainActor func testFoodSearchAddEditAndDelete() {
        let app = launch()
        app.buttons["tab-food"].tap()
        XCTAssertTrue(app.staticTexts["СУТОЧНЫЙ БАЛАНС"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["foodDate"].label.contains("Сегодня"))
        capture("05-Питание")
        app.buttons["Предыдущий день"].tap()
        XCTAssertFalse(app.staticTexts["foodDate"].label.contains("Сегодня"))
        app.buttons["Следующий день"].tap()

        app.buttons["addFood"].tap()
        let search = app.textFields["Поиск продукта"]
        XCTAssertTrue(search.waitForExistence(timeout: 5))
        capture("06-Добавить еду")
        search.tap()
        search.typeText("apple")
        let apple = app.buttons["Яблоко"]
        XCTAssertTrue(apple.waitForExistence(timeout: 5))
        apple.tap()
        let grams = app.textFields["Порция, г"]
        replace(grams, from: "100", to: "150", in: app)
        let preview = app.staticTexts["portionCalories"]
        reveal(preview, in: app)
        XCTAssertEqual(preview.label, "78 ккал")
        let save = app.buttons["saveFoodEntry"]
        reveal(save, in: app)
        save.tap()

        let entry = app.buttons["Изменить запись: Яблоко"]
        reveal(entry, in: app)
        XCTAssertTrue((entry.value as? String)?.contains("150 г") == true)
        entry.tap()
        XCTAssertTrue(app.staticTexts["Изменить запись"].waitForExistence(timeout: 5))
        capture("19-Редактирование записи питания")
        replace(grams, from: "150", to: "200", in: app)
        reveal(save, in: app)
        save.tap()
        XCTAssertTrue((entry.value as? String)?.contains("104 ккал") == true)

        app.buttons["Удалить запись: Яблоко"].tap()
        app.alerts.buttons["Удалить"].tap()
        XCTAssertFalse(entry.exists)
    }

    @MainActor func testAutomaticRestAndWorkoutHistory() {
        let app = launch()
        app.buttons["planDay-1"].tap()
        app.buttons["startWorkout"].tap()

        for _ in 0..<4 { advanceExercise(app) }
        XCTAssertEqual(app.staticTexts["exerciseName"].label, "Приседания с гантелью у груди")
        let save = app.buttons["saveSet"]
        reveal(save, in: app)
        let weightChoices = app.buttons["setWeightChoices"]
        weightChoices.tap()
        let weight = app.buttons["4,5"]
        XCTAssertTrue(weight.waitForExistence(timeout: 5))
        capture("31-Вес из списка")
        weight.tap()
        let repChoices = app.buttons["setRepsChoices"]
        reveal(repChoices, in: app)
        repChoices.tap()
        app.buttons["10"].tap()
        reveal(save, in: app)
        save.tap()
        XCTAssertTrue(app.staticTexts["АВТОМАТИЧЕСКИЙ ОТДЫХ"].waitForExistence(timeout: 5))
        checkDayProgress(app, exercises: 0, sets: 1)
        XCTAssertTrue(app.staticTexts["setSummary-1"].label.contains("4,5 кг · 10 повт."))
        XCTAssertTrue((95...105).contains(seconds(app.staticTexts["restClock"].label)))
        app.buttons["pauseRest"].tap()
        capture("13-Автоматический отдых")
        app.buttons["skipRest"].tap()
        XCTAssertEqual(app.staticTexts["exerciseName"].label, "Приседания с гантелью у груди")
        for _ in 0..<7 { advanceExercise(app) }

        XCTAssertTrue(app.staticTexts["Тренировка завершена!"].waitForExistence(timeout: 5))
        checkDayProgress(app, exercises: 0, sets: 1)
        capture("14-Завершение")
        app.buttons["К прогрессу"].tap()
        let history = app.buttons["workoutHistory-1"]
        reveal(history, in: app)
        capture("28-Календарь и история занятий")
        history.tap()
        XCTAssertTrue(app.staticTexts["История подходов"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["1 подходов записано"].exists)
        capture("15-История подходов")
        let edit = app.buttons["Изменить подход 1"]
        reveal(edit, in: app)
        edit.tap()
        let remove = app.buttons["Удалить подход"]
        XCTAssertTrue(remove.waitForExistence(timeout: 5))
        remove.tap()
        app.alerts.buttons["Удалить"].tap()
        XCTAssertTrue(app.staticTexts["0 подходов записано"].waitForExistence(timeout: 5))
        checkDayProgress(app, exercises: 0, sets: 0)
    }

    @MainActor func testProgressRecords() {
        let app = launch()
        app.buttons["tab-progress"].tap()
        XCTAssertTrue(app.staticTexts["Мой прогресс"].waitForExistence(timeout: 5))
        capture("07-Прогресс")
        let profile = app.buttons["Сохранить параметры"]
        reveal(profile, in: app)
        profile.tap()
        let weight = app.textFields["Вес, кг"]
        reveal(weight, in: app)
        weight.tap()
        weight.typeText("81")
        dismissKeyboard(app)
        let logWeight = app.buttons["＋ Записать"]
        reveal(logWeight, in: app)
        logWeight.tap()
        XCTAssertTrue(app.staticTexts["currentWeight"].label.contains("81 кг"))
        let editWeight = app.buttons["Изменить вес 81 кг"]
        reveal(editWeight, in: app)
        editWeight.tap()
        capturePanel("Изменить вес", image: "22-Редактирование веса", in: app)

        let waist = app.textFields["Талия, см"]
        reveal(waist, in: app)
        waist.tap()
        waist.typeText("84")
        dismissKeyboard(app)
        let logMeasurements = app.buttons["Сохранить замеры"]
        reveal(logMeasurements, in: app)
        logMeasurements.tap()
        let saved = app.staticTexts.containing(NSPredicate(format: "label CONTAINS %@", "Талия: 84 см")).firstMatch
        reveal(saved, in: app)
        capture("27-Вес и замеры")
        let editMeasurements = app.buttons.containing(NSPredicate(format: "label BEGINSWITH %@", "Изменить замеры за")).firstMatch
        reveal(editMeasurements, in: app)
        editMeasurements.tap()
        capturePanel("Изменить замеры", image: "23-Редактирование замеров", in: app)

        app.buttons["tab-food"].tap()
        XCTAssertNotEqual(app.staticTexts["calorieGoal"].label, "—")
    }

    @MainActor func testSettingsMealsFavoritesAndPrivacy() {
        let app = launch()
        app.buttons["tab-settings"].tap()
        let sound = app.buttons["Звуковые сигналы"]
        XCTAssertTrue(sound.waitForExistence(timeout: 5))
        capture("08-Настройки")
        sound.tap()
        XCTAssertEqual(sound.value as? String, "Выключено")
        let meals = app.buttons["mealSettings"]
        reveal(meals, in: app)
        meals.tap()
        let addMeal = app.buttons["＋ Ещё приём пищи"]
        XCTAssertTrue(addMeal.waitForExistence(timeout: 5))
        capture("09-Приёмы пищи")
        reveal(addMeal, in: app)
        addMeal.tap()
        let save = app.buttons["Сохранить"]
        reveal(save, in: app)
        save.tap()
        XCTAssertTrue(meals.label.contains("5"))

        let products = app.buttons["Мои продукты и избранное →"]
        reveal(products, in: app)
        products.tap()
        XCTAssertTrue(app.staticTexts["Мои продукты"].waitForExistence(timeout: 5))
        capture("10-Мои продукты")
        let favorite = app.buttons["В избранное: Гречка варёная"]
        reveal(favorite, in: app)
        favorite.tap()
        let removeFavorite = app.buttons["Убрать из избранного: Гречка варёная"].firstMatch
        XCTAssertTrue(removeFavorite.exists)

        app.buttons["tab-settings"].tap()
        let theme = app.buttons["Тема"]
        reveal(theme, in: app)
        theme.tap()
        app.buttons["Светлая"].tap()
        XCTAssertEqual(theme.value as? String, "Светлая")
        app.buttons["Цвет: Синий"].tap()
        capture("11-Светлая тема")
        let privacy = app.buttons["Конфиденциальность и удаление данных →"]
        reveal(privacy, in: app)
        privacy.tap()
        XCTAssertTrue(app.staticTexts["Конфиденциальность"].waitForExistence(timeout: 5))
        capture("12-Конфиденциальность")
        app.buttons["Удалить все данные приложения"].tap()
        app.alerts.buttons["Отмена"].tap()
        XCTAssertTrue(app.staticTexts["Конфиденциальность"].exists)
    }

    @MainActor func testCustomProductAndManualCalorieGoal() {
        let app = launch()
        app.buttons["tab-settings"].tap()
        let mode = app.buttons["Суточная калорийность"]
        reveal(mode, in: app)
        mode.tap()
        app.buttons["Установить вручную"].tap()
        let calorieField = app.textFields["Цель, ккал"]
        replace(calorieField, from: "2200", to: "1900", in: app)
        let saveCalories = app.buttons["Сохранить норму"]
        reveal(saveCalories, in: app)
        saveCalories.tap()
        app.buttons["tab-food"].tap()
        XCTAssertEqual(app.staticTexts["calorieGoal"].label, "1900")

        app.buttons["tab-settings"].tap()
        let products = app.buttons["Мои продукты и избранное →"]
        reveal(products, in: app)
        products.tap()
        app.buttons["addProduct"].tap()
        let name = app.textFields["Название"]
        XCTAssertTrue(name.waitForExistence(timeout: 5))
        capture("20-Новый продукт")
        name.tap()
        name.typeText("Rice Snack")
        dismissKeyboard(app)
        let calories = app.textFields["Ккал на 100 г"]
        reveal(calories, in: app)
        calories.tap()
        calories.typeText("200")
        dismissKeyboard(app)
        let save = app.buttons["Сохранить продукт"]
        reveal(save, in: app)
        save.tap()
        let saved = app.buttons["Изменить продукт: Rice Snack"].firstMatch
        XCTAssertTrue(saved.waitForExistence(timeout: 5))
        saved.tap()
        capturePanel("Изменить продукт", image: "21-Редактирование продукта", in: app)
        app.buttons["tab-food"].tap()
        app.buttons["addFood"].tap()
        let search = app.textFields["Поиск продукта"]
        XCTAssertTrue(search.waitForExistence(timeout: 5))
        search.tap()
        search.typeText("rice snack")
        XCTAssertTrue(app.buttons["Rice Snack"].waitForExistence(timeout: 5))
    }

    @MainActor func testPresentationPanelsForDayOneAndSettings() {
        let app = launch()
        app.buttons["planDay-1"].tap()
        let plan = app.buttons["Изменить план"]
        reveal(plan, in: app)
        plan.tap()
        capturePanel("План дня", image: "18-Редактирование плана", in: app)

        app.buttons["tab-settings"].tap()
        let time = app.buttons["Время напоминания"]
        reveal(time, in: app)
        time.tap()
        capturePanel("Время напоминания", image: "24-Время напоминания", in: app)

        let goals = app.buttons["Дневные цели БЖУ →"]
        reveal(goals, in: app)
        goals.tap()
        capturePanel("Дневные цели БЖУ", image: "25-Цели БЖУ", in: app)

        let backup = app.buttons["Что сохраняется в копии →"]
        reveal(backup, in: app)
        backup.tap()
        capturePanel("Полная резервная копия", image: "26-Резервная копия", in: app)
    }

    @MainActor private func checkDayProgress(_ app: XCUIApplication, exercises: Int, sets: Int, file: StaticString = #filePath, line: UInt = #line) {
        let done = app.staticTexts["workoutCompleted"]
        XCTAssertTrue(done.waitForExistence(timeout: 5), file: file, line: line)
        XCTAssertEqual(done.label, "Выполнено: \(exercises) упражнений, \(sets) подходов", file: file, line: line)
        XCTAssertEqual(app.staticTexts["workoutRemaining"].label, "Осталось: \(11-exercises) упражнений, \(20-sets) подходов", file: file, line: line)
    }

    @MainActor private func capturePanel(_ title: String, image: String, in app: XCUIApplication, file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertTrue(app.staticTexts[title].waitForExistence(timeout: 5), file: file, line: line)
        capture(image)
        let close = app.buttons["Закрыть окно"]
        close.tap()
        XCTAssertTrue(close.waitForNonExistence(timeout: 5), file: file, line: line)
    }

    private enum Swipe { case up, down }

    @MainActor private func reveal(_ element: XCUIElement, in app: XCUIApplication, direction: Swipe = .up, file: StaticString = #filePath, line: UInt = #line) {
        for _ in 0..<10 where !element.isHittable {
            let start = app.coordinate(withNormalizedOffset: CGVector(dx: 0.52, dy: direction == .up ? 0.74 : 0.32))
            let end = app.coordinate(withNormalizedOffset: CGVector(dx: 0.52, dy: direction == .up ? 0.30 : 0.75))
            start.press(forDuration: 0.06, thenDragTo: end)
        }
        XCTAssertTrue(element.isHittable, element.debugDescription, file: file, line: line)
    }

    @MainActor private func replace(_ field: XCUIElement, from old: String, to new: String, in app: XCUIApplication) {
        reveal(field, in: app)
        field.tap()
        field.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: old.count) + new)
        dismissKeyboard(app)
        XCTAssertEqual(field.value as? String, new)
    }

    @MainActor private func dismissKeyboard(_ app: XCUIApplication) {
        let panelDone = app.buttons["panelKeyboardDone"]
        let done = app.buttons["keyboardDone"]
        if panelDone.isHittable { panelDone.tap() }
        else if done.isHittable { done.tap() }
        else if app.keyboards.firstMatch.exists { app.swipeDown(velocity: .slow) }
    }

    @MainActor private func advanceExercise(_ app: XCUIApplication) {
        let next = app.buttons["nextExercise"]
        reveal(next, in: app)
        let final = next.label == "Завершить тренировку"
        next.tap()
        let confirmation = app.alerts.buttons[final ? "Завершить" : "Перейти дальше"]
        XCTAssertTrue(confirmation.waitForExistence(timeout: 5))
        confirmation.tap()
        let skip = app.buttons["skipRest"]
        if !final, skip.waitForExistence(timeout: 3) { skip.tap() }
    }

    private func seconds(_ clock: String) -> Int {
        let parts = clock.split(separator: ":").compactMap { Int($0) }
        return parts.count == 2 ? parts[0] * 60 + parts[1] : -1
    }

    @MainActor private func capture(_ name: String) {
        let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
