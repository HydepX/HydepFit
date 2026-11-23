import SwiftUI

struct NutritionScreen: View {
    @Environment(\.fitnessTheme) private var theme
    let store: FitnessStore
    @Binding var date: Date
    @State private var editing: FoodDraft?
    @State private var removing: FoodEntry?

    var body: some View {
        let entries = store.all(FoodEntry.self).filter { Calendar.current.isDate($0.date, inSameDayAs: date) }
            .sorted { $0.date < $1.date }
        let calories = totalCalories(entries)
        let settings = store.settings

        FitnessScroll {
            FitnessHeading(group: "HYDEP / NUTRITION", title: "Питание")
            HStack {
                FitnessButton("‹") { shift(-1) }.accessibilityLabel("Предыдущий день")
                Spacer(minLength: 4)
                Text(dateLabel).bold().multilineTextAlignment(.center).accessibilityIdentifier("foodDate")
                Spacer(minLength: 4)
                FitnessButton("›") { shift(1) }.accessibilityLabel("Следующий день")
            }
            balance(calories: calories, goal: store.calorieGoal)
                .padding(.top, 12)
            FitnessButton("＋ Добавить еду", appearance: .primary, wide: true) {
                let meal = settings.meals.first { $0.name == "Обед" } ?? settings.meals.first
                editing = FoodDraft(date: date, meal: meal)
            }
            .accessibilityIdentifier("addFood")
            .padding(.top, 24)
            if settings.macros {
                FitnessCard {
                    Text("БЖУ за день").bold()
                    HStack(alignment: .top, spacing: 12) {
                        macro("Белки", entries.map { $0.portion($0.product.protein) }, goal: settings.proteinGoal)
                        Spacer(minLength: 0)
                        macro("Жиры", entries.map { $0.portion($0.product.fat) }, goal: settings.fatGoal)
                        Spacer(minLength: 0)
                        macro("Углеводы", entries.map { $0.portion($0.product.carbs) }, goal: settings.carbGoal)
                    }
                    .padding(.top, 12)
                    if entries.contains(where: { $0.product.protein == nil || $0.product.fat == nil || $0.product.carbs == nil }) {
                        FitnessNote("Для некоторых записей БЖУ не указаны.").padding(.top, 12)
                    } else if entries.isEmpty {
                        FitnessNote("БЖУ появятся после добавления продуктов.").padding(.top, 12)
                    }
                }
                .padding(.top, 12)
            }
            ForEach(mealGroups(settings.meals, entries: entries)) { meal in
                mealSection(meal, food: entries.filter { $0.meal.id == meal.id }, macros: settings.macros)
            }
            FitnessNote("Калории рассчитаны для всей съеденной порции. Норма — оценка по формуле Миффлина — Сан Жеора.")
                .padding(.top, 14)
        }
        .sheet(item: $editing) { FoodEditor(store: store, draft: $0) }
        .alert("Удалить запись питания?", isPresented: Binding(
            get: { removing != nil }, set: { if !$0 { removing = nil } }
        ), presenting: removing) { entry in
            Button("Отмена", role: .cancel) {}
            Button("Удалить", role: .destructive) { store.remove(entry) }
        } message: { entry in
            Text(entry.product.name)
        }
    }

