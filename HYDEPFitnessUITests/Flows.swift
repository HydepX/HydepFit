import XCTest

final class Flows: XCTestCase {
    func testFourTabsAndSaveFirstSet() {
        let app = XCUIApplication()
        app.launchArguments = ["-ui-testing"]
        app.launch()
        let tabs = app.tabBars.firstMatch
        XCTAssertTrue(tabs.waitForExistence(timeout: 10))
        XCTAssertEqual(tabs.buttons.count, 4)
        tabs.buttons["Прогресс"].tap()
        XCTAssertTrue(app.buttons["Добавить вес"].exists || app.staticTexts["История тренировок"].exists)
        tabs.buttons["Питание"].tap()
        XCTAssertTrue(app.buttons["Добавить еду"].exists)
        tabs.buttons["Настройки"].tap()
        XCTAssertTrue(app.switches["Звуки"].exists)
        tabs.buttons["Тренировка"].tap()
        app.staticTexts["День 1 · СИЛОВАЯ A"].tap()
        let start = app.buttons["Начать тренировку"]
        for _ in 0..<12 where !start.isHittable { app.swipeUp() }
        XCTAssertTrue(start.isHittable)
        start.tap()
        XCTAssertTrue(app.staticTexts["Бег на месте"].waitForExistence(timeout: 5))
        let seconds = app.textFields["Фактическое время, сек"]
        if !seconds.isHittable { app.swipeUp() }
        seconds.tap()
        seconds.typeText("120")
        let save = app.buttons["Сохранить подход"]
        if !save.isHittable { app.swipeUp() }
        save.tap()
        XCTAssertTrue(app.staticTexts["Круги руками"].exists)
    }
}
