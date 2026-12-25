import SwiftUI
#if canImport(GasTrackerKit)
import GasTrackerKit
#endif

public let ScreenPadding: CGFloat = 20

// MARK: - Header & Chrome

public struct ScreenHeader<Subtitle: View, Leading: View, Trailing: View>: View {
    @Environment(\.gasColors) private var c
    let title: String
    let subtitle: Subtitle
    let leading: Leading
    let trailing: Trailing

    public init(
        _ title: String,
        @ViewBuilder subtitle: () -> Subtitle = { EmptyView() },
        @ViewBuilder leading: () -> Leading = { EmptyView() },
        @ViewBuilder trailing: () -> Trailing = { EmptyView() }
    ) {
        self.title = title
        self.subtitle = subtitle()
        self.leading = leading()
        self.trailing = trailing()
    }

    public var body: some View {
        HStack(alignment: .top, spacing: 12) {
            VStack(alignment: .leading, spacing: 6) {
                leading
                Text(title)
                    .font(GasType.titleFont)
                    .tracking(GasType.titleTracking)
                    .foregroundColor(c.ink)
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
                subtitle
            }
            Spacer(minLength: 0)
            trailing
        }
        .padding(.horizontal, ScreenPadding)
        .padding(.top, 14)
        .padding(.bottom, 10)
    }
}

public struct SettingsHeader: View {
    let title: String
    let onBack: () -> Void

    public init(_ title: String, onBack: @escaping () -> Void) {
        self.title = title
        self.onBack = onBack
    }

    public var body: some View {
        ScreenHeader(
            title,
            leading: {
                SquareIconButton(systemName: "chevron.left", label: "Back", action: onBack)
                    .padding(.bottom, 8)
            }
        )
    }
}

public struct SquareIconButton: View {
    @Environment(\.gasColors) private var c
    let systemName: String
    let label: String
    var badge: Bool = false
    let action: () -> Void

    public init(systemName: String, label: String, badge: Bool = false, action: @escaping () -> Void) {
        self.systemName = systemName
        self.label = label
        self.badge = badge
        self.action = action
    }

    public var body: some View {
        Button(action: action) {
            ZStack(alignment: .topTrailing) {
                Image(systemName: systemName)
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundColor(c.ink)
                    .frame(width: 42, height: 42)
                    .background(c.card)
                    .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                if badge {
                    Circle()
                        .fill(c.acc)
                        .frame(width: 9, height: 9)
                        .offset(x: -4, y: 4)
                }
            }
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }
}

public struct SettingsButton: View {
    let action: () -> Void
    public init(action: @escaping () -> Void) { self.action = action }
    public var body: some View {
        SquareIconButton(systemName: "gearshape", label: "Settings", action: action)
    }
}

public struct Hairline: View {
    @Environment(\.gasColors) private var c
    public init() {}
    public var body: some View {
        Rectangle()
            .fill(c.line)
            .frame(height: 1)
    }
}

public struct CapsLabel: View {
    @Environment(\.gasColors) private var c
    let text: String
    let color: Color?

    public init(_ text: String, color: Color? = nil) {
        self.text = text
        self.color = color
    }

    public var body: some View {
        Text(text.uppercased())
            .font(GasType.capsFont)
            .tracking(GasType.capsTracking)
            .foregroundColor(color ?? c.sub)
    }
}

public struct GasPill: View {
    @Environment(\.gasColors) private var c
    let text: String
    let warn: Bool
    let neutral: Bool

    public init(_ text: String, warn: Bool = false, neutral: Bool = false) {
        self.text = text
        self.warn = warn
        self.neutral = neutral
    }

    public var body: some View {
        let bg = warn ? c.warnBg : (neutral ? c.card : c.soft)
        let fg = warn ? c.warn : (neutral ? c.ink : c.accText)
        Text(text)
            .font(.system(size: 12, weight: .semibold))
            .foregroundColor(fg)
            .lineLimit(1)
            .padding(.horizontal, 9)
            .padding(.vertical, 3)
            .background(bg)
            .clipShape(RoundedRectangle(cornerRadius: 11, style: .continuous))
    }
}

// MARK: - Tabs

public struct VehicleTabs: View {
    @Environment(\.gasColors) private var c
    let vehicles: [Vehicle]
    let selectedId: Int64?
    let onSelect: (Int64) -> Void
    let onAdd: () -> Void

