import SwiftUI
import SwiftData
import UIKit

@main @MainActor struct HYDEPFitnessApp: App {
    private let startup: Result<FitnessStore, Error>

    init() {
        startup = Result {
            let schema = Schema(versionedSchema: DataSchema.self)
            #if DEBUG
            let inMemory = CommandLine.arguments.contains("-ui-testing")
            #else
            let inMemory = false
            #endif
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

private enum FitnessTab: String, CaseIterable {
    case training = "Тренировка"
    case food = "Питание"
    case progress = "Прогресс"
    case settings = "Настройки"

    var symbol: String {
        switch self {
        case .training: "dumbbell"
        case .food: "fork.knife"
        case .progress: "chart.line.uptrend.xyaxis"
        case .settings: "gearshape"
        }
    }
}

struct RootView: View {
    let store: FitnessStore
    @State private var tab = FitnessTab.training
    @State private var tabSelection = 0
    @State private var foodDate = Date()
    @State private var keyboardVisible = false

    var body: some View {
        let settings = store.settings
        let theme = FitnessTheme(light: settings.light, accentName: settings.accent)
        ZStack(alignment: .bottom) {
            theme.background.ignoresSafeArea()
            VStack(spacing: 0) {
                activeTab
                    .id(tabSelection)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                if !keyboardVisible {
                    tabs(theme: theme)
                } else {
                    HStack {
                        Spacer()
                        FitnessButton("Готово", compact: true, action: finishFitnessInput)
                            .accessibilityIdentifier("keyboardDone")
                    }
                    .padding(.horizontal, 18)
                    .padding(.vertical, 4)
                    .background(theme.background)
                    .frame(maxWidth: 480)
                }
            }
        }
        .overlay(alignment: .top) {
            GeometryReader { geometry in
                theme.background
                    .frame(height: geometry.safeAreaInsets.top)
                    .offset(y: -geometry.safeAreaInsets.top)
            }
            .allowsHitTesting(false)
            .accessibilityHidden(true)
        }
        .font(.system(size: 15))
        .foregroundStyle(theme.text)
        .preferredColorScheme(settings.light ? .light : .dark)
        .tint(theme.accent)
        .environment(\.fitnessTheme, theme)
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillShowNotification)) { _ in keyboardVisible = true }
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillHideNotification)) { _ in keyboardVisible = false }
        .alert("Ошибка", isPresented: Binding(get: { store.error != nil }, set: { if !$0 { store.error = nil } })) {
            Button("OK") { store.error = nil }
        } message: {
            Text(store.error ?? "")
        }
    }

    @ViewBuilder private var activeTab: some View {
        switch tab {
        case .training: TrainingView(store: store, resumeOnLaunch: tabSelection == 0) { select(.progress) }
        case .food: NutritionScreen(store: store, date: $foodDate)
        case .progress: ProgressScreen(store: store)
        case .settings: SettingsScreen(store: store)
        }
    }

    private func tabs(theme: FitnessTheme) -> some View {
        HStack(spacing: 0) {
            ForEach(FitnessTab.allCases, id: \.self) { item in
                Button { select(item) } label: {
                    VStack(spacing: 4) {
                        Image(systemName: item.symbol)
                            .font(.system(size: 22, weight: .medium))
                            .symbolRenderingMode(.monochrome)
                            .frame(width: 30, height: 26)
                            .accessibilityHidden(true)
                        Text(item.rawValue).font(.system(size: 12)).lineLimit(1).minimumScaleFactor(0.75)
                    }
                    .foregroundStyle(tab == item ? theme.selectedTabText : theme.tabText)
                    .frame(maxWidth: .infinity, minHeight: 66)
                    .background(tab == item ? theme.selectedTab : .clear, in: RoundedRectangle(cornerRadius: 21))
                    .contentShape(Rectangle())
                }
                .buttonStyle(FitnessPressStyle())
                .accessibilityAddTraits(tab == item ? .isSelected : [])
                .accessibilityIdentifier("tab-\(item)")
            }
        }
        .padding(7)
        .background {
            RoundedRectangle(cornerRadius: 26)
                .fill(.ultraThinMaterial)
                .overlay { RoundedRectangle(cornerRadius: 26).fill(theme.tabSurface.opacity(0.91)) }
                .overlay { RoundedRectangle(cornerRadius: 26).strokeBorder(theme.fieldBorder.opacity(0.52)) }
        }
        .frame(maxWidth: 460)
        .padding(.horizontal, 10)
        .padding(.bottom, 4)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Вкладки")
    }

    private func select(_ item: FitnessTab) {
        finishFitnessInput()
        tab = item
        tabSelection += 1
    }
}
