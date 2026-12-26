// Tests getting a Mac ready for the mod (mac/Setup.swift) with a pretend Steam, a pretend game and a pretend app. setup.sh runs them.
import Foundation
import Network

struct Failed: Error { let why: String }
func same<T: Equatable>(_ got: T, _ want: T, _ what: String) throws { if got != want { throw Failed(why: "\(what): expected \(want), got \(got)") } }
let files = FileManager.default, parts = URL(filePath: ProcessInfo.processInfo.environment["PRETEND_PARTS"]!), rules = URL(filePath: ProcessInfo.processInfo.environment["PRETEND_RULES"]!)
let macs = files.temporaryDirectory.appending(path: "fm27 setup \(UUID().uuidString)").resolvingSymlinksInPath()   // all pretend Macs, deleted at the end
@MainActor func until(_ what: String, _ ready: () -> Bool) async throws { for _ in 0..<400 { if ready() { return }; try await Task.sleep(for: .milliseconds(10)) }; throw Failed(why: "never happened: \(what)") }

// Looks for a file without a pause and counts how often it was not there.
final class Watch: @unchecked Sendable {
  var on = true, looks = 0, misses = 0
  init(_ file: URL) { Thread.detachNewThread { while self.on { self.looks += 1; if access(file.path, F_OK) != 0 { self.misses += 1 } } } }
}

// A program that answers on some port of this Mac: the text for a path, or 404.
func program(_ texts: [String: String]) async throws -> URL {
  let to = NWParameters.tcp; to.requiredLocalEndpoint = .hostPort(host: "127.0.0.1", port: .any); let it = try NWListener(using: to)
  it.newConnectionHandler = { c in c.start(queue: .global()); c.receive(minimumIncompleteLength: 1, maximumLength: 65536) { data, _, _, _ in
    let path = String(decoding: data ?? Data(), as: UTF8.self).split(separator: " ").dropFirst().first.map(String.init) ?? "", text = texts[path]
    c.send(content: Data("HTTP/1.1 \(text == nil ? "404 Not Found" : "200 OK")\r\nContent-Length: \((text ?? "").utf8.count)\r\nConnection: close\r\n\r\n\(text ?? "")".utf8), completion: .contentProcessed { _ in c.cancel() })
  } }
  it.start(queue: .global()); while it.port == nil || it.port == .any { try await Task.sleep(for: .milliseconds(5)) }; return URL(string: "http://127.0.0.1:\(it.port!.rawValue)/")!
}

@MainActor final class Mac {
  let all = macs.appending(path: UUID().uuidString)
  var steam: URL { all.appending(path: "Steam") }
  var home: URL { all.appending(path: "Support/FM27 Access") }
  var contents: URL { all.appending(path: "FM27 Access.app/Contents") }
  var disk: URL { all.appending(path: "Other Disk/Steam Games") }
  var game: URL { disk.appending(path: "steamapps/common/Football Manager 27/fm.app/Contents") }
  var run: URL { home.appending(path: "run") }
  var programs = ["/x/steam_osx"], opened = 0, said: [String] = [], up: () -> Bool = { false }
  lazy var it: Setup = {
    var s = Setup(steam: steam, home: home, contents: contents); s.programs = { self.programs }; s.openSteam = { self.opened += 1 }; s.pageUp = { self.up() }; s.wait = 30; s.extra = ["PRETEND": self.all.path]; return s
  }()