    private func balance(calories: Double, goal: Double?) -> some View {
        FitnessCard(hero: true) {
            FitnessEyebrow("СУТОЧНЫЙ БАЛАНС", overHero: true)
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text(goal.map { fitnessNumber($0, digits: 0) } ?? "—").fitnessFont(43, weight: .heavy, tracking: -2)
                    .accessibilityIdentifier("calorieGoal")
                Text("ккал / цель").fontWeight(.medium)
            }
            Meter(fraction: goal.flatMap { $0 > 0 ? calories / $0 : nil } ?? 0, height: 12, isHero: true)
                .accessibilityLabel("Доля дневной нормы")
                .padding(.vertical, 15)
            FitnessGrid {
                balanceMetric("Съедено", value: "\(fitnessNumber(calories, digits: 0)) ккал")
                    .accessibilityIdentifier("dailyCalories")
                balanceMetric(goal == nil ? "Нет расчёта" : "Осталось",
                              value: goal.map { fitnessNumber($0 - calories, digits: 0) + " ккал" } ?? "— ккал")
            }
            .padding(.vertical, 4)
            if goal == nil {
                Text("Добавь вес и параметры в разделе «Прогресс», чтобы рассчитать норму.")
                    .foregroundStyle(FitnessTheme.heroText).fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 14).padding(.bottom, 12)
            }
        }
    }

    private func balanceMetric(_ title: String, value: String) -> some View {
        VStack(alignment: .leading, spacing: 11) {
            Text(title).fitnessFont(12).foregroundStyle(FitnessTheme.heroLabel)
            Text(value).fitnessFont(23, weight: .bold)
        }
    }

    private func macro(_ name: String, _ values: [Double?], goal: Double?) -> some View {
        let known = values.compactMap { $0 }
        let total = known.reduce(0, +)
        return VStack(alignment: .leading, spacing: 4) {
            FitnessNote(name)
            Text(known.isEmpty && !values.isEmpty ? "—" : "\(fitnessNumber(total)) г").bold()
            if let goal, goal > 0, known.count == values.count {
                Meter(fraction: total / goal, height: 4).frame(width: 66)
                    .accessibilityLabel("\(name) · цель \(fitnessNumber(goal)) г")
            }
        }
    }

    private func mealSection(_ meal: MealType, food: [FoodEntry], macros: Bool) -> some View {
        Group {
            FitnessSectionTitle(meal.name, detail: "\(fitnessNumber(totalCalories(food), digits: 0)) ккал")
            FitnessCard {
                if food.isEmpty {
                    Text("Пока ничего не добавлено").foregroundStyle(theme.softText)
                }
                ForEach(food) { entry in
                    foodRow(entry, macros: macros)
                    if entry.id != food.last?.id { FitnessDivider() }
                }
            }
        }
    }

    private func foodRow(_ entry: FoodEntry, macros: Bool) -> some View {
        HStack(spacing: 10) {
            Button {
                editing = FoodDraft(date: entry.date, meal: entry.meal, entry: entry)
            } label: {
                HStack(spacing: 12) {
                    Text(foodIcon(entry.product.category)).fitnessFont(22)
                        .frame(width: 42, height: 42)
                        .background(theme.pill, in: RoundedRectangle(cornerRadius: 13))
                        .accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 3) {
                        Text(entry.product.name).bold()
                        FitnessNote("\(entry.product.category) · \(fitnessNumber(entry.grams)) г")
                        if macros {
                            FitnessNote(NutrientInput.macroSummary(
                                protein: entry.portion(entry.product.protein), fat: entry.portion(entry.product.fat), carbs: entry.portion(entry.product.carbs)
                            ))
                        }
                    }.fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 0)
                    Text(fitnessNumber(entry.portion(entry.product.kcal) ?? 0, digits: 0)).bold()
                }.contentShape(Rectangle())
            }
            .buttonStyle(FitnessPressStyle())
            .accessibilityLabel("Изменить запись: \(entry.product.name)")
            .accessibilityValue("\(fitnessNumber(entry.grams)) г · \(fitnessNumber(entry.portion(entry.product.kcal) ?? 0, digits: 0)) ккал")
            FitnessButton("×", compact: true) { removing = entry }
                .accessibilityLabel("Удалить запись: \(entry.product.name)")
        }
        .padding(.vertical, 9)
    }

    private var dateLabel: String {
        let day = date.formatted(.dateTime.day().month(.wide).locale(fitnessLocale))
        return Calendar.current.isDateInToday(date) ? "Сегодня · \(day)" : day
    }

    private func shift(_ days: Int) {
        if let newDate = Calendar.current.date(byAdding: .day, value: days, to: date) { date = newDate }
    }

    private func totalCalories(_ entries: [FoodEntry]) -> Double {
        entries.reduce(0) { $0 + ($1.portion($1.product.kcal) ?? 0) }
    }

    private func mealGroups(_ meals: [MealType], entries: [FoodEntry]) -> [MealType] {
        var included = Set(meals.map(\.id))
        return meals + entries.map(\.meal).filter { included.insert($0.id).inserted }
    }

    private func foodIcon(_ category: String) -> String {
        switch category {
        case "Сладости": "🍫"
        case "Фрукты и ягоды": "🍎"
        case "Напитки": "🥤"
        default: "🍽️"
        }
    }
}

struct Meter: View {
    @Environment(\.fitnessTheme) private var theme
    let fraction: Double
    let height: CGFloat
    var isHero = false

    var body: some View {
        GeometryReader { geometry in
            Capsule().fill(isHero ? Color(rgb: 0x39423f) : theme.secondary)
                .overlay(alignment: .leading) {
                    Capsule().fill(theme.accent).frame(width: geometry.size.width * min(1, max(0, fraction)))
                }
        }
        .frame(height: height)
        .accessibilityValue("\(fitnessNumber(min(1, max(0, fraction)) * 100, digits: 0))%")
    }
}

struct FoodDraft: Identifiable {
    var id: UUID { entry?.id ?? draftID }
    private let draftID = UUID()
    var date: Date
    var meal: MealType?
    var entry: FoodEntry?
}

