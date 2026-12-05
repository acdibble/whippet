import Foundation
import WhippetCore

/// How the calculator shows answers, and whether Return pastes them as shown or as the number alone. ⌥Return pastes
/// them the other way.
@MainActor
@Observable
final class CalculatorSettings {
    enum PasteMode: String, CaseIterable, Identifiable {
        /// The number alone, such as `1234567.891`, which any app can read.
        case plain
        /// The answer as shown, such as `1,234,567.89` or `€5.00`.
        case formatted

        var id: Self { self }
    }

    private enum Keys {
        static let separators = "calculatorSeparators"
        static let groupsThousands = "calculatorGroupsThousands"
        static let decimalPlaces = "calculatorDecimalPlaces"
        static let pasteMode = "calculatorPasteMode"
    }

    @ObservationIgnored private let defaults: UserDefaults

    var separators: AnswerFormat.Separators {
        didSet { defaults.set(separators.rawValue, forKey: Keys.separators) }
    }

    var groupsThousands: Bool {
        didSet { defaults.set(groupsThousands, forKey: Keys.groupsThousands) }
    }

    /// Nil for as many as each answer needs.
    var decimalPlaces: Int? {
        didSet { defaults.set(decimalPlaces, forKey: Keys.decimalPlaces) }
    }

    var pasteMode: PasteMode {
        didSet { defaults.set(pasteMode.rawValue, forKey: Keys.pasteMode) }
    }

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        separators = AnswerFormat.Separators(rawValue: defaults.string(forKey: Keys.separators) ?? "") ?? .system
        groupsThousands = defaults.object(forKey: Keys.groupsThousands) as? Bool ?? true
        decimalPlaces = defaults.object(forKey: Keys.decimalPlaces) as? Int
        pasteMode = PasteMode(rawValue: defaults.string(forKey: Keys.pasteMode) ?? "") ?? .plain
    }

    var format: AnswerFormat {
        AnswerFormat(separators: separators, groupsThousands: groupsThousands, decimalPlaces: decimalPlaces)
    }

    /// What Return pastes for `calculation`: as it's shown, or the number alone.
    func pasted(_ calculation: Calculation) -> String {
        pasteMode == .formatted ? calculation.displayAnswer(format) : calculation.answer
    }

    func pasted(_ record: CalculationRecord) -> String {
        pasteMode == .formatted ? record.displayAnswer(format) : record.answer
    }
}