  init() throws {
    try put("\"libraryfolders\" { \"0\" { \"path\"\t\t\"\(steam.path)\" } \"1\" { \"path\"\t\t\"\(disk.path)\" } }", steam.appending(path: "steamapps/libraryfolders.vdf")); try entry("4")
    for (part, what) in [("Info.plist", "<plist version=\"1.0\"><dict><key>CFBundleExecutable</key><string>Football Manager 27</string><key>CFBundleIdentifier</key><string>pretend.game</string><key>CFBundleShortVersionString</key><string>27.2.1.5</string></dict></plist>"), ("Frameworks/GameAssembly.dylib", "code 1"),
      ("PlugIns/x", "x"), ("Resources/Data/il2cpp_data/Metadata/global-metadata.dat", "names 1")] { try put(what, game.appending(path: part)) }
    try files.createDirectory(at: game.appending(path: "MacOS"), withIntermediateDirectories: true); try files.copyItem(at: parts.appending(path: "game"), to: game.appending(path: "MacOS/Football Manager 27"))
    for part in ["BepInEx/core/loader.dll", "BepInEx/plugins/FM27Access/mod.dll", "BepInEx/config/BepInEx.cfg", "dotnet/System.dll"] { try put(part, contents.appending(path: "Resources/Loader/\(part)")) }
    try put("1", contents.appending(path: "Resources/Loader/made.txt")); try put("[]", contents.appending(path: "Resources/required-api.json")); try files.copyItem(at: rules, to: contents.appending(path: "Resources/launcher.plist"))
    try files.createDirectory(at: contents.appending(path: "Frameworks"), withIntermediateDirectories: true); for l in ["libdoorstop", "libdobby", "libcoreclr"] { try files.copyItem(at: parts.appending(path: "library"), to: contents.appending(path: "Frameworks/\(l).dylib")) }
    try put("<plist version=\"1.0\"><dict><key>CFBundleShortVersionString</key><string>0.9.0</string><key>CFBundleVersion</key><string>41</string></dict></plist>", contents.appending(path: "Info.plist")); try helper("exit 0")
  }

  func put(_ text: String, _ to: URL) throws { try files.createDirectory(at: to.deletingLastPathComponent(), withIntermediateDirectories: true); try text.write(to: to, atomically: false, encoding: .utf8) }
  func entry(_ state: String) throws { try put("\"AppState\" { \"appid\"\t\t\"4530370\" \"StateFlags\"\t\t\"\(state)\" \"installdir\"\t\t\"Football Manager 27\" }", disk.appending(path: "steamapps/appmanifest_4530370.acf")) }
  // Stands in for the program that makes the helper files. It counts how often it ran.
  func helper(_ then: String) throws {
    let at = contents.appending(path: "MacOS/prepare"); try put("#!/bin/bash\necho \"$1|$2\" >> '\(all.path)/helped'; [ -L \"$1/GameAssembly.dylib\" ] || exit 9; mkdir -p \"$1/BepInEx/interop\" \"$1/BepInEx/unity-libs\"; echo made > \"$1/BepInEx/interop/a.dll\"; echo got > \"$1/BepInEx/unity-libs/u.dll\"; \(then)\n", at); chmod(at.path, 0o755)
  }
  func text(_ at: URL) -> String { (try? String(contentsOf: at, encoding: .utf8)) ?? "nothing there" }
  var helped: Int { text(all.appending(path: "helped")).split(separator: "\n").filter { $0.contains("|") }.count }
  func list(_ of: URL) -> [String] { (files.enumerator(atPath: of.path)?.allObjects as? [String] ?? []).sorted() }

  // Starts the game, whose page answers as soon as it runs, and gives back how it was started.
  func play() async throws -> [String] {
    let started = all.appending(path: "started"); try? files.removeItem(at: started); up = { files.fileExists(atPath: started.path) }
    try await it.start { self.said.append($0) }; let how = text(started).split(separator: "\n").map(String.init); try put("", all.appending(path: "end")); try await Task.sleep(for: .milliseconds(60)); try? files.removeItem(at: all.appending(path: "end")); up = { false }; return how
  }
  func problem() async throws -> Problem { do { try await it.start { self.said.append($0) } } catch let p as Problem { return p }; throw Failed(why: "no problem was told") }
}

