import AppKit
import Carbon.HIToolbox
import Testing
@testable import Thinglet

/// Stands in for Things: a list that completing a to-do removes it from.
private final class FakeThings: @unchecked Sendable {
    private let lock = NSLock()
    private var ids = ["a", "b"]
    private var sent: [String] = []
    let failure: CompletionFailure?

    init(failure: CompletionFailure? = nil) { self.failure = failure }

    var completed: [String] { lock.withLock { sent } }

    func load() -> TodayList {
        lock.withLock {
            TodayList(groups: [TodoGroup(id: "", title: nil, items: ids.map {
                TodoItem(id: $0, title: $0, isProject: false, context: nil)
            })])
        }
    }

    func complete(_ id: String) -> CompletionFailure? {
        lock.withLock {
            sent.append(id)
            if failure == nil { ids.removeAll { $0 == id } }
            return failure
        }
    }
}

@MainActor
struct StoreTests {
    private func store(_ things: FakeThings) async -> TodayStore {
        let store = TodayStore(load: { things.load() }, complete: { things.complete($0) })
        await store.refresh()
        return store
    }

    @Test func completesAfterThePause() async throws {
        let things = FakeThings()
        let store = await store(things)
        store.toggle(store.list.items[0])
        try await Task.sleep(for: .seconds(1))
        #expect(things.completed.isEmpty)
        #expect(store.count == 2)
        try await Task.sleep(for: .seconds(2))
        #expect(things.completed == ["a"])
        #expect(store.count == 1)
    }

    @Test func secondClickUndoes() async throws {
        let things = FakeThings()
        let store = await store(things)
        store.toggle(store.list.items[0])
        store.toggle(store.list.items[0])
        try await Task.sleep(for: .seconds(3))
        #expect(things.completed.isEmpty)
        #expect(store.count == 2)
        #expect(store.checked.isEmpty)
    }

    @Test(arguments: [CompletionFailure.refused, .notAllowed])
    func bringsTheTodoBackWhenItFails(failure: CompletionFailure) async throws {
        let things = FakeThings(failure: failure)
        let store = await store(things)
        store.toggle(store.list.items[0])
        try await Task.sleep(for: .seconds(3))
        #expect(store.count == 2)
        #expect(store.completionFailure == failure)
    }

    @Test func tellsAMissingPermissionFromOtherErrors() {
        #expect(CompletionFailure(message: "0:9: execution error: Not authorized to send Apple events to Things3. (-1743)\n") == .notAllowed)
        #expect(CompletionFailure(message: "0:9: execution error: Can’t get to do id \"a\". (-1728)\n") == .refused)
    }

    @Test func selectionStopsAtBothEnds() async {
        let store = await store(FakeThings())
        store.moveSelection(by: -1)
        #expect(store.selection == "b")
        store.moveSelection(by: 1)
        #expect(store.selection == "b")
        store.moveSelection(by: -1)
        store.moveSelection(by: -1)
        #expect(store.selection == "a")
    }

    @Test func selectionMovesOnWhenItsRowLeaves() async throws {
        let store = await store(FakeThings())
        store.moveSelection(by: 1)
        store.toggle(store.list.items[0])
        try await Task.sleep(for: .seconds(3))
        #expect(store.selection == "b")
        store.toggle(store.list.items[0])
        try await Task.sleep(for: .seconds(3))
        #expect(store.selection == nil)
    }

    @Test func keysDriveTheList() async {
        _ = NSApplication.shared
        let store = await store(FakeThings())
        var opened: [String] = []
        let view = TodayView(store: store, open: { opened.append($0) })
        let panel = TodayPanel(rootView: view, below: .zero, in: NSRect(x: 0, y: 0, width: 800, height: 600))
        func event(_ key: Int, _ characters: String, _ flags: NSEvent.ModifierFlags = [], repeats: Bool = false) -> NSEvent {
            NSEvent.keyEvent(
                with: .keyDown, location: .zero, modifierFlags: flags, timestamp: 0,
                windowNumber: panel.windowNumber, context: nil, characters: characters,
                charactersIgnoringModifiers: characters, isARepeat: repeats, keyCode: UInt16(key)
            )!
        }

        panel.sendEvent(event(kVK_Space, " "))
        #expect(store.checked.isEmpty)
        panel.sendEvent(event(kVK_DownArrow, "\u{F701}"))
        panel.sendEvent(event(kVK_DownArrow, "\u{F701}"))
        panel.sendEvent(event(kVK_Space, " "))
        #expect(store.checked == ["b"])
        panel.sendEvent(event(kVK_Space, " ", repeats: true))
        #expect(store.checked == ["b"])
        panel.sendEvent(event(kVK_Space, " "))
        #expect(store.checked.isEmpty)
        panel.sendEvent(event(kVK_UpArrow, "\u{F700}"))
        panel.sendEvent(event(kVK_Return, "\r"))
        #expect(store.expanded == "a")
        #expect(opened.isEmpty)
        #expect(panel.performKeyEquivalent(with: event(kVK_Return, "\r", .command)))
        #expect(opened == ["a"])
        panel.sendEvent(event(kVK_Return, "\r"))
        #expect(store.expanded == nil)
    }

    @Test func showsDetailsOfOneRowAtATime() async throws {
        let store = await store(FakeThings())
        store.toggleDetails("a")
        store.toggleDetails("b")
        #expect(store.expanded == "b")
        store.toggle(store.list.items[1])
        try await Task.sleep(for: .seconds(3))
        #expect(store.expanded == nil)
    }

    @Test func registersEveryShortcut() {
        let hotKey = HotKey()
        for shortcut in Shortcut.allCases { #expect(hotKey.use(shortcut)) }
        #expect(hotKey.use(nil))
    }

    @Test func quittingSendsWaitingCheckOffs() async {
        let things = FakeThings()
        let store = await store(things)
        store.toggle(store.list.items[1])
        store.flush()
        #expect(things.completed == ["b"])
    }
}