private struct FoodEditor: View {
    @Environment(\.fitnessTheme) private var theme
    @Environment(\.dismiss) private var dismiss
    let store: FitnessStore
    let draft: FoodDraft

    @State private var mealID: UUID?
    @State private var searchText: String
    @State private var grams: String
    @State private var category: String
    @State private var nutrients: NutrientInput
    @State private var selected: FoodProduct?
    @State private var onlyFavorites = false
    @State private var inputError: String?

    init(store: FitnessStore, draft: FoodDraft) {
        self.store = store
        self.draft = draft
        let entry = draft.entry
        _mealID = State(initialValue: draft.meal?.id)
        _searchText = State(initialValue: entry?.product.name ?? "")
        _grams = State(initialValue: entry.map { fitnessNumber($0.grams, digits: 4) } ?? "100")
        _category = State(initialValue: entry?.product.category ?? "")
        _nutrients = State(initialValue: NutrientInput(product: entry?.product))
        _selected = State(initialValue: entry?.product)
    }

    var body: some View {
        let categories = Set(store.products.map(\.category) + [category, "Основное блюдо", "Другое"]).subtracting([""]).sorted()
        FitnessPanel(title: draft.entry == nil ? "Добавить еду" : "Изменить запись") {
            FitnessSelect(title: "Приём пищи", selection: $mealID, options: availableMeals.map { (Optional($0.id), $0.name) })
            FitnessSelect(title: "Категория", selection: $category, options: [("", "Все категории")] + categories.map { ($0, $0) })
                .padding(.top, 8)
                .onChange(of: category) { _, value in
                    if let selected, selected.category != value { self.selected = nil }
                }
            HStack(alignment: .bottom, spacing: 8) {
                FitnessInput(title: "Поиск продукта", text: bindingForSearch, placeholder: "Начни вводить название…")
                    .accessibilityIdentifier("foodSearch")
                FitnessButton(onlyFavorites ? "★" : "☆") {
                    onlyFavorites.toggle()
                    if selected != nil { selected = nil }
                }
                .accessibilityLabel("Только избранное")
                .accessibilityAddTraits(onlyFavorites ? .isSelected : [])
            }
            .padding(.top, 8)
            if let selected {
                FitnessNote("Выбран продукт: \(selected.name)").padding(.top, 6)
            } else {
                searchResults
            }
            FitnessGrid {
                FitnessInput(title: "Порция, г", text: $grams, keyboard: .decimalPad)
                FitnessInput(title: "Ккал на 100 г", text: $nutrients.calories, placeholder: "Укажи", keyboard: .decimalPad)
            }
            .padding(.top, 8)
            NutrientFields(values: $nutrients)
                .padding(.top, 10)
            preview.padding(.top, 12)
            if let inputError { InlineError(inputError).padding(.top, 8) }
            FitnessButton(draft.entry == nil ? "Добавить в дневник" : "Сохранить запись",
                          appearance: .primary, wide: true, action: save)
                .accessibilityIdentifier("saveFoodEntry")
                .padding(.top, 14)
            FitnessNote("Значения в каталоге ориентировочные на 100 г. Для точности сверяй с упаковкой.")
                .padding(.top, 12)
        }
    }

    private var availableMeals: [MealType] {
        let meals = store.settings.meals
        guard let prior = draft.meal, !meals.contains(where: { $0.id == prior.id }) else { return meals }
        return meals + [prior]
    }

    private var bindingForSearch: Binding<String> {
        Binding(get: { searchText }, set: { updated in
            if let selected, selected.name != updated {
                self.selected = nil
                nutrients = NutrientInput()
                category = ""
            }
            searchText = updated
        })
    }

    private var searchResults: some View {
        let favorites = Set(store.all(Favorite.self).map(\.product))
        let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        let matches = store.products.filter { item in
            (category.isEmpty || item.category == category) &&
            (!onlyFavorites || favorites.contains(item.id)) && item.matches(query: query)
        }
        return Group {
            if matches.isEmpty {
                FitnessNote("Нет совпадений. Можно ввести свой продукт вручную.")
                    .padding(12).frame(maxWidth: .infinity, alignment: .leading)
                    .background(theme.field.opacity(0.65), in: RoundedRectangle(cornerRadius: 15))
            } else {
                ScrollView {
                    LazyVStack(spacing: 0) {
                        ForEach(matches) { item in
                            Button { choose(item) } label: {
                                HStack(spacing: 6) {
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(item.name).fixedSize(horizontal: false, vertical: true)
                                        FitnessNote(item.category)
                                    }
                                    Spacer(minLength: 0)
                                    Text("\(fitnessNumber(item.kcal, digits: 0))").bold()
                                    Text("ккал/100г").fitnessFont(11).foregroundStyle(theme.muted)
                                }
                                .padding(.horizontal, 13).padding(.vertical, 10)
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(FitnessPressStyle())
                            .accessibilityLabel(item.name)
                            .accessibilityIdentifier("foodResult-\(item.id)")
                            if item.id != matches.last?.id { FitnessDivider() }
                        }
                    }
                }
                .frame(height: min(210, CGFloat(matches.count) * 56))
                .background(theme.light ? theme.field : Color(rgb: 0x292e2e), in: RoundedRectangle(cornerRadius: 15))
                .clipShape(RoundedRectangle(cornerRadius: 15))
            }
            FitnessNote("Выбери продукт из списка или введи свой")
        }
        .padding(.top, 6)
    }

