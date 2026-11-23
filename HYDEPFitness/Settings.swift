import SwiftUI
import UserNotifications

struct SettingsScreen: View {
    let store: FitnessStore
    @State private var exporting = false
    @State private var importing = false
    @State private var document: BackupDocument?
    @State private var pending: Backup?
    @State private var confirming = false
    @State private var meals = false

    var body: some View {
        Form {
            Section("Тренировка") {
                Toggle("Звуки", isOn: setting(\.sounds))
                Toggle("Вибрация", isOn: setting(\.vibration))
                Toggle("Не блокировать экран", isOn: setting(\.awake))
            }
            Section("Напоминания") {
                Toggle("Ежедневное напоминание", isOn: Binding(get: { store.settings.reminder }, set: { enabled in
                    Task { await configureReminder(enabled: enabled, hour: store.settings.reminderHour) }
                }))
                if store.settings.reminder {
                    Picker("Час", selection: Binding(get: { store.settings.reminderHour }, set: { hour in
                        Task { await configureReminder(enabled: true, hour: hour) }
                    })) {
                        ForEach(0..<24) { Text(String(format: "%02d:00", $0)).tag($0) }
                    }
                }
            }
            Section("Питание") {
                Toggle("Ручная норма калорий", isOn: setting(\.manual))
                if store.settings.manual {
                    Stepper("\(Int(store.settings.manualCalories)) ккал", value: setting(\.manualCalories), in: 500...10000, step: 50)
                }
                Toggle("Показывать БЖУ", isOn: setting(\.macros))
                if store.settings.macros {
                    NavigationLink("Дневные цели БЖУ") { MacroGoals(store: store) }
                }
                Button("Приёмы пищи") { meals = true }
                NavigationLink("Мои продукты и избранное") { ProductLibrary(store: store) }
            }
            Section("Оформление") {
                Toggle("Светлая тема", isOn: setting(\.light))
                Picker("Акцент", selection: setting(\.accent)) {
                    ForEach(["Бирюзовый", "Синий", "Лиловый", "Оранжевый"], id: \.self) { Text($0) }
                }
            }
            Section("Резервные копии") {
                Button("Экспортировать в Файлы") {
                    do {
                        document = BackupDocument(data: try store.backup())
                        exporting = true
                    } catch { store.error = error.localizedDescription }
                }
                Button("Восстановить из файла") { importing = true }
            }
            Section("Конфиденциальность") {
                Text("HYDEP Fitness хранит записи на устройстве. Место хранения экспортированной копии выбираете вы.")
            }
        }
        .navigationTitle("Настройки")
        .sheet(isPresented: $meals) { MealEditor(store: store, meals: store.settings.meals) }
        .fileExporter(isPresented: $exporting, document: document, contentType: .json, defaultFilename: "HYDEP-Backup") { result in
            if case .failure(let error) = result { store.error = error.localizedDescription }
        }
        .fileImporter(isPresented: $importing, allowedContentTypes: [.json]) { result in
            do {
                let url = try result.get()
                let scoped = url.startAccessingSecurityScopedResource()
                defer { if scoped { url.stopAccessingSecurityScopedResource() } }
                let size = try url.resourceValues(forKeys: [.fileSizeKey]).fileSize ?? 0
                guard size <= 50 * 1024 * 1024 else { throw StoreError.invalid }
                pending = try Backup.read(Data(contentsOf: url))
                confirming = true
            } catch { store.error = error.localizedDescription }
        }
        .alert("Восстановить резервную копию?", isPresented: $confirming, presenting: pending) { archive in
            Button("Восстановить", role: .destructive) {
                store.restore(archive)
                Task { await configureReminder(enabled: store.settings.reminder, hour: store.settings.reminderHour) }
                pending = nil
            }
            Button("Отмена", role: .cancel) { pending = nil }
        } message: { archive in
            let counts = Dictionary(grouping: archive.records, by: \.kind)
            Text("Копия от \(archive.createdAt.formatted()). Тренировки: \(counts[WorkoutSession.kind]?.count ?? 0), подходы: \(counts[CompletedSet.kind]?.count ?? 0), записи питания: \(counts[FoodEntry.kind]?.count ?? 0). Приложение сохранит защитную копию перед заменой данных.")
        }
    }

    private func setting<T>(_ key: WritableKeyPath<AppSettings, T>) -> Binding<T> {
        Binding(get: { store.settings[keyPath: key] }, set: { value in
            var settings = store.settings
            settings[keyPath: key] = value
            store.write(settings)
        })
    }

    private func configureReminder(enabled: Bool, hour: Int) async {
        let center = UNUserNotificationCenter.current()
        let identifier = "hydep-daily"
        do {
            if enabled {
                guard try await center.requestAuthorization(options: [.alert, .sound, .badge]) else {
                    store.error = "Разрешите уведомления для HYDEP Fitness в настройках iOS."
                    return
                }
                let content = UNMutableNotificationContent()
                content.title = "HYDEP Fitness"
                content.body = "Откройте план тренировок на сегодня."
                if store.settings.sounds { content.sound = .default }
                let time = DateComponents(hour: hour, minute: 0)
                try await center.add(UNNotificationRequest(identifier: identifier, content: content, trigger: UNCalendarNotificationTrigger(dateMatching: time, repeats: true)))
            } else {
                center.removePendingNotificationRequests(withIdentifiers: [identifier])
            }
            var updated = store.settings
            updated.reminder = enabled
            updated.reminderHour = hour
            store.write(updated)
        } catch { store.error = error.localizedDescription }
    }
}

struct MealEditor: View {
    let store: FitnessStore
    @State var meals: [MealType]
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            Form {
                ForEach($meals) { $meal in TextField("Название", text: $meal.name) }
                    .onDelete { meals.remove(atOffsets: $0) }
                Button("Добавить приём пищи") { meals.append(MealType(name: "")) }
            }
            .navigationTitle("Приёмы пищи")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { EditButton() }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Сохранить") {
                        var settings = store.settings
                        settings.meals = meals
                        if store.write(settings) { dismiss() }
                    }.disabled(meals.isEmpty || meals.contains { $0.name.trimmingCharacters(in: .whitespaces).isEmpty })
                }
            }
        }
    }
}

struct MacroGoals: View {
    let store: FitnessStore
    @State private var protein = ""
    @State private var fat = ""
    @State private var carbs = ""
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        Form {
            TextField("Белки, г", text: $protein).keyboardType(.decimalPad)
            TextField("Жиры, г", text: $fat).keyboardType(.decimalPad)
            TextField("Углеводы, г", text: $carbs).keyboardType(.decimalPad)
        }
        .navigationTitle("Дневные цели БЖУ")
        .toolbar {
            Button("Сохранить") {
                var updated = store.settings
                updated.proteinGoal = decimal(protein)
                updated.fatGoal = decimal(fat)
                updated.carbGoal = decimal(carbs)
                if store.write(updated) { dismiss() }
            }
            .disabled([protein, fat, carbs].contains { !$0.isEmpty && !(1...2000).contains(decimal($0) ?? 0) })
        }
        .onAppear {
            protein = store.settings.proteinGoal.map { String($0) } ?? ""
            fat = store.settings.fatGoal.map { String($0) } ?? ""
            carbs = store.settings.carbGoal.map { String($0) } ?? ""
        }
    }
}
