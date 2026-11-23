import SwiftUI
import UserNotifications

struct SettingsScreen: View {
    @Environment(\.fitnessTheme) private var theme
    let store: FitnessStore
    @State private var products = false
    @State private var panel: Panel?
    @State private var exportAfterPanel = false
    @State private var exporting = false
    @State private var importing = false
    @State private var document: BackupDocument?
    @State private var pending: Backup?
    @State private var confirming = false

    private enum Panel: String, Identifiable {
        case time, meals, macroGoals, backup, privacy
        var id: Self { self }
    }

    var body: some View {
        Group {
            if products {
                ProductLibrary(store: store) { products = false }
            } else {
                overview
            }
        }
        .sheet(item: $panel, onDismiss: exportIfQueued, content: presentedPanel)
        .fileExporter(isPresented: $exporting, document: document, contentType: .json, defaultFilename: "hydep-full-backup") { result in
            if case .failure(let error) = result { store.error = error.localizedDescription }
        }
        .fileImporter(isPresented: $importing, allowedContentTypes: [.json], onCompletion: importFile)
        .alert("Восстановить резервную копию?", isPresented: $confirming, presenting: pending) { archive in
            Button("Восстановить", role: .destructive) {
                if store.restore(archive) {
                    Task { await WorkoutReminder.refresh(settings: store.settings) }
                }
                pending = nil
            }
            Button("Отмена", role: .cancel) { pending = nil }
        } message: { archive in
            let summary = RecordCounts(archive)
            Text("Копия от \(archive.createdAt.formatted(.dateTime.day().month().year().locale(fitnessLocale))). \(summary.workouts) тренировок · \(summary.sets) подходов · \(summary.food) записей питания. Текущие данные будут заменены после сохранения защитной копии.")
        }
    }

    private var overview: some View {
        let settings = store.settings
        return FitnessScroll {
            FitnessHeading(group: "HYDEP / PREFERENCES", title: "Настройки")
            VStack(spacing: 12) {
                trainingCard(settings)
                NutritionSettings(store: store, meals: { panel = .meals }, products: { products = true }, goals: { panel = .macroGoals })
                appearanceCard(settings)
                FitnessCard {
                    SettingsGroup("ДАННЫЕ И КОНФИДЕНЦИАЛЬНОСТЬ")
                    FitnessNote("История тренировок, питание и замеры сохраняются локально. Данные не отправляются на сервер.")
                        .padding(.vertical, 4)
                    FitnessButton("↓ Скачать полную копию данных JSON", wide: true, action: export)
                        .padding(.top, 12)
                    FitnessButton("↑ Восстановить все данные из JSON", wide: true) { importing = true }
                        .padding(.top, 12)
                    FitnessButton("Что сохраняется в копии →", wide: true) { panel = .backup }
                        .padding(.top, 12)
                    FitnessButton("Конфиденциальность и удаление данных →", wide: true) { panel = .privacy }
                        .padding(.top, 12)
                }
            }
            FitnessNote("HYDEP Fitness v" + (Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "1.1"))
                .padding(.top, 14)
        }
    }

