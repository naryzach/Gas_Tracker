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
                    .minimumScaleFactor(0.6)
                    .accessibilityAddTraits(.isHeader)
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
                    .font(.gas(17, .semibold))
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
        .accessibilityValue(badge ? "On" : "")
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
            .accessibilityLabel(text)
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
            .font(.gas(12, .semibold))
            .foregroundColor(fg)
            .lineLimit(1)
            .padding(.horizontal, 9)
            .padding(.vertical, 3)
            .background(bg)
            .clipShape(RoundedRectangle(cornerRadius: 11, style: .continuous))
    }
}

public extension View {
    /// For pages that scroll all the way up: nothing shows through behind the clock.
    func statusBarCover() -> some View { modifier(StatusBarCover()) }
}

private struct StatusBarCover: ViewModifier {
    @Environment(\.gasColors) private var c

    func body(content: Content) -> some View {
        content.overlay(alignment: .top) {
            Color.clear
                .frame(maxWidth: .infinity)
                .frame(height: 0)
                .background(c.bg, ignoresSafeAreaEdges: .top)
        }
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
            TabStrip(selected: selectedId) {
                HStack(spacing: 22) {
                    ForEach(vehicles) { v in
                        let selected = v.id == selectedId
                        Button {
                            onSelect(v.id)
                        } label: {
                            VStack(spacing: 0) {
                                HStack(spacing: 7) {
                                    VehicleArtView(type: v.type, color: Color(argb: v.color), electric: false)
                                        .frame(width: 30, height: 17)
                                    Text(v.name)
                                        .font(GasType.bodyStrongFont)
                                        .foregroundColor(selected ? c.ink : c.sub)
                                        .lineLimit(1)
                                    if v.isElectric {
                                        Image(systemName: "bolt.fill")
                                            .font(.gas(11, .bold))
                                            .foregroundColor(Color(hex: 0x12B886))
                                            .accessibilityHidden(true)
                                    }
                                }
                                .padding(.top, 10)
                                .padding(.bottom, 11)
                                Rectangle()
                                    .fill(selected ? c.acc : Color.clear)
                                    .frame(height: 3)
                            }
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityAddTraits(selected ? .isSelected : [])
                        .id(v.id)
                    }

                    Button(action: onAdd) {
                        VStack(spacing: 0) {
                            Image(systemName: "plus")
                                .font(.gas(17, .bold))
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

/// The tabs "All" and one for each vehicle. nil stands for all of them.
public struct VehicleFilterTabs: View {
    @Environment(\.gasColors) private var c
    let vehicles: [Vehicle]
    @Binding var selectedId: Int64?

    public var body: some View {
        VStack(spacing: 0) {
            TabStrip(selected: selectedId ?? 0) {
                HStack(spacing: 22) {
                    tab("All", id: nil)
                    ForEach(vehicles) { tab($0.name, id: $0.id) }
                }
                .padding(.horizontal, ScreenPadding)
            }
            Hairline()
        }
    }

    private func tab(_ label: String, id: Int64?) -> some View {
        let on = id == selectedId
        return Button {
            selectedId = id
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
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(on ? .isSelected : [])
        .id(id ?? 0)
    }
}

/// A row that can be moved sideways, and that shows the selected tab.
private struct TabStrip<Content: View>: View {
    let selected: Int64?
    let content: Content

    init(selected: Int64?, @ViewBuilder content: () -> Content) {
        self.selected = selected
        self.content = content()
    }

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView(.horizontal, showsIndicators: false) { content }
                .onAppear {
                    if let selected { proxy.scrollTo(selected) }
                }
                .onChange(of: selected) { id in
                    guard let id else { return }
                    withAnimation(.easeInOut(duration: 0.2)) { proxy.scrollTo(id) }
                }
        }
    }
}

// MARK: - Inputs & Controls

/// The text fields of a page, in the order in which the keyboard's arrow goes through them.
public enum InputField: Hashable, CaseIterable, Sendable {
    // Add a fill-up
    case volume, price, distance, station, notes
    // Vehicle
    case name, make, model, year, tank, odometer
}

/// Ties a text field to the page's focus, and selects a number that is there already so that typing replaces it.
private struct FocusLink: ViewModifier {
    let focus: FocusState<InputField?>.Binding?
    let field: InputField?
    var selectsAll = false

    func body(content: Content) -> some View {
        if let focus, let field {
            content
                .focused(focus, equals: field)
                .onChange(of: focus.wrappedValue == field) { isFocused in
                    guard isFocused, selectsAll else { return }
                    DispatchQueue.main.async {
                        UIApplication.shared.sendAction(#selector(UIResponder.selectAll(_:)), to: nil, from: nil, for: nil)
                    }
                }
        } else {
            content
        }
    }
}

public extension View {
    /// The number pads have no return key, so the way on is a bar above them.
    func keyboardBar(_ focus: FocusState<InputField?>.Binding, fields: [InputField], save: (() -> Void)? = nil) -> some View {
        toolbar {
            ToolbarItemGroup(placement: .keyboard) {
                let index = focus.wrappedValue.flatMap { fields.firstIndex(of: $0) }
                Button {
                    if let index, index > 0 { focus.wrappedValue = fields[index - 1] }
                } label: {
                    Image(systemName: "chevron.up")
                }
                .disabled((index ?? 0) == 0)
                .accessibilityLabel("Previous field")
                Button {
                    if let index, index + 1 < fields.count { focus.wrappedValue = fields[index + 1] }
                } label: {
                    Image(systemName: "chevron.down")
                }
                .disabled((index ?? fields.count) + 1 >= fields.count)
                .accessibilityLabel("Next field")
                Spacer()
                Button("Done") { focus.wrappedValue = nil }
                    .fontWeight(save == nil ? .semibold : .regular)
                if let save {
                    Button("Save", action: save)
                        .fontWeight(.semibold)
                }
            }
        }
    }
}

public struct ValueRow: View {
    @Environment(\.gasColors) private var c
    let label: String
    @Binding var value: String
    var hint: String? = nil
    var error: String? = nil
    var placeholder: String = "0.0"
    var unit: String? = nil
    let focus: FocusState<InputField?>.Binding
    let field: InputField

    public var body: some View {
        VStack(spacing: 0) {
            HStack(alignment: .center, spacing: 12) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(label)
                        .font(.gas(12, .semibold))
                        .foregroundColor(c.sub)
                        .accessibilityHidden(true)
                    if let line = error ?? hint {
                        Text(line)
                            .font(.gas(11, error != nil ? .bold : .medium))
                            .foregroundColor(error != nil ? c.warn : c.sub)
                    }
                }
                Spacer(minLength: 8)
                HStack(spacing: 4) {
                    TextField(
                        "",
                        text: Binding(
                            get: { value },
                            set: { value = InputRules.typedNumber($0) }
                        ),
                        prompt: Text(placeholder)
                            .font(GasType.numInputFont)
                            .foregroundColor(c.sub.opacity(0.4))
                    )
                    .font(GasType.numInputFont)
                    .foregroundColor(c.ink)
                    .multilineTextAlignment(.trailing)
                    .keyboardType(.decimalPad)
                    .minimumScaleFactor(0.7)
                    .frame(width: 148)
                    .modifier(FocusLink(focus: focus, field: field, selectsAll: true))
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
            .contentShape(Rectangle())
            .onTapGesture { focus.wrappedValue = field }
            Hairline()
        }
        .id(field)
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
    var focus: FocusState<InputField?>.Binding? = nil
    var field: InputField? = nil
    @State private var shown: Bool = false

    public var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            CapsLabel(label)
                .accessibilityHidden(true)
            HStack(alignment: singleLine ? .center : .top, spacing: 8) {
                Group {
                    if secret && !shown {
                        SecureField(
                            "",
                            text: $value,
                            prompt: Text(verbatim: placeholder).foregroundColor(c.sub.opacity(0.7))
                        )
                    } else if singleLine {
                        TextField(
                            "",
                            text: $value,
                            prompt: Text(verbatim: placeholder).foregroundColor(c.sub.opacity(0.7))
                        )
                    } else {
                        TextField(
                            "",
                            text: $value,
                            prompt: Text(verbatim: placeholder).foregroundColor(c.sub.opacity(0.7)),
                            axis: .vertical
                        )
                        .lineLimit(3...6)
                    }
                }
                .font(.gas(16, .medium))
                .foregroundColor(c.ink)
                .keyboardType(keyboardType)
                .textInputAutocapitalization((secret || plain) ? .never : .sentences)
                .autocorrectionDisabled(secret || plain)
                .submitLabel(singleLine ? .done : .return)
                .modifier(FocusLink(focus: focus, field: field))
                .accessibilityLabel(label)

                if secret {
                    Button(shown ? "Hide" : "Show") {
                        shown.toggle()
                    }
                    .font(.gas(13, .bold))
                    .foregroundColor(c.accText)
                    .buttonStyle(.plain)
                    .accessibilityLabel(shown ? "Hide the password" : "Show the password")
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
                        .font(.gas(14, .bold))
                        .foregroundColor(on ? c.bg : c.sub)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                        .frame(maxWidth: .infinity)
                        .frame(height: 36)
                        .background(on ? c.ink : Color.clear)
                        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(on ? .isSelected : [])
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
                    .fill(isOn && c.isDark ? c.accInk : .white)
                    .frame(width: 24, height: 24)
                    .shadow(color: .black.opacity(0.16), radius: 2, y: 1)
                    .padding(3)
            }
        }
        .buttonStyle(.plain)
        .accessibilityRepresentation { Toggle(label, isOn: $isOn) }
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
                    .font(.gas(14, .semibold))
                    .foregroundColor(c.ink)
                if let subtitle = subtitle {
                    Text(subtitle)
                        .font(.gas(11, .medium))
                        .foregroundColor(c.sub)
                }
            }
            Spacer(minLength: 8)
            GasSwitch(isOn: $isOn, label: title)
        }
        .padding(.horizontal, flush ? 0 : ScreenPadding + 4)
        .padding(.vertical, flush ? 4 : 8)
        .contentShape(Rectangle())
        .onTapGesture { withAnimation(.spring(response: 0.24, dampingFraction: 0.78)) { isOn.toggle() } }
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
                    .font(.gas(14, .bold))
                    .foregroundColor(c.accText)
                    .frame(width: 18)
                    .accessibilityHidden(true)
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
        .accessibilityLabel(title)
        .accessibilityValue(expanded ? "Open" : "Closed")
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
            let sz = Self.size(of: sub, maxWidth: maxW)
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

    /// A long name is cut off instead of running out of the screen.
    private static func size(of view: LayoutSubview, maxWidth: CGFloat) -> CGSize {
        let ideal = view.sizeThatFits(.unspecified)
        guard ideal.width > maxWidth else { return ideal }
        return CGSize(width: maxWidth, height: view.sizeThatFits(ProposedViewSize(width: maxWidth, height: nil)).height)
    }

    public func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var x = bounds.minX
        var y = bounds.minY
        var lineH: CGFloat = 0

        for sub in subviews {
            let sz = Self.size(of: sub, maxWidth: bounds.width)
            if x > bounds.minX && x + sz.width > bounds.maxX + 0.5 {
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
                let on = selected.map { option.caseInsensitiveCompare($0) == .orderedSame } ?? false
                Button {
                    onSelect(on ? nil : option)
                } label: {
                    Text(option)
                        .font(.gas(13, .bold))
                        .foregroundColor(on ? c.bg : c.ink)
                        .lineLimit(1)
                        .padding(.horizontal, 16)
                        .frame(height: 36)
                        .background(on ? c.ink : c.card)
                        .clipShape(Capsule())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(on ? .isSelected : [])
            }
            if let onAdd = onAdd {
                Button(action: onAdd) {
                    Image(systemName: "plus")
                        .font(.gas(14, .bold))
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
                        .foregroundColor(c.accOnBlk)
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                    if let unit = rightUnit {
                        Text(unit)
                            .font(.gas(12, .bold))
                            .foregroundColor(c.accOnBlk)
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
                        .font(.gas(12, .semibold))
                        .foregroundColor(c.accInkOnBlk)
                        .lineLimit(1)
                        .padding(.horizontal, 9)
                        .padding(.vertical, 3)
                        .background(c.accOnBlk)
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
                    .font(.gas(17, .bold, .rounded))
                    .foregroundColor(c.bg)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                Spacer()
                if let icon = icon {
                    Image(systemName: icon)
                        .font(.gas(17, .bold))
                        .foregroundColor(c.accOnInk)
                        .accessibilityHidden(true)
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
                                .font(.gas(onAdd ? 24 : 22, .bold))
                                .foregroundColor(centerDim ? c.sub : c.accInk)
                        }
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(onAdd ? "Save fill-up" : "Add a fill-up")

                    Text(onAdd ? "Save" : "Add")
                        .font(.gas(11, .bold))
                        .foregroundColor(c.ink)
                        .accessibilityHidden(true)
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
                    .font(.gas(19, on ? .bold : .medium))
                    .foregroundColor(tint)
                Text(tab.label)
                    .font(GasType.tinyFont)
                    .foregroundColor(tint)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                Circle()
                    .fill(on ? c.acc : Color.clear)
                    .frame(width: 5, height: 5)
            }
            .frame(maxWidth: .infinity)
            .frame(height: 68)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(tab.label)
        .accessibilityAddTraits(on ? .isSelected : [])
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
                .lineLimit(4)
                .fixedSize(horizontal: false, vertical: true)
            if toast.undoAction != nil {
                Button(action: onUndo) {
                    Text("Undo")
                        .font(GasType.bodyStrongFont)
                        .foregroundColor(c.accOnInk)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 8)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .padding(-8)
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

// MARK: - Swipe back

/// iOS switches the swipe from the left edge off when a page hides the navigation bar. This switches it on again.
public struct SwipeBack: UIViewControllerRepresentable {
    let isAllowed: () -> Bool

    public func makeUIViewController(context: Context) -> Controller { Controller() }

    public func updateUIViewController(_ controller: Controller, context: Context) { controller.isAllowed = isAllowed }

    public final class Controller: UIViewController, UIGestureRecognizerDelegate {
        var isAllowed: () -> Bool = { true }

        override public func viewDidAppear(_ animated: Bool) {
            super.viewDidAppear(animated)
            navigationController?.interactivePopGestureRecognizer?.delegate = self
            navigationController?.interactivePopGestureRecognizer?.isEnabled = true
        }

        public func gestureRecognizerShouldBegin(_ gestureRecognizer: UIGestureRecognizer) -> Bool {
            (navigationController?.viewControllers.count ?? 0) > 1 && isAllowed()
        }
    }
}

// MARK: - Days

public extension CalendarDay {
    /// "Fri, Dec 25", with the year when it is another one than now.
    static func headerText(_ day: String) -> String {
        guard let date = date(from: day) else { return day }
        let style = Date.FormatStyle.dateTime.weekday(.abbreviated).month(.abbreviated).day()
        return date.formatted(isThisYear(day) ? style : style.year())
    }

    /// "Dec 25", with the year when it is another one than now.
    static func shortText(_ day: String, withYear: Bool = false) -> String {
        guard let date = date(from: day) else { return day }
        let style = Date.FormatStyle.dateTime.month(.abbreviated).day()
        return date.formatted(withYear ? style.year() : style)
    }

    /// "Friday, December 25, 2026"
    static func longText(_ day: String) -> String {
        guard let date = date(from: day) else { return day }
        return date.formatted(date: .complete, time: .omitted)
    }

    private static func isThisYear(_ day: String) -> Bool {
        day.prefix(4) == text(from: Date()).prefix(4)
    }
}
