import Foundation
import Testing
@testable import Thinglet

/// Stands in for Things: a list that completing a to-do removes it from.
private final class FakeThings: @unchecked Sendable {
    private let lock = NSLock()
    private var ids = ["a", "b"]
    private var sent: [String] = []
    let accepts: Bool

    init(accepts: Bool = true) { self.accepts = accepts }

    var completed: [String] { lock.withLock { sent } }

    func load() -> TodayList {
        lock.withLock {
            TodayList(groups: [TodoGroup(id: "", title: nil, items: ids.map {
                TodoItem(id: $0, title: $0, isProject: false, context: nil)
            })])
        }
    }

    func complete(_ id: String) -> Bool {
        lock.withLock {
            sent.append(id)
            if accepts { ids.removeAll { $0 == id } }
            return accepts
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

    @Test func bringsTheTodoBackWhenThingsRefuses() async throws {
        let things = FakeThings(accepts: false)
        let store = await store(things)
        store.toggle(store.list.items[0])
        try await Task.sleep(for: .seconds(3))
        #expect(store.count == 2)
        #expect(store.completionFailed)
    }

    @Test func quittingSendsWaitingCheckOffs() async {
        let things = FakeThings()
        let store = await store(things)
        store.toggle(store.list.items[1])
        store.flush()
        #expect(things.completed == ["b"])
    }
}
