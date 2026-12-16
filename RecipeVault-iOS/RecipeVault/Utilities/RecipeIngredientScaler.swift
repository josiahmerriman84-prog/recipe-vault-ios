import Foundation

enum MeasurementSystem: String, CaseIterable, Identifiable {
    case us = "US"
    case metric = "Metric"
    var id: String { rawValue }
    var label: String { rawValue }
}

enum RecipeIngredientScaler {
    static let multipliers: [Double] = [0.5, 1.0, 2.0, 3.0]

    static func formatMultiplierLabel(_ multiplier: Double) -> String {
        if abs(multiplier - 0.5) < 0.01 { return "0.5x" }
        if abs(multiplier - 1.0) < 0.01 { return "1x" }
        if abs(multiplier - 2.0) < 0.01 { return "2x" }
        if abs(multiplier - 3.0) < 0.01 { return "3x" }
        return "\(formatDecimal(multiplier))x"
    }

    private enum UnitKind {
        case usVolume, usWeight, usButterStick, metricVolume, metricWeight
    }

    private struct UnitSpec {
        let canonical: String
        let kind: UnitKind
        let factorToBase: Double
    }

    private static let unitMap: [String: UnitSpec] = {
        var map: [String: UnitSpec] = [:]
        func addAll(_ spec: UnitSpec, _ aliases: String...) {
            for alias in aliases { map[alias.lowercased()] = spec }
        }
        addAll(UnitSpec(canonical: "tsp", kind: .usVolume, factorToBase: 4.92892), "tsp", "tsps", "teaspoon", "teaspoons", "t.")
        addAll(UnitSpec(canonical: "tbsp", kind: .usVolume, factorToBase: 14.7868), "tbsp", "tbsps", "tbs", "tablespoon", "tablespoons")
        addAll(UnitSpec(canonical: "fl oz", kind: .usVolume, factorToBase: 29.5735), "fl oz", "fl. oz", "fluid ounce", "fluid ounces")
        addAll(UnitSpec(canonical: "cup", kind: .usVolume, factorToBase: 236.588), "c", "c.", "cup", "cups")
        addAll(UnitSpec(canonical: "pint", kind: .usVolume, factorToBase: 473.176), "pt", "pts", "pint", "pints")
        addAll(UnitSpec(canonical: "quart", kind: .usVolume, factorToBase: 946.353), "qt", "qts", "quart", "quarts")
        addAll(UnitSpec(canonical: "gallon", kind: .usVolume, factorToBase: 3785.41), "gal", "gals", "gallon", "gallons")

        addAll(UnitSpec(canonical: "oz", kind: .usWeight, factorToBase: 28.3495), "oz", "oz.", "ounce", "ounces")
        addAll(UnitSpec(canonical: "lb", kind: .usWeight, factorToBase: 453.592), "lb", "lbs", "lb.", "lbs.", "pound", "pounds")
        addAll(UnitSpec(canonical: "stick", kind: .usButterStick, factorToBase: 113.4), "stick", "sticks")

        addAll(UnitSpec(canonical: "ml", kind: .metricVolume, factorToBase: 1.0), "ml", "milliliter", "milliliters", "millilitre", "millilitres")
        addAll(UnitSpec(canonical: "l", kind: .metricVolume, factorToBase: 1000.0), "l", "liter", "liters", "litre", "litres")

        addAll(UnitSpec(canonical: "g", kind: .metricWeight, factorToBase: 1.0), "g", "gram", "grams")
        addAll(UnitSpec(canonical: "kg", kind: .metricWeight, factorToBase: 1000.0), "kg", "kgs", "kilogram", "kilograms")
        return map
    }()

    private static let unicodeFractions: [Character: Double] = [
        "¼": 0.25, "½": 0.5, "¾": 0.75, "⅐": 1.0 / 7.0, "⅑": 1.0 / 9.0, "⅒": 0.1,
        "⅓": 1.0 / 3.0, "⅔": 2.0 / 3.0, "⅕": 0.2, "⅖": 0.4, "⅗": 0.6, "⅘": 0.8,
        "⅙": 1.0 / 6.0, "⅚": 5.0 / 6.0, "⅛": 0.125, "⅜": 0.375, "⅝": 0.625, "⅞": 0.875
    ]

    private static let fractionCandidates: [(Double, String)] = [
        (0.125, "1/8"), (0.25, "1/4"), (1.0 / 3.0, "1/3"), (0.375, "3/8"),
        (0.5, "1/2"), (0.625, "5/8"), (2.0 / 3.0, "2/3"), (0.75, "3/4"), (0.875, "7/8")
    ]

    private static let leadingQtyRegex = try! NSRegularExpression(
        pattern: #"^\s*((?:\d+\s*[- ]\s*\d+/\d+|\d+[¼½¾⅓⅔⅛⅜⅝⅞]|\d+/\d+|\d+(?:\.\d+)?|[¼½¾⅓⅔⅛⅜⅝⅞]))(?:\s*(?:-|–|to)\s*((?:\d+\s*[- ]\s*\d+/\d+|\d+[¼½¾⅓⅔⅛⅜⅝⅞]|\d+/\d+|\d+(?:\.\d+)?|[¼½¾⅓⅔⅛⅜⅝⅞])))?(?=\s|$|[a-zA-Z])(.*)$"#
    )

