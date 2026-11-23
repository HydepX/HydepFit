import SwiftUI
import UIKit

struct FitnessTheme {
    var light = false
    var accentName = "Бирюзовый"

    static let accentOptions: [(name: String, rgb: UInt32)] = [
        ("Бирюзовый", 0x4eb59e), ("Синий", 0x5a82e8), ("Оранжевый", 0xe69c57), ("Лиловый", 0xbf83da)
    ]

    var background: Color { Color(rgb: light ? 0xf5f7f6 : 0x090a0b) }
    var card: Color { Color(rgb: light ? 0xffffff : 0x1c1e20) }
    var sheet: Color { Color(rgb: light ? 0xffffff : 0x202324) }
    var field: Color { Color(rgb: light ? 0xedf1ef : 0x303437) }
    var fieldBorder: Color { Color(rgb: light ? 0xcbd4cf : 0x4a5051) }
    var secondary: Color { Color(rgb: light ? 0xe5eae7 : 0x303437) }
    var number: Color { Color(rgb: light ? 0xe5eae7 : 0x303538) }
    var text: Color { Color(rgb: light ? 0x17211f : 0xf5f6f6) }
    var muted: Color { Color(rgb: light ? 0x64716d : 0x92999c) }
    var softText: Color { Color(rgb: light ? 0x52635e : 0xa9b2b3) }
    var divider: Color { text.opacity(light ? 0.10 : 0.08) }
    var pill: Color { Color(rgb: light ? 0xe3eee9 : 0x2d3535) }
    var pillText: Color { Color(rgb: light ? 0x235248 : 0xc5f0e5) }
    var tabSurface: Color { Color(rgb: light ? 0xe9efec : 0x26292b) }
    var selectedTab: Color { Color(rgb: light ? 0xffffff : 0x0c0e0f) }
    var selectedTabText: Color { Color(rgb: light ? 0x206251 : 0x5fd8b7) }
    var tabText: Color { Color(rgb: light ? 0x52635e : 0x969c9e) }
    var accent: Color { Color(rgb: Self.accentOptions.first { $0.name == accentName }?.rgb ?? 0x4eb59e) }
    var onAccent: Color { Color(rgb: 0x071c17) }
    var eyebrow: Color {
        guard light else { return accent }
        switch accentName {
        case "Синий": return Color(rgb: 0x3155ad)
        case "Оранжевый": return Color(rgb: 0x8b4a16)
        case "Лиловый": return Color(rgb: 0x763591)
        default: return Color(rgb: 0x206251)
        }
    }
    var danger: Color { Color(rgb: light ? 0xa72f2a : 0xff9c91) }

    static let heroLabel = Color(rgb: 0xd7fff1)
    static let heroText = Color(rgb: 0xd5e9e4)
    static let hero = LinearGradient(
        colors: [Color(rgb: 0x327d6d), Color(rgb: 0x1b3934)], startPoint: .topLeading, endPoint: .bottomTrailing
    )
}

extension Color {
    init(rgb: UInt32) {
        self.init(
            red: Double((rgb >> 16) & 0xff) / 255,
            green: Double((rgb >> 8) & 0xff) / 255,
            blue: Double(rgb & 0xff) / 255
        )
    }
}

private struct FitnessThemeKey: EnvironmentKey {
    static let defaultValue = FitnessTheme()
}

extension EnvironmentValues {
    var fitnessTheme: FitnessTheme {
        get { self[FitnessThemeKey.self] }
        set { self[FitnessThemeKey.self] = newValue }
    }
}

private struct FitnessFont: ViewModifier {
    @ScaledMetric private var size: CGFloat
    let weight: Font.Weight
    let spacing: CGFloat

    init(size: CGFloat, weight: Font.Weight, spacing: CGFloat) {
        _size = ScaledMetric(wrappedValue: size, relativeTo: .body)
        self.weight = weight
        self.spacing = spacing
    }

    func body(content: Content) -> some View {
        content.font(.system(size: size, weight: weight)).tracking(spacing)
    }
}

extension View {
    func fitnessFont(_ size: CGFloat, weight: Font.Weight = .regular, tracking: CGFloat = 0) -> some View {
        modifier(FitnessFont(size: size, weight: weight, spacing: tracking))
    }
}

