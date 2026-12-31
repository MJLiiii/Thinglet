#if DEBUG
import AppKit
import SwiftUI

/// Renders the popover with sample data: `swift run Thinglet --snapshots <folder>`
@MainActor
enum Snapshots {
    static func write(to folder: URL) {
        func item(_ title: String, project: Bool = false, in context: String? = nil) -> TodoItem {
            TodoItem(id: title, title: title, isProject: project, context: context)
        }
        let sample = TodayList(
            groups: [
                TodoGroup(id: "", title: nil, items: [
                    TodoItem(id: "r", title: "Reply to the landlord", isProject: false, context: nil, daysLeft: 0, hasNotes: true),
                    item("Plan the spring trip", project: true),
                ]),
                TodoGroup(id: "w", title: "Website refresh", items: [
                    item("Choose the header photo"),
                    TodoItem(id: "s", title: "Send the draft to everyone who asked for it and collect their feedback", isProject: false,
                             context: nil, daysLeft: 3, hasNotes: true, hasChecklist: true),
                ]),
            ],
            evening: [item("Water the plants"), item("Book train tickets", in: "Plan the spring trip")]
        )
        let long = TodayList(groups: [TodoGroup(id: "l", title: "Long project", items: (1...30).map { item("To-do number \($0)") })])

        for dark in [false, true] {
            let suffix = dark ? "dark" : "light"
            render({ sample }, check: "Choose the header photo", dark: dark, to: folder.appending(path: "list-\(suffix).png"))
            render({ TodayList() }, dark: dark, to: folder.appending(path: "empty-\(suffix).png"))
        }
        render({ long }, dark: false, to: folder.appending(path: "long-light.png"))
        render({ sample }, select: 3, dark: false, to: folder.appending(path: "keyboard-light.png"))
        render({ sample }, select: 3, dark: true, to: folder.appending(path: "keyboard-dark.png"))
        render({ sample }, check: "Choose the header photo", failure: .notAllowed, dark: false, to: folder.appending(path: "automation-light.png"))
        render({ throw ThingsError.accessDenied }, dark: false, to: folder.appending(path: "denied-light.png"))
    }

    private static func render(
        _ load: @escaping @Sendable () throws -> TodayList, check: String? = nil, select: Int = 0,
        failure: CompletionFailure? = nil, dark: Bool, to file: URL
    ) {
        let store = TodayStore(load: load, complete: { _ in failure })
        Task { await store.refresh() }
        RunLoop.main.run(until: .now + 0.6)
        if let item = store.list.items.first(where: { $0.title == check }) { store.toggle(item) }
        for _ in 0..<select { store.moveSelection(by: 1) }
        // A failure only shows once the undo pause is over.
        if failure != nil { RunLoop.main.run(until: .now + 3) }

        let screen = NSRect(x: 0, y: 0, width: 1200, height: 900)
        let panel = TodayPanel(rootView: TodayView(store: store), below: NSRect(x: 600, y: 900, width: 40, height: 24), in: screen)
        panel.appearance = NSAppearance(named: dark ? .darkAqua : .aqua)
        RunLoop.main.run(until: .now + 0.6)
        guard let view = panel.contentView, let bitmap = view.bitmapImageRepForCachingDisplay(in: view.bounds) else { return }
        view.cacheDisplay(in: view.bounds, to: bitmap)
        try? bitmap.representation(using: .png, properties: [:])?.write(to: file)
        print(file.lastPathComponent, view.bounds.size)
    }
}
#endif
