import Foundation
import Testing

@testable import WhippetCore

struct AnswerFormatTests {
    static let cases: [(AnswerFormat, String)] = [
        (AnswerFormat(separators: .commaPeriod), "1,234,567.891"),
        (AnswerFormat(separators: .periodComma), "1.234.567,891"),
        (AnswerFormat(separators: .spaceComma, decimalPlaces: 2), "1 234 567,89"),
        (AnswerFormat(separators: .apostrophePeriod, decimalPlaces: 0), "1'234'568"),
        (AnswerFormat(separators: .commaPeriod, groupsThousands: false), "1234567.891"),
        (AnswerFormat(separators: .periodComma, groupsThousands: false, decimalPlaces: 4), "1234567,8910"),
    ]

    @Test(arguments: cases)
    func formats(_ format: AnswerFormat, _ expected: String) {
        #expect(format.format(1_234_567.891) == expected)
    }

    @Test func theSystemsFollowTheRegion() {
        #expect(AnswerFormat().format(1234.5, locale: Locale(identifier: "de_DE")) == "1.234,5")
        #expect(AnswerFormat().format(1234.5, locale: Locale(identifier: "en_US")) == "1,234.5")
    }

    @Test func decimalAnswersAreFormatted() throws {
        let format = AnswerFormat(separators: .periodComma, decimalPlaces: 2)
        #expect(try #require(Calculator.calculate("1000 * 1.5")).displayAnswer(format) == "1.500,00")
        #expect(try #require(Calculator.calculate("0.1 + 0.2")).displayAnswer(format) == "0,30")
        #expect(
            try #require(Calculator.calculate("0.1 + 0.2")).displayAnswer(AnswerFormat(separators: .commaPeriod))
                == "0.3")
        #expect(try #require(Calculator.calculate("500 - 2000")).displayAnswer(format) == "-1.500,00")
        // What's copied without formatting stays as it was.
        #expect(try #require(Calculator.calculate("1000 * 1.5")).answer == "1500")
    }

    @Test func otherBasesAndConversionsKeepTheirOwn() throws {
        let format = AnswerFormat(separators: .periodComma, decimalPlaces: 2)
        #expect(try #require(Calculator.calculate("0xFF + 1")).displayAnswer(format) == "0x100")
        #expect(try #require(Calculator.calculate("255 in hex")).displayAnswer(format) == "0xFF")
        let conversion = try #require(Calculator.calculate("5 km to mi"))
        #expect(conversion.displayAnswer(format) == conversion.displayAnswer)
    }

    @Test func historyIsShownInTheFormat() {
        let format = AnswerFormat(separators: .periodComma)
        let sum = CalculationRecord(id: 1, expression: "1000*2.5", answer: "2500", mode: "standard", calculatedAt: .now)
        #expect(sum.displayAnswer(format) == "2.500")
        let hex = CalculationRecord(
            id: 2, expression: "0xFF + 1", answer: "0x100", mode: "standard", calculatedAt: .now)
        #expect(hex.displayAnswer(format) == "0x100")
        let conversion = CalculationRecord(
            id: 3, expression: "5 km to mi", answer: "3.106855961", mode: "standard", calculatedAt: .now)
        #expect(conversion.displayAnswer(format) == conversion.displayAnswer)
    }
}
