import AppKit
import Carbon.HIToolbox
import Combine
import ServiceManagement
import SwiftUI

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private let store = TodayStore()
    private let watcher = DatabaseWatcher()
    private let hotKey = HotKey()
    private let statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
    private var panel: TodayPanel?
    private var outsideClicks: Any?
    private var observers: Set<AnyCancellable> = []

    func applicationDidFinishLaunching(_ notification: Notification) {
        let icon = NSImage(systemSymbolName: "star.fill", accessibilityDescription: "Things Today")
        icon?.isTemplate = true
        statusItem.button?.image = icon
        statusItem.button?.imagePosition = .imageLeading
        statusItem.button?.font = .monospacedDigitSystemFont(ofSize: 0, weight: .regular)
        statusItem.button?.target = self
        statusItem.button?.action = #selector(clicked)
        statusItem.button?.sendAction(on: [.leftMouseUp, .rightMouseUp])

        store.$list
            .sink { [weak self] list in
                let count = list.items.count
                self?.statusItem.button?.title = count == 0 ? "" : " \(count)"
            }
            .store(in: &observers)

        Timer.publish(every: 30, tolerance: 5, on: .main, in: .common)
            .autoconnect()
            .sink { [weak self] _ in self?.refresh() }
            .store(in: &observers)

        hotKey.onPress = { [weak self] in self?.togglePanel(selectsFirst: true) }
        hotKey.use(Shortcut.current)

        watcher.onChange = { [weak self] in self?.refresh() }
        refresh()
    }

    /// Changes in Things trigger this right away. The timer covers a new day, and Things
    /// replacing its database files.
    private func refresh() {
        Task {
            await store.refresh()
            if store.error == nil, let database = try? ThingsDatabase.locate() { watcher.watch(database) }
        }
    }

    func applicationWillTerminate(_ notification: Notification) {
        store.flush()
    }

    @objc private func clicked() {
        let event = NSApp.currentEvent
        if event?.type == .rightMouseUp || event?.modifierFlags.contains(.control) == true {
            closePanel()
            showMenu()
        } else {
            togglePanel()
        }
    }

    /// Opened from the keyboard, the list starts with its first row selected.
    private func togglePanel(selectsFirst: Bool = false) {
        guard panel == nil else { return closePanel() }
        store.startOver()
        if selectsFirst { store.moveSelection(by: 1) }
        openPanel()
    }

    // MARK: Popover

    private func openPanel() {
        guard let button = statusItem.button, let window = button.window else { return }
        refresh()

        let anchor = window.convertToScreen(button.convert(button.bounds, to: nil))
        let screen = (window.screen ?? NSScreen.main)?.visibleFrame ?? anchor
        let view = TodayView(
            store: store,
            maxListHeight: min(560, screen.height - 120),
            open: { [weak self] id in
                ThingsApp.show(id)
                self?.closePanel()
            }
        )
        let panel = TodayPanel(rootView: view, below: anchor, in: screen)
        panel.onCancel = { [weak self] in self?.closePanel() }
        panel.fadeIn()
        self.panel = panel
        // The button clears its highlight when the click ends, so set it afterwards.
        DispatchQueue.main.async { [weak self] in button.highlight(self?.panel != nil) }

        outsideClicks = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] _ in
            // A click on the menu bar icon is handled by `clicked`.
            if !anchor.contains(NSEvent.mouseLocation) { self?.closePanel() }
        }
    }

    private func closePanel() {
        outsideClicks.map(NSEvent.removeMonitor)
        outsideClicks = nil
        panel?.fadeOut()
        panel = nil
        statusItem.button?.highlight(false)
    }

    // MARK: Menu

    private func showMenu() {
        let menu = NSMenu()
        menu.addItem(withTitle: "Open Things", action: #selector(openThings), keyEquivalent: "").target = self
        menu.addItem(.separator())
        menu.addItem(withTitle: "Keyboard Shortcut", action: nil, keyEquivalent: "").submenu = shortcutMenu()
        let login = menu.addItem(withTitle: "Launch at Login", action: #selector(toggleLaunchAtLogin), keyEquivalent: "")
        login.target = self
        login.state = SMAppService.mainApp.status == .enabled ? .on : .off
        menu.addItem(.separator())
        // The page shows the newest version, so show the installed one to compare it with.
        if let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String {
            menu.addItem(withTitle: "Version \(version)", action: nil, keyEquivalent: "")
        }
        menu.addItem(withTitle: "Check for Updates…", action: #selector(checkForUpdates), keyEquivalent: "").target = self
        menu.addItem(.separator())
        menu.addItem(withTitle: "Quit Thinglet", action: #selector(NSApplication.terminate), keyEquivalent: "")

        // Attaching the menu only for this click keeps the left click free for the popover.
        statusItem.menu = menu
        statusItem.button?.performClick(nil)
        statusItem.menu = nil
    }

    private func shortcutMenu() -> NSMenu {
        let menu = NSMenu()
        for shortcut in Shortcut.allCases + [nil] {
            let item = menu.addItem(withTitle: shortcut?.title ?? "Off", action: #selector(chooseShortcut), keyEquivalent: "")
            item.target = self
            item.representedObject = shortcut?.rawValue
            item.state = shortcut == Shortcut.current ? .on : .off
        }
        return menu
    }

    @objc private func chooseShortcut(_ item: NSMenuItem) {
        let shortcut = (item.representedObject as? String).flatMap(Shortcut.init)
        guard hotKey.use(shortcut) else {
            hotKey.use(Shortcut.current)
            let alert = NSAlert()
            alert.messageText = "\(item.title) isn’t available"
            alert.informativeText = "Another app may be using it. Choose a different shortcut."
            NSApp.activate()
            alert.runModal()
            return
        }
        Shortcut.current = shortcut
    }

    @objc private func openThings() {
        ThingsApp.show("today")
    }

    /// Opens the download page in the browser. Thinglet itself never goes online.
    @objc private func checkForUpdates() {
        NSWorkspace.shared.open(URL(string: "https://github.com/MJLiiii/Thinglet/releases/latest")!)
    }

    @objc private func toggleLaunchAtLogin() {
        do {
            if SMAppService.mainApp.status == .enabled {
                try SMAppService.mainApp.unregister()
            } else {
                try SMAppService.mainApp.register()
            }
        } catch {
            NSApp.activate()
            NSAlert(error: error).runModal()
        }
    }
}

/// A rounded panel that hangs from the menu bar icon and follows the height of its content.
final class TodayPanel: NSPanel {
    var onCancel: () -> Void = {}
    private let rootView: TodayView
    private var glide: Timer?
    /// The first layout sets the height at once. Later changes glide.
    private var animatesHeight = false

    init(rootView: TodayView, below anchor: NSRect, in screen: NSRect) {
        self.rootView = rootView
        super.init(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        isReleasedWhenClosed = false
        isOpaque = false
        backgroundColor = .clear
        hasShadow = true
        level = .popUpMenu
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]

        let x = min(max(anchor.midX - TodayView.width / 2, screen.minX + 8), screen.maxX - TodayView.width - 8)
        let top = anchor.minY - 5
        let shape = RoundedRectangle(cornerRadius: 12, style: .continuous)
        let content = rootView
            .fixedSize(horizontal: false, vertical: true)
            .background(GeometryReader { proxy in
                Color.clear.preference(key: PanelHeight.self, value: proxy.size.height)
            })
            .onPreferenceChange(PanelHeight.self) { [weak self] height in
                MainActor.assumeIsolated {
                    self?.resize(to: NSRect(x: x, y: top - height, width: TodayView.width, height: height))
                }
            }
            // Fill the panel while it is still growing or shrinking to the new height.
            .frame(maxHeight: .infinity, alignment: .top)
            .background(Color.paper)
            .clipShape(shape)
            .overlay(shape.strokeBorder(Color.primary.opacity(0.12), lineWidth: 0.5))
        let host = NSHostingView(rootView: content)
        // SwiftUI would otherwise snap the panel to each new height.
        host.sizingOptions = []
        contentView = host
        setFrame(NSRect(x: x, y: top - 100, width: TodayView.width, height: 100), display: false)
        host.layoutSubtreeIfNeeded()
    }

    /// Moves the bottom edge along with the rows, which use the same timing in SwiftUI.
    private func resize(to target: NSRect) {
        glide?.invalidate()
        guard animatesHeight else { return setFrame(target, display: true) }
        let start = frame
        let began = CACurrentMediaTime()
        let timer = Timer(timeInterval: 1 / 120, repeats: true) { [weak self] timer in
            MainActor.assumeIsolated {
                let time = min(1, (CACurrentMediaTime() - began) / 0.3)
                let eased = time * time * (3 - 2 * time)
                let height = start.height + (target.height - start.height) * eased
                self?.setFrame(NSRect(x: target.minX, y: target.maxY - height, width: target.width, height: height), display: true)
                if time == 1 {
                    timer.invalidate()
                    self?.invalidateShadow()
                }
            }
        }
        RunLoop.main.add(timer, forMode: .common)
        glide = timer
    }

    func fadeIn() {
        alphaValue = 0
        contentView?.layoutSubtreeIfNeeded()
        makeKeyAndOrderFront(nil)
        NSAnimationContext.runAnimationGroup { context in
            context.duration = 0.12
            animator().alphaValue = 1
        } completionHandler: { [weak self] in
            MainActor.assumeIsolated {
                self?.animatesHeight = true
                self?.invalidateShadow()
            }
        }
    }

    func fadeOut() {
        ignoresMouseEvents = true
        NSAnimationContext.runAnimationGroup { context in
            context.duration = 0.15
            animator().alphaValue = 0
        } completionHandler: {
            MainActor.assumeIsolated { self.orderOut(nil) }
        }
    }

    override var canBecomeKey: Bool { true }

    override func cancelOperation(_ sender: Any?) { onCancel() }

    override func keyDown(with event: NSEvent) {
        let store = rootView.store
        guard event.modifierFlags.isDisjoint(with: [.command, .control, .option, .shift]) else {
            return super.keyDown(with: event)
        }
        switch Int(event.keyCode) {
        case kVK_DownArrow: store.moveSelection(by: 1)
        case kVK_UpArrow: store.moveSelection(by: -1)
        case kVK_Space, kVK_Return, kVK_ANSI_KeypadEnter:
            // Holding the key down must not check and uncheck a to-do over and over.
            guard !event.isARepeat, let item = store.selectedItem else { return }
            if Int(event.keyCode) != kVK_Space {
                store.toggleDetails(item.id)
            } else if item.isProject {
                // As with a click on its circle, a project only opens.
                rootView.open(item.id)
            } else {
                store.toggle(item)
            }
        default: super.keyDown(with: event)
        }
    }

    /// Command-Return opens the selected row in Things, or else the one showing its details.
    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        let store = rootView.store
        guard event.type == .keyDown, [kVK_Return, kVK_ANSI_KeypadEnter].contains(Int(event.keyCode)),
              event.modifierFlags.intersection([.command, .control, .option, .shift]) == .command,
              let id = store.selectedItem?.id ?? store.expanded
        else { return super.performKeyEquivalent(with: event) }
        if !event.isARepeat { rootView.open(id) }
        return true
    }
}

private struct PanelHeight: PreferenceKey {
    static let defaultValue: CGFloat = 0
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) { value = max(value, nextValue()) }
}