struct FitnessScroll<Content: View>: View {
    @Environment(\.fitnessTheme) private var theme
    @ViewBuilder let content: () -> Content

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0, content: content)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 18)
                .padding(.top, 26)
                .padding(.bottom, 22)
                .frame(maxWidth: 480)
                .frame(maxWidth: .infinity)
        }
        .scrollIndicators(.hidden)
        .scrollDismissesKeyboard(.interactively)
        .foregroundStyle(theme.text)
        .defaultScrollAnchor(.top)
    }
}

struct FitnessHeading: View {
    let group: String
    let title: String

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            FitnessEyebrow(group)
            FitnessTitle(title)
        }
        .padding(.bottom, 22)
    }
}

struct FitnessTitle: View {
    let title: String
    init(_ title: String) { self.title = title }

    var body: some View {
        Text(title)
            .fitnessFont(32, weight: .bold, tracking: -1.1)
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityAddTraits(.isHeader)
    }
}

struct FitnessEyebrow: View {
    @Environment(\.fitnessTheme) private var theme
    let title: String
    let overHero: Bool

    init(_ title: String, overHero: Bool = false) {
        self.title = title
        self.overHero = overHero
    }

    var body: some View {
        Text(title).fitnessFont(11, weight: .heavy, tracking: 2)
            .foregroundStyle(overHero ? FitnessTheme.heroLabel : theme.eyebrow)
    }
}

struct FitnessSectionTitle: View {
    @Environment(\.fitnessTheme) private var theme
    let title: String
    var detail: String?

    init(_ title: String, detail: String? = nil) {
        self.title = title
        self.detail = detail
    }

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 5) {
            Text(title).fitnessFont(19, weight: .heavy).accessibilityAddTraits(.isHeader)
            if let detail { Text(detail).fitnessFont(12).foregroundStyle(theme.muted) }
        }
        .padding(.top, 26)
        .padding(.bottom, 13)
    }
}

struct FitnessNote: View {
    @Environment(\.fitnessTheme) private var theme
    let title: String

    init(_ title: String) { self.title = title }

    var body: some View {
        Text(title)
            .fitnessFont(12)
            .foregroundStyle(theme.muted)
            .lineSpacing(3)
            .fixedSize(horizontal: false, vertical: true)
    }
}

struct FitnessCard<Content: View>: View {
    @Environment(\.fitnessTheme) private var theme
    var hero = false
    @ViewBuilder let content: () -> Content

    var body: some View {
        VStack(alignment: .leading, spacing: 0, content: content)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(hero ? 24 : 19)
            .foregroundStyle(hero ? Color.white : theme.text)
            .background {
                if hero { RoundedRectangle(cornerRadius: 24).fill(FitnessTheme.hero) }
                else { RoundedRectangle(cornerRadius: 24).fill(theme.card) }
            }
    }
}

struct FitnessPill: View {
    @Environment(\.fitnessTheme) private var theme
    let title: String
    init(_ title: String) { self.title = title }

    var body: some View {
        Text(title).fitnessFont(12)
            .foregroundStyle(theme.pillText)
            .multilineTextAlignment(.center)
            .padding(.vertical, 7).padding(.horizontal, 10)
            .background(theme.pill, in: Capsule())
    }
}

struct FitnessButton: View {
    @Environment(\.fitnessTheme) private var theme
    let title: String
    var appearance: Appearance
    var wide: Bool
    var compact: Bool
    let action: () -> Void

    enum Appearance { case primary, secondary, danger }

    init(_ title: String, appearance: Appearance = .secondary, wide: Bool = false, compact: Bool = false, action: @escaping () -> Void) {
        self.title = title
        self.appearance = appearance
        self.wide = wide
        self.compact = compact
        self.action = action
    }

    var body: some View {
        Button(action: action) {
            Text(title).fitnessFont(compact ? 12 : 15, weight: appearance == .primary ? .heavy : .regular)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .frame(minWidth: compact ? 32 : 15)
                .padding(.horizontal, compact ? 8 : 15)
                .padding(.vertical, compact ? 6 : (appearance == .primary ? 14 : 11))
                .frame(maxWidth: wide ? .infinity : nil, minHeight: compact ? 36 : (appearance == .primary ? 48 : 44))
                .foregroundStyle(appearance == .primary ? theme.onAccent : appearance == .danger ? theme.danger : theme.text)
                .background(appearance == .primary ? theme.accent : theme.secondary,
                            in: RoundedRectangle(cornerRadius: appearance == .primary ? 17 : compact ? 12 : 15))
        }
        .buttonStyle(FitnessPressStyle())
    }
}

