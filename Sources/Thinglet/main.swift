import AppKit

if let flag = CommandLine.arguments.firstIndex(of: "--self-check"), CommandLine.arguments.count > flag + 1 {
    SelfCheck.run(reportTo: URL(filePath: CommandLine.arguments[flag + 1]))
    exit(0)
}

#if DEBUG
if let flag = CommandLine.arguments.firstIndex(of: "--snapshots"), CommandLine.arguments.count > flag + 1 {
    MainActor.assumeIsolated { Snapshots.write(to: URL(filePath: CommandLine.arguments[flag + 1])) }
    exit(0)
}
#endif

let app = NSApplication.shared
let delegate = MainActor.assumeIsolated { AppDelegate() }
app.delegate = delegate
app.setActivationPolicy(.accessory)
app.run()
