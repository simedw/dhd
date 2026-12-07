import Foundation

/// Small fuzzy matcher tuned for app names.
/// "saf" -> Safari (prefix), "vsc" -> Visual Studio Code (initials), "chr" -> Google Chrome (word prefix),
/// "grm" -> Grammarly (subsequence).
enum Matcher {
    static func score(_ query: String, _ name: String) -> Double? {
        let q = query.lowercased().filter { !$0.isWhitespace }
        let n = name.lowercased()
        guard !q.isEmpty else { return 0 }

        // Compare with spaces removed on both sides, so "Visual Studio Code" typed in full
        // is still an exact match rather than a subsequence.
        let squashed = n.filter { !$0.isWhitespace }
        if squashed == q { return 1000 }
        if n.hasPrefix(q) || squashed.hasPrefix(q) { return 900 - Double(n.count) }

        let words = name.split(whereSeparator: { $0 == " " || $0 == "-" || $0 == "_" || $0 == "." })
            .map { $0.lowercased() }
        if words.contains(where: { $0.hasPrefix(q) }) { return 700 - Double(n.count) }

        let initials = String(words.compactMap(\.first))
        let caps = name.filter(\.isUppercase).lowercased()  // "PyCharm" -> "pc"
        if initials.hasPrefix(q) || (caps.count > 1 && caps.hasPrefix(q)) { return 600 - Double(n.count) }

        if n.contains(q) { return 400 - Double(n.count) }

        // Subsequence: reward consecutive runs, penalise gaps.
        var score = 0.0
        var run = 0
        var idx = n.startIndex
        for ch in q {
            guard let found = n[idx...].firstIndex(of: ch) else { return nil }
            run = (found == idx) ? run + 1 : 0
            score += 1 + Double(run) * 2
            score -= Double(n.distance(from: idx, to: found)) * 0.2
            idx = n.index(after: found)
        }
        return 100 + score - Double(n.count) * 0.1
    }
}