struct FitnessPressStyle: ButtonStyle {
    @Environment(\.isEnabled) private var enabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label.opacity(!enabled ? 0.46 : configuration.isPressed ? 0.72 : 1)
    }
}

struct FitnessBack: View {
    @Environment(\.fitnessTheme) private var theme
    var close = false
    var label: String?
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(close ? "×" : "‹").fitnessFont(24)
                .frame(width: 44, height: 44)
                .background(theme.light ? theme.secondary : Color(rgb: 0x292c2e), in: Circle())
        }
        .buttonStyle(FitnessPressStyle())
        .accessibilityLabel(label ?? (close ? "Закрыть" : "Назад"))
    }
}

struct FitnessGrid<Content: View>: View {
    @Environment(\.dynamicTypeSize) private var typeSize
    @ViewBuilder let content: () -> Content

    var body: some View {
        FitnessGridLayout(columns: typeSize.isAccessibilitySize ? 1 : 2).callAsFunction { content() }
    }
}

/// Keeps form fields mounted when the keyboard shrinks the scroll viewport.
private struct FitnessGridLayout: Layout {
    let columns: Int
    private let columnGap: CGFloat = 11
    private let rowGap: CGFloat = 10

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let gaps = CGFloat(columns - 1) * columnGap
        let ideal = subviews.map { $0.sizeThatFits(.unspecified).width }.max() ?? 0
        let width = proposal.width.flatMap { $0.isFinite ? $0 : nil } ?? ideal * CGFloat(columns) + gaps
        let heights = rowHeights(width: width, subviews: subviews)
        return CGSize(width: width, height: heights.reduce(0, +) + CGFloat(max(0, heights.count - 1)) * rowGap)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let cellWidth = cellWidth(for: bounds.width)
        let heights = rowHeights(width: bounds.width, subviews: subviews)
        var y = bounds.minY
        for (index, subview) in subviews.enumerated() {
            let column = index % columns
            let row = index / columns
            subview.place(
                at: CGPoint(x: bounds.minX + CGFloat(column) * (cellWidth + columnGap), y: y),
                anchor: .topLeading, proposal: ProposedViewSize(width: cellWidth, height: nil)
            )
            if column == columns - 1 { y += heights[row] + rowGap }
        }
    }

    private func cellWidth(for width: CGFloat) -> CGFloat {
        max(0, (width - CGFloat(columns - 1) * columnGap) / CGFloat(columns))
    }

    private func rowHeights(width: CGFloat, subviews: Subviews) -> [CGFloat] {
        var heights = Array(repeating: CGFloat.zero, count: (subviews.count + columns - 1) / columns)
        let cell = ProposedViewSize(width: cellWidth(for: width), height: nil)
        for (index, subview) in subviews.enumerated() {
            let row = index / columns
            heights[row] = max(heights[row], subview.sizeThatFits(cell).height)
        }
        return heights
    }
}

struct FitnessFieldLabel: View {
    @Environment(\.fitnessTheme) private var theme
    @Environment(\.dynamicTypeSize) private var typeSize
    let title: String
    init(_ title: String) { self.title = title }

    var body: some View {
        Text(title).fitnessFont(12).foregroundStyle(theme.muted)
            .lineLimit(typeSize.isAccessibilitySize ? nil : 1)
            .minimumScaleFactor(0.78)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.bottom, 6)
    }
}

struct FitnessFieldSurface: ViewModifier {
    @Environment(\.fitnessTheme) private var theme

    func body(content: Content) -> some View {
        content
            .padding(.horizontal, 13)
            .padding(.vertical, 11)
            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
            .background(theme.field, in: RoundedRectangle(cornerRadius: 13))
            .overlay { RoundedRectangle(cornerRadius: 13).strokeBorder(theme.fieldBorder, lineWidth: 1).allowsHitTesting(false) }
    }
}

