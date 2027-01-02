import Foundation
import SQLite3

struct TodoItem: Identifiable, Equatable {
    let id: String
    let title: String
    let isProject: Bool
    /// The project or area the to-do belongs to.
    let context: String?
    /// Days from today until the deadline. Negative when it has passed.
    var daysLeft: Int?
    /// Days since the day it was scheduled for. Nil when that is today.
    var daysWaiting: Int?
    var notes: String?
    var checklist: [ChecklistItem] = []
    var tags: [String] = []
}

struct ChecklistItem: Equatable {
    let title: String
    /// Completed or canceled.
    let isDone: Bool
}

struct TodoGroup: Identifiable, Equatable {
    let id: String
    let title: String?
    var items: [TodoItem]
}

struct TodayList: Equatable {
    var groups: [TodoGroup] = []
    var evening: [TodoItem] = []

    var items: [TodoItem] { groups.flatMap(\.items) + evening }

    func removing(_ ids: Set<String>) -> TodayList {
        TodayList(
            groups: groups.compactMap { group in
                var group = group
                group.items.removeAll { ids.contains($0.id) }
                return group.items.isEmpty ? nil : group
            },
            evening: evening.filter { !ids.contains($0.id) }
        )
    }
}

enum ThingsError: Error, Equatable {
    case notFound
    case accessDenied
    case unreadable(String)
}

/// Reads the Today list from Things' local database. Never writes to it.
struct ThingsDatabase {
    let file: URL

    static func locate() throws -> ThingsDatabase {
        let container = FileManager.default.homeDirectoryForCurrentUser
            .appending(path: "Library/Group Containers/JLMPQHK86H.com.culturedcode.ThingsMac")
        let folders: [URL]
        do {
            folders = try FileManager.default.contentsOfDirectory(at: container, includingPropertiesForKeys: nil)
        } catch CocoaError.fileReadNoPermission {
            throw ThingsError.accessDenied
        } catch {
            throw ThingsError.notFound
        }
        let newest = folders
            .filter { $0.lastPathComponent.hasPrefix("ThingsData-") }
            .map { $0.appending(path: "Things Database.thingsdatabase/main.sqlite") }
            .compactMap { file -> (URL, Date)? in
                let values = try? file.resourceValues(forKeys: [.contentModificationDateKey])
                return values?.contentModificationDate.map { (file, $0) }
            }
            .max { $0.1 < $1.1 }
        guard let newest else { throw ThingsError.notFound }
        return ThingsDatabase(file: newest.0)
    }

    func today(on date: Date = .now) throws -> TodayList {
        // While Things runs, recent changes sit in the -wal file, which has to be read
        // too. Without that file the database can be opened as a plain immutable file.
        // Neither mode creates or changes anything in Things' folder.
        let hasWAL = FileManager.default.fileExists(atPath: file.path + "-wal")
        let uri = file.absoluteString + (hasWAL ? "?mode=ro&readonly_shm=1" : "?mode=ro&immutable=1")

        var db: OpaquePointer?
        defer { sqlite3_close(db) }
        guard sqlite3_open_v2(uri, &db, SQLITE_OPEN_READONLY | SQLITE_OPEN_URI, nil) == SQLITE_OK else {
            throw failure(db)
        }
        sqlite3_busy_timeout(db, 1000)

        var statement: OpaquePointer?
        defer { sqlite3_finalize(statement) }
        guard sqlite3_prepare_v2(db, Self.query, -1, &statement, nil) == SQLITE_OK else {
            throw failure(db)
        }
        sqlite3_bind_int64(statement, 1, Self.packed(date))

        func text(_ column: Int32) -> String? {
            sqlite3_column_text(statement, column).map { String(cString: $0) }
        }

        var list = TodayList()
        var evening: [(day: Int64, index: Int64, item: TodoItem)] = []
        var status = sqlite3_step(statement)
        while status == SQLITE_ROW {
            let title = text(1) ?? ""
            let notes = text(9)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            let start = Self.days(from: date, toPacked: sqlite3_column_int64(statement, 12)) ?? 0
            let item = TodoItem(
                id: text(0) ?? "",
                title: title.isEmpty ? "New To-Do" : title,
                isProject: sqlite3_column_int(statement, 2) == 1,
                context: text(6),
                daysLeft: Self.days(from: date, toPacked: sqlite3_column_int64(statement, 8)),
                daysWaiting: start < 0 ? -start : nil,
                notes: notes.isEmpty ? nil : notes,
                checklist: Self.split(text(10)).map { ChecklistItem(title: String($0.dropFirst()), isDone: $0.first != "0") },
                tags: Self.split(text(11))
            )
            if sqlite3_column_int(statement, 3) == 1 {
                evening.append((sqlite3_column_int64(statement, 7), sqlite3_column_int64(statement, 4), item))
            } else {
                let groupID = text(5) ?? ""
                if list.groups.last?.id == groupID {
                    list.groups[list.groups.count - 1].items.append(item)
                } else {
                    list.groups.append(TodoGroup(id: groupID, title: item.context, items: [item]))
                }
            }
            status = sqlite3_step(statement)
        }
        guard status == SQLITE_DONE else { throw failure(db) }
        list.evening = evening.sorted { ($1.day, $0.index) < ($0.day, $1.index) }.map(\.item)
        return list
    }