    private func trainingCard(_ settings: AppSettings) -> some View {
        FitnessCard {
            SettingsGroup("ТРЕНИРОВКИ")
            SettingCheck(title: "Звуковые сигналы", subtitle: "Окончание отдыха и таймеров", value: settings.sounds) {
                if store.changeSettings({ $0.sounds.toggle() }) {
                    Task { await WorkoutReminder.refresh(settings: store.settings) }
                }
            }
            FitnessDivider()
            SettingCheck(title: "Вибрация", subtitle: "В конце отдыха", value: settings.vibration) {
                store.changeSettings { $0.vibration.toggle() }
            }
            FitnessDivider()
            SettingCheck(title: "Не выключать экран", subtitle: "Во время активной тренировки", value: settings.awake) {
                store.changeSettings { $0.awake.toggle() }
            }
            FitnessDivider()
            SettingCheck(title: "Напоминания", subtitle: "Ежедневное уведомление о тренировке", value: settings.reminder) {
                Task { await setReminder(!settings.reminder) }
            }
            FitnessDivider()
            FitnessFieldLabel("Время напоминания").padding(.top, 10)
            Button {
                panel = .time
            } label: {
                HStack {
                    Text(String(format: "%02d:%02d", settings.reminderHour, settings.reminderMinute ?? 0))
                        .monospacedDigit()
                    Spacer()
                    Image(systemName: "clock")
                }
                .modifier(FitnessFieldSurface())
            }
            .buttonStyle(FitnessPressStyle())
            .accessibilityLabel("Время напоминания")
            .accessibilityValue(String(format: "%02d:%02d", settings.reminderHour, settings.reminderMinute ?? 0))
            FitnessNote("Уведомления приходят в выбранное время после разрешения в iOS.")
                .padding(.top, 12).padding(.bottom, 9)
        }
    }

    private func appearanceCard(_ settings: AppSettings) -> some View {
        FitnessCard {
            SettingsGroup("ОФОРМЛЕНИЕ")
            FitnessSelect(title: "Тема", selection: Binding(
                get: { store.settings.light }, set: { value in store.changeSettings { $0.light = value } }
            ), options: [(false, "Тёмная"), (true, "Светлая")])
            FitnessFieldLabel("Акцентный цвет").padding(.top, 10)
            HStack {
                ForEach(FitnessTheme.accentOptions, id: \.name) { option in
                    Button {
                        store.changeSettings { $0.accent = option.name }
                    } label: {
                        RoundedRectangle(cornerRadius: 14)
                            .fill(Color(rgb: option.rgb))
                            .overlay {
                                if settings.accent == option.name {
                                    RoundedRectangle(cornerRadius: 14)
                                        .strokeBorder(theme.light ? .black : .white, lineWidth: 3)
                                }
                            }
                            .frame(width: 48, height: 42)
                    }
                    .buttonStyle(FitnessPressStyle())
                    .accessibilityLabel("Цвет: \(option.name)")
                    .accessibilityAddTraits(settings.accent == option.name ? .isSelected : [])
                    if option.name != FitnessTheme.accentOptions.last?.name { Spacer(minLength: 0) }
                }
            }
        }
    }

    @ViewBuilder private func presentedPanel(_ panel: Panel) -> some View {
        switch panel {
        case .time:
            ReminderTimeEditor(store: store)
        case .meals:
            MealEditor(store: store, meals: store.settings.meals)
        case .macroGoals:
            MacroGoals(store: store)
        case .backup:
            BackupDetails(store: store) { closePanelAndExport() }
        case .privacy:
            PrivacyDetails(store: store) { closePanelAndExport() }
        }
    }

    private func closePanelAndExport() {
        exportAfterPanel = true
        panel = nil
    }

    private func exportIfQueued() {
        guard exportAfterPanel else { return }
        exportAfterPanel = false
        export()
    }

    private func export() {
        do {
            document = BackupDocument(data: try store.backup())
            exporting = true
        } catch {
            store.error = error.localizedDescription
        }
    }

    private func importFile(_ result: Result<URL, Error>) {
        do {
            let url = try result.get()
            let scoped = url.startAccessingSecurityScopedResource()
            defer { if scoped { url.stopAccessingSecurityScopedResource() } }
            let size = try url.resourceValues(forKeys: [.fileSizeKey]).fileSize ?? 0
            guard size <= 50 * 1024 * 1024 else { throw StoreError.invalid }
            pending = try Backup.read(Data(contentsOf: url), plan: store.plan)
            confirming = true
        } catch { store.error = error.localizedDescription }
    }

    private func setReminder(_ enabled: Bool) async {
        do {
            var settings = store.settings
            settings.reminder = enabled
            try await WorkoutReminder.schedule(settings: settings, requestPermission: true)
            store.changeSettings { $0.reminder = enabled }
        } catch { store.error = error.localizedDescription }
    }
}

