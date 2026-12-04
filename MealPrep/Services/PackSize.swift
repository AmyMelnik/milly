import Foundation

/// Reads sizes like "1.2 kg", "500 gram", "1kg", "6 x 125 g", "1,5 liter" or "4 stuks", so the app
/// can work out how many packs of a product cover what the plan needs.
struct PackSize: Equatable {
    enum Kind { case mass, volume, pieces }

    var kind: Kind
    /// In grams, millilitres or pieces.
    var value: Double

    /// How many packs to order. Worked out from the two sizes when they can be compared, otherwise
    /// Claude's `estimate`. A result far above the estimate usually means a misread size or an odd
    /// product, and adding a pile of the wrong thing is worse than too few, so the estimate wins then.
    static func packCount(amount: String, packSize: String?, estimate: Int, limit: Int) -> Int {
        let estimate = max(1, estimate)
        guard let worked = packs(toCover: amount, packSize: packSize), worked <= estimate * 3 else { return estimate }
        return min(worked, limit)
    }

    /// Packs of `packSize` that cover `needed`, or nil when the two can't be compared:
    /// "3 pcs" against "500 gram", or an amount like "2 tbsp".
    static func packs(toCover needed: String, packSize: String?) -> Int? {
        guard let packSize,
              let pack = all(in: packSize).first, pack.value > 0,
              let need = all(in: needed).first(where: { $0.kind == pack.kind }), need.value > 0
        else { return nil }
        let ratio = need.value / pack.value
        // Nothing sensible needs this many, and it keeps Int() from overflowing on odd text.
        guard ratio < 10_000 else { return nil }
        // The small margin keeps rounding noise (0.6 kg is 600.0000000001 g) from adding a pack.
        return max(1, Int((ratio - 1e-9).rounded(.up)))
    }

    /// Every size in the text, in order: "3 pcs (about 450 g)" gives both.
    /// Units it doesn't know, like "tbsp", "clove" or "bunch", are skipped.
    static func all(in text: String) -> [PackSize] {
        let tokens = tokenize(text)
        var sizes: [PackSize] = []
        var i = 0
        while i < tokens.count {
            if i + 3 < tokens.count, case let .number(multiple) = tokens[i], tokens[i + 1] == .word("x"),
               case let .number(each) = tokens[i + 2], let unit = lookUp(tokens[i + 3]) {
                // "6 x 125 g"
                sizes.append(PackSize(kind: unit.kind, value: multiple * each * unit.factor))
                i += 4
            } else if i + 1 < tokens.count, case let .number(amount) = tokens[i], let unit = lookUp(tokens[i + 1]) {
                sizes.append(PackSize(kind: unit.kind, value: amount * unit.factor))
                i += 2
            } else if i + 1 < tokens.count, tokens[i] == .word("per"), lookUp(tokens[i + 1])?.kind == .pieces {
                // "per stuk": sold one at a time
                sizes.append(PackSize(kind: .pieces, value: 1))
                i += 2
            } else {
                i += 1
            }
        }
        return sizes
    }

    // MARK: Reading the text

    private enum Token: Equatable {
        case number(Double)
        case word(String)
    }

    private struct Unit {
        var kind: Kind
        var factor: Double
    }

    private static func lookUp(_ token: Token) -> Unit? {
        guard case let .word(word) = token else { return nil }
        return units[word]
    }

    /// English as Claude writes amounts, Dutch (and German) as Picnic writes pack sizes.
    private static let units: [String: Unit] = {
        var table: [String: Unit] = [:]
        for word in ["g", "gr", "gram", "grams", "gramm"] { table[word] = Unit(kind: .mass, factor: 1) }
        for word in ["kg", "kilo", "kilos", "kilogram", "kilograms"] { table[word] = Unit(kind: .mass, factor: 1000) }
        for word in ["ml", "milliliter", "millilitre"] { table[word] = Unit(kind: .volume, factor: 1) }
        table["cl"] = Unit(kind: .volume, factor: 10)
        table["dl"] = Unit(kind: .volume, factor: 100)
        for word in ["l", "ltr", "liter", "litre", "liters", "litres"] { table[word] = Unit(kind: .volume, factor: 1000) }
        for word in ["pcs", "pc", "piece", "pieces", "stuk", "stuks", "st", "stück"] {
            table[word] = Unit(kind: .pieces, factor: 1)
        }
        return table
    }()

    /// Splits "6x125g" or "ca. 1,5 kg" into numbers and words. A comma is a decimal point, as in Dutch.
    private static func tokenize(_ text: String) -> [Token] {
        var tokens: [Token] = []
        var current = ""
        var inNumber = false

        func flush() {
            defer { current = "" }
            guard !current.isEmpty else { return }
            if inNumber {
                while current.hasSuffix(".") { current.removeLast() }
                if let value = Double(current) { tokens.append(.number(value)) }
            } else {
                tokens.append(.word(current))
            }
        }

        for character in text.lowercased() {
            let isDigit = character.isASCII && character.isNumber
            if isDigit || (inNumber && (character == "." || character == ",")) {
                if !inNumber { flush() }
                inNumber = true
                current.append(character == "," ? "." : character)
            } else if character.isLetter {
                if inNumber { flush() }
                inNumber = false
                current.append(character)
            } else {
                flush()
                inNumber = false
                // "6×125 g" uses a multiplication sign rather than the letter x.
                if character == "×" { tokens.append(.word("x")) }
            }
        }
        flush()
        return tokens
    }
}