    private var preview: some View {
        let portion = decimal(grams)
        let kcal = decimal(nutrients.calories)
        let multiplier = (portion ?? 0) / 100
        let portionCalories = (portion ?? 0) > 0 && (kcal ?? -1) >= 0 ? kcal.map { $0 * multiplier } : nil
        return FitnessCard {
            Text("Калорийность порции").foregroundStyle(theme.softText)
            Text((portionCalories.map { fitnessNumber($0, digits: 0) } ?? "—") + " ккал")
                .fitnessFont(40, weight: .heavy, tracking: -1.5)
                .accessibilityIdentifier("portionCalories")
            FitnessNote(NutrientInput.macroSummary(
                protein: decimal(nutrients.protein).map { $0 * multiplier },
                fat: decimal(nutrients.fat).map { $0 * multiplier },
                carbs: decimal(nutrients.carbs).map { $0 * multiplier }
            ))
        }
    }

    private func choose(_ product: FoodProduct) {
        selected = product
        searchText = product.name
        category = product.category
        nutrients = NutrientInput(product: product)
        finishFitnessInput()
    }

    private func save() {
        let name = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let meal = availableMeals.first(where: { $0.id == mealID }),
              let amount = decimal(grams), amount > 0, !name.isEmpty,
              let product = nutrients.product(id: selected?.id ?? UUID().uuidString, name: name,
                                              category: category.isEmpty ? "Другое" : category, english: selected?.english) else {
            inputError = "Проверь название, приём пищи, массу, калории и БЖУ на 100 г."
            return
        }
        let entry = FoodEntry(id: draft.id, date: draft.date, meal: meal, product: product, grams: amount)
        if store.write(entry) { dismiss() }
    }
}

extension FoodProduct {
    func matches(query: String) -> Bool {
        query.isEmpty || name.localizedStandardContains(query) || (english?.localizedStandardContains(query) ?? false)
    }
}

struct NutrientInput {
    var calories: String
    var protein: String
    var fat: String
    var carbs: String

    init(product: FoodProduct? = nil) {
        calories = product.map { fitnessNumber($0.kcal, digits: 4) } ?? ""
        protein = product?.protein.map { fitnessNumber($0, digits: 4) } ?? ""
        fat = product?.fat.map { fitnessNumber($0, digits: 4) } ?? ""
        carbs = product?.carbs.map { fitnessNumber($0, digits: 4) } ?? ""
    }

    func product(id: String, name: String, category: String, english: String?) -> FoodProduct? {
        guard !name.isEmpty, !category.isEmpty, let kcal = decimal(calories), (0...1000).contains(kcal),
              [protein, fat, carbs].allSatisfy({ $0.isEmpty || (0...100).contains(decimal($0) ?? -1) }) else { return nil }
        return FoodProduct(id: id, name: name, category: category, kcal: kcal,
                           protein: decimal(protein), fat: decimal(fat), carbs: decimal(carbs), english: english)
    }

    static func macroSummary(protein: Double?, fat: Double?, carbs: Double?) -> String {
        guard protein != nil || fat != nil || carbs != nil else { return "БЖУ: не указаны" }
        let values = [protein, fat, carbs].map { $0.map { fitnessNumber($0) + " г" } ?? "—" }
        return "Б \(values[0]) · Ж \(values[1]) · У \(values[2])"
    }
}

struct NutrientFields: View {
    @Binding var values: NutrientInput
    var title = "БЖУ на 100 г (можно редактировать)"

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            FitnessFieldLabel(title)
            FitnessGrid {
                FitnessInput(title: "Белки, г", text: $values.protein, placeholder: "Не указано", keyboard: .decimalPad)
                FitnessInput(title: "Жиры, г", text: $values.fat, placeholder: "Не указано", keyboard: .decimalPad)
                FitnessInput(title: "Углеводы, г", text: $values.carbs, placeholder: "Не указано", keyboard: .decimalPad)
            }
        }
    }
}