    private func failure(_ db: OpaquePointer?) -> ThingsError {
        if sqlite3_errcode(db) == SQLITE_AUTH || sqlite3_system_errno(db) == EPERM { return .accessDenied }
        return .unreadable(String(cString: sqlite3_errmsg(db)))
    }

    /// The query joins checklist items and tags with a control character that titles don't contain.
    private static func split(_ joined: String?) -> [String] {
        joined?.components(separatedBy: "\u{1F}") ?? []
    }

    /// Things stores days as an integer with the year, month and day in separate bits.
    static func packed(_ date: Date) -> Int64 {
        let day = Calendar(identifier: .gregorian).dateComponents([.year, .month, .day], from: date)
        return Int64(day.year! << 16 | day.month! << 12 | day.day! << 7)
    }

    /// The reverse of `packed`, as a distance. A missing deadline reads as 0.
    static func days(from date: Date, toPacked value: Int64) -> Int? {
        guard value > 0 else { return nil }
        let calendar = Calendar.current
        var day = DateComponents()
        day.year = Int(value >> 16)
        day.month = Int(value >> 12 & 0xF)
        day.day = Int(value >> 7 & 0x1F)
        guard let deadline = Calendar(identifier: .gregorian).date(from: day) else { return nil }
        return calendar.dateComponents([.day], from: calendar.startOfDay(for: date), to: deadline).day
    }

    /// Open to-dos and projects that are scheduled for today or earlier, or whose deadline
    /// has arrived. NULLs sort first, so loose to-dos lead, followed by projects without an
    /// area, then each area with its projects: the order of Things' sidebar. Positions within
    /// Today only compare within the day they were set on, and the newest day comes first.
    /// Each checklist item starts with its status: 0 is open.
    private static let query = """
        SELECT t.uuid, t.title, t.type,
               t.startBucket = 1 AND t.startDate = ?1,
               t.todayIndex,
               COALESCE(p.uuid, a.uuid),
               COALESCE(p.title, a.title),
               COALESCE(t.todayIndexReferenceDate, t.startDate) AS todayIndexDay,
               t.deadline,
               t.notes,
               (SELECT GROUP_CONCAT(line, CHAR(31)) FROM (
                   SELECT COALESCE(c.status, 0) || COALESCE(c.title, '') AS line
                   FROM TMChecklistItem c WHERE c.task = t.uuid ORDER BY c."index")),
               (SELECT GROUP_CONCAT(title, CHAR(31)) FROM (
                   SELECT g.title FROM TMTaskTag l JOIN TMTag g ON g.uuid = l.tags
                   WHERE l.tasks = t.uuid ORDER BY g."index")),
               t.startDate
        FROM TMTask t
        LEFT JOIN TMTask h ON h.uuid = t.heading
        LEFT JOIN TMTask p ON p.uuid = COALESCE(t.project, h.project)
        LEFT JOIN TMArea a ON a.uuid = COALESCE(t.area, p.area)
        WHERE t.status = 0 AND t.trashed = 0 AND t.type IN (0, 1)
          AND t.rt1_recurrenceRule IS NULL
          AND COALESCE(p.trashed, 0) = 0
          AND ((t.start IN (1, 2) AND t.startDate <= ?1)
               OR (t.startDate IS NULL AND t.deadline <= ?1 AND t.deadlineSuppressionDate IS NULL))
        ORDER BY a."index", a.uuid, p."index", p.uuid, todayIndexDay DESC, t.todayIndex
        """
}