    public var body: some View {
        VStack(spacing: 0) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 22) {
                    ForEach(vehicles) { v in
                        let selected = v.id == selectedId
                        Button {
                            onSelect(v.id)
                        } label: {
                            VStack(spacing: 0) {
                                HStack(spacing: 7) {
                                    VehicleArtView(type: v.type, color: Color(argb: v.color), electric: false)
                                        .frame(width: 30)
                                    Text(v.name)
                                        .font(GasType.bodyStrongFont)
                                        .foregroundColor(selected ? c.ink : c.sub)
                                        .lineLimit(1)
                                    if v.isElectric {
                                        Image(systemName: "bolt.fill")
                                            .font(.system(size: 11, weight: .bold))
                                            .foregroundColor(Color(hex: 0x12B886))
                                    }
                                }
                                .padding(.top, 10)
                                .padding(.bottom, 11)
                                Rectangle()
                                    .fill(selected ? c.acc : Color.clear)
                                    .frame(height: 3)
                            }
                        }
                        .buttonStyle(.plain)
                    }

                    Button(action: onAdd) {
                        VStack(spacing: 0) {
                            Image(systemName: "plus")
                                .font(.system(size: 17, weight: .bold))
                                .foregroundColor(c.ink)
                                .frame(width: 24, height: 21)
                                .padding(.top, 10)
                                .padding(.bottom, 11)
                            Rectangle()
                                .fill(Color.clear)
                                .frame(height: 3)
                        }
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Add a vehicle")
                }
                .padding(.horizontal, ScreenPadding)
            }
            Hairline()
        }
    }
}

public struct TextTabs: View {
    @Environment(\.gasColors) private var c
    let labels: [String]
    let selected: Int
    let onSelect: (Int) -> Void

    public var body: some View {
        VStack(spacing: 0) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 22) {
                    ForEach(Array(labels.enumerated()), id: \.offset) { idx, label in
                        let on = idx == selected
                        Button {
                            onSelect(idx)
                        } label: {
                            VStack(spacing: 0) {
                                Text(label)
                                    .font(GasType.bodyStrongFont)
                                    .foregroundColor(on ? c.ink : c.sub)
                                    .lineLimit(1)
                                    .padding(.top, 10)
                                    .padding(.bottom, 11)
                                Rectangle()
                                    .fill(on ? c.acc : Color.clear)
                                    .frame(height: 3)
                            }
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, ScreenPadding)
            }
            Hairline()
        }
    }
}

// MARK: - Inputs & Controls

public struct ValueRow: View {
    @Environment(\.gasColors) private var c
    let label: String
    @Binding var value: String
    var hint: String? = nil
    var error: String? = nil
    var placeholder: String = "0.0"
    var unit: String? = nil

    public var body: some View {
        VStack(spacing: 0) {
            HStack(alignment: .center, spacing: 12) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(label)
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundColor(c.sub)
                    if let line = error ?? hint {
                        Text(line)
                            .font(.system(size: 11, weight: .medium))
                            .foregroundColor(error != nil ? c.warn : c.sub)
                    }
                }
                Spacer(minLength: 8)
                HStack(spacing: 4) {
                    TextField(
                        "",
                        text: Binding(
                            get: { value },
                            set: { newVal in
                                let filtered = newVal.filter { $0.isNumber || $0 == "." || $0 == "," }
                                value = filtered
                            }
                        ),
                        prompt: Text(placeholder)
                            .font(GasType.numInputFont)
                            .foregroundColor(c.sub.opacity(0.4))
                    )
                    .font(GasType.numInputFont)
                    .foregroundColor(c.ink)
                    .multilineTextAlignment(.trailing)
                    .keyboardType(.decimalPad)
                    .frame(width: 148)
                    .accessibilityLabel(label)

                    if let unit = unit {
                        Text(unit)
                            .font(GasType.bodyStrongFont)
                            .foregroundColor(c.sub)
                    }
                }
            }
            .padding(.horizontal, ScreenPadding)
            .padding(.vertical, 12)
            Hairline()
        }
    }
}

