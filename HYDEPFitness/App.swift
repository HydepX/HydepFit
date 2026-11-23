import SwiftUI
import SwiftData
import UIKit

@main @MainActor struct HYDEPFitnessApp: App {
    private let startup: Result<FitnessStore, Error>

    init() {
        startup = Result {
            let schema = Schema(versionedSchema: DataSchema.self)
            let inMemory = CommandLine.arguments.contains("-ui-testing")
            if !inMemory {
                _ = try FileManager.default.url(for: .applicationSupportDirectory, in: .userDomainMask, appropriateFor: nil, create: true)
            }
            let configuration = ModelConfiguration(schema: schema, isStoredInMemoryOnly: inMemory, cloudKitDatabase: .none)
            let container = try ModelContainer(for: schema, migrationPlan: StoreMigration.self, configurations: [configuration])
            return FitnessStore(container: container, plan: try FitnessStore.loadPlan())
        }
    }

    var body: some Scene {
        WindowGroup {
            switch startup {
            case .success(let store): RootView(store: store)
            case .failure(let error):
                ContentUnavailableView("Не удалось открыть HYDEP Fitness", systemImage: "exclamationmark.triangle", description: Text(error.localizedDescription))
            }
        }
    }
}

struct RootView: View {
    @Bindable var store: FitnessStore
    var body: some View {
        TabView {
            NavigationStack { TrainingView(store: store) }
                .tabItem { Label("Тренировка", systemImage: "dumbbell") }
            NavigationStack { ProgressScreen(store: store) }
                .tabItem { Label("Прогресс", systemImage: "chart.line.uptrend.xyaxis") }
            NavigationStack { NutritionScreen(store: store) }
                .tabItem { Label("Питание", systemImage: "fork.knife") }
            NavigationStack { SettingsScreen(store: store) }
                .tabItem { Label("Настройки", systemImage: "gearshape") }
        }
        .preferredColorScheme(store.settings.light ? .light : .dark)
        .tint(accent)
        .alert("Ошибка", isPresented: Binding(get: { store.error != nil }, set: { if !$0 { store.error = nil } })) {
            Button("OK") { store.error = nil }
        } message: {
            Text(store.error ?? "")
        }
    }

    private var accent: Color {
        switch store.settings.accent {
        case "Синий": .blue
        case "Лиловый": .purple
        case "Оранжевый": .orange
        default: .teal
        }
    }
}

extension View {
    func card() -> some View {
        self.padding(16).frame(maxWidth: .infinity, alignment: .leading)
            .background(.background.secondary, in: RoundedRectangle(cornerRadius: 20))
    }
}
