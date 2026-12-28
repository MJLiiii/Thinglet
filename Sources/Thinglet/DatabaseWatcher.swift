import Foundation

/// Calls back shortly after Things saves a change.
@MainActor
final class DatabaseWatcher {
    var onChange: () -> Void = {}
    private var path: String?
    private var source: DispatchSourceFileSystemObject?
    private var pending: Task<Void, Never>?

    /// Safe to call often: it only acts when the file to watch is a different one.
    func watch(_ database: ThingsDatabase) {
        // Things writes to the -wal file first. Without one, the database itself changes.
        let wal = database.file.path + "-wal"
        let path = FileManager.default.fileExists(atPath: wal) ? wal : database.file.path
        guard path != self.path else { return }
        stop()

        let descriptor = open(path, O_EVTONLY)
        guard descriptor >= 0 else { return }
        let source = DispatchSource.makeFileSystemObjectSource(
            fileDescriptor: descriptor, eventMask: [.write, .extend, .delete, .rename], queue: .main
        )
        source.setEventHandler { [weak self] in
            MainActor.assumeIsolated {
                guard let self else { return }
                // A replaced file no longer reports changes. The next call to `watch` finds the new one.
                if !source.data.isDisjoint(with: [.delete, .rename]) { self.stop() }
                self.changed()
            }
        }
        source.setCancelHandler { close(descriptor) }
        source.activate()
        self.source = source
        self.path = path
    }

    func stop() {
        source?.cancel()
        source = nil
        path = nil
    }

    /// One change in Things causes several writes, so wait until they settle.
    private func changed() {
        guard pending == nil else { return }
        pending = Task {
            try? await Task.sleep(for: .milliseconds(300))
            pending = nil
            onChange()
        }
    }
}