public struct GasTextField: View {
    @Environment(\.gasColors) private var c
    @Binding var value: String
    let label: String
    var placeholder: String = ""
    var singleLine: Bool = true
    var minHeight: CGFloat = 48
    var keyboardType: UIKeyboardType = .default
    var error: String? = nil
    var secret: Bool = false
    var plain: Bool = false
    @State private var shown: Bool = false

    public var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            CapsLabel(label)
            HStack(alignment: singleLine ? .center : .top, spacing: 8) {
                Group {
                    if secret && !shown {
                        SecureField(
                            "",
                            text: $value,
                            prompt: Text(placeholder).foregroundColor(c.sub.opacity(0.7))
                        )
                    } else if singleLine {
                        TextField(
                            "",
                            text: $value,
                            prompt: Text(placeholder).foregroundColor(c.sub.opacity(0.7))
                        )
                    } else {
                        TextField(
                            "",
                            text: $value,
                            prompt: Text(placeholder).foregroundColor(c.sub.opacity(0.7)),
                            axis: .vertical
                        )
                        .lineLimit(3...6)
                    }
                }
                .font(.system(size: 16, weight: .medium))
                .foregroundColor(c.ink)
                .keyboardType(keyboardType)
                .textInputAutocapitalization((secret || plain) ? .never : .sentences)
                .autocorrectionDisabled(secret || plain)

                if secret {
                    Button(shown ? "Hide" : "Show") {
                        shown.toggle()
                    }
                    .font(.system(size: 13, weight: .bold))
                    .foregroundColor(c.accText)
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 12)
            .frame(minHeight: minHeight, alignment: singleLine ? .center : .topLeading)
            .background(c.card)
            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .stroke(error != nil ? c.warn : Color.clear, lineWidth: 1)
            )

            if let error = error {
                Text(error)
                    .font(GasType.tinyFont)
                    .foregroundColor(c.warn)
            }
        }
    }
}

public struct GasSegmented: View {
    @Environment(\.gasColors) private var c
    let options: [String]
    let selected: Int
    let onSelect: (Int) -> Void

    public var body: some View {
        HStack(spacing: 2) {
            ForEach(Array(options.enumerated()), id: \.offset) { idx, label in
                let on = idx == selected
                Button {
                    withAnimation(.easeInOut(duration: 0.16)) {
                        onSelect(idx)
                    }
                } label: {
                    Text(label)
                        .font(.system(size: 14, weight: .bold))
                        .foregroundColor(on ? c.bg : c.sub)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                        .frame(maxWidth: .infinity)
                        .frame(height: 36)
                        .background(on ? c.ink : Color.clear)
                        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                }
                .buttonStyle(.plain)
            }
        }
        .padding(4)
        .background(c.card)
        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
    }
}

public struct GasSwitch: View {
    @Environment(\.gasColors) private var c
    @Binding var isOn: Bool
    let label: String

    public var body: some View {
        Button {
            withAnimation(.spring(response: 0.24, dampingFraction: 0.78)) {
                isOn.toggle()
            }
        } label: {
            ZStack(alignment: isOn ? .trailing : .leading) {
                Capsule()
                    .fill(isOn ? (c.isDark ? c.acc : c.ink) : c.line)
                    .frame(width: 50, height: 30)
                Circle()
                    .fill(.white)
                    .frame(width: 24, height: 24)
                    .shadow(color: .black.opacity(0.16), radius: 2, y: 1)
                    .padding(3)
            }
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
        .accessibilityValue(isOn ? "On" : "Off")
    }
}

public struct ToggleRow: View {
    @Environment(\.gasColors) private var c
    let title: String
    let subtitle: String?
    @Binding var isOn: Bool
    var flush: Bool = false

    public var body: some View {
        HStack(alignment: .center, spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundColor(c.ink)
                if let subtitle = subtitle {
                    Text(subtitle)
                        .font(.system(size: 11, weight: .medium))
                        .foregroundColor(c.sub)
                }
            }
            Spacer(minLength: 8)
            GasSwitch(isOn: $isOn, label: title)
        }
        .padding(.horizontal, flush ? 0 : ScreenPadding + 4)
        .padding(.vertical, flush ? 4 : 8)
    }
}

