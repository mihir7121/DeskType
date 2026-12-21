import AppKit

struct Typing {
    var text = ""
    var autocorrect = true
    private var undoText: String?
    var canUndo: Bool { undoText != nil }

    mutating func press(_ key: String) {
        undoText = nil
        switch key {
        case "⌫":
            if !text.isEmpty { text.removeLast() }
        case "space":
            if autocorrect { correctWord() }
            text.append(" ")
        default:
            let start = text.isEmpty || [". ", "! ", "? "].contains(where: text.hasSuffix)
            text += start ? key : key.lowercased()
        }
    }

    mutating func clear() { text = ""; undoText = nil }

    mutating func undo() {
        if let undoText { text = undoText }
        undoText = nil
    }

    // Limit suggestions to nearby QWERTY substitutions. Keep valid words,
    // punctuation and short fragments out of automatic replacement.
    private mutating func correctWord() {
        let word = String(text.reversed().prefix { $0.isLetter }.reversed())
        guard word.count >= 3, word.count <= 20, word.allSatisfy(\.isASCII) else { return }
        let checker = NSSpellChecker.shared
        let original = word.lowercased()
        let range = checker.checkSpelling(of: original, startingAt: 0, language: "en_US",
                                          wrap: false, inSpellDocumentWithTag: 0, wordCount: nil)
        guard range.location == 0, range.length == original.utf16.count,
              let options = checker.guesses(forWordRange: range, in: original, language: "en_US",
                                            inSpellDocumentWithTag: 0) else { return }
        let layout = Keyboard(left: .zero, right: CGPoint(x: 3, y: 0), pitch: 1)
        let keys = Dictionary(uniqueKeysWithValues: layout.keys.map { ($0.id.lowercased(), $0.center) })
        var best: (String, CGFloat)?
        for option in options.prefix(10) where option.count == original.count {
            var score: CGFloat = 0
            for (a, b) in zip(original, option.lowercased()) where a != b {
                guard let x = keys[String(a)], let y = keys[String(b)] else { score = .infinity; break }
                score += x.distance(y) / layout.pitch
            }
            if score > 0, score < 1.65, score < best?.1 ?? .infinity { best = (option, score) }
        }
        if let replacement = best?.0 {
            undoText = text + " "
            text.removeLast(word.count)
            text += word.first?.isUppercase == true ? replacement.capitalized : replacement.lowercased()
        }
    }
}
