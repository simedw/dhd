import AppKit

/// A keyword shortcut that opens a URL with the rest of the query, e.g. "gpt how tall is everest".
struct Shortcut {
    let keywords: [String]
    let title: String
    let urlTemplate: String  // `%s` is replaced with the encoded query
    let symbol: String

    func url(for query: String) -> URL? {
        var allowed = CharacterSet.urlQueryAllowed
        allowed.remove(charactersIn: "&+=?#")
        guard let encoded = query.addingPercentEncoding(withAllowedCharacters: allowed) else { return nil }
        return URL(string: urlTemplate.replacingOccurrences(of: "%s", with: encoded))
    }

    static let all: [Shortcut] = [
        Shortcut(keywords: ["gpt", "?"], title: "Ask ChatGPT",
                 urlTemplate: "https://chatgpt.com/?q=%s", symbol: "bubble.left.and.text.bubble.right"),
        Shortcut(keywords: ["tgpt", "??"], title: "Ask ChatGPT (temporary chat)",
                 urlTemplate: "https://chatgpt.com/?q=%s&temporary-chat=true", symbol: "eye.slash"),
    ]

    static var chatGPT: Shortcut { all[0] }

    /// Splits "gpt some question" into (shortcut, "some question").
    /// Symbol keywords ("?", "??") need no space: "??question". Longest keyword wins, so "??" beats "?".
    static func match(_ input: String) -> (Shortcut, String)? {
        let trimmed = input.trimmingCharacters(in: .whitespaces)
        let lower = trimmed.lowercased()
        let candidates = all.flatMap { s in s.keywords.map { (s, $0) } }
            .sorted { $0.1.count > $1.1.count }
        for (shortcut, keyword) in candidates {
            let isSymbol = keyword.allSatisfy { !$0.isLetter && !$0.isNumber }
            if lower.hasPrefix(isSymbol ? keyword : keyword + " ") {
                return (shortcut, String(trimmed.dropFirst(keyword.count)).trimmingCharacters(in: .whitespaces))
            }
        }
        return nil
    }
}

enum LauncherItem {
    case app(AppEntry)
    case shortcut(Shortcut, query: String)
    case calculation(expression: String, result: MathResult)

    /// Stable identity, used to keep the selection when results refresh.
    var id: String {
        switch self {
        case .app(let app): return app.url.path
        case .shortcut(let s, let q): return s.keywords[0] + ":" + q
        case .calculation(_, let r): return "calc:" + r.copy
        }
    }

    /// A shortcut with no question yet has nothing to do.
    var canRun: Bool {
        if case .shortcut(_, let q) = self { return !q.isEmpty }
        return true
    }

    /// Restore focus to the previous app after running (e.g. copying to clipboard),
    /// rather than letting a newly opened app take focus.
    var restoresFocusOnRun: Bool {
        if case .calculation = self { return true }
        return false
    }

    var title: String {
        switch self {
        case .app(let app): return app.name
        case .shortcut(let s, let q): return q.isEmpty ? s.title : "\(s.title): \(q)"
        case .calculation(_, let r): return "= \(r.display)"
        }
    }

    var subtitle: String {
        switch self {
        case .app(let app):
            return app.url.deletingLastPathComponent().path
                .replacingOccurrences(of: FileManager.default.homeDirectoryForCurrentUser.path, with: "~")
        case .shortcut(let s, _): return s.keywords.joined(separator: " / ")
        case .calculation(let expr, _): return "\(expr)  —  Return to copy"
        }
    }

    var icon: NSImage {
        switch self {
        case .app(let app): return IconCache.shared.icon(for: app.url)
        case .shortcut(let s, _):
            return NSImage(systemSymbolName: s.symbol, accessibilityDescription: nil) ?? NSImage()
        case .calculation:
            return NSImage(systemSymbolName: "equal.circle", accessibilityDescription: nil) ?? NSImage()
        }
    }

    func run() {
        switch self {
        case .app(let app):
            NSWorkspace.shared.openApplication(at: app.url, configuration: .init()) { _, error in
                DispatchQueue.main.async {
                    if let error {
                        NSLog("DHD: couldn't open \(app.url.path): \(error)")
                        NSSound.beep()
                    } else {
                        Usage.shared.record(app.url)  // only successful launches count
                    }
                }
            }
        case .shortcut(let s, let q):
            guard !q.isEmpty, let url = s.url(for: q) else { return }
            NSWorkspace.shared.open(url)
        case .calculation(_, let r):
            NSPasteboard.general.clearContents()
            NSPasteboard.general.setString(r.copy, forType: .string)
        }
    }
}

final class IconCache {
    static let shared = IconCache()
    private var cache: [URL: NSImage] = [:]

    func icon(for url: URL) -> NSImage {
        if let cached = cache[url] { return cached }
        let image = NSWorkspace.shared.icon(forFile: url.path)
        cache[url] = image
        return image
    }
}

/// Launch counts so frequently used apps float up.
final class Usage {
    static let shared = Usage()
    private let key = "launchCounts"
    private var counts: [String: Int]

    init() {
        counts = UserDefaults.standard.dictionary(forKey: key) as? [String: Int] ?? [:]
    }

    func count(for url: URL) -> Int { counts[url.path] ?? 0 }

    func record(_ url: URL) {
        counts[url.path, default: 0] += 1
        UserDefaults.standard.set(counts, forKey: key)
    }
}