struct SettingsGroup: View {
    @Environment(\.fitnessTheme) private var theme
    let title: String

    init(_ title: String) { self.title = title }

    var body: some View {
        Text(title).fitnessFont(12, weight: .heavy, tracking: 1.4)
            .foregroundStyle(theme.eyebrow)
            .accessibilityAddTraits(.isHeader)
            .padding(.bottom, 8)
    }
}

struct SettingCheck: View {
    @Environment(\.fitnessTheme) private var theme
    let title: String
    let subtitle: String
    let value: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(title).bold()
                    FitnessNote(subtitle)
                }
                Spacer(minLength: 0)
                RoundedRectangle(cornerRadius: 3)
                    .fill(value ? theme.accent : theme.field)
                    .overlay {
                        if value {
                            Image(systemName: "checkmark").font(.system(size: 14, weight: .heavy)).foregroundStyle(theme.onAccent)
                        } else {
                            RoundedRectangle(cornerRadius: 3).strokeBorder(theme.muted.opacity(0.7))
                        }
                    }
                    .frame(width: 21, height: 21)
                    .accessibilityHidden(true)
            }
            .padding(.vertical, 12)
            .contentShape(Rectangle())
        }
        .buttonStyle(FitnessPressStyle())
        .accessibilityLabel(title)
        .accessibilityValue(value ? "Включено" : "Выключено")
        .accessibilityHint(subtitle)
    }
}

private struct NutritionSettings: View {
    let store: FitnessStore
    let meals: () -> Void
    let products: () -> Void
    let goals: () -> Void
    @State private var manualCalories = ""
    @State private var error: String?

    var body: some View {
        let settings = store.settings
        FitnessCard {
            SettingsGroup("ПИТАНИЕ")
            FitnessSelect(title: "Суточная калорийность", selection: Binding(
                get: { store.settings.manual },
                set: { value in store.changeSettings { $0.manual = value } }
            ), options: [(false, "Автоматически из прогресса"), (true, "Установить вручную")])
            if settings.manual {
                FitnessInput(title: "Цель, ккал", text: $manualCalories, keyboard: .numberPad)
                    .padding(.top, 10)
                if let error { InlineError(error).padding(.top, 8) }
                FitnessButton("Сохранить норму", wide: true, action: saveManualCalories).padding(.top, 12)
            }
            FitnessNote("Рост, возраст, вес и темп похудения редактируются в «Прогрессе».")
                .padding(.top, 12)
            FitnessButton("Приёмы пищи · \(settings.meals.count) →", wide: true, action: meals)
                .accessibilityIdentifier("mealSettings")
                .padding(.top, 14)
            FitnessButton("Мои продукты и избранное →", wide: true, action: products)
                .padding(.vertical, 12)
            SettingCheck(title: "Учёт БЖУ", subtitle: "Белки, жиры и углеводы в дневнике", value: settings.macros) {
                store.changeSettings { $0.macros.toggle() }
            }
            if settings.macros { FitnessButton("Дневные цели БЖУ →", wide: true, action: goals) }
        }
        .onAppear { manualCalories = fitnessNumber(settings.manualCalories, digits: 0) }
    }

    private func saveManualCalories() {
        guard let value = decimal(manualCalories), (500...10000).contains(value) else {
            error = "Проверь дневную норму. Введи от 500 до 10 000 ккал."
            return
        }
        if store.changeSettings({ $0.manualCalories = value }) {
            error = nil
            finishFitnessInput()
        }
    }
}

private struct ReminderTimeEditor: View {
    let store: FitnessStore
    @State private var time = Date()
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        FitnessPanel(title: "Время напоминания") {
            DatePicker("Время", selection: $time, displayedComponents: .hourAndMinute)
                .datePickerStyle(.wheel)
                .labelsHidden()
                .environment(\.locale, fitnessLocale)
                .frame(maxWidth: .infinity)
            FitnessButton("Сохранить", appearance: .primary, wide: true) {
                let components = Calendar.current.dateComponents([.hour, .minute], from: time)
                if store.changeSettings({
                    $0.reminderHour = components.hour ?? 19
                    $0.reminderMinute = components.minute
                }) {
                    Task { await WorkoutReminder.refresh(settings: store.settings) }
                    dismiss()
                }
            }
        }
        .onAppear {
            let settings = store.settings
            time = Calendar.current.date(bySettingHour: settings.reminderHour, minute: settings.reminderMinute ?? 0, second: 0, of: .now) ?? .now
        }
    }
}