    static func formatServings(_ rawServings: String, multiplier: Double) -> String {
        let trimmed = rawServings.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty || abs(multiplier - 1.0) < 0.001 { return trimmed }
        guard let parsed = matchLeadingQuantity(trimmed), let startVal = parseQuantityToken(parsed.start) else {
            return "\(trimmed) (\(formatMultiplierLabel(multiplier)))"
        }
        let scaledStart = formatUsQuantity(startVal * multiplier)
        let qtyStr: String
        if let endToken = parsed.end, let endVal = parseQuantityToken(endToken) {
            qtyStr = "\(scaledStart)-\(formatUsQuantity(endVal * multiplier))"
        } else {
            qtyStr = scaledStart
        }
        return "\(qtyStr)\(parsed.rest)".trimmingCharacters(in: .whitespacesAndNewlines)
    }

    static func transformIngredientLine(
        _ rawLine: String,
        multiplier: Double,
        targetSystem: MeasurementSystem
    ) -> String {
        let trimmed = rawLine.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return trimmed }
        guard let parsed = matchLeadingQuantity(trimmed),
              let startVal = parseQuantityToken(parsed.start) else {
            return trimmed
        }

        let endVal = parsed.end.flatMap(parseQuantityToken)
        let scaledStart = startVal * multiplier
        let scaledEnd = endVal.map { $0 * multiplier }

        let restTrimmed = parsed.rest.trimmingCharacters(in: .whitespacesAndNewlines)
        let unitExtraction = extractLeadingUnit(restTrimmed)

