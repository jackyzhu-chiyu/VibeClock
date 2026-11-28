import Foundation

/// Thread-safe per-file mtime+size cache so unchanged `.jsonl` logs are never re-read from disk.
final class FileScanCache: @unchecked Sendable {
    static let shared = FileScanCache()

    private struct Entry {
        let mtime: Date
        let size: UInt64
        let value: Any
    }

    private let lock = NSLock()
    private var entries: [String: Entry] = [:]
    private(set) var hits: Int = 0
    private(set) var misses: Int = 0

    func getOrCompute<T>(for fileURL: URL, compute: (Data) -> T?) -> T? {
        let vals = try? fileURL.resourceValues(forKeys: [.contentModificationDateKey, .fileSizeKey])
        let mtime = vals?.contentModificationDate ?? .distantPast
        let size = UInt64(vals?.fileSize ?? 0)
        let key = fileURL.path

        lock.lock()
        if let existing = entries[key],
           existing.mtime == mtime,
           existing.size == size,
           let typed = existing.value as? T {
            hits += 1
            lock.unlock()
            return typed
        }
        lock.unlock()

        guard let data = try? Data(contentsOf: fileURL),
              let computed = compute(data) else {
            return nil
        }

        lock.lock()
        misses += 1
        entries[key] = Entry(mtime: mtime, size: size, value: computed)
        lock.unlock()
        return computed
    }

    func invalidateAll() {
        lock.lock()
        entries.removeAll()
        hits = 0
        misses = 0
        lock.unlock()
    }

    func stats() -> (hits: Int, misses: Int) {
        lock.lock()
        defer { lock.unlock() }
        return (hits, misses)
    }
}

/// Watches AI log/cache directories via DispatchSource with 1.5s debounce.
final class DirectoryWatcher {
    private var sources: [DispatchSourceFileSystemObject] = []
    private var pendingWorkItem: DispatchWorkItem?
    private let onChange: () -> Void

    init(urls: [URL], onChange: @escaping () -> Void) {
        self.onChange = onChange
        for url in urls {
            watch(url: url)
        }
    }

    private func watch(url: URL) {
        let fd = open(url.path, O_EVTONLY)
        guard fd >= 0 else { return }

        let source = DispatchSource.makeFileSystemObjectSource(
            fileDescriptor: fd,
            eventMask: [.write, .extend, .rename, .delete],
            queue: DispatchQueue.global(qos: .utility)
        )
        source.setEventHandler { [weak self] in
            self?.scheduleCallback()
        }
        source.setCancelHandler {
            close(fd)
        }
        source.resume()
        sources.append(source)
    }

    private func scheduleCallback() {
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            self.pendingWorkItem?.cancel()
            let item = DispatchWorkItem { [weak self] in
                self?.onChange()
            }
            self.pendingWorkItem = item
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.5, execute: item)
        }
    }

    deinit {
        pendingWorkItem?.cancel()
        for s in sources {
            s.cancel()
        }
        sources.removeAll()
    }
}
