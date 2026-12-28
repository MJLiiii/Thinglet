import Foundation
import SwiftUI

@MainActor
final class TodayStore: ObservableObject {
    @Published private(set) var list = TodayList()
    @Published private(set) var error: ThingsError?
    @Published private(set) var completionFailed = false
    /// Checked off, but still on screen so the click can be undone.
    @Published private(set) var checked: Set<String> = []

    var count: Int { list.items.count }

    /// Sent to Things and hidden until its database catches up.
    private var completed: Set<String> = []
    private var pending: [String: Task<Void, Never>] = [:]
    private var isLoading = false
    private var needsReload = false
    private let load: @Sendable () throws -> TodayList
    private let complete: @Sendable (String) -> Bool

    init(
        load: @escaping @Sendable () throws -> TodayList = { try ThingsDatabase.locate().today() },
        complete: @escaping @Sendable (String) -> Bool = { ThingsApp.complete($0) }
    ) {
        self.load = load
        self.complete = complete
    }

    func refresh() async {
        // The first read waits for the macOS permission prompt, so it must not block the app.
        // A change that arrives meanwhile is picked up by one more read.
        guard !isLoading else { return needsReload = true }
        isLoading = true
        repeat {
            needsReload = false
            await read()
        } while needsReload
        isLoading = false
    }

    private func read() async {
        let load = load
        let result = await Task.detached { Result { try load() } }.value
        switch result {
        case .success(let fresh):
            completed.formIntersection(fresh.items.map(\.id))
            show(fresh.removing(completed))
            error = nil
        case .failure(let failure):
            error = failure as? ThingsError ?? .unreadable(failure.localizedDescription)
        }
    }

    func toggle(_ item: TodoItem) {
        completionFailed = false
        if checked.remove(item.id) != nil {
            pending.removeValue(forKey: item.id)?.cancel()
            return
        }
        checked.insert(item.id)
        pending[item.id] = Task {
            try? await Task.sleep(for: .seconds(2))
            guard !Task.isCancelled else { return }
            await finish(item.id)
        }
    }

    /// Sends check-offs that are still in their undo pause. Called when Thinglet quits.
    func flush() {
        for (id, task) in pending {
            task.cancel()
            _ = complete(id)
        }
        pending = [:]
    }

    private func finish(_ id: String) async {
        pending[id] = nil
        completed.insert(id)
        show(list.removing([id]))
        checked.remove(id)
        let complete = complete
        if await Task.detached(operation: { complete(id) }).value == false {
            completed.remove(id)
            completionFailed = true
            await refresh()
        }
    }

    private func show(_ new: TodayList) {
        guard new != list else { return }
        withAnimation(.easeInOut(duration: 0.3)) { list = new }
    }
}
