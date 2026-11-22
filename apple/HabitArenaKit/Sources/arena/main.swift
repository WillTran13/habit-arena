// arena: the engine on the command line, for parity checks against Python.
//   arena tables --events DIR --repo ROOT [--now ISO] [--tz NAME]
//   arena state  --events DIR --repo ROOT [--now ISO] [--tz NAME]
//   arena dump   --events DIR --repo ROOT [--now ISO] [--tz NAME]   (everything the parity tool compares)
import ArenaCore
import Foundation

var args = Array(CommandLine.arguments.dropFirst())
let command = args.isEmpty ? "help" : args.removeFirst()
var opts: [String: String] = [:]
while args.count >= 2, args[0].hasPrefix("--") {
    opts[String(args[0].dropFirst(2))] = args[1]
    args.removeFirst(2)
}
func fail(_ m: String) -> Never {
    FileHandle.standardError.write((m + "\n").data(using: .utf8) ?? Data())
    exit(2)
}
guard let eventsPath = opts["events"], let repo = opts["repo"] else {
    fail("usage: arena tables|state|dump --events DIR --repo ROOT [--now ISO] [--tz NAME]")
}
let resources = ArenaResources.repo(URL(fileURLWithPath: repo, isDirectory: true))
let tz = opts["tz"].flatMap(TimeZone.init(identifier:)) ?? .current
var now: Instant?
if let n = opts["now"] {
    guard case let .aware(i)? = Timestamps.parse(n) else { fail("bad --now") }
    now = i
}
do {
    let arena = try Arena.sandboxCopy(events: URL(fileURLWithPath: eventsPath, isDirectory: true),
                                      resources: resources, now: now, timeZone: tz)
    let started = Date()
    try arena.rebuildDatabase()
    let rebuildSeconds = Date().timeIntervalSince(started)
    var out = JSONObject()
    switch command {
    case "tables":
        out["tables"] = try arena.dumpTables()
    case "state":
        out["state"] = try arena.currentAppState()
    case "dump":
        out["tables"] = try arena.dumpTables()
        out["state"] = try arena.currentAppState()
        out["reads"] = try arena.parityReads()
    default:
        fail("unknown command \(command)")
    }
    out["rebuild_seconds"] = .double(rebuildSeconds)
    print(JSON.object(out).dumps(ensureASCII: false))
} catch {
    fail("error: \(error)")
}
