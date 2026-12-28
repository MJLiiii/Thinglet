import AppKit

/// Everything Thinglet asks the Things app to do.
enum ThingsApp {
    static func show(_ id: String) {
        guard let url = URL(string: "things:///show?id=\(id)") else { return }
        NSWorkspace.shared.open(url)
    }

    /// Completes a to-do through Things' scripting interface. Blocks until Things answers.
    static func complete(_ id: String) -> Bool {
        run("tell application id \"com.culturedcode.ThingsMac\" to set status of to do id \"\(id)\" to completed") != nil
    }

    static func todayIDs() -> [String]? {
        run("tell application id \"com.culturedcode.ThingsMac\" to get id of to dos of list id \"TMTodayListSource\"")?
            .split(separator: ",").map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
    }

    private static func run(_ script: String) -> String? {
        let process = Process()
        let output = Pipe()
        process.executableURL = URL(filePath: "/usr/bin/osascript")
        process.arguments = ["-e", script]
        process.standardOutput = output
        process.standardError = FileHandle.nullDevice
        guard (try? process.run()) != nil else { return nil }
        let data = output.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        return process.terminationStatus == 0 ? String(decoding: data, as: UTF8.self) : nil
    }
}
