import Foundation

/// Compares Thinglet's reading of the database with Things' own Today list.
/// The report holds only counts, never the content of a to-do:
/// `open -n build/Thinglet.app --args --self-check /tmp/report.txt`
enum SelfCheck {
    static func run(reportTo file: URL) {
        var report: [String] = []
        do {
            let list = try ThingsDatabase.locate().today()
            report.append("database: \(list.items.count) items, \(list.groups.count) groups, \(list.evening.count) this evening")
            report.append("with a deadline: \(list.items.filter { $0.daysLeft != nil }.count), notes: \(list.items.filter { $0.notes != nil }.count), checklist: \(list.items.filter { !$0.checklist.isEmpty }.count)")
            if let ids = ThingsApp.todayIDs() {
                let mine = Set(list.items.map(\.id))
                let rank = Dictionary(ids.enumerated().map { ($1, $0) }, uniquingKeysWith: min)
                let unordered = (list.groups.map(\.items) + [list.evening]).filter { items in
                    let ranks = items.compactMap { rank[$0.id] }
                    return ranks != ranks.sorted()
                }
                report.append("Things: \(ids.count) items")
                report.append("missing from Thinglet: \(Set(ids).subtracting(mine).count)")
                report.append("only in Thinglet: \(mine.subtracting(ids).count)")
                report.append("groups in a different order: \(unordered.count)")
            } else {
                report.append("Things did not answer")
            }
        } catch {
            report.append("database error: \(error)")
        }
        try? (report.joined(separator: "\n") + "\n").write(to: file, atomically: true, encoding: .utf8)
    }
}
