import SwiftUI

struct NutritionScreen: View {
    let store: FitnessStore
    @State private var date = Date()
    @State private var editing: FoodDraft?

    var body: some View {
        let entries = store.all(FoodEntry.self).filter { Calendar.current.isDate($0.date, inSameDayAs: date) }
            .sorted { $0.date < $1.date }
        let calories = entries.reduce(0.0) { $0 + ($1.portion($1.product.kcal) ?? 0) }
        List {
            Section {
                DatePicker("День", selection: $date, displayedComponents: .date)
                LabeledContent("Съедено", value: "\(calories.formatted(.number.precision(.fractionLength(0)))) ккал")
                if let goal = store.calorieGoal, goal > 0 {
                    LabeledContent("Дневная норма", value: "\(goal.formatted(.number.precision(.fractionLength(0)))) ккал")
                    LabeledContent("Осталось", value: "\((goal - calories).formatted(.number.precision(.fractionLength(0)))) ккал")
                    ProgressView(value: min(calories / goal, 1)).accessibilityLabel("Доля дневной нормы")
                }
                if store.settings.macros {
                    macro("Белки", entries.map { $0.portion($0.product.protein) }, goal: store.settings.proteinGoal)
                    macro("Жиры", entries.map { $0.portion($0.product.fat) }, goal: store.settings.fatGoal)
                    macro("Углеводы", entries.map { $0.portion($0.product.carbs) }, goal: store.settings.carbGoal)
                }
            }
            Section {
                Button("Добавить еду", systemImage: "plus") { editing = FoodDraft(date: date) }
            }
            ForEach(mealGroups(entries)) { meal in
                Section(meal.name) {
                    ForEach(entries.filter { $0.meal.id == meal.id }) { entry in
                        Button {
                            editing = FoodDraft(id: entry.id, date: entry.date, meal: entry.meal, product: entry.product, grams: String(entry.grams))
                        } label: {
                            LabeledContent(entry.product.name, value: "\(entry.grams.formatted()) г")
                        }
                        .swipeActions { Button("Удалить", role: .destructive) { store.remove(entry) } }
                    }
                }
            }
        }
        .navigationTitle("Питание")
        .sheet(item: $editing) { FoodEditor(store: store, draft: $0) }
    }

    private func mealGroups(_ entries: [FoodEntry]) -> [MealType] {
        var seen = Set<UUID>()
        return entries.map(\.meal).filter { seen.insert($0.id).inserted }
    }

    @ViewBuilder private func macro(_ name: String, _ values: [Double?], goal: Double?) -> some View {
        let known = values.compactMap { $0 }
        let amount = known.reduce(0, +)
        let sum = amount.formatted(.number.precision(.fractionLength(0...1)))
        let label = known.isEmpty && !values.isEmpty ? "—" : "\(sum) г"
        VStack(alignment: .leading, spacing: 6) {
            LabeledContent(name, value: known.count < values.count && !known.isEmpty ? label + " · неполные данные" : label)
            if let goal, goal > 0, known.count == values.count {
                ProgressView(value: min(amount / goal, 1))
                    .accessibilityLabel("\(name) · цель \(goal.formatted()) г")
            }
        }
    }
}

struct FoodDraft: Identifiable {
    var id = UUID()
    var date: Date
    var meal: MealType?
    var product: FoodProduct?
    var grams = ""
    var selectedMealID: UUID? = nil
}

struct FoodEditor: View {
    let store: FitnessStore
    @State var draft: FoodDraft
    @State private var query = ""
    @State private var category = ""
    @State private var favoritesOnly = false
    @State private var creating: FoodProduct?
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        let favorites = store.all(Favorite.self)
        let meals = store.settings.meals
        let available = Set(store.products.map(\.category)).sorted()
        let filtered = store.products.filter { product in
            let match = query.isEmpty || product.name.localizedStandardContains(query) || (product.english?.localizedStandardContains(query) ?? false)
            return match && (category.isEmpty || product.category == category) && (!favoritesOnly || favorites.contains { $0.product == product.id })
        }
        NavigationStack {
            Form {
                Picker("Приём пищи", selection: $draft.mealID) {
                    Text("Выберите").tag(UUID?.none)
                    ForEach(meals) { Text($0.name).tag(Optional($0.id)) }
                    if let meal = draft.meal, !meals.contains(where: { $0.id == meal.id }) { Text(meal.name).tag(Optional(meal.id)) }
                }
                .onChange(of: draft.mealID) { _, value in
                    if let meal = meals.first(where: { $0.id == value }) { draft.meal = meal }
                    else if value == nil { draft.meal = nil }
                }
                Picker("Категория", selection: $category) {
                    Text("Все").tag("")
                    ForEach(available, id: \.self) { Text($0).tag($0) }
                }
                Toggle("Только избранное", isOn: $favoritesOnly)
                TextField("Поиск на русском или английском", text: $query)
                if let product = draft.product {
                    Section("Порция") {
                        Text(product.name).font(.headline)
                        TextField("Масса, г", text: $draft.grams).keyboardType(.decimalPad)
                        if let grams = decimal(draft.grams), grams > 0 {
                            let portion = FoodEntry(meal: draft.meal ?? MealType(name: ""), product: product, grams: grams)
                            Text("\((portion.portion(product.kcal) ?? 0).formatted(.number.precision(.fractionLength(0)))) ккал")
                        }
                        Button("Изменить пищевую ценность") { creating = product }
                    }
                }
                Section("Каталог") {
                    ForEach(filtered) { product in
                        Button(product.name) { draft.product = product }
                    }
                    Button("Создать продукт") {
                        creating = FoodProduct(id: UUID().uuidString, name: query, category: category, kcal: 0)
                    }
                }
            }
            .navigationTitle("Запись питания")
            .toolbar {
                Button("Сохранить") {
                    guard let meal = draft.meal, let product = draft.product, let grams = decimal(draft.grams), grams > 0 else { return }
                    if store.write(FoodEntry(id: draft.id, date: draft.date, meal: meal, product: product, grams: grams)) { dismiss() }
                }.disabled(draft.meal == nil || draft.product == nil || (decimal(draft.grams) ?? 0) <= 0)
            }
            .sheet(item: $creating) { product in
                ProductEditor(store: store, product: product) { draft.product = $0 }
            }
            .onAppear {
                if draft.meal == nil { draft.meal = meals.first }
                draft.mealID = draft.meal?.id
            }
        }
    }
}

