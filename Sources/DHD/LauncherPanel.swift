import AppKit

/// Spotlight-style floating panel: a search field over a list of results.
final class LauncherPanel: NSPanel, NSTextFieldDelegate, NSTableViewDataSource, NSTableViewDelegate {
    private let index: AppIndex
    private let field = NSTextField()
    private let table = NSTableView()
    private let scroll = NSScrollView()
    private var items: [LauncherItem] = []
    private var previousApp: NSRunningApplication?
    private var isHiding = false  // orderOut triggers resignKey, which calls hide() again

    private let width: CGFloat = 640
    private let fieldHeight: CGFloat = 56
    private let rowHeight: CGFloat = 44
    private let maxRows = 8

    init(index: AppIndex) {
        self.index = index
        super.init(contentRect: NSRect(x: 0, y: 0, width: 640, height: 56),
                   styleMask: [.titled, .fullSizeContentView, .nonactivatingPanel],
                   backing: .buffered, defer: false)
        titleVisibility = .hidden
        titlebarAppearsTransparent = true
        isMovableByWindowBackground = false
        level = .floating
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient]
        hidesOnDeactivate = false
        isReleasedWhenClosed = false
        backgroundColor = .clear
        [.closeButton, .miniaturizeButton, .zoomButton].forEach { standardWindowButton($0)?.isHidden = true }
        buildViews()
    }

    override var canBecomeKey: Bool { true }

    // MARK: - Layout

    private func buildViews() {
        let background = NSVisualEffectView()
        background.material = .popover
        background.blendingMode = .behindWindow
        background.state = .active
        contentView = background

        field.isBordered = false
        field.drawsBackground = false
        field.focusRingType = .none
        field.font = .systemFont(ofSize: 24, weight: .light)
        field.placeholderString = "Dial…   (gpt / ? to ask ChatGPT)"
        field.delegate = self
        field.cell?.usesSingleLineMode = true
        field.cell?.isScrollable = true

        let column = NSTableColumn(identifier: .init("main"))
        table.addTableColumn(column)
        table.headerView = nil
        table.rowHeight = rowHeight
        table.intercellSpacing = .zero
        table.backgroundColor = .clear
        table.style = .plain
        table.selectionHighlightStyle = .regular
        table.dataSource = self
        table.delegate = self
        table.target = self
        table.doubleAction = #selector(runSelected)
        table.refusesFirstResponder = true

        scroll.documentView = table
        scroll.drawsBackground = false
        scroll.hasVerticalScroller = true
        scroll.autohidesScrollers = true

        let separator = NSBox()
        separator.boxType = .separator

        for v in [field, separator, scroll] as [NSView] {
            v.translatesAutoresizingMaskIntoConstraints = false
            background.addSubview(v)
        }
        NSLayoutConstraint.activate([
            field.leadingAnchor.constraint(equalTo: background.leadingAnchor, constant: 18),
            field.trailingAnchor.constraint(equalTo: background.trailingAnchor, constant: -18),
            field.centerYAnchor.constraint(equalTo: background.topAnchor, constant: fieldHeight / 2),

            separator.topAnchor.constraint(equalTo: background.topAnchor, constant: fieldHeight),
            separator.leadingAnchor.constraint(equalTo: background.leadingAnchor),
            separator.trailingAnchor.constraint(equalTo: background.trailingAnchor),

            scroll.topAnchor.constraint(equalTo: separator.bottomAnchor),
            scroll.leadingAnchor.constraint(equalTo: background.leadingAnchor),
            scroll.trailingAnchor.constraint(equalTo: background.trailingAnchor),
            scroll.bottomAnchor.constraint(equalTo: background.bottomAnchor),
        ])
    }

    private func resize() {
        let rows = min(items.count, maxRows)
        let height = fieldHeight + (rows > 0 ? CGFloat(rows) * rowHeight + 6 : 0)
        var frame = self.frame
        frame.origin.y += frame.height - height  // grow downward, keep top edge fixed
        frame.size.height = height
        setFrame(frame, display: true)
    }

    private func position() {
        let mouse = NSEvent.mouseLocation
        let screen = NSScreen.screens.first { $0.frame.contains(mouse) } ?? NSScreen.main
        guard let visible = screen?.visibleFrame else { return }
        let top = visible.maxY - visible.height * 0.22
        setFrame(NSRect(x: visible.midX - width / 2, y: top - fieldHeight, width: width, height: fieldHeight),
                 display: false)
    }

    // MARK: - Show / hide

    func toggle() { isVisible ? hide() : show() }

    func show() {
        let front = NSWorkspace.shared.frontmostApplication
        previousApp = front == NSRunningApplication.current ? nil : front
        index.refresh { [weak self] in self?.refreshResults(keepSelection: true) }  // pick up new apps
        position()
        field.stringValue = ""
        refreshResults()
        // A non-activating panel always gets keyboard focus, even when macOS refuses to
        // activate us (cooperative activation, macOS 14+), so typing works over every app.
        makeKeyAndOrderFront(nil)
        makeFirstResponder(field)
        // Dictation tools like Granola type/paste into the *active app*, so also ask to become
        // active. On macOS 14+ this is a request the system may decline; it's best effort.
        let previous = previousApp
        activateApp()
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) {
            if self.isVisible, !NSApp.isActive {
                NSLog("DHD: activation declined over \(previous?.localizedName ?? "?")")
            }
        }
    }

    /// `restoreFocus: false` when we're about to open something that will take focus itself.
    func hide(restoreFocus: Bool = true) {
        guard isVisible, !isHiding else { return }
        isHiding = true
        orderOut(nil)
        isHiding = false
        guard restoreFocus, NSApp.isActive else { return }
        // Give focus back to the app we opened over. NSApp.hide alone lets macOS pick
        // the next app, which isn't always the one you came from.
        if let previousApp, !previousApp.isTerminated {
            previousApp.activate()
        } else {
            NSApp.hide(nil)
        }
    }

    override func resignKey() {
        super.resignKey()
        hide()
    }

    override func cancelOperation(_ sender: Any?) { hide() }

    // MARK: - Search

    private func refreshResults(keepSelection: Bool = false) {
        let previousID = keepSelection && items.indices.contains(table.selectedRow)
            ? items[table.selectedRow].id : nil
        let query = field.stringValue
        let trimmed = query.trimmingCharacters(in: .whitespaces)

        if let (shortcut, rest) = Shortcut.match(query) {
            items = [.shortcut(shortcut, query: rest)]
        } else if trimmed.isEmpty {
            items = []
        } else {
            let usage = Usage.shared
            let ranked = index.apps
                .compactMap { app -> (AppEntry, Double)? in
                    guard let s = Matcher.score(trimmed, app.name) else { return nil }
                    return (app, s + min(Double(usage.count(for: app.url)), 50) * 4)
                }
                .sorted { $0.1 > $1.1 }
                .prefix(20)
                .map { LauncherItem.app($0.0) }
            let calc: [LauncherItem] = MathEvaluator.evaluate(trimmed)
                .map { [.calculation(expression: trimmed, result: $0)] } ?? []
            items = calc + Array(ranked) + [.shortcut(.chatGPT, query: trimmed)]
        }

        table.reloadData()
        let row = previousID.flatMap { id in items.firstIndex { $0.id == id } } ?? 0
        if !items.isEmpty { table.selectRowIndexes([row], byExtendingSelection: false) }
        table.scrollRowToVisible(row)
        resize()
    }

    func controlTextDidChange(_ obj: Notification) { refreshResults() }

    func control(_ control: NSControl, textView: NSTextView, doCommandBy selector: Selector) -> Bool {
        switch selector {
        case #selector(NSResponder.moveDown(_:)): move(1); return true
        case #selector(NSResponder.moveUp(_:)): move(-1); return true
        case #selector(NSResponder.insertNewline(_:)):
            runSelected()
            return true
        case #selector(NSResponder.cancelOperation(_:)):
            if field.stringValue.isEmpty { hide() } else { field.stringValue = ""; refreshResults() }
            return true
        default:
            return false
        }
    }

    private func move(_ delta: Int) {
        guard !items.isEmpty else { return }
        let row = (table.selectedRow + delta + items.count) % items.count
        table.selectRowIndexes([row], byExtendingSelection: false)
        table.scrollRowToVisible(row)
    }

    @objc private func runSelected() {
        let row = table.clickedRow >= 0 ? table.clickedRow : table.selectedRow
        guard items.indices.contains(row), items[row].canRun else { return }
        hide(restoreFocus: items[row].restoresFocusOnRun)
        items[row].run()
    }

    // MARK: - Table

    func numberOfRows(in tableView: NSTableView) -> Int { items.count }

    func tableView(_ tableView: NSTableView, viewFor tableColumn: NSTableColumn?, row: Int) -> NSView? {
        let cell = (tableView.makeView(withIdentifier: ResultCell.id, owner: nil) as? ResultCell) ?? ResultCell()
        cell.configure(with: items[row])
        return cell
    }
}

