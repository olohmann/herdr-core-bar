import Foundation
import HerdrCoreKit

/// How AI credits are shown.
nonisolated enum UsageUnit: String, CaseIterable, Identifiable {
    case credits
    case usd

    var id: Self { self }

    var title: String {
        switch self {
        case .credits: "AI credits"
        case .usd: "US dollars"
        }
    }
}

/// Short and spoken texts for AI credit amounts: "42 cr", "1.2K cr", "$0.42".
nonisolated enum UsageFormat {
    static func compact(_ amount: AICredits, unit: UsageUnit, locale: Locale = .current) -> String {
        switch unit {
        case .credits:
            let credits = amount.credits
            let number: String
            if credits < 10 {
                number = credits.formatted(.number.precision(.fractionLength(0...1)).locale(locale))
            } else if credits < 1_000 {
                number = credits.formatted(.number.precision(.fractionLength(0)).locale(locale))
            } else {
                number = credits.formatted(
                    .number.notation(.compactName).precision(.fractionLength(0...1)).locale(locale))
            }
            return "\(number) cr"
        case .usd:
            let usd = amount.usd
            let style = Decimal.FormatStyle.Currency(code: "USD", locale: locale)
            let value = Decimal(usd)
            if usd < 100 { return value.formatted(style.precision(.fractionLength(2))) }
            if usd < 10_000 { return value.formatted(style.precision(.fractionLength(0))) }
            return value.formatted(style.notation(.compactName).precision(.fractionLength(0...1)))
        }
    }

    /// For VoiceOver and tooltips: "42.5 AI credits", "$0.42".
    static func spoken(_ amount: AICredits, unit: UsageUnit, locale: Locale = .current) -> String {
        switch unit {
        case .credits:
            let credits = amount.credits
            let number = credits.formatted(.number.precision(.fractionLength(0...1)).locale(locale))
            return credits == 1 ? "1 AI credit" : "\(number) AI credits"
        case .usd:
            return Decimal(amount.usd).formatted(
                Decimal.FormatStyle.Currency(code: "USD", locale: locale).precision(.fractionLength(2)))
        }
    }
}
