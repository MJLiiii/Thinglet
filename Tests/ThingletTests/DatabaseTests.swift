import Foundation
import SQLite3
import Testing
@testable import Thinglet

/// A made-up database with the columns of Things' own that Thinglet reads.
final class SampleDatabase {
    let file: URL
    private var db: OpaquePointer?

    init(wal: Bool = false) throws {
        let folder = FileManager.default.temporaryDirectory.appending(path: "thinglet test \(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        file = folder.appending(path: "main.sqlite")
        sqlite3_open(file.path, &db)
        if wal { run("PRAGMA journal_mode=WAL") }
        run("""
            CREATE TABLE TMArea (uuid TEXT PRIMARY KEY, title TEXT, "index" INTEGER);
            CREATE TABLE TMTask (uuid TEXT PRIMARY KEY, title TEXT, type INTEGER DEFAULT 0, status INTEGER DEFAULT 0,
                trashed INTEGER DEFAULT 0, start INTEGER DEFAULT 1, startDate INTEGER, startBucket INTEGER DEFAULT 0,
                deadline INTEGER, deadlineSuppressionDate INTEGER, todayIndex INTEGER DEFAULT 0, todayIndexReferenceDate INTEGER, "index" INTEGER DEFAULT 0,
                project TEXT, heading TEXT, area TEXT, rt1_recurrenceRule BLOB, notes TEXT);
            CREATE TABLE TMChecklistItem (uuid TEXT PRIMARY KEY, title TEXT, status INTEGER, task TEXT, "index" INTEGER);
            CREATE TABLE TMTag (uuid TEXT PRIMARY KEY, title TEXT, "index" INTEGER);
            CREATE TABLE TMTaskTag (tasks TEXT NOT NULL, tags TEXT NOT NULL);
            """)
    }

    deinit {
        close()
        try? FileManager.default.removeItem(at: file.deletingLastPathComponent())
    }

    func run(_ sql: String) {
        precondition(sqlite3_exec(db, sql, nil, nil, nil) == SQLITE_OK, String(cString: sqlite3_errmsg(db)))
    }

    func add(_ id: String, _ values: [String: String] = [:]) {
        let columns = values.keys.sorted()
        let names = (["uuid", "title"] + columns).map { "\"\($0)\"" }.joined(separator: ",")
        run("INSERT INTO TMTask (\(names)) VALUES (\((["'\(id)'", "'\(id)'"] + columns.map { values[$0]! }).joined(separator: ",")))")
    }

    func close() {
        sqlite3_close(db)
        db = nil
    }

    var files: [String] {
        (try? FileManager.default.contentsOfDirectory(atPath: file.deletingLastPathComponent().path).sorted()) ?? []
    }
}

struct DatabaseTests {
    let day = Calendar.current.date(from: DateComponents(year: 2026, month: 12, day: 28, hour: 12))!
    let today = String(ThingsDatabase.packed(Calendar.current.date(from: DateComponents(year: 2026, month: 12, day: 28))!))
    let yesterday = String(ThingsDatabase.packed(Calendar.current.date(from: DateComponents(year: 2026, month: 12, day: 27))!))
    let tomorrow = String(ThingsDatabase.packed(Calendar.current.date(from: DateComponents(year: 2026, month: 12, day: 29))!))

    @Test func picksOnlyWhatIsDueToday() throws {
        let db = try SampleDatabase()
        db.add("today", ["startDate": today])
        db.add("carried over", ["startDate": yesterday])
        db.add("scheduled", ["start": "2", "startDate": today])
        db.add("deadline", ["deadline": today])
        db.add("dismissed deadline", ["deadline": today, "deadlineSuppressionDate": today])
        db.add("tomorrow", ["start": "2", "startDate": tomorrow])
        db.add("anytime")
        db.add("done", ["startDate": today, "status": "3"])
        db.add("canceled", ["startDate": today, "status": "2"])
        db.add("trashed", ["startDate": today, "trashed": "1"])
        db.add("repeating template", ["startDate": today, "rt1_recurrenceRule": "x'00'"])
        db.add("trashed project", ["type": "1", "trashed": "1"])
        db.add("in trashed project", ["startDate": today, "project": "'trashed project'"])
        let ids = try ThingsDatabase(file: db.file).today(on: day).items.map(\.id)
        #expect(Set(ids) == ["today", "carried over", "scheduled", "deadline"])
    }

    @Test func groupsInSidebarOrderWithEveningLast() throws {
        let db = try SampleDatabase()
        db.run("INSERT INTO TMArea VALUES ('home','Home',2), ('work','Work',1)")
        db.add("Site", ["type": "1", "area": "'work'"])
        db.add("Trip", ["type": "1", "index": "5"])
        db.add("heading", ["type": "2", "project": "'Site'"])
        db.add("h", ["startDate": today, "area": "'home'"])
        db.add("s2", ["startDate": today, "heading": "'heading'", "todayIndex": "2"])
        db.add("s1", ["startDate": today, "project": "'Site'", "todayIndex": "-1"])
        db.add("w", ["startDate": today, "area": "'work'"])
        db.add("t", ["startDate": today, "project": "'Trip'"])
        db.add("loose", ["startDate": today, "todayIndex": "9"])
        db.add("e2", ["startDate": today, "startBucket": "1", "todayIndex": "2"])
        db.add("e1", ["startDate": today, "startBucket": "1", "todayIndex": "1", "project": "'Trip'"])
        db.add("last evening", ["startDate": yesterday, "startBucket": "1", "todayIndex": "10"])
        let list = try ThingsDatabase(file: db.file).today(on: day)
        #expect(list.groups.map(\.title) == [nil, "Trip", "Work", "Site", "Home"])
        #expect(list.groups.map { $0.items.map(\.id) } == [["loose", "last evening"], ["t"], ["w"], ["s1", "s2"], ["h"]])
        #expect(list.evening.map(\.id) == ["e1", "e2"])
        #expect(list.evening.first?.context == "Trip")
    }