public struct DisclosureRow: View {
    @Environment(\.gasColors) private var c
    let title: String
    let summary: String
    let expanded: Bool
    var sidePadding: CGFloat = ScreenPadding + 4
    let onToggle: () -> Void

    public var body: some View {
        Button(action: onToggle) {
            HStack(spacing: 8) {
                Image(systemName: expanded ? "chevron.up" : "plus")
                    .font(.system(size: 14, weight: .bold))
                    .foregroundColor(c.acc)
                    .frame(width: 18)
                Text(title)
                    .font(GasType.bodyStrongFont)
                    .foregroundColor(c.ink)
                if !expanded {
                    Text(summary)
                        .font(GasType.smallFont)
                        .foregroundColor(c.sub)
                        .lineLimit(1)
                }
                Spacer(minLength: 0)
            }
            .padding(.horizontal, sidePadding)
            .padding(.vertical, 12)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

// MARK: - Wrapping Flow Layout & Chips

public struct GasFlowLayout: Layout {
    public var spacing: CGFloat = 8

    public init(spacing: CGFloat = 8) {
        self.spacing = spacing
    }

    public func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let maxW = proposal.width ?? .infinity
        var x: CGFloat = 0
        var y: CGFloat = 0
        var lineH: CGFloat = 0
        var usedW: CGFloat = 0

        for sub in subviews {
            let sz = sub.sizeThatFits(.unspecified)
            if x > 0 && x + sz.width > maxW {
                x = 0
                y += lineH + spacing
                lineH = 0
            }
            x += sz.width + spacing
            usedW = max(usedW, x - spacing)
            lineH = max(lineH, sz.height)
        }
        return CGSize(width: min(maxW, usedW), height: y + lineH)
    }

    public func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var x = bounds.minX
        var y = bounds.minY
        var lineH: CGFloat = 0

        for sub in subviews {
            let sz = sub.sizeThatFits(.unspecified)
            if x > bounds.minX && x + sz.width > bounds.maxX {
                x = bounds.minX
                y += lineH + spacing
                lineH = 0
            }
            sub.place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(sz))
            x += sz.width + spacing
            lineH = max(lineH, sz.height)
        }
    }
}

public struct ChipChoices: View {
    @Environment(\.gasColors) private var c
    let options: [String]
    let selected: String?
    let onSelect: (String?) -> Void
    var onAdd: (() -> Void)? = nil

    public var body: some View {
        GasFlowLayout(spacing: 8) {
            ForEach(options, id: \.self) { option in
                let on = option == selected
                Button {
                    onSelect(on ? nil : option)
                } label: {
                    Text(option)
                        .font(.system(size: 13, weight: .bold))
                        .foregroundColor(on ? c.bg : c.ink)
                        .padding(.horizontal, 16)
                        .frame(height: 36)
                        .background(on ? c.ink : c.card)
                        .clipShape(Capsule())
                }
                .buttonStyle(.plain)
            }
            if let onAdd = onAdd {
                Button(action: onAdd) {
                    Image(systemName: "plus")
                        .font(.system(size: 14, weight: .bold))
                        .foregroundColor(c.ink)
                        .padding(.horizontal, 14)
                        .frame(height: 36)
                        .overlay(Capsule().stroke(c.line, lineWidth: 1.5))
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Add a choice")
            }
        }
    }
}

// MARK: - Blocks, Cards & Buttons

public struct SummaryBlock: View {
    @Environment(\.gasColors) private var c
    let leftLabel: String
    let leftValue: String
    let rightLabel: String
    let rightValue: String
    let rightUnit: String?

    public var body: some View {
        HStack(alignment: .bottom) {
            VStack(alignment: .leading, spacing: 4) {
                CapsLabel(leftLabel, color: c.blkSub)
                Text(leftValue)
                    .font(GasType.numBigFont)
                    .foregroundColor(c.blkInk)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            }
            Spacer(minLength: 12)
            VStack(alignment: .trailing, spacing: 4) {
                CapsLabel(rightLabel, color: c.blkSub)
                HStack(alignment: .lastTextBaseline, spacing: 4) {
                    Text(rightValue)
                        .font(GasType.numMidFont)
                        .foregroundColor(c.acc)
                        .lineLimit(1)
                    if let unit = rightUnit {
                        Text(unit)
                            .font(.system(size: 12, weight: .bold))
                            .foregroundColor(c.acc)
                    }
                }
            }
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 16)
        .background(c.blk)
        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
    }
}

public struct HeroBlock: View {
    @Environment(\.gasColors) private var c
    let label: String
    let value: String
    let badge: String?
    let stats: [(String, String)]

