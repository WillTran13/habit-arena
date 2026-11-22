// Launch tracing for ./build.sh shots: each step goes to <snapshots dir>/boot.txt as it
// happens, and a watchdog samples the app (/usr/bin/sample) and ends a run that hangs, so the
// build helper never waits forever. Does nothing unless the app was started with --snapshots.

import Foundation

enum BootTrace {
    static let dir: URL? = {
        let a = CommandLine.arguments
        guard let i = a.firstIndex(of: "--snapshots"), i + 1 < a.count else { return nil }
        return URL(fileURLWithPath: a[i + 1], isDirectory: true)
    }()
    private static let lock = NSLock()
    nonisolated(unsafe) private static var seen: Set<String> = []
    private static let start = Date()

    static func note(_ s: String) {
        guard let dir else { return }
        lock.lock(); defer { lock.unlock() }
        let line = String(format: "%7.2f  ", Date().timeIntervalSince(start)) + s + "\n"
        let u = dir.appendingPathComponent("boot.txt")
        if let h = try? FileHandle(forWritingTo: u) {
            h.seekToEndOfFile(); h.write(Data(line.utf8)); try? h.close()
        } else {
            try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
            try? line.write(to: u, atomically: false, encoding: .utf8)
        }
    }

    /// Once per label, for view bodies that run many times.
    static func once(_ s: String) {
        guard dir != nil else { return }
        lock.lock()
        let new = seen.insert(s).inserted
        lock.unlock()
        if new { note(s) }
    }

    static func startWatchdog(after seconds: Double) {
        guard let dir else { return }
        DispatchQueue.global(qos: .userInitiated).asyncAfter(deadline: .now() + seconds) {
            note("watchdog: \(Int(seconds)) s, sampling the app")
            let p = Process()
            p.executableURL = URL(fileURLWithPath: "/usr/bin/sample")
            p.arguments = [String(getpid()), "3", "-file", dir.appendingPathComponent("sample.txt").path]
            p.standardOutput = FileHandle.nullDevice
            p.standardError = FileHandle.nullDevice
            try? p.run()
            p.waitUntilExit()
            note("watchdog: stopped")
            _exit(3)
        }
    }
}
