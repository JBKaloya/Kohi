import Foundation

/// Cleans what a page or a photo leaves in a field: HTML entities, a label
/// read along with its value.
nonisolated enum CatalogueText {
    private static let named: [String: String] = [
        "amp": "&", "lt": "<", "gt": ">", "quot": "\"", "apos": "'", "nbsp": " ",
        "eacute": "é", "egrave": "è", "ecirc": "ê", "agrave": "à", "acirc": "â",
        "ccedil": "ç", "ocirc": "ô", "ouml": "ö", "uuml": "ü", "auml": "ä",
        "iacute": "í", "oacute": "ó", "aacute": "á", "uacute": "ú", "ntilde": "ñ",
        "rsquo": "’", "lsquo": "‘", "ldquo": "“", "rdquo": "”",
        "ndash": "–", "mdash": "—", "hellip": "…", "deg": "°",
    ]

    /// "Finca &amp;amp; Co" was escaped twice: decoded until nothing moves.
    static func decoded(_ text: String) -> String {
        var current = text
        for _ in 0..<3 {
            guard current.contains("&"), current.contains(";") else { break }
            let next = decodedOnce(current)
            if next == current { break }
            current = next
        }
        return current
    }

    private static func decodedOnce(_ text: String) -> String {
        text.replacing(/&(#[xX][0-9a-fA-F]{1,6}|#[0-9]{1,7}|[A-Za-z]{2,8});/) { match in
            let token = String(match.1)
            if token.hasPrefix("#") {
                let digits = token.dropFirst()
                let code = digits.first == "x" || digits.first == "X"
                    ? UInt32(digits.dropFirst(), radix: 16)
                    : UInt32(digits)
                guard let scalar = code.flatMap(Unicode.Scalar.init) else { return String(match.0) }
                return String(Character(scalar))
            }
            return named[token] ?? named[token.lowercased()] ?? String(match.0)
        }
    }

    /// "Process/ *EL5iz: Traditional Washed" is a bilingual heading, its
    /// Japanese half misread, then the value. A value alone is left as it is.
    static func process(_ text: String) -> String {
        let text = decoded(text)
        guard let match = text.firstMatch(of: /^\s*(?i:process(?:ing)?|procédé|traitement)\b[^:：]{0,24}[:：]\s*(.+)$/)
        else { return text }
        return String(match.1)
    }

    /// The model without the brand it repeats: "UFO", "UFO V03" is UFO V03.
    static func model(_ model: String, brand: String) -> String {
        let brand = brand.trimmingCharacters(in: .whitespaces)
        let model = model.trimmingCharacters(in: .whitespaces)
        guard !brand.isEmpty, model.count > brand.count,
              model.lowercased().hasPrefix(brand.lowercased() + " ")
        else { return model }
        return model.dropFirst(brand.count).trimmingCharacters(in: .whitespaces)
    }
}
