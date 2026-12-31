import AppKit

enum CompletionFailure: Error {
    /// macOS doesn't let Thinglet control Things.
    case notAllowed
    case refused

    /// `osascript` ends its message with the error number, in every language.
    init(message: String) {
        self = message.contains("(-1743)") ? .notAllowed : .refused
    }
}

/// Everything Thinglet asks the Things app to do.
enum ThingsApp {
    static func show(_ id: String) {
        guard let url = URL(string: "things:///show?id=\(id)") else { return }
        NSWorkspace.shared.open(url)
    }

    /// Opens Things' own Quick Entry window, set to Today.
    static func newTodo() {
        NSWorkspace.shared.open(URL(string: "things:///add?show-quick-entry=true&when=today")!)
    }

    /// Completes a to-do through Things' scripting interface. Blocks until Things answers.
    static func complete(_ id: String) -> CompletionFailure? {
        let script = "tell application id \"com.culturedcode.ThingsMac\" to set status of to do id \"\(id)\" to completed"
        if case .failure(let failure) = run(script) { return failure }
        return nil
    }

    static func todayIDs() -> [String]? {
        try? run("tell application id \"com.culturedcode.ThingsMac\" to get id of to dos of list id \"TMTodayListSource\"").get()
            .split(separator: ",").map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
    }

    private static func run(_ script: String) -> Result<String, CompletionFailure> {
        let process = Process()
        let output = Pipe()
        let errors = Pipe()
        process.executableURL = URL(filePath: "/usr/bin/osascript")
        process.arguments = ["-e", script]
        process.standardOutput = output
        process.standardError = errors
        guard (try? process.run()) != nil else { return .failure(.refused) }
        let data = output.fileHandleForReading.readDataToEndOfFile()
        let message = errors.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        guard process.terminationStatus == 0 else {
            return .failure(CompletionFailure(message: String(decoding: message, as: UTF8.self)))
        }
        return .success(String(decoding: data, as: UTF8.self))
    }
}
