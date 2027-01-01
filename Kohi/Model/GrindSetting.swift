import Foundation

/// A grind setting as a number on a named grinder, with a text fallback.
///
/// The number is what makes two brews comparable and what lets conversion
/// and Insights speak in clicks. `raw` is what you typed when there was no
/// grinder, or a verbal setting ("fine") that has no number. `micronsProxy`
/// is never stored: it is derived from a calibration, then the maker step,
/// and always shown with "≈".
nonisolated struct GrindSetting: Codable, Hashable, Sendable {
    var grinderId: UUID?
    var value: Double?
    var raw: String?
    /// 1…7, matching `GrindGrade`. Survives a grinder with no range.
    var position: Int?

    init(grinderId: UUID? = nil, value: Double? = nil, raw: String? = nil, position: Int? = nil) {
        self.grinderId = grinderId
        self.value = value
        self.raw = raw
        self.position = position
    }

    /// Parse a free-text setting: "22 clicks", "2.4", "fine".
    init(raw text: String) {
        let trimmed = text.trimmingCharacters(in: .whitespaces)
        self.raw = trimmed.isEmpty ? nil : trimmed
        if let parsed = Self.parse(trimmed) {
            self.value = parsed.value
            if self.raw == nil { self.raw = trimmed }
        }
    }

    var isEmpty: Bool {
        value == nil && (raw == nil || raw?.isEmpty == true)
    }

    /// "22 clicks", "2.4", or the raw text. Empty when nothing was set.
    func display(unit: String? = nil) -> String {
        if let value {
            let number = GrindRange.number(value)
            if let unit, !unit.isEmpty { return "\(number) \(unit)" }
            if let raw, raw.contains(where: { $0.isLetter }) { return raw }
            return number
        }
        return raw ?? ""
    }

    /// Particle-size proxy. Calibration for this grinder wins; otherwise
    /// setting × maker microns per step; otherwise nil. Always shown "≈".
    func micronsProxy(
        grinder: Equipment?,
        calibrations: [GrindCalibration],
        method: BrewMethod?
    ) -> Double? {
        guard let value else { return nil }
        if let grinder, let method,
           let match = calibrations.first(where: {
               $0.grinderID == grinder.id && $0.method == method && $0.micronsProxy != nil
           }),
           let microns = match.micronsProxy, match.setting != 0
        {
            return microns * (value / match.setting)
        }
        if let step = grinder?.makerMicronsPerStep, step > 0 {
            return value * step
        }
        return nil
    }

    var micronsLabel: String? {
        nil
    }

    func micronsLabel(
        grinder: Equipment?,
        calibrations: [GrindCalibration],
        method: BrewMethod?
    ) -> String? {
        guard let microns = micronsProxy(
            grinder: grinder,
            calibrations: calibrations,
            method: method
        ) else { return nil }
        return "≈ \(GrindRange.number(microns)) µm"
    }

    /// Number and a recognised unit, if the text has one.
    struct Parsed: Equatable, Sendable {
        var value: Double
        var unit: String?
    }

    /// "zp6 5" is 5 on a ZP6, not 6: the names of grinders are taken out
    /// first, then the number is read. Two numbers left with nothing to tell
    /// them apart are not a setting, and the text stays as it was written.
    static func parse(_ text: String, grinders: [String] = []) -> Parsed? {
        let lowered = text.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !lowered.isEmpty else { return nil }
        // A particle size is not a position of the burrs.
        guard !lowered.contains("µm"), !lowered.contains("micron") else { return nil }

        let unit: String?
        if lowered.contains("click") || lowered.contains("clic") {
            unit = "clicks"
        } else if lowered.contains("position") {
            unit = "position"
        } else if lowered.contains("#") {
            unit = "number"
        } else {
            unit = nil
        }

        let tokens = GrinderNames.stripping(GrinderNames.tokens(lowered), also: grinders)
        var found: [(value: Double, marked: Bool)] = []
        for (index, token) in tokens.enumerated() {
            let digits = token.prefix { $0.isNumber || $0 == "." || $0 == "," }
            guard token.first?.isNumber == true, let number = NumberText.parse(String(digits)) else { continue }
            let rest = token.dropFirst(digits.count)
            let after = index + 1 < tokens.count ? tokens[index + 1] : ""
            let isUnit = { (word: Substring) in word.hasPrefix("clic") || word.hasPrefix("position") || word == "c" }
            // "5x" or "64mm" is a word with a number in it, not a setting.
            guard rest.isEmpty || isUnit(rest) else { continue }
            found.append((number, isUnit(rest) || isUnit(Substring(after))))
        }
        let marked = found.filter(\.marked)
        let value: Double?
        if marked.count == 1 {
            value = marked[0].value
        } else if found.count == 1 {
            value = found[0].value
        } else if found.count == 2, isRange(lowered) {
            value = found[0].value
        } else {
            value = nil
        }
        return value.map { Parsed(value: $0, unit: unit) }
    }

    /// "20-22 clicks": a range starts at its first number, as it always read.
    private static func isRange(_ text: String) -> Bool {
        text.range(of: #"\d\s*[-–]\s*\d"#, options: .regularExpression) != nil
    }
}

/// Grinder names, as they get typed in front of a setting.
nonisolated enum GrinderNames {
    /// Every word of the catalogue's brands and models that carries a digit:
    /// zp6, c40, mk4, 1zpresso. Longest first.
    private static let words: Set<String> = Set(
        ReferenceBase.grinders.flatMap { tokens("\($0.brand) \($0.model)".lowercased()) }.filter(hasDigit)
    )

    /// The brands, whose models can be a bare number: Ditting 807.
    private static let brands: Set<String> = Set(
        ReferenceBase.grinders.flatMap { tokens($0.brand.lowercased()) }
    )

    /// Words split on anything that is not a letter or a digit. A point or a
    /// comma between two digits stays: 4,5 is one number.
    static func tokens(_ text: String) -> [String] {
        let characters = Array(text)
        var out: [String] = []
        var word = ""
        for (index, character) in characters.enumerated() {
            let isDecimal = (character == "." || character == ",")
                && word.last?.isNumber == true
                && index + 1 < characters.count && characters[index + 1].isNumber
            if character.isLetter || character.isNumber || isDecimal {
                word.append(character)
            } else if !word.isEmpty {
                out.append(word)
                word = ""
            }
        }
        if !word.isEmpty { out.append(word) }
        return out
    }

    static func stripping(_ tokens: [String], also names: [String] = []) -> [String] {
        let known = words.union(names.flatMap { self.tokens($0.lowercased()) }.filter(hasDigit))
        var out: [String] = []
        var index = 0
        while index < tokens.count {
            let token = tokens[index]
            // "zp 6 5": the name written in two words.
            if index + 1 < tokens.count, !hasDigit(token), known.contains(token + tokens[index + 1]) {
                index += 2
                continue
            }
            let bareNumber = token.allSatisfy(\.isNumber)
            if known.contains(token), !bareNumber || (out.last.map(brands.contains) ?? false) {
                index += 1
                continue
            }
            out.append(token)
            index += 1
        }
        return out
    }

    private static func hasDigit(_ word: String) -> Bool { word.contains(where: \.isNumber) }
}

extension GrindSetting: ExpressibleByStringLiteral {
    init(stringLiteral value: String) {
        self.init(raw: value)
    }
}

/// The seven verbal grades a recipe prints when it has no number. Fine is the
/// left of a grind rail, coarse the right — the same direction as click counts.
nonisolated enum GrindGrade: Int, CaseIterable, Identifiable, Sendable {
    case extraFine
    case fine
    case mediumFine
    case medium
    case mediumCoarse
    case coarse
    case extraCoarse

    var id: Int { rawValue }

    var label: String {
        switch self {
        case .extraFine: "extra-fine"
        case .fine: "fine"
        case .mediumFine: "medium-fine"
        case .medium: "medium"
        case .mediumCoarse: "medium-coarse"
        case .coarse: "coarse"
        case .extraCoarse: "extra-coarse"
        }
    }

    /// 0 is extra-fine, 1 is extra-coarse.
    var position: Double {
        Double(rawValue) / Double(Self.allCases.count - 1)
    }

    static func parse(_ raw: String?) -> GrindGrade? {
        guard let raw else { return nil }
        let key = raw.lowercased().filter { $0.isLetter }
        switch key {
        case "extrafine", "superfine", "espressofine": return .extraFine
        case "fine": return .fine
        case "mediumfine": return .mediumFine
        case "medium": return .medium
        case "mediumcoarse": return .mediumCoarse
        case "coarse": return .coarse
        case "extracoarse", "supercoarse": return .extraCoarse
        default: return nil
        }
    }

    static func nearest(position: Double) -> GrindGrade {
        let scaled = min(max(position, 0), 1) * Double(allCases.count - 1)
        return Self(rawValue: min(max(Int(scaled.rounded()), 0), allCases.count - 1)) ?? .medium
    }

    /// 1…7 notch index.
    var notch: Int { rawValue + 1 }

    static func notch(_ value: Int) -> GrindGrade {
        Self(rawValue: min(max(value, 1), 7) - 1) ?? .medium
    }
}

nonisolated extension GrindSetting {
    /// Writes a 1…7 notch, interpolating clicks when a span is present, never `raw`.
    mutating func setNotch(_ notch: Int, span: GrindSpan?, grinderId: UUID?) {
        let clamped = min(max(notch, 1), 7)
        position = clamped
        raw = nil
        if let span {
            let t = Double(clamped - 1) / 6
            value = span.value(at: t)
            if self.grinderId == nil { self.grinderId = grinderId }
        } else {
            value = nil
        }
    }

    /// A typed setting, kept to one decimal. The detents and the range bound
    /// what the rail lands on, not what was typed: 4.3 stays 4.3 on a grinder
    /// counted in clicks, and a number outside its range is not pulled back in.
    mutating func setValue(_ value: Double, span: GrindSpan?, grinderId: UUID?) {
        raw = nil
        self.value = max(0, (value * 10).rounded() / 10)
        if let span {
            position = GrindGrade.nearest(position: span.position(of: self.value ?? value)).notch
        }
        if self.grinderId == nil { self.grinderId = grinderId }
    }

    var resolvedNotch: Int {
        if let position { return min(max(position, 1), 7) }
        if let raw, let grade = GrindGrade.parse(raw) { return grade.notch }
        return GrindGrade.medium.notch
    }
}

/// The numbers a grind rail can travel. Nil means the rail is grades only —
/// a verbal recipe is not invented into clicks until you drag.
nonisolated struct GrindSpan: Equatable, Sendable {
    var low: Double
    var high: Double
    var step: Double
    var unit: String
    var band: ClosedRange<Double>?

    var width: Double { high - low }

    static func stepSize(for grinder: Equipment?) -> Double {
        grinder?.adjustment?.isDetented == true ? 1 : 0.1
    }

    static func make(
        grinder: Equipment?,
        method: BrewMethod?,
        current: Double?
    ) -> GrindSpan? {
        let unit = grinder?.unitLabel ?? ""
        let step = stepSize(for: grinder)
        if let grinder, let method,
           let range = GrindConversion.range(for: method, on: grinder),
           range.span > 0
        {
            let pad = range.span * 0.25
            return GrindSpan(
                low: max(0, range.low - pad),
                high: range.high + pad,
                step: step,
                unit: unit,
                band: range.low...range.high
            )
        }
        if let steps = grinder?.stepsPerRotation, steps > 0 {
            let high = reach(for: current, within: max(Double(steps * 3), current ?? 0))
            return GrindSpan(low: 0, high: high, step: step, unit: unit, band: nil)
        }
        guard let adjustment = grinder?.adjustment else { return nil }
        let floor: Double = switch adjustment {
        case .clicks: 240
        case .stepless, .dial: 10
        }
        return GrindSpan(
            low: 0,
            high: reach(for: current, within: max(floor, current ?? 0)),
            step: step,
            unit: unit,
            band: nil
        )
    }

    /// Without a declared range the maker's whole travel is the only bound:
    /// 240 clicks, on which 4 and 5 are the same point. Once a setting is
    /// known the rail runs to the first round number above it.
    static func reach(for current: Double?, within travel: Double) -> Double {
        guard let current, current > 0 else { return travel }
        return [10, 20, 40, 80, 160].first { $0 >= current && $0 < travel } ?? travel
    }

    func snap(_ value: Double) -> Double {
        guard width > 0, step > 0 else { return min(max(value, low), high) }
        let snapped = (value / step).rounded() * step
        return min(max(snapped, low), high)
    }

    func position(of value: Double) -> Double {
        guard width > 0 else { return 0.5 }
        return min(max((value - low) / width, 0), 1)
    }

    func value(at position: Double) -> Double {
        snap(low + min(max(position, 0), 1) * width)
    }
}

    nonisolated extension GrindSetting {
    enum CodingKeys: String, CodingKey {
        case grinderId, value, raw, position
    }

    init(from decoder: any Decoder) throws {
        if let text = try? decoder.singleValueContainer().decode(String.self) {
            self.init(raw: text)
            return
        }
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let grinderId = try c.decodeIfPresent(UUID.self, forKey: .grinderId)
        var value = try c.decodeIfPresent(Double.self, forKey: .value)
        let raw = try c.decodeIfPresent(String.self, forKey: .raw)
        let position = try c.decodeIfPresent(Int.self, forKey: .position)
        // A number beside words was read from them, and "zp6 5" used to read
        // 6: the words are read again. A number typed or set has no words.
        if let raw, value == nil || raw.contains(where: \.isLetter) {
            value = Self.parse(raw)?.value
        }
        self.init(grinderId: grinderId, value: value, raw: raw, position: position)
    }
}

nonisolated enum Agitation: String, Codable, CaseIterable, Identifiable, Sendable {
    case none
    case swirl
    case stir
    case wdt
    case pulse

    var id: String { rawValue }

    var label: String {
        switch self {
        case .none: "None"
        case .swirl: "Swirl"
        case .stir: "Stir"
        case .wdt: "WDT"
        case .pulse: "Pulse"
        }
    }
}

nonisolated enum Completeness: Equatable, Sendable {
    enum Field: String, CaseIterable, Sendable {
        case method, dose, output, time, grind, rating

        var label: String {
            switch self {
            case .method: "method"
            case .dose: "dose"
            case .output: "output"
            case .time: "time"
            case .grind: "grind"
            case .rating: "rating"
            }
        }
    }

    case complete
    case missing([Field])

    var tag: String {
        switch self {
        case .complete:
            return "Comparable"
        case .missing(let fields):
            if fields == [.rating] { return Copy.addRatingToCompareLater }
            return "missing " + fields.map(\.label).joined(separator: " · ")
        }
    }
}

nonisolated struct BrewFilter: Identifiable, Codable, Hashable, Sendable {
    var id: UUID
    var brand: String
    var shape: String

    init(id: UUID = UUID(), brand: String = "", shape: String = "") {
        self.id = id
        self.brand = brand
        self.shape = shape
    }

    var displayName: String {
        let parts = [brand, shape]
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
        return parts.joined(separator: " · ")
    }

    var isEmpty: Bool {
        brand.trimmingCharacters(in: .whitespaces).isEmpty
            && shape.trimmingCharacters(in: .whitespaces).isEmpty
    }
}