struct FitnessInput: View {
    @Environment(\.fitnessTheme) private var theme
    @FocusState private var focused: Bool
    let title: String
    @Binding var text: String
    var placeholder = ""
    var keyboard: UIKeyboardType = .default
    var showLabel = true

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if showLabel { FitnessFieldLabel(title).accessibilityHidden(true) }
            TextField(title, text: $text, prompt: Text(placeholder).foregroundColor(theme.muted))
                .textFieldStyle(.plain)
                .keyboardType(keyboard)
                .submitLabel(.done)
                .focused($focused)
                .fitnessFont(15)
                .accessibilityLabel(title)
                .modifier(FitnessFieldSurface())
                .contentShape(Rectangle())
                .simultaneousGesture(TapGesture().onEnded { focused = true })
        }
    }
}

struct FitnessSelect<Value: Hashable>: View {
    let title: String
    @Binding var selection: Value
    let options: [(value: Value, label: String)]
    var showLabel = true

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if showLabel { FitnessFieldLabel(title).accessibilityHidden(true) }
            Menu {
                ForEach(options, id: \.value) { option in
                    Button {
                        selection = option.value
                    } label: {
                        if selection == option.value { Label(option.label, systemImage: "checkmark") }
                        else { Text(option.label) }
                    }
                }
            } label: {
                HStack(spacing: 8) {
                    Text(currentTitle).fitnessFont(15)
                        .lineLimit(1).minimumScaleFactor(0.76)
                    Spacer(minLength: 0)
                    Image(systemName: "chevron.down").font(.system(size: 9, weight: .semibold))
                }
                .modifier(FitnessFieldSurface())
            }
            .buttonStyle(FitnessPressStyle())
            .accessibilityLabel(title)
            .accessibilityValue(currentTitle)
        }
    }

    private var currentTitle: String {
        options.first { $0.value == selection }?.label ?? "Выбрать"
    }
}

struct FitnessDivider: View {
    @Environment(\.fitnessTheme) private var theme

    var body: some View { Rectangle().fill(theme.divider).frame(height: 1).accessibilityHidden(true) }
}

struct FitnessPanel<Content: View>: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.fitnessTheme) private var theme
    @State private var height: CGFloat = 400
    @State private var keyboardVisible = false
    let title: String
    @ViewBuilder let content: () -> Content

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 10) {
                    Text(title).fitnessFont(22, weight: .bold).accessibilityAddTraits(.isHeader)
                    Spacer(minLength: 4)
                    FitnessButton("×", compact: true) { dismiss() }
                        .accessibilityLabel("Закрыть окно")
                }
                .padding(.bottom, 16)
                content()
            }
            .padding(.horizontal, 20)
            .padding(.top, 22)
            .padding(.bottom, 18)
            .onGeometryChange(for: CGFloat.self, of: { round($0.size.height) }) { height = $0 }
            .frame(maxWidth: 480)
            .frame(maxWidth: .infinity)
        }
        .scrollIndicators(.hidden)
        .scrollDismissesKeyboard(.interactively)
        .safeAreaInset(edge: .bottom, spacing: 0) {
            if keyboardVisible {
                HStack {
                    Spacer()
                    FitnessButton("Готово", compact: true, action: finishFitnessInput)
                        .accessibilityIdentifier("panelKeyboardDone")
                }
                .padding(.horizontal, 20)
                .padding(.vertical, 3)
                .background(theme.sheet)
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillShowNotification)) { _ in keyboardVisible = true }
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillHideNotification)) { _ in keyboardVisible = false }
        .foregroundStyle(theme.text)
        .font(.system(size: 15))
        .presentationDragIndicator(.hidden)
        .presentationCornerRadius(28)
        .presentationBackground(theme.sheet)
        .presentationDetents([.height(min(max(height, 190), UIScreen.main.bounds.height * 0.88))])
    }
}

let fitnessLocale = Locale(identifier: "ru_RU")

func decimal(_ input: String) -> Double? {
    let cleaned = input.trimmingCharacters(in: .whitespacesAndNewlines).replacingOccurrences(of: ",", with: ".")
    guard let value = Double(cleaned), value.isFinite else { return nil }
    return value
}

func fitnessNumber(_ value: Double, digits: Int = 1) -> String {
    value.formatted(.number.grouping(.never).precision(.fractionLength(0...digits)).locale(fitnessLocale))
}

func finishFitnessInput() {
    UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
}

struct InlineError: View {
    @Environment(\.fitnessTheme) private var theme
    let message: String

    init(_ message: String) { self.message = message }

    var body: some View {
        Text(message).fitnessFont(13).foregroundStyle(theme.danger)
            .fixedSize(horizontal: false, vertical: true)
    }
}