private enum WorkoutReminder {
    static let identifier = "hydep-daily"

    static func refresh(settings: AppSettings) async {
        try? await schedule(settings: settings, requestPermission: false)
    }

    static func schedule(settings: AppSettings, requestPermission: Bool) async throws {
        let center = UNUserNotificationCenter.current()
        if !settings.reminder {
            center.removePendingNotificationRequests(withIdentifiers: [identifier])
            return
        }
        if requestPermission {
            guard try await center.requestAuthorization(options: [.alert, .sound]) else {
                throw ReminderPermissionError()
            }
        }
        let content = UNMutableNotificationContent()
        content.title = "HYDEP Fitness"
        content.body = "Открой план тренировок на сегодня."
        if settings.sounds { content.sound = .default }
        let time = DateComponents(hour: settings.reminderHour, minute: settings.reminderMinute ?? 0)
        try await center.add(UNNotificationRequest(identifier: identifier, content: content,
                                                    trigger: UNCalendarNotificationTrigger(dateMatching: time, repeats: true)))
    }
}

private struct ReminderPermissionError: LocalizedError {
    var errorDescription: String? { "Разреши уведомления HYDEP Fitness в настройках iOS." }
}

private struct MealEditor: View {
    let store: FitnessStore
    @State var meals: [MealType]
    @State private var error: String?
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        FitnessPanel(title: "Приёмы пищи") {
            FitnessNote("Названия разделов в дневнике питания")
            ForEach($meals) { $meal in
                HStack(spacing: 8) {
                    FitnessInput(title: "Название приёма пищи", text: $meal.name, placeholder: "Название", showLabel: false)
                    FitnessButton("×", compact: true) {
                        meals.removeAll { $0.id == meal.id }
                    }
                    .accessibilityLabel("Удалить приём пищи: \(meal.name)")
                    .disabled(meals.count == 1)
                }.padding(.top, 8)
            }
            FitnessButton("＋ Ещё приём пищи", wide: true) {
                let titles = Set(meals.map(\.name))
                var number = meals.count + 1
                while titles.contains("Дополнительный приём \(number)") { number += 1 }
                meals.append(MealType(name: "Дополнительный приём \(number)"))
            }
            .padding(.top, 14)
            if let error { InlineError(error).padding(.top, 8) }
            FitnessButton("Сохранить", appearance: .primary, wide: true, action: save)
                .padding(.top, 12)
        }
    }

    private func save() {
        let updated = meals.map { MealType(id: $0.id, name: $0.name.trimmingCharacters(in: .whitespacesAndNewlines)) }
        let distinctNames = Set(updated.map { $0.name.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: fitnessLocale) })
        guard !updated.contains(where: { $0.name.isEmpty }), distinctNames.count == updated.count else {
            error = "Введи уникальные названия приёмов пищи."
            return
        }
        if store.changeSettings({ $0.meals = updated }) { dismiss() }
    }
}