extension FoodDraft {
    var mealID: UUID? {
        get { selectedMealID ?? meal?.id }
        set { selectedMealID = newValue; if newValue == nil { meal = nil } }
    }
}

struct ProductEditor: View {
    let store: FitnessStore
    @State var product: FoodProduct
    var onSave: (FoodProduct) -> Void = { _ in }
    @State private var kcal = ""
    @State private var protein = ""
    @State private var fat = ""
    @State private var carbs = ""
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            Form {
                TextField("Название", text: $product.name)
                TextField("Название на английском", text: Binding(get: { product.english ?? "" }, set: { product.english = $0 }))
                TextField("Категория", text: $product.category)
                Section("На 100 г") {
                    TextField("Калории", text: $kcal).keyboardType(.decimalPad)
                    TextField("Белки, г", text: $protein).keyboardType(.decimalPad)
                    TextField("Жиры, г", text: $fat).keyboardType(.decimalPad)
                    TextField("Углеводы, г", text: $carbs).keyboardType(.decimalPad)
                }
            }
            .navigationTitle("Продукт")
            .toolbar {
                Button("Сохранить") {
                    guard let number = decimal(kcal) else { return }
                    product.kcal = number
                    product.protein = decimal(protein)
                    product.fat = decimal(fat)
                    product.carbs = decimal(carbs)
                    let existing = store.all(CustomProduct.self).first { $0.value.id == product.id }
                    if store.write(CustomProduct(id: existing?.id ?? UUID(), value: product)) {
                        onSave(product)
                        dismiss()
                    }
                }.disabled(product.name.trimmingCharacters(in: .whitespaces).isEmpty ||
                           product.category.trimmingCharacters(in: .whitespaces).isEmpty ||
                           !(0...1000).contains(decimal(kcal) ?? -1) ||
                           [protein, fat, carbs].contains { !$0.isEmpty && !(0...100).contains(decimal($0) ?? -1) })
            }
            .onAppear {
                kcal = String(product.kcal)
                protein = product.protein.map { String($0) } ?? ""
                fat = product.fat.map { String($0) } ?? ""
                carbs = product.carbs.map { String($0) } ?? ""
            }
        }
    }
}

struct ProductLibrary: View {
    let store: FitnessStore
    @State private var query = ""
    @State private var editing: FoodProduct?

    var body: some View {
        let favorites = store.all(Favorite.self)
        let custom = store.all(CustomProduct.self)
        List {
            Section {
                Button("Создать продукт", systemImage: "plus") {
                    editing = FoodProduct(id: UUID().uuidString, name: "", category: "", kcal: 0)
                }
            }
            ForEach(store.products.filter { query.isEmpty || $0.name.localizedStandardContains(query) || ($0.english?.localizedStandardContains(query) ?? false) }) { product in
                let favorite = favorites.first { $0.product == product.id }
                HStack {
                    Button(product.name) { editing = product }.buttonStyle(.borderless)
                    Spacer()
                    Button {
                        if let favorite { store.remove(favorite) }
                        else { store.write(Favorite(product: product.id)) }
                    } label: {
                        Image(systemName: favorite == nil ? "star" : "star.fill")
                    }.buttonStyle(.borderless).accessibilityLabel(favorite == nil ? "В избранное" : "Убрать из избранного")
                }
                .swipeActions {
                    if let item = custom.first(where: { $0.value.id == product.id }) {
                        Button("Удалить изменение", role: .destructive) {
                            if !store.plan.foods.contains(where: { $0.id == product.id }), let favorite { store.remove(favorite) }
                            store.remove(item)
                        }
                    }
                }
            }
        }
        .searchable(text: $query, prompt: "Поиск продуктов")
        .navigationTitle("Мои продукты и избранное")
        .sheet(item: $editing) { ProductEditor(store: store, product: $0) }
    }
}
