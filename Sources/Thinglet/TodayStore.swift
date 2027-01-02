import Foundation
import SwiftUI

@MainActor
final class TodayStore: ObservableObject {
    @Published private(set) var list = TodayList()
    @Published private(set) var error: ThingsError?
    @Published private(set) var completionFailure: CompletionFailure?
    /// Checked off, but still on screen so the click can be undone.
    @Published private(set) var checked: Set<String> = []

    /// The row the keyboard acts on.
    @Published private(set) var selection: String?

    /// The row that shows its details.
    @Published private(set) var expanded: String?

    var selectedItem: TodoItem? {
        error == nil ? list.items.first { $0.id == selection } : nil
    }

    var count: Int { list.items.count }

    /// Sent to Things and hidden until its database catches up.
    private var completed: Set<String> = []
    private var pending: [String: Task<Void, Never>] = [:]
    private var isLoading = false
    private var needsReload = false
    private let load: @Sendable () throws -> TodayList
    private let complete: @Sendable (String) -> CompletionFailure?

    init(
        load: @escaping @Sendable () throws -> TodayList = { try ThingsDatabase.locate().today() },
        complete: @escaping @Sendable (String) -> CompletionFailure? = { ThingsApp.complete($0) }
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

    /// Starts at the top or bottom, and stops there.
    func moveSelection(by step: Int) {
        let ids = list.items.map(\.id)
        guard error == nil, !ids.isEmpty else { return }
        if let index = ids.firstIndex(where: { $0 == selection }) {
            selection = ids[min(max(index + step, 0), ids.count - 1)]
        } else {
            selection = step > 0 ? ids.first : ids.last
        }
    }

    /// Only one row shows its details at a time.
    func toggleDetails(_ id: String) {
        withAnimation(.easeInOut(duration: 0.3)) { expanded = expanded == id ? nil : id }
    }

    /// Back to a plain list, for the next time it opens.
    func startOver() {
        selection = nil
        expanded = nil
    }

    func toggle(_ item: TodoItem) {
        completionFailure = nil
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
        if let failure = await Task.detached(operation: { complete(id) }).value {
            completed.remove(id)
            completionFailure = failure
            await refresh()
        }
    }

    private func show(_ new: TodayList) {
        guard new != list else { return }
        // When the selected row leaves, continue from the one after it.
        let old = list.items.map(\.id)
        let remaining = Set(new.items.map(\.id))
        if let index = old.firstIndex(where: { $0 == selection }), !remaining.contains(old[index]) {
            selection = old[index...].first(where: remaining.contains) ?? old[..<index].last(where: remaining.contains)
        }
        withAnimation(.easeInOut(duration: 0.3)) {
            list = new
            if let id = expanded, !remaining.contains(id) { expanded = nil }
        }
    }
}