    public var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .center) {
                CapsLabel(label, color: c.blkSub)
                Spacer(minLength: 8)
                if let badge = badge {
                    Text(badge)
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundColor(c.accInk)
                        .lineLimit(1)
                        .padding(.horizontal, 9)
                        .padding(.vertical, 3)
                        .background(c.acc)
                        .clipShape(RoundedRectangle(cornerRadius: 11, style: .continuous))
                }
            }
            Spacer().frame(height: 8)
            Text(value)
                .font(GasType.numHeroFont)
                .tracking(-1.5)
                .foregroundColor(c.blkInk)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            Spacer().frame(height: 14)
            HStack(spacing: 8) {
                ForEach(Array(stats.enumerated()), id: \.offset) { _, item in
                    VStack(alignment: .leading, spacing: 2) {
                        Text(item.0)
                            .font(GasType.numSmallFont)
                            .foregroundColor(c.blkInk)
                            .lineLimit(1)
                            .minimumScaleFactor(0.8)
                        Text(item.1)
                            .font(GasType.tinyFont)
                            .foregroundColor(c.blkSub)
                            .lineLimit(1)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
        }
        .padding(18)
        .background(c.blk)
        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
    }
}

public struct PrimaryButton: View {
    @Environment(\.gasColors) private var c
    let text: String
    var icon: String? = "arrow.right"
    var enabled: Bool = true
    let action: () -> Void

    public var body: some View {
        Button(action: action) {
            HStack {
                Text(text)
                    .font(.system(size: 17, weight: .bold, design: .rounded))
                    .foregroundColor(c.bg)
                Spacer()
                if let icon = icon {
                    Image(systemName: icon)
                        .font(.system(size: 17, weight: .bold))
                        .foregroundColor(c.acc)
                }
            }
            .padding(.horizontal, 22)
            .frame(maxWidth: .infinity)
            .frame(height: 58)
            .background(c.ink.opacity(enabled ? 1.0 : 0.4))
            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        }
        .buttonStyle(.plain)
        .disabled(!enabled)
    }
}

public struct GhostButton: View {
    @Environment(\.gasColors) private var c
    let text: String
    var danger: Bool = false
    var fullWidth: Bool = false
    let action: () -> Void

    public var body: some View {
        Button(action: action) {
            Text(text)
                .font(GasType.bodyStrongFont)
                .foregroundColor(danger ? c.warn : c.ink)
                .padding(.horizontal, 18)
                .frame(maxWidth: fullWidth ? .infinity : nil)
                .frame(height: 46)
                .background(c.card)
                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        }
        .buttonStyle(.plain)
    }
}

public struct GasCard<Content: View>: View {
    @Environment(\.gasColors) private var c
    let padding: EdgeInsets
    let content: Content

    public init(padding: EdgeInsets = EdgeInsets(top: 16, leading: 16, bottom: 16, trailing: 16), @ViewBuilder content: () -> Content) {
        self.padding = padding
        self.content = content()
    }

    public var body: some View {
        content
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(padding)
            .background(c.card)
            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
    }
}

public struct EmptyStateView<Action: View>: View {
    @Environment(\.gasColors) private var c
    let title: String
    let bodyText: String
    let action: Action

    public init(title: String, bodyText: String, @ViewBuilder action: () -> Action = { EmptyView() }) {
        self.title = title
        self.bodyText = bodyText
        self.action = action()
    }

    public var body: some View {
        VStack(spacing: 8) {
            Text(title)
                .font(GasType.headingFont)
                .tracking(GasType.headingTracking)
                .foregroundColor(c.ink)
                .multilineTextAlignment(.center)
            Text(bodyText)
                .font(GasType.bodyFont)
                .foregroundColor(c.sub)
                .multilineTextAlignment(.center)
            action
                .padding(.top, 8)
        }
        .frame(maxWidth: .infinity)
        .padding(32)
    }
}

// MARK: - Custom Sport Bottom Bar (4 tabs + Center Add/Save button)

public enum MainRoute: Hashable, Sendable {
    case add
    case insights
    case history
    case compare
    case garage
}

public enum BarTab: CaseIterable {
    case insights
    case history
    case compare
    case garage

