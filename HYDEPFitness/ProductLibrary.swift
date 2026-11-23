import SwiftUI

struct ProductLibrary: View {
    @Environment(\.fitnessTheme) private var theme
    let store: FitnessStore
    let goBack: () -> Void
    @State private var editing: FoodProduct?
    @State private var removing: CustomProduct?

    var body: some View {
        let all = store.products
        let ids = Set(store.all(Favorite.self).map(\.product))
        let custom = store.all(CustomProduct.self).sorted { $0.value.name.localizedStandardCompare($1.value.name) == .orderedAscending }
        let favorites = all.filter { ids.contains($0.id) }

        FitnessScroll {
            HStack {
                FitnessBack(label: "К настройкам", action: goBack)
                Spacer()
                FitnessPill("Каталог питания")
            }
            FitnessTitle("Мои продукты").padding(.top, 10).padding(.bottom, 24)
            FitnessButton("＋ Добавить продукт", appearance: .primary, wide: true) {
                editing = FoodProduct(id: UUID().uuidString, name: "", category: "Другое", kcal: 0)
            }
            .accessibilityIdentifier("addProduct")
            FitnessSectionTitle("Сохранённые продукты")
            if custom.isEmpty {
                FitnessCard { Text("Пока нет своих продуктов").foregroundStyle(theme.softText) }
            } else {
                LazyVStack(spacing: 12) {
                    ForEach(custom) { item in
                        FitnessCard {
                            HStack(spacing: 6) {
                                Button {
                                    editing = item.value
                                } label: {
                                    VStack(alignment: .leading, spacing: 4) {
                                        Text(item.value.name).bold()
                                        FitnessNote("\(item.value.category) · \(fitnessNumber(item.value.kcal)) ккал / 100 г")
                                        FitnessNote(NutrientInput.macroSummary(protein: item.value.protein, fat: item.value.fat, carbs: item.value.carbs))
                                    }
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .contentShape(Rectangle())
                                }
                                .buttonStyle(FitnessPressStyle())
                                .accessibilityLabel("Изменить продукт: \(item.value.name)")
                                favoriteButton(item.value, saved: ids.contains(item.value.id))
                                FitnessButton("×", compact: true) { removing = item }
                                    .accessibilityLabel("Удалить продукт: \(item.value.name)")
                            }
                        }
                    }
                }
            }
            FitnessSectionTitle("Избранное")
            FitnessCard {
                if favorites.isEmpty {
                    FitnessNote("Выбери продукты из каталога ниже.")
                } else {
                    ForEach(favorites) { item in
                        HStack {
                            Text(item.name)
                            Spacer()
                            FitnessButton("Удалить", compact: true) { toggleFavorite(item) }
                                .accessibilityLabel("Убрать из избранного: \(item.name)")
                        }
                        .padding(.vertical, 6)
                        if item.id != favorites.last?.id { FitnessDivider() }
                    }
                }
            }
            FitnessSectionTitle("Добавить в избранное")
            FitnessCard {
                LazyVStack(spacing: 0) {
                    ForEach(all) { item in
                        HStack {
                            Button(item.name) { editing = item }
                                .buttonStyle(FitnessPressStyle())
                                .accessibilityLabel("Изменить продукт: \(item.name)")
                            Spacer(minLength: 0)
                            favoriteButton(item, saved: ids.contains(item.id))
                        }
                        .padding(.vertical, 6)
                        if item.id != all.last?.id { FitnessDivider() }
                    }
                }
            }
        }
        .sheet(item: $editing) { ProductEditor(store: store, product: $0) }
        .alert("Удалить продукт из каталога?", isPresented: Binding(
            get: { removing != nil }, set: { if !$0 { removing = nil } }
        ), presenting: removing) { product in
            Button("Отмена", role: .cancel) {}
            Button("Удалить", role: .destructive) { store.removeProduct(product) }
        } message: { _ in
            Text("Записи дневника сохранятся.")
        }
    }

    private func favoriteButton(_ product: FoodProduct, saved: Bool) -> some View {
        Button {
            toggleFavorite(product)
        } label: {
            Text(saved ? "★" : "☆").fitnessFont(23).foregroundStyle(theme.eyebrow)
                .frame(width: 44, height: 42)
                .contentShape(Rectangle())
        }
        .buttonStyle(FitnessPressStyle())
        .accessibilityLabel((saved ? "Убрать из избранного: " : "В избранное: ") + product.name)
        .accessibilityAddTraits(saved ? .isSelected : [])
    }

    private func toggleFavorite(_ product: FoodProduct) {
        if let favorite = store.all(Favorite.self).first(where: { $0.product == product.id }) {
            store.remove(favorite)
        } else {
            store.write(Favorite(product: product.id))
        }
    }
}

private struct ProductEditor: View {
    let store: FitnessStore
    let product: FoodProduct
    @State private var name: String
    @State private var category: String
    @State private var english: String
    @State private var values: NutrientInput
    @State private var error: String?
    @Environment(\.dismiss) private var dismiss

    init(store: FitnessStore, product: FoodProduct) {
        self.store = store
        self.product = product
        _name = State(initialValue: product.name)
        _category = State(initialValue: product.category)
        _english = State(initialValue: product.english ?? "")
        _values = State(initialValue: NutrientInput(product: product.name.isEmpty ? nil : product))
    }

    var body: some View {
        FitnessPanel(title: product.name.isEmpty ? "Новый продукт" : "Изменить продукт") {
            FitnessInput(title: "Название", text: $name, placeholder: "Название продукта")
            FitnessInput(title: "Категория", text: $category).padding(.top, 8)
            FitnessInput(title: "Ккал на 100 г", text: $values.calories, placeholder: "Укажи", keyboard: .decimalPad).padding(.top, 8)
            NutrientFields(values: $values, title: "Пищевая ценность на 100 г").padding(.top, 10)
            FitnessInput(title: "Название на английском", text: $english, placeholder: "Для поиска").padding(.top, 8)
            if let error { InlineError(error).padding(.top, 8) }
            FitnessButton("Сохранить продукт", appearance: .primary, wide: true, action: save).padding(.top, 14)
        }
    }

    private func save() {
        let name = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let category = category.trimmingCharacters(in: .whitespacesAndNewlines)
        let english = english.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let result = values.product(id: product.id, name: name, category: category, english: english.isEmpty ? nil : english) else {
            error = "Проверь название, категорию, калории и БЖУ."
            return
        }
        let existing = store.all(CustomProduct.self).first { $0.value.id == product.id }
        if store.write(CustomProduct(id: existing?.id ?? UUID(), value: result)) { dismiss() }
    }
}