    @Test func putsNewerPositionsFirst() throws {
        let db = try SampleDatabase()
        for (prefix, bucket) in [("day", "0"), ("evening", "1")] {
            db.add("\(prefix) old", ["startDate": today, "startBucket": bucket, "todayIndex": "-5", "todayIndexReferenceDate": yesterday])
            db.add("\(prefix) new 2", ["startDate": today, "startBucket": bucket, "todayIndex": "2", "todayIndexReferenceDate": today])
            db.add("\(prefix) new 1", ["startDate": today, "startBucket": bucket, "todayIndex": "1", "todayIndexReferenceDate": today])
        }
        let list = try ThingsDatabase(file: db.file).today(on: day)
        #expect(list.groups.first?.items.map(\.id) == ["day new 1", "day new 2", "day old"])
        #expect(list.evening.map(\.id) == ["evening new 1", "evening new 2", "evening old"])
    }

    @Test func readsDetails() throws {
        let db = try SampleDatabase()
        let nextYear = ThingsDatabase.packed(Calendar.current.date(from: DateComponents(year: 2027, month: 1, day: 2))!)
        db.add("plain", ["startDate": today, "notes": "''"])
        db.add("late", ["startDate": today, "deadline": yesterday, "notes": "'call first'"])
        db.add("later", ["startDate": today, "deadline": String(nextYear)])
        db.add("waiting", ["startDate": yesterday, "notes": "' \n '"])
        db.run("INSERT INTO TMChecklistItem VALUES ('c2', '2nd step', 0, 'later', 5), ('c1', '1st, done', 3, 'later', -5), ('c3', 'dropped', 2, 'later', 9)")
        db.run("INSERT INTO TMTag VALUES ('g1', 'Home', 2), ('g2', 'Errand', 1), ('g3', 'Unused', 0)")
        db.run("INSERT INTO TMTaskTag VALUES ('later', 'g1'), ('later', 'g2')")
        let items = try ThingsDatabase(file: db.file).today(on: day).items
        func item(_ id: String) -> TodoItem? { items.first { $0.id == id } }
        #expect(item("plain") == TodoItem(id: "plain", title: "plain", isProject: false, context: nil))
        #expect(item("late")?.daysLeft == -1)
        #expect(item("late")?.notes == "call first")
        #expect(item("late")?.daysWaiting == nil)
        #expect(item("later")?.daysLeft == 5)
        #expect(item("later")?.checklist == [
            ChecklistItem(title: "1st, done", isDone: true),
            ChecklistItem(title: "2nd step", isDone: false),
            ChecklistItem(title: "dropped", isDone: true),
        ])
        #expect(item("later")?.tags == ["Errand", "Home"])
        #expect(item("waiting")?.daysWaiting == 1)
        #expect(item("waiting")?.notes == nil)
    }

    @MainActor @Test(arguments: [true, false])
    func noticesChangesQuickly(wal: Bool) async throws {
        let db = try SampleDatabase(wal: wal)
        let watcher = DatabaseWatcher()
        var changes = 0
        watcher.onChange = { changes += 1 }
        watcher.watch(ThingsDatabase(file: db.file))
        try await Task.sleep(for: .milliseconds(500))
        #expect(changes == 0)
        db.add("a", ["startDate": today])
        db.add("b", ["startDate": today])
        try await Task.sleep(for: .milliseconds(900))
        #expect(changes >= 1)
        watcher.stop()
    }

    @Test func seesUnsavedChangesWhileThingsRuns() throws {
        let db = try SampleDatabase(wal: true)
        db.add("a", ["startDate": today])
        let before = db.files
        #expect(try ThingsDatabase(file: db.file).today(on: day).items.count == 1)
        db.add("b", ["startDate": today])
        #expect(try ThingsDatabase(file: db.file).today(on: day).items.count == 2)
        #expect(db.files == before)
    }

    @Test(arguments: [true, false])
    func leavesTheFolderAloneWhenThingsIsClosed(keepsHelperFiles: Bool) throws {
        let db = try SampleDatabase(wal: true)
        db.add("a", ["startDate": today])
        db.run("PRAGMA wal_checkpoint(TRUNCATE)")
        db.close()
        if !keepsHelperFiles {
            for suffix in ["-wal", "-shm"] {
                try? FileManager.default.removeItem(atPath: db.file.path + suffix)
            }
        }
        let before = db.files
        #expect(try ThingsDatabase(file: db.file).today(on: day).items.count == 1)
        #expect(db.files == before)
    }
}