    var label: String {
        switch self {
        case .insights: return "Insights"
        case .history: return "History"
        case .compare: return "Compare"
        case .garage: return "Garage"
        }
    }

    var systemImage: String {
        switch self {
        case .insights: return "chart.line.uptrend.xyaxis"
        case .history: return "clock.arrow.circlepath"
        case .compare: return "arrow.left.arrow.right"
        case .garage: return "car.2"
        }
    }

    var route: MainRoute {
        switch self {
        case .insights: return .insights
        case .history: return .history
        case .compare: return .compare
        case .garage: return .garage
        }
    }
}

public struct GasBottomBar: View {
    @Environment(\.gasColors) private var c
    let route: MainRoute
    let centerDim: Bool
    let onSelectTab: (BarTab) -> Void
    let onCenter: () -> Void

    private var onAdd: Bool { route == .add }

    public var body: some View {
        VStack(spacing: 0) {
            Hairline()
            ZStack(alignment: .top) {
                HStack(spacing: 0) {
                    barItem(.insights)
                    barItem(.history)
                    Spacer().frame(width: 84)
                    barItem(.compare)
                    barItem(.garage)
                }
                .padding(.horizontal, 6)
                .frame(height: 68)

                // Raised center action button (Add on tabs, morphing to Save on Add)
                VStack(spacing: 4) {
                    Button(action: onCenter) {
                        ZStack {
                            Circle()
                                .fill(c.bg)
                                .frame(width: 66, height: 66)
                                .shadow(color: centerDim ? .clear : .black.opacity(0.18), radius: 10, y: 4)
                            Circle()
                                .fill(centerDim ? c.card : c.acc)
                                .frame(width: 54, height: 54)
                            Image(systemName: onAdd ? "checkmark" : "fuelpump.fill")
                                .font(.system(size: onAdd ? 24 : 22, weight: .bold))
                                .foregroundColor(centerDim ? c.sub : c.accInk)
                        }
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(onAdd ? "Save fill-up" : "Add a fill-up")

                    Text(onAdd ? "Save" : "Add")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundColor(c.ink)
                }
                .offset(y: -26)
            }
        }
        .background(c.bg.ignoresSafeArea(edges: .bottom))
    }

    private func barItem(_ tab: BarTab) -> some View {
        let on = route == tab.route
        let tint = on ? c.ink : c.sub
        return Button {
            onSelectTab(tab)
        } label: {
            VStack(spacing: 3) {
                Image(systemName: tab.systemImage)
                    .font(.system(size: 19, weight: on ? .bold : .medium))
                    .foregroundColor(tint)
                Text(tab.label)
                    .font(GasType.tinyFont)
                    .foregroundColor(tint)
                    .lineLimit(1)
                Circle()
                    .fill(on ? c.acc : Color.clear)
                    .frame(width: 5, height: 5)
            }
            .frame(maxWidth: .infinity)
            .frame(height: 68)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

// MARK: - Toast Banner

public struct ToastMessage: Identifiable, Equatable {
    public let id = UUID()
    public let message: String
    public let undoAction: UndoKind?

    public enum UndoKind: Equatable {
        case deleteAddedFillUp(Int64)
        case restoreDeletedFillUp(FillUp)
    }

    public init(_ message: String, undo: UndoKind? = nil) {
        self.message = message
        self.undoAction = undo
    }
}

public struct ToastBannerView: View {
    @Environment(\.gasColors) private var c
    let toast: ToastMessage
    let onUndo: () -> Void

    public var body: some View {
        HStack(spacing: 16) {
            Text(toast.message)
                .font(GasType.bodyStrongFont)
                .foregroundColor(c.bg)
                .lineLimit(2)
            if toast.undoAction != nil {
                Button("Undo", action: onUndo)
                    .font(GasType.bodyStrongFont)
                    .foregroundColor(c.acc)
                    .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .background(c.ink)
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        .shadow(color: .black.opacity(0.22), radius: 8, y: 3)
        .padding(.horizontal, 20)
    }
}
