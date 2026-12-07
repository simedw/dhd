import AppKit

struct AppEntry: Hashable {
    let name: String
    let url: URL
}

/// Indexes .app bundles in the user and global Applications folders.
final class AppIndex {
    static let roots: [URL] = [
        FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Applications"),
        URL(fileURLWithPath: "/Applications"),
        URL(fileURLWithPath: "/System/Applications"),  // Calendar, Notes, Utilities, ...
    ]

    private let lock = NSLock()
    private var _apps: [AppEntry] = []
    private var refreshing = false

    var apps: [AppEntry] {
        lock.lock(); defer { lock.unlock() }
        return _apps
    }

    /// Rescans in the background. Cheap enough to run every time the panel opens.
    func refresh(completion: (() -> Void)? = nil) {
        lock.lock()
        if refreshing { lock.unlock(); return }
        refreshing = true
        lock.unlock()

        DispatchQueue.global(qos: .userInitiated).async {
            let found = Self.scan()
            self.lock.lock()
            self._apps = found
            self.refreshing = false
            self.lock.unlock()
            if let completion { DispatchQueue.main.async(execute: completion) }
        }
    }

    static func scan() -> [AppEntry] {
        var seen = Set<String>()
        var result: [AppEntry] = []
        for root in roots { walk(root, depth: 0, seen: &seen, into: &result) }
        return result.sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
    }

    /// Note: /Applications/Safari.app is a symlink into the Safari cryptex carrying the `hidden`
    /// file flag, so we can't use `.skipsHiddenFiles`; dotfiles are skipped by name instead.
    private static func walk(_ dir: URL, depth: Int, seen: inout Set<String>, into result: inout [AppEntry]) {
        let fm = FileManager.default
        guard let entries = try? fm.contentsOfDirectory(
            at: dir, includingPropertiesForKeys: [.isDirectoryKey, .isSymbolicLinkKey], options: []
        ) else { return }

        for url in entries where !url.lastPathComponent.hasPrefix(".") {
            if url.pathExtension == "app" {
                guard seen.insert(url.resolvingSymlinksInPath().path).inserted else { continue }
                var name = fm.displayName(atPath: url.path)
                if name.hasSuffix(".app") { name = String(name.dropLast(4)) }
                result.append(AppEntry(name: name, url: url))
                continue
            }
            // Recurse into plain folders (Utilities, vendor folders), not into symlinks, and not too deep.
            let values = try? url.resourceValues(forKeys: [.isDirectoryKey, .isSymbolicLinkKey])
            if depth < 3, values?.isDirectory == true, values?.isSymbolicLink != true {
                walk(url, depth: depth + 1, seen: &seen, into: &result)
            }
        }
    }
}