@MainActor let tests: [(String, () async throws -> Void)] = [
  ("puts everything in its place and starts the copy of the launcher with the mod", {
    let m = try Mac(), before = m.list(m.steam) + m.list(m.disk), how = try await m.play(), r = m.run.path; try same(m.list(m.steam) + m.list(m.disk), before, "Steam's folders")
    for part in ["BepInEx/core/loader.dll", "BepInEx/plugins/FM27Access/mod.dll", "BepInEx/config/BepInEx.cfg", "dotnet/System.dll", "libdoorstop.dylib", "BepInEx/core/libdobby.dylib", "dotnet/libcoreclr.dylib", "BepInEx/interop/a.dll", "fm.app/Contents/Info.plist"] { try same(files.fileExists(atPath: "\(r)/\(part)"), true, part) }
    for (link, to) in [("Data", "Resources/Data"), ("GameAssembly.dylib", "Frameworks/GameAssembly.dylib"), ("fm.app/Contents/Frameworks", "Frameworks"), ("fm.app/Contents/PlugIns", "PlugIns"), ("fm.app/Contents/Resources", "Resources")] { try same(try files.destinationOfSymbolicLink(atPath: "\(r)/\(link)"), m.game.appending(path: to).path, link) }
    try same(m.text(m.run.appending(path: "steam_appid.txt")).trimmingCharacters(in: .whitespacesAndNewlines), "4530370", "the game's number")
    try same(how.first?.hasSuffix(r), true, "started in its folder"); for want in ["word=\(r)/fm.app/Contents/MacOS/Football Manager 27", "word=-logFile", "word=\(m.home.path)/logs/Player.log", "DOORSTOP_ENABLED=1", "DOORSTOP_IGNORE_DISABLED_ENV=0", "DOORSTOP_TARGET_ASSEMBLY=\(r)/BepInEx/core/BepInEx.Unity.IL2CPP.dll",
      "DOORSTOP_CLR_RUNTIME_CORECLR_PATH=\(r)/dotnet/libcoreclr.dylib", "DOORSTOP_CLR_CORLIB_DIR=\(r)/dotnet", "BEPINEX_GAME_ASSEMBLY_PATH=\(r)/fm.app/Contents/Frameworks/GameAssembly.dylib", "BEPINEX_FAIL_FAST=", "BEPINEX_PRELOADER_LOG=\(m.home.path)/logs/Loader-error.log",
      "SteamAppId=4530370", "SteamGameId=4530370", "SteamOverlayGameId=4530370", "DYLD_LIBRARY_PATH=\(r)/dotnet", "DYLD_INSERT_LIBRARIES=\(r)/libdoorstop.dylib"] { try same(how.contains(want), true, "started with \(want)") }
  }),
  ("the copy of the launcher may do what the mod needs, and the player hears what is going on", {
    let m = try Mac(), copy = m.run.appending(path: "fm.app").path; _ = try await m.play()
    func codesign(_ words: String...) throws -> (Int32, String) {
      let p = Process(), out = Pipe(); p.executableURL = URL(filePath: "/usr/bin/codesign"); p.arguments = words + [copy]; p.standardOutput = out; p.standardError = FileHandle.nullDevice
      try p.run(); let said = String(decoding: out.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self); p.waitUntilExit(); return (p.terminationStatus, said)
    }
    try same(codesign("--verify").0, 0, "its signature is intact")
    let may = try codesign("-d", "--entitlements", "-", "--xml").1; for right in ["allow-dyld-environment-variables", "allow-jit", "disable-library-validation"] { try same(may.contains("com.apple.security.cs.\(right)"), true, right) }
    try same(m.said.count, 2, "times told"); try same(m.said[0].contains("only happens"), true, "told about the first time"); try same(m.said[1], "Football Manager is starting. This takes about a minute.", "told about the start")
  }),
  ("does the long part only once", {
    let m = try Mac(); _ = try await m.play(); m.said = []; _ = try await m.play(); try same(m.helped, 1, "times made"); try same(m.said.count, 1, "times told")
  }),
  ("does it again after an update of the game, of this app, or when the game was moved", {
    let m = try Mac(); _ = try await m.play(); try m.put("code 2 is longer", m.game.appending(path: "Frameworks/GameAssembly.dylib")); _ = try await m.play(); try same(m.helped, 2, "after new code")
    try m.put("names 2 are longer", m.game.appending(path: "Resources/Data/il2cpp_data/Metadata/global-metadata.dat")); _ = try await m.play(); try same(m.helped, 3, "after new names")
    try m.put("2", m.contents.appending(path: "Resources/Loader/made.txt")); try files.removeItem(at: m.contents.appending(path: "Resources/Loader/BepInEx/plugins/FM27Access/mod.dll")); try m.put("new", m.contents.appending(path: "Resources/Loader/BepInEx/plugins/FM27Access/new.dll")); _ = try await m.play()
    try same(m.helped, 4, "after a new app"); try same(m.list(m.run.appending(path: "BepInEx/plugins/FM27Access")), ["new.dll"], "the mod's files")
    try files.moveItem(at: m.disk.appending(path: "steamapps"), to: m.steam.appending(path: "moved")); try files.removeItem(at: m.steam.appending(path: "steamapps")); try files.moveItem(at: m.steam.appending(path: "moved"), to: m.steam.appending(path: "steamapps"))
    _ = try await m.play(); try same(try files.destinationOfSymbolicLink(atPath: m.run.appending(path: "Data").path), m.steam.appending(path: "steamapps/common/Football Manager 27/fm.app/Contents/Resources/Data").path, "after a move")
  }),
  ("keeps the player's bookmarks and sound settings, and what was downloaded", {
    let m = try Mac(); _ = try await m.play(); let mod = m.run.appending(path: "BepInEx/plugins/FM27Access"); try m.put("mine", mod.appending(path: "bookmarks.json")); try m.put("loud", mod.appending(path: "soundsettings.json"))
    try m.helper("[ \"$(cat \"$1/BepInEx/unity-libs/u.dll\")\" = got ] || exit 8"); try m.put("2", m.contents.appending(path: "Resources/Loader/made.txt")); _ = try await m.play(); try same([m.helped, 2], [2, 2], "times made")
    try same([m.text(mod.appending(path: "bookmarks.json")), m.text(mod.appending(path: "soundsettings.json"))], ["mine", "loud"], "settings")
  }),
  ("the settings are there at every moment of an update, also when the old files cannot be deleted", {
    let m = try Mac(); _ = try await m.play(); let mine = m.run.appending(path: "BepInEx/plugins/FM27Access/bookmarks.json"); try m.put("mine", mine); try m.put("2", m.contents.appending(path: "Resources/Loader/made.txt"))
    let watch = Watch(mine); _ = try await m.play(); watch.on = false; try same(watch.looks > 1000, true, "looked often enough"); try same(watch.misses, 0, "times they were gone"); try same(m.text(mine), "mine", "settings"); try same(files.fileExists(atPath: m.home.appending(path: "new").path), false, "left the old files behind")
    let stuck = "dotnet/System.dll"; chflags(m.run.appending(path: stuck).path, UInt32(UF_IMMUTABLE)); try m.put("3", m.contents.appending(path: "Resources/Loader/made.txt")); defer { for old in ["run", "new"] { chflags(m.home.appending(path: "\(old)/\(stuck)").path, 0) } }
    _ = try await m.play(); try same([m.text(mine), m.text(m.run.appending(path: "ready.txt")).prefix(1).description], ["mine", "3"], "settings and version, with a file that cannot be deleted")
  }),
  ("a failure leaves the settings alone, and the next start tries again", {
    let m = try Mac(); _ = try await m.play(); let mine = m.run.appending(path: "BepInEx/plugins/FM27Access/bookmarks.json"); try m.put("mine", mine); try m.put("2", m.contents.appending(path: "Resources/Loader/made.txt")); try m.helper("exit 1")
    let p = try await m.problem(); try same(p.button, "Report a Problem", "button"); try same(p.opens, m.it.report, "its page"); try same(m.text(mine), "mine", "settings"); try m.helper("exit 0"); _ = try await m.play(); try same(m.text(mine), "mine", "settings after that"); try same(m.helped, 3, "times made")
  }),
  ("says so when the mod does not fit this version of the game, or the internet is missing", {
    let m = try Mac(); try m.helper("exit 2"); var p = try await m.problem(); try same(p.title.contains("doesn't fit"), true, "title: \(p.title)"); try same(p.button, "Look for a New Version", "button"); try same(p.opens?.absoluteString, Setup.site + "/releases", "its page"); try same(files.fileExists(atPath: m.all.appending(path: "started").path), false, "started")
    try m.helper("exit 3"); p = try await m.problem(); try same(p.title.contains("download") && p.text.contains("internet"), true, "told: \(p.title) \(p.text)"); try same(p.button, "Try Again", "button"); try same(p.opens, nil, "a page")
    try m.helper("exec sleep 30"); m.it.limit = 0.3; let since = Date(); p = try await m.problem(); try same(p.title.contains("download") && -since.timeIntervalSinceNow < 5, true, "a download that hangs: \(p.title), after \(-since.timeIntervalSinceNow) seconds")
  }),
  ("says so when the game is not there or Steam still works on it", {
    let m = try Mac(); for state in ["6", "1026", "2"] { try m.entry(state); let p = try await m.problem(); try same(p.title.contains("Steam"), true, "title: \(p.title)"); try same(p.button, "Try Again", "button") }
    try m.entry("4"); try files.removeItem(at: m.game.appending(path: "Frameworks")); try same(try await m.problem().button, "Try Again", "button without all files")
    try files.removeItem(at: m.disk); let p = try await m.problem(); try same(p.title.contains("isn't on this Mac"), true, "title: \(p.title)"); try same(p.button, nil, "button"); try same(m.opened, 0, "opened Steam")
  }),
  ("opens Steam when it is closed, and goes on when the player says so", {
    let m = try Mac(); m.programs = []; let p = try await m.problem(); try same(p.button, "Start Game", "button"); try same([m.opened, m.helped], [1, 0], "opened Steam, made the files"); m.programs = ["/x/steam_osx"]; _ = try await m.play(); try same(m.opened, 1, "opened Steam")
  }),
  ("opens Steam when it is closed, also when Steam still has to update the game", {
    let m = try Mac(); m.programs = []; try m.entry("1026"); try same(try await m.problem().button, "Start Game", "button"); try same(m.opened, 1, "opened Steam")
    m.programs = ["/x/steam_osx"]; try same(try await m.problem().title.contains("hasn't finished"), true, "then it waits for Steam"); try same(m.opened, 1, "opened Steam")
  }),
  ("waits for a game that is just starting, and starts a new one when that one closes", {
    let m = try Mac(), copy = m.run.appending(path: "fm.app/Contents/MacOS/Football Manager 27").path; m.programs.append(copy); let start = Task { try await m.play() }
    try await until("a word about it") { m.said.count == 1 }; try same(m.said[0], "Football Manager is open. The mod is still loading.", "told"); try same(files.fileExists(atPath: m.all.appending(path: "started").path), false, "started a second one")
    m.programs.removeLast(); try same(try await start.value.contains("word=\(copy)"), true, "started a new one")
  }),
  ("only takes the mod's own page for the mod", {
    try same(await Setup.page(try await program(["/": "another program"])), false, "another program"); try same(await Setup.page(try await program(["/": "x", "/health": "{\"status\":\"ok\"}"])), false, "another program with a health page")
    try same(await Setup.page(try await program(["/health": "{\"pid\":7}"])), false, "the mod before its page is there"); try same(await Setup.page(try await program(["/": "page", "/health": "{\"pid\":7,\"protocol\":1}"])), true, "the mod")
  }),
  ("leaves a game alone that is open without the mod, and goes to one that has it", {
    let m = try Mac(); m.programs.append(m.game.appending(path: "MacOS/Football Manager 27").path); let p = try await m.problem(); try same(p.title.contains("already open"), true, "title: \(p.title)"); try same(p.button, "Try Again", "button")
    m.programs = [m.run.appending(path: "fm.app/Contents/MacOS/Football Manager 27").path]; var asked = 0; m.up = { asked += 1; return asked > 2 }; try await m.it.start { m.said.append($0) }; try same(files.fileExists(atPath: m.all.appending(path: "started").path), false, "started a second one"); try same(m.helped, 0, "made the files")
    m.programs = []; m.up = { true }; try await m.it.start { m.said.append($0) }; try same(m.opened, 0, "opened Steam although the page was there")
  }),
  ("says so when the game closes too early or never gets ready", {
    let m = try Mac(); try m.put("", m.all.appending(path: "ends-early")); var p = try await m.problem(); try same(p.title.contains("closed") && p.opens == m.it.report, true, "told that it closed"); let closed = try files.attributesOfItem(atPath: m.all.appending(path: "started").path)[.modificationDate] as! Date; try same(Date().timeIntervalSince(closed) < 2, true, "at once")
    try files.removeItem(at: m.all.appending(path: "ends-early")); m.it.wait = 2; p = try await m.problem(); try same(p.title.contains("didn't get ready") && p.opens == m.it.report, true, "told that it takes too long"); try m.put("", m.all.appending(path: "end"))
  }),
  ("what nobody expected is told as well, and the report has the versions in it", {
    let m = try Mac(); try m.put("in the way", m.home); let p = try await m.problem(); try same(p.opens, m.it.report, "its page"); try same(p.text.contains("FM27 Access"), true, "text: \(p.text)")
    let asked = URLComponents(url: m.it.report, resolvingAgainstBaseURL: false)!.queryItems!, v = ProcessInfo.processInfo.operatingSystemVersion; try same(m.it.report.absoluteString.hasPrefix(Setup.site + "/issues/new?"), true, "address")
    for (name, value) in [("template", "01-bug-report.yml"), ("macos-version", "\(v.majorVersion).\(v.minorVersion)"), ("game-version", "27.2.1.5"), ("mod-version", "0.9.0 (41)")] { try same(asked.first { $0.name == name }?.value?.hasPrefix(value), true, name) }
    try files.removeItem(at: m.disk); try same(URLComponents(url: m.it.report, resolvingAgainstBaseURL: false)!.queryItems!.contains { $0.name == "game-version" }, false, "the version of a game that is not there")
  }),
  ("a start that is given up leaves nothing running", {
    let m = try Mac(); try m.helper("echo $$ > '\(m.all.path)/worker'; exec sleep 30"); let it = m.it, start = Task { try await it.start { _ in } }, worker = m.all.appending(path: "worker")
    while Int32(m.text(worker).trimmingCharacters(in: .whitespacesAndNewlines)) == nil { try await Task.sleep(for: .milliseconds(10)) }; let pid = Int32(m.text(worker).trimmingCharacters(in: .whitespacesAndNewlines))!; start.cancel()
    for _ in 0..<100 where kill(pid, 0) == 0 { try await Task.sleep(for: .milliseconds(20)) }; try same(kill(pid, 0) == 0, false, "still runs")
  }),
  ("takes the browser's mark off its own copies only", {
    let m = try Mac(), mark = Array("0083;0;Safari;".utf8), marked = { (u: URL) in getxattr(u.path, "com.apple.quarantine", nil, 0, 0, 0) >= 0 }, app = m.contents.appending(path: "Frameworks/libcoreclr.dylib"), mine = m.contents.appending(path: "Resources/Loader/BepInEx/core/loader.dll")
    for f in [app, mine, m.contents.appending(path: "Resources/Loader")] { setxattr(f.path, "com.apple.quarantine", mark, mark.count, 0, 0) }; _ = try await m.play(); try same([app, mine].map(marked), [true, true], "the app's files"); let copies = [m.run] + ["dotnet/libcoreclr.dylib", "BepInEx/core/loader.dll"].map { m.run.appending(path: $0) }; try same(copies.map { files.fileExists(atPath: $0.path) && !marked($0) }, [true, true, true], "the copies are there without it")
  }),
  ("collects the logs in one folder and keeps those of the time before", {
    let m = try Mac(); _ = try await m.play(); let log = m.run.appending(path: "BepInEx/LogOutput.log"); try m.put("first", log); try m.put("game first", m.home.appending(path: "logs/Player.log")); _ = try await m.play(); try m.put("second", log)
    try same(m.text(try m.it.logs().appending(path: "Mod.log")), "second", "the newest"); try same(m.text(m.home.appending(path: "logs/Mod before.log")), "first", "the one before"); try same(m.text(m.home.appending(path: "logs/Player before.log")), "game first", "the game's one before")
  }),
]

@main struct Run {
  static func main() async {
    let only = CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "", some = await MainActor.run { tests.filter { only.isEmpty || $0.0.contains(only) } }; var failed = 0
    await withTaskGroup(of: String?.self) { g in for t in some { g.addTask { @MainActor in do { try await t.1(); return nil } catch { return "FAILED \(t.0)\n       \((error as? Failed)?.why ?? "\(error)")" } } }; for await r in g { if let r { failed += 1; print(r) } } }
    try? files.removeItem(at: macs); print("\(some.count - failed) of \(some.count) passed"); exit(failed == 0 ? 0 : 1)
  }
}