private struct MacroGoals: View {
    let store: FitnessStore
    @State private var protein = ""
    @State private var fat = ""
    @State private var carbs = ""
    @State private var error: String?
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        FitnessPanel(title: "Дневные цели БЖУ") {
            FitnessGrid {
                FitnessInput(title: "Белки, г", text: $protein, placeholder: "—", keyboard: .decimalPad)
                FitnessInput(title: "Жиры, г", text: $fat, placeholder: "—", keyboard: .decimalPad)
                FitnessInput(title: "Углеводы, г", text: $carbs, placeholder: "—", keyboard: .decimalPad)
            }
            if let error { InlineError(error).padding(.top, 8) }
            FitnessButton("Сохранить", appearance: .primary, wide: true, action: save).padding(.top, 14)
        }
        .onAppear {
            protein = store.settings.proteinGoal.map { fitnessNumber($0) } ?? ""
            fat = store.settings.fatGoal.map { fitnessNumber($0) } ?? ""
            carbs = store.settings.carbGoal.map { fitnessNumber($0) } ?? ""
        }
    }

    private func save() {
        guard [protein, fat, carbs].allSatisfy({ $0.isEmpty || (1...2000).contains(decimal($0) ?? 0) }) else {
            error = "Для каждой цели введи от 1 до 2000 г или оставь поле пустым."
            return
        }
        if store.changeSettings({
            $0.proteinGoal = decimal(protein)
            $0.fatGoal = decimal(fat)
            $0.carbGoal = decimal(carbs)
        }) { dismiss() }
    }
}

private struct RecordCounts {
    let workouts: Int
    let sets: Int
    let weights: Int
    let measurements: Int
    let food: Int
    let products: Int

    init(_ archive: Backup) {
        let groups = Dictionary(grouping: archive.records, by: \.kind)
        self.workouts = groups[WorkoutSession.kind]?.count ?? 0
        self.sets = groups[CompletedSet.kind]?.count ?? 0
        self.weights = groups[WeightRecord.kind]?.count ?? 0
        self.measurements = groups[BodyMeasurement.kind]?.count ?? 0
        self.food = groups[FoodEntry.kind]?.count ?? 0
        self.products = groups[CustomProduct.kind]?.count ?? 0
    }
}

private struct BackupDetails: View {
    let store: FitnessStore
    let export: () -> Void
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        FitnessPanel(title: "Полная резервная копия") {
            Text("В JSON входят тренировки, подходы и веса, замеры тела, дневник питания, свои продукты и избранное, профиль, цели и настройки.")
            if let data = try? store.backup(), let archive = try? Backup.read(data) {
                let count = RecordCounts(archive)
                FitnessCard {
                    Text("Сейчас в приложении").bold().padding(.bottom, 10)
                    Text("\(count.workouts) тренировок · \(count.sets) подходов\n\(count.weights) записей веса · \(count.measurements) замеров\n\(count.food) записей питания · \(count.products) своих продуктов")
                }
                .padding(.top, 12)
            }
            FitnessNote("GIF и исходная программа уже встроены в приложение. Поддерживается импорт копий из HYDEP Fitness HTML v0.9.")
                .padding(.top, 12)
            FitnessButton("Скачать JSON", appearance: .primary, wide: true, action: export).padding(.top, 14)
            FitnessButton("Закрыть", wide: true) { dismiss() }.padding(.top, 12)
        }
    }
}

private struct PrivacyDetails: View {
    let store: FitnessStore
    let export: () -> Void
    @State private var confirmation = false
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        FitnessPanel(title: "Конфиденциальность") {
            Text("HYDEP Fitness хранит данные на устройстве. Синхронизации с сервером нет. При удалении приложения история может потеряться.")
            Text("Перед удалением можно экспортировать резервную копию.").padding(.top, 10)
            FitnessButton("Скачать резервную копию", wide: true, action: export).padding(.top, 14)
            FitnessButton("Удалить все данные приложения", appearance: .danger, wide: true) {
                confirmation = true
            }.padding(.top, 12)
            FitnessButton("Закрыть", appearance: .primary, wide: true) { dismiss() }.padding(.top, 12)
        }
        .alert("Удалить все данные HYDEP Fitness?", isPresented: $confirmation) {
            Button("Отмена", role: .cancel) {}
            Button("Удалить данные", role: .destructive) {
                if store.eraseAll() {
                    UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: [WorkoutReminder.identifier])
                    dismiss()
                }
            }
        } message: {
            Text("Все записи и локальные настройки будут удалены.")
        }
    }
}
