import SwiftUI
#if canImport(GasTrackerKit)
import GasTrackerKit
#endif

/// Manage saved stations/chargers, fuel grades/charge types, and octane/charging speeds.
public struct ChoicesView: View {
    @EnvironmentObject var state: AppState
    @Environment(\.gasColors) private var c

    @State private var addingTarget: (power: Powertrain, kind: OptionKind)? = nil
    @State private var inputText: String = ""

    public init() {}

    public var body: some View {
        let choices = state.prefs.choices
        VStack(spacing: 0) {
            SettingsHeader("Fill-up choices") { state.pop() }

            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    Text("These are the choices under More details when you log a fill-up. Add the stations, grades, and speeds you use, or remove ones you never need. Past fill-ups keep what they were saved with.")
                        .font(GasType.bodyFont)
                        .foregroundColor(c.sub)

                    ForEach(Powertrain.allCases, id: \.self) { power in
                        CapsLabel("\(power.label) vehicles")
                            .padding(.top, 6)

                        ForEach([OptionKind.station, .grade, .rating], id: \.self) { kind in
                            choiceEditorCard(
                                title: titleFor(power: power, kind: kind),
                                items: choices.of(power, kind),
                                isCustom: choices.isCustom(power, kind),
                                showReset: kind != .station && choices.isCustom(power, kind),
                                onAdd: {
                                    addingTarget = (power, kind)
                                    inputText = ""
                                },
                                onRemove: { item in
                                    state.removeChoice(power: power, kind: kind, item: item)
                                },
                                onReset: {
                                    state.resetChoices(power: power, kind: kind)
                                }
                            )
                        }
                    }

                    Spacer().frame(height: 28)
                }
                .padding(.horizontal, ScreenPadding)
            }
        }
        .background(c.bg)
        .alert(
            alertTitle,
            isPresented: Binding(
                get: { addingTarget != nil },
                set: { if !$0 { addingTarget = nil } }
            )
        ) {
            TextField(alertPlaceholder, text: $inputText)
            Button("Cancel", role: .cancel) { addingTarget = nil }
            Button("Add") {
                if let target = addingTarget, !inputText.trimmingCharacters(in: .whitespaces).isEmpty {
                    state.addChoice(power: target.power, kind: target.kind, text: inputText)
                }
                addingTarget = nil
            }
        }
    }

    private func titleFor(power: Powertrain, kind: OptionKind) -> String {
        switch kind {
        case .station: return power == .electric ? "Saved chargers" : "Saved stations"
        case .grade: return power.gradeLabel
        case .rating: return power.ratingLabel
        }
    }

    private var alertTitle: String {
        guard let target = addingTarget else { return "Add choice" }
        switch target.kind {
        case .station: return "Add \(target.power.stationLabel.lowercased())"
        case .grade: return "Add \(target.power.gradeLabel.lowercased())"
        case .rating: return "Add \(target.power.ratingLabel.lowercased())"
        }
    }

    private var alertPlaceholder: String {
        guard let target = addingTarget else { return "" }
        switch (target.power, target.kind) {
        case (.gas, .station): return "e.g. Costco, Shell"
        case (.electric, .station): return "e.g. Home, Supercharger"
        case (.gas, .grade): return "e.g. E85, Super"
        case (.gas, .rating): return "e.g. 95, 98 RON"
        case (.electric, .grade): return "e.g. Supercharger, CCS"
        case (.electric, .rating): return "e.g. 350 kW, 32 A"
        }
    }

    private func choiceEditorCard(
        title: String,
        items: [String],
        isCustom: Bool,
        showReset: Bool,
        onAdd: @escaping () -> Void,
        onRemove: @escaping (String) -> Void,
        onReset: @escaping () -> Void
    ) -> some View {
        GasCard {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Text(title)
                        .font(GasType.itemTitleFont)
                        .foregroundColor(c.ink)
                    Spacer()
                    if showReset {
                        Button("Reset", action: onReset)
                            .font(.system(size: 13, weight: .bold))
                            .foregroundColor(c.accText)
                            .buttonStyle(.plain)
                    }
                }

                GasFlowLayout(spacing: 8) {
                    ForEach(items, id: \.self) { item in
                        HStack(spacing: 4) {
                            Text(item)
                                .font(.system(size: 13, weight: .bold))
                                .foregroundColor(c.ink)
                                .lineLimit(1)
                            Button {
                                onRemove(item)
                            } label: {
                                Image(systemName: "xmark")
                                    .font(.system(size: 11, weight: .bold))
                                    .foregroundColor(c.sub)
                                    .frame(width: 24, height: 24)
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel("Remove \(item)")
                        }
                        .padding(.leading, 14)
                        .padding(.trailing, 4)
                        .frame(height: 36)
                        .background(c.bg)
                        .clipShape(Capsule())
                    }

                    Button(action: onAdd) {
                        HStack(spacing: 6) {
                            Image(systemName: "plus")
                                .font(.system(size: 12, weight: .bold))
                            Text("Add")
                                .font(.system(size: 13, weight: .bold))
                        }
                        .foregroundColor(c.accText)
                        .padding(.horizontal, 14)
                        .frame(height: 36)
                        .background(c.soft)
                        .clipShape(Capsule())
                    }
                    .buttonStyle(.plain)
                }

                if items.isEmpty {
                    Text("Nothing here yet. Tap Add to save quick picks.")
                        .font(GasType.smallFont)
                        .foregroundColor(c.sub)
                }
            }
        }
    }
}
