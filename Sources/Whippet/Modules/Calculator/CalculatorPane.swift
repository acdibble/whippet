import SwiftUI
import WhippetCore

/// Settings for the calculator: how answers are shown, and how Return pastes them.
struct CalculatorPane: View {
    @Bindable var settings: CalculatorSettings

    /// Shown under the choices, with enough digits on both sides of the point to show every one of them.
    private static let example = 1_234_567.891

    var body: some View {
        Form {
            Section {
                Picker("Separators", selection: $settings.separators) {
                    ForEach(AnswerFormat.Separators.allCases) { separators in
                        Text(title(of: separators)).tag(separators)
                    }
                }
                Toggle("Group Thousands", isOn: $settings.groupsThousands)
                Picker("Decimal Places", selection: $settings.decimalPlaces) {
                    Text("Automatic").tag(Int?.none)
                    ForEach(0...10, id: \.self) { places in
                        Text(places.formatted()).tag(Int?.some(places))
                    }
                }
                LabeledContent("Example", value: settings.format.format(Self.example))
            } header: {
                Text("Answers")
            } footer: {
                Text("Conversions, and answers in another base such as hexadecimal, keep their own format.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Section {
                Picker("Paste Answers", selection: $settings.pasteMode) {
                    Text("Without Formatting").tag(CalculatorSettings.PasteMode.plain)
                    Text("With Formatting").tag(CalculatorSettings.PasteMode.formatted)
                }
            } footer: {
                Text(
                    "Without formatting pastes the number alone, such as \(Calculator.format(Self.example)). With formatting pastes the answer as it's shown, such as \(settings.format.format(Self.example)) or €5.00. Hold Option and press Return to paste the other way."
                )
                .font(.caption)
                .foregroundStyle(.secondary)
            }
        }
        .toggleStyle(.switch)
    }

    private func title(of separators: AnswerFormat.Separators) -> String {
        let example = AnswerFormat(separators: separators).format(1234.5)
        guard separators == .system else { return example }
        return String(localized: "Region (\(example))")
    }
}
