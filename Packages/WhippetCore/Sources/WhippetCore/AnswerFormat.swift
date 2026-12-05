import Foundation

/// How a calculation's answer is shown: the marks between thousands and before decimals, and how many decimals. Only a
/// number in decimal is shown this way: an answer in another base, such as `0xFF`, and a conversion, such as `€5.00` or
/// `3.106855961 mi`, keep their own.
public struct AnswerFormat: Hashable, Sendable {
    public enum Separators: String, CaseIterable, Identifiable, Sendable {
        /// The Mac's region, as set in System Settings, such as `1,234.5` in the US or `1.234,5` in Germany.
        case system
        case commaPeriod
        case periodComma
        case spaceComma
        case apostrophePeriod

        public var id: Self { self }

        /// The marks between thousands and before decimals, or nil to take the region's.
        var marks: (grouping: Character, decimal: Character)? {
            switch self {
            case .system: nil
            case .commaPeriod: (",", ".")
            case .periodComma: (".", ",")
            case .spaceComma: (" ", ",")
            case .apostrophePeriod: ("'", ".")
            }
        }
    }

    public var separators: Separators
    /// Whether thousands are marked, as in `1,234,567`, rather than run together, as in `1234567`.
    public var groupsThousands: Bool
    /// Digits after the decimal point, always shown, as in `4.00`, or nil for as many as the answer needs.
    public var decimalPlaces: Int?

    public init(separators: Separators = .system, groupsThousands: Bool = true, decimalPlaces: Int? = nil) {
        self.separators = separators
        self.groupsThousands = groupsThousands
        self.decimalPlaces = decimalPlaces
    }

    /// `value` in this format, rounded to `decimalPlaces` or to 15 significant digits, as `Calculator.format` is.
    public func format(_ value: Double, locale: Locale = .autoupdatingCurrent) -> String {
        let precision: NumberFormatStyleConfiguration.Precision =
            decimalPlaces.map { .fractionLength($0) } ?? .significantDigits(1...15)
        let grouping: NumberFormatStyleConfiguration.Grouping = groupsThousands ? .automatic : .never
        guard let marks = separators.marks else {
            return value.formatted(.number.locale(locale).grouping(grouping).precision(precision))
        }
        // Formatted in the US, whose marks are `,` and `.`, which are then swapped for these.
        let text = value.formatted(.number.locale(Locale(identifier: "en_US")).grouping(grouping).precision(precision))
        return String(text.map { $0 == "," ? marks.grouping : $0 == "." ? marks.decimal : $0 })
    }
}

extension Calculation {
    /// The answer as shown in `format`, when it's a number in decimal, or as `displayAnswer` otherwise.
    public func displayAnswer(_ format: AnswerFormat) -> String {
        guard conversion == nil, base == .decimal else { return displayAnswer }
        return format.format(value)
    }
}

extension CalculationRecord {
    /// The answer as shown in `format`, when it's a number in decimal, or as `displayAnswer` otherwise.
    public func displayAnswer(_ format: AnswerFormat) -> String {
        let display = displayAnswer
        guard display == answer, NumberBase(literal: answer) == .decimal, let value = Double(answer) else {
            return display
        }
        return format.format(value)
    }
}