        if let spec = unitExtraction.spec {
            let converted = convertQuantityAndUnit(
                startVal: scaledStart,
                endVal: scaledEnd,
                spec: spec,
                targetSystem: targetSystem
            )
            let remainder = unitExtraction.remainder.trimmingCharacters(in: .whitespacesAndNewlines)
            if remainder.isEmpty {
                return "\(converted.quantity) \(converted.unit)".trimmingCharacters(in: .whitespacesAndNewlines)
            }
            return "\(converted.quantity) \(converted.unit) \(remainder)".trimmingCharacters(in: .whitespacesAndNewlines)
        } else {
            let qtyFormatted: String
            if let scaledEnd {
                qtyFormatted = "\(formatUsQuantity(scaledStart))-\(formatUsQuantity(scaledEnd))"
            } else {
                qtyFormatted = formatUsQuantity(scaledStart)
            }
            if restTrimmed.isEmpty { return qtyFormatted }
            return "\(qtyFormatted) \(restTrimmed)"
        }
    }

    private static func matchLeadingQuantity(_ input: String) -> (start: String, end: String?, rest: String)? {
        let ns = input as NSString
        let range = NSRange(location: 0, length: ns.length)
        guard let match = leadingQtyRegex.firstMatch(in: input, range: range) else { return nil }
        let startRange = match.range(at: 1)
        guard startRange.location != NSNotFound else { return nil }
        let start = ns.substring(with: startRange)
        let endRange = match.range(at: 2)
        let end = endRange.location != NSNotFound ? ns.substring(with: endRange) : nil
        let restRange = match.range(at: 3)
        let rest = restRange.location != NSNotFound ? ns.substring(with: restRange) : ""
        return (start, end, rest)
    }

    private static func extractLeadingUnit(_ text: String) -> (spec: UnitSpec?, remainder: String) {
        let lower = text.lowercased()
        let sortedAliases = unitMap.keys.sorted { $0.count > $1.count }
        for alias in sortedAliases {
            if lower.hasPrefix(alias) {
                let afterIdx = text.index(text.startIndex, offsetBy: alias.count)
                if afterIdx == text.endIndex || !text[afterIdx].isLetter {
                    let remainder = String(text[afterIdx...]).trimmingCharacters(in: CharacterSet(charactersIn: " ."))
                    return (unitMap[alias], remainder)
                }
            }
        }
        return (nil, text)
    }

    private static func convertQuantityAndUnit(
        startVal: Double,
        endVal: Double?,
        spec: UnitSpec,
        targetSystem: MeasurementSystem
    ) -> (quantity: String, unit: String) {
        switch targetSystem {
        case .metric:
            switch spec.kind {
            case .usVolume, .metricVolume:
                let mlStart = startVal * spec.factorToBase
                let mlEnd = endVal.map { $0 * spec.factorToBase }
                if mlStart >= 1000.0 {
                    let lStart = mlStart / 1000.0
                    let qty = mlEnd.map { "\(formatDecimal(lStart))-\(formatDecimal($0 / 1000.0))" } ?? formatDecimal(lStart)
                    return (qty, "L")
                } else {
                    let rounded = roundMetric(mlStart)
                    let qty = mlEnd.map { "\(rounded)-\(roundMetric($0))" } ?? "\(rounded)"
                    return (qty, "ml")
                }
            case .usWeight, .usButterStick, .metricWeight:
                let gStart = startVal * spec.factorToBase
                let gEnd = endVal.map { $0 * spec.factorToBase }
                if gStart >= 1000.0 {
                    let kgStart = gStart / 1000.0
                    let qty = gEnd.map { "\(formatDecimal(kgStart))-\(formatDecimal($0 / 1000.0))" } ?? formatDecimal(kgStart)
                    return (qty, "kg")
                } else {
                    let rounded = roundMetric(gStart)
                    let qty = gEnd.map { "\(rounded)-\(roundMetric($0))" } ?? "\(rounded)"
                    return (qty, "g")
                }
            }
        case .us:
            switch spec.kind {
            case .metricVolume:
                let mlStart = startVal * spec.factorToBase
                let mlEnd = endVal.map { $0 * spec.factorToBase }
                let unit: String
                let factor: Double
                if mlStart >= 236.588 * 0.25 {
                    unit = mlStart >= 236.588 * 1.1 ? "cups" : "cup"
                    factor = 236.588
                } else if mlStart >= 14.7868 {
                    unit = "tbsp"
                    factor = 14.7868
                } else {
                    unit = "tsp"
                    factor = 4.92892
                }
                let qStart = formatUsQuantity(mlStart / factor)
                let qty = mlEnd.map { "\(qStart)-\(formatUsQuantity($0 / factor))" } ?? qStart
                return (qty, unit)
            case .metricWeight:
                let gStart = startVal * spec.factorToBase
                let gEnd = endVal.map { $0 * spec.factorToBase }
                if gStart >= 453.592 {
                    let qStart = formatUsQuantity(gStart / 453.592)
                    let qty = gEnd.map { "\(qStart)-\(formatUsQuantity($0 / 453.592))" } ?? qStart
                    return (qty, "lb")
                } else {
                    let qStart = formatUsQuantity(gStart / 28.3495)
                    let qty = gEnd.map { "\(qStart)-\(formatUsQuantity($0 / 28.3495))" } ?? qStart
                    return (qty, "oz")
                }
            default:
                let qStart = formatUsQuantity(startVal)
                let qty = endVal.map { "\(qStart)-\(formatUsQuantity($0))" } ?? qStart
                let pluralUnit = pluralizeUsUnit(spec.canonical, maxValue: endVal ?? startVal)
                return (qty, pluralUnit)
            }
        }
    }

    private static func pluralizeUsUnit(_ canonical: String, maxValue: Double) -> String {
        guard maxValue > 1.001 else { return canonical }
        switch canonical {
        case "cup": return "cups"
        case "pint": return "pints"
        case "quart": return "quarts"
        case "gallon": return "gallons"
        case "stick": return "sticks"
        default: return canonical
        }
    }

    private static func roundMetric(_ value: Double) -> Int {
        if value >= 100 { return Int((value / 5.0).rounded() * 5.0) }
        return max(1, Int(value.rounded()))
    }

    static func parseQuantityToken(_ raw: String) -> Double? {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        if trimmed.count == 1, let ch = trimmed.first, let frac = unicodeFractions[ch] {
            return frac
        }
        if let last = trimmed.last, let frac = unicodeFractions[last] {
            let prefix = String(trimmed.dropLast()).trimmingCharacters(in: .whitespacesAndNewlines)
            if let whole = Double(prefix) { return whole + frac }
        }
        let parts = trimmed.replacingOccurrences(of: "-", with: " ")
            .split(separator: " ")
            .map(String.init)
        if parts.count == 2, let whole = Double(parts[0]), let frac = parseSimpleFraction(parts[1]) {
            return whole + frac
        }
        if let frac = parseSimpleFraction(trimmed) { return frac }
        return Double(trimmed)
    }

    private static func parseSimpleFraction(_ token: String) -> Double? {
        let comps = token.split(separator: "/")
        guard comps.count == 2,
              let num = Double(comps[0].trimmingCharacters(in: .whitespaces)),
              let den = Double(comps[1].trimmingCharacters(in: .whitespaces)),
              den != 0 else { return nil }
        return num / den
    }

    static func formatUsQuantity(_ value: Double) -> String {
        if value <= 0.001 { return "0" }
        let whole = Int(floor(value))
        let rem = value - Double(whole)
        if rem < 0.06 { return "\(max(1, whole))" }
        if rem > 0.94 { return "\(whole + 1)" }
        if let best = fractionCandidates.min(by: { abs($0.0 - rem) < abs($1.0 - rem) }),
           abs(best.0 - rem) < 0.08 {
            return whole > 0 ? "\(whole) \(best.1)" : best.1
        }
        return formatDecimal(value)
    }

    static func formatDecimal(_ value: Double) -> String {
        let rounded = (value * 100).rounded() / 100
        if abs(rounded - rounded.rounded()) < 0.01 {
            return "\(Int(rounded.rounded()))"
        }
        return String(format: "%.1f", rounded).replacingOccurrences(of: ".0", with: "")
    }
}