private final class ResultCell: NSTableCellView {
    static let id = NSUserInterfaceItemIdentifier("ResultCell")
    private let icon = NSImageView()
    private let title = NSTextField(labelWithString: "")
    private let subtitle = NSTextField(labelWithString: "")

    init() {
        super.init(frame: .zero)
        identifier = Self.id
        title.font = .systemFont(ofSize: 15)
        title.lineBreakMode = .byTruncatingTail
        subtitle.font = .systemFont(ofSize: 11)
        subtitle.textColor = .secondaryLabelColor
        subtitle.lineBreakMode = .byTruncatingMiddle
        icon.imageScaling = .scaleProportionallyUpOrDown

        let text = NSStackView(views: [title, subtitle])
        text.orientation = .vertical
        text.alignment = .leading
        text.spacing = 1

        for v in [icon, text] as [NSView] {
            v.translatesAutoresizingMaskIntoConstraints = false
            addSubview(v)
        }
        NSLayoutConstraint.activate([
            icon.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 14),
            icon.centerYAnchor.constraint(equalTo: centerYAnchor),
            icon.widthAnchor.constraint(equalToConstant: 32),
            icon.heightAnchor.constraint(equalToConstant: 32),
            text.leadingAnchor.constraint(equalTo: icon.trailingAnchor, constant: 10),
            text.trailingAnchor.constraint(lessThanOrEqualTo: trailingAnchor, constant: -14),
            text.centerYAnchor.constraint(equalTo: centerYAnchor),
        ])
    }

    required init?(coder: NSCoder) { fatalError() }

    func configure(with item: LauncherItem) {
        icon.image = item.icon
        title.stringValue = item.title
        subtitle.stringValue = item.subtitle
    }
}
