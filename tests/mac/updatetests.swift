// Tests how the app gets its new version (mac/Update.swift), with a pretend GitHub and pretend apps. update.sh runs them.
import Foundation
import Network

struct Failed: Error { let why: String }
func same<T: Equatable>(_ got: T, _ want: T, _ what: String) throws { if got != want { throw Failed(why: "\(what): expected \(want), got \(got)") } }
let files = FileManager.default, all = files.temporaryDirectory.appending(path: "fm27 update \(UUID().uuidString)").resolvingSymlinksInPath()   // everything the tests make, deleted at the end

// The pretend GitHub. It answers with a file, with 404, or not at all, and can send a file slowly or stop in the middle.
final class GitHub: @unchecked Sendable {
  var has: [String: Data] = [:], asked: [String] = [], silent = false, pieces = 1, pause = 0.0, stops = false; let it: NWListener
  init() async throws {
    let to = NWParameters.tcp; to.requiredLocalEndpoint = .hostPort(host: "127.0.0.1", port: .any); it = try NWListener(using: to)
    it.newConnectionHandler = { c in c.start(queue: .global()); c.receive(minimumIncompleteLength: 1, maximumLength: 65536) { data, _, _, _ in
      let path = String(decoding: data ?? Data(), as: UTF8.self).split(separator: " ").dropFirst().first.map(String.init) ?? ""; self.asked.append(path); if self.silent { return }
      guard let body = self.has[path] else { c.send(content: Data("HTTP/1.1 404 Not Found\r\nContent-Length: 0\r\nConnection: close\r\n\r\n".utf8), completion: .contentProcessed { _ in c.cancel() }); return }
      c.send(content: Data("HTTP/1.1 200 OK\r\nContent-Length: \(body.count)\r\nConnection: close\r\n\r\n".utf8), completion: .idempotent); let big = path.hasSuffix(".zip"), size = big ? body.count / self.pieces + 1 : body.count
      func more(_ from: Int) {
        if from >= body.count { return c.cancel() }; if big, self.stops, from > 0 { return }
        c.send(content: body[from..<min(from + size, body.count)], completion: .contentProcessed { _ in DispatchQueue.global().asyncAfter(deadline: .now() + (big ? self.pause : 0)) { more(from + size) } })
      }
      more(0)
    } }
    it.start(queue: .global()); while it.port == nil || it.port == .any { try await Task.sleep(for: .milliseconds(5)) }
  }
  var address: String { "http://127.0.0.1:\(it.port!.rawValue)" }
  // What GitHub says about the newest version.
  func newest(_ tag: String, _ names: [String] = ["Notes.txt", "FM27-Access-Mac-new.zip"]) { has["/latest"] = Data("{\"tag_name\":\"\(tag)\",\"name\":\"x\",\"assets\":[\(names.map { "{\"name\":\"\($0)\",\"size\":1,\"browser_download_url\":\"\(address)/\($0)\"}" }.joined(separator: ","))]}".utf8) }
}

@discardableResult func run(_ program: String, _ words: String...) throws -> Int32 {
  let p = Process(); p.executableURL = URL(filePath: program); p.arguments = words; p.standardOutput = FileHandle.nullDevice; p.standardError = FileHandle.nullDevice; try p.run(); p.waitUntilExit(); return p.terminationStatus
}

// A pretend app with a signature and a library. Which apps count as made by the same maker is part of it, as in one that is signed with an Apple Developer account.
func app(_ version: String, maker: String = "me", needs: String = "15.0", at: URL) throws {
  try? files.removeItem(at: at); try files.createDirectory(at: at.appending(path: "Contents/MacOS"), withIntermediateDirectories: true); for f in ["Resources", "Frameworks"] { try files.createDirectory(at: at.appending(path: "Contents/" + f), withIntermediateDirectories: true) }
  try files.copyItem(at: URL(filePath: "/usr/bin/true"), to: at.appending(path: "Contents/MacOS/x")); try "this is \(version)".write(to: at.appending(path: "Contents/Resources/word.txt"), atomically: false, encoding: .utf8)
  let library = at.appending(path: "Contents/Frameworks/x.dylib"); try files.copyItem(at: URL(filePath: "/usr/bin/true"), to: library); try same(run("/usr/bin/codesign", "-f", "-s", "-", library.path), 0, "signed a pretend library")
  try "<plist version=\"1.0\"><dict><key>CFBundleExecutable</key><string>x</string><key>CFBundleIdentifier</key><string>pretend.app</string><key>CFBundlePackageType</key><string>APPL</string><key>Maker</key><string>\(maker)</string><key>CFBundleShortVersionString</key><string>\(version)</string><key>LSMinimumSystemVersion</key><string>\(needs)</string></dict></plist>".write(to: at.appending(path: "Contents/Info.plist"), atomically: false, encoding: .utf8)
  try same(run("/usr/bin/codesign", "-f", "-s", "-", "-r=designated => identifier \"pretend.app\" and info [Maker] = \"\(maker)\"", at.path), 0, "signed a pretend app")
}

// Keeps what the updater wants to remember, without a file in the player's Library.
final class Memory: UserDefaults, @unchecked Sendable { var all: [String: Any] = [:]; override func set(_ v: Any?, forKey k: String) { all[k] = v }; override func dictionary(forKey k: String) -> [String: Any]? { all[k] as? [String: Any] } }

@MainActor final class Mac {
  let place = all.appending(path: UUID().uuidString), github: GitHub; var said: [String] = [], skips: [Bool] = [], opened: [String] = [], opens = true, yes = true, questions: [Problem] = [], before: [[String]] = []   // what was asked of GitHub before each question
  var mine: URL { place.appending(path: "Applications/FM27 Access.app") }
  var logs: URL { place.appending(path: "logs") }
  lazy var it: Update = { var u = Update(app: mine, page: URL(string: github.address + "/latest")!, logs: logs) { app in await MainActor.run { self.opened.append(self.word(app)) }; if !(await self.opens) { throw CocoaError(.executableLoad) } }; u.wait = 1; u.silence = 2; u.memory = Memory(); return u }()
  init(_ version: String = "0.9.0") async throws { github = try await GitHub(); try app(version, at: mine) }
  // Puts a new version on the pretend GitHub, packed as mac/release.sh does it.
  func release(_ version: String, inside: String? = nil, maker: String = "me", needs: String = "15.0", change: (URL) throws -> Void = { _ in }) throws {
    let new = place.appending(path: "made/FM27 Access.app"), zip = place.appending(path: "made/x.zip"); try app(inside ?? version, maker: maker, needs: needs, at: new); try change(new); try? files.removeItem(at: zip); try run("/usr/bin/ditto", "-c", "-k", "--keepParent", new.path, zip.path)
    github.has["/FM27-Access-Mac-new.zip"] = try Data(contentsOf: zip); github.newest("mac-v\(version)")
  }
  func word(_ app: URL) -> String { (try? String(contentsOf: app.appending(path: "Contents/Resources/word.txt"), encoding: .utf8)) ?? "nothing there" }
  func look() async throws(Problem) -> Bool { try await it.run({ self.said.append($0); self.skips.append($1) }, { self.questions.append($0); self.before.append(self.github.asked); return self.yes }) }
  func problem() async throws -> Problem { do { _ = try await look() } catch { return error }; throw Failed(why: "no problem was told, said: \(said)") }
  // The old app is as it was, and nothing was opened.
  func untouched(_ what: String) throws { try same(word(mine), "this is 0.9.0", "\(what): the app"); try same(run("/usr/bin/codesign", "--verify", "--strict", mine.path), 0, "\(what): its signature"); try same(try files.contentsOfDirectory(atPath: mine.deletingLastPathComponent().path), ["FM27 Access.app"], "\(what): beside it") }
}

@MainActor let tests: [(String, () async throws -> Void)] = [
  ("puts a new version in the place of this one and opens it", {
    let m = try await Mac(); try m.release("0.9.1"); let old = Darwin.open(m.mine.appending(path: "Contents/Resources/word.txt").path, O_RDONLY); defer { close(old) }; try same(try await m.look(), true, "done"); try same(m.word(m.mine), "this is 0.9.1", "the app");
    var file = stat(); fstat(old, &file); try same(file.st_nlink, 0, "the old one is still on the disk, times"); try same(m.opened, ["this is 0.9.1"], "opened"); try same(m.github.asked, ["/latest", "/FM27-Access-Mac-new.zip"], "asked of GitHub")
    try same(run("/usr/bin/codesign", "--verify", "--strict", m.mine.path), 0, "its signature"); try same(try files.contentsOfDirectory(atPath: m.mine.deletingLastPathComponent().path), ["FM27 Access.app"], "beside it")
    try same(m.said.count, 2, "times told: \(m.said)"); try same(m.said[1].contains("0.9.1") && m.said[1].contains("restarts"), true, "told what is going on: \(m.said[1])")
  }),
  ("asks the player before it downloads anything, and changes nothing after a no", {
    let m = try await Mac(); try m.release("0.9.1"); m.yes = false; try same(try await m.look(), false, "after a no"); try same(m.questions.count, 1, "questions"); let q = m.questions[0]; try same(q.buttons, ["Update", "Not Now"], "buttons"); try same(q.opens, nil, "opens a page")
    try same(q.title, "There's a new version of FM27 Access", "title"); try same(q.text, "Version 0.9.1 is out. You have 0.9.0. If you update, the app downloads it and restarts.", "text"); try same(m.github.asked, ["/latest"], "asked of GitHub"); try same(m.said, ["Looking for a new version of FM27 Access."], "told"); try m.untouched("after a no"); try same(m.opened, [], "opened")
    m.github.asked = []; m.yes = true; try same(try await m.look(), true, "after a yes the next time"); try same(m.before, [["/latest"], ["/latest"]], "asked of GitHub before the questions"); try same(m.word(m.mine), "this is 0.9.1", "the app"); try same(m.opened, ["this is 0.9.1"], "opened")
  }),
  ("leaves this one alone when it is the newest", {
    for (mine, newest) in [("0.9.0", "mac-v0.9.0"), ("0.9.0.1", "mac-v0.9.0"), ("0.10.0", "mac-v0.9.9"), ("1.0", "mac-v0.99.12")] { let m = try await Mac(mine); m.github.newest(newest); try same(try await m.look(), false, "\(newest) over \(mine)"); try same([m.github.asked.count, m.said.count, m.opened.count, m.questions.count], [1, 1, 0, 0], "asked, told, opened, questions with \(newest)") }
  }),
  ("knows which version is newer", {
    for (mine, newest) in [("0.9.0", "0.9.0.1"), ("0.9.0.1", "0.9.0.2"), ("0.9.0.9", "0.9.0.10"), ("0.9.0.2", "0.9.1"), ("0.9.1", "0.10.0"), ("0.10.0", "1.0")] { let m = try await Mac(mine); try m.release(newest); try same(try await m.look(), true, "\(newest) over \(mine)"); try same(m.word(m.mine), "this is \(newest)", "the app") }
  }),
  ("lets the game start when GitHub is not there, says nothing useful or takes too long", {
    let m = try await Mac(); try same(try await m.look(), false, "without a page"); for nonsense in ["<html>Sign in to this network</html>", "{\"message\":\"API rate limit exceeded\"}", "{\"tag_name\":\"nightly\",\"assets\":[]}"] { m.github.has["/latest"] = Data(nonsense.utf8); try same(try await m.look(), false, nonsense) }
    m.github.newest("mac-v0.9.1", ["Notes.txt"]); try same(try await m.look(), false, "a new version without the app"); m.github.silent = true; let since = Date(); try same(try await m.look(), false, "without an answer"); try same(-since.timeIntervalSinceNow < 2, true, "gave up after \(-since.timeIntervalSinceNow) s")
    var gone = Update(app: m.mine, page: URL(string: "http://127.0.0.1:9/latest")!, logs: m.logs) { _ in }; gone.wait = 1; try same(try await gone.run({ _, _ in }, { _ in true }), false, "with nobody there"); try m.untouched("after that")
  }),
  ("only takes an app from the same maker that nobody changed", {
    let m = try await Mac(); try m.release("0.9.1", maker: "somebody else"); let p = try await m.problem(); try same(p.buttons, ["Open the Download Page", "Play Now"], "buttons"); try same(p.opens?.absoluteString, Setup.site + "/releases/latest", "its page"); try same(p.text.contains("0.9.1"), true, "names the version: \(p.text)"); try m.untouched("from somebody else")
    try m.release("0.9.1") { try "changed".write(to: $0.appending(path: "Contents/Resources/word.txt"), atomically: false, encoding: .utf8) }; _ = try await m.problem(); try m.untouched("changed after it was signed")
    let library = "Contents/Frameworks/x.dylib"; try m.release("0.9.1") { let f = try FileHandle(forUpdating: $0.appending(path: library)); try f.seek(toOffset: 20000); try f.write(contentsOf: Data([1, 2, 3])); try f.close() }; _ = try await m.problem(); try m.untouched("with a changed library")
    try m.release("0.9.1") { try same(run("/usr/bin/codesign", "-f", "-s", "-", "-i", "other", $0.appending(path: library).path), 0, "signed another library") }; _ = try await m.problem(); try m.untouched("with another library")
    try m.release("0.9.1") { try "more".write(to: $0.appending(path: "more.txt"), atomically: false, encoding: .utf8) }; _ = try await m.problem(); try m.untouched("with something more in it")
    try m.release("0.9.1") { try same(run("/usr/bin/codesign", "--remove-signature", $0.appending(path: "Contents/MacOS/x").path), 0, "took the signature off"); try files.removeItem(at: $0.appending(path: "Contents/_CodeSignature")) }; _ = try await m.problem(); try m.untouched("without a signature"); try same(m.opened, [], "opened")
  }),
  // Otherwise the app would get it again and again.
  ("says once that a new version needs a newer macOS, and does not get it again until macOS or the version is another", {
    let m = try await Mac(); try m.release("0.9.1", needs: "99.1"); let p = try await m.problem(); try same(p.text.contains("0.9.1") && p.text.contains("macOS 99.1"), true, "told: \(p.text)"); try same(p.buttons, ["Play Now"], "buttons"); try m.untouched("too new"); try same(m.opened, [], "opened")
    m.github.asked = []; try same(try await m.look(), false, "the next time"); try same(m.github.asked, ["/latest"], "asked of GitHub the next time"); try same(m.questions.count, 1, "questions"); m.it.memory.set(["0.9.1": "15.0"], forKey: "needs"); _ = try await m.problem(); try same(m.github.asked.count, 3, "asked of GitHub with a newer macOS")
    let v = ProcessInfo.processInfo.operatingSystemVersion; try m.release("0.9.2", needs: "\(v.majorVersion).\(v.minorVersion)"); try same(try await m.look(), true, "one that needs this macOS"); try same(m.word(m.mine), "this is 0.9.2", "the app")
  }),
  ("stops when the player would rather play", {
    let m = try await Mac(); try m.release("0.9.1"); m.github.pieces = 40; m.github.pause = 0.1; let t = Task { do { return try await m.look() ? "updated" : "went on" } catch { return "told: \(error)" } }; while m.github.asked.count < 2 { try await Task.sleep(for: .milliseconds(20)) }
    try await Task.sleep(for: .milliseconds(300)); let since = Date(); t.cancel(); try same(await t.value, "went on", "after Play Now"); try same(-since.timeIntervalSinceNow < 0.5, true, "it took \(-since.timeIntervalSinceNow) s"); try m.untouched("after that"); try same(m.opened, [], "opened"); try same(m.skips, [false, true], "could go on while it: \(m.said)")
  }),
  ("does not take a file with another version in it than GitHub says", { let m = try await Mac(); try m.release("0.9.2", inside: "0.9.1"); _ = try await m.problem(); try m.untouched("with another version"); try same(m.opened, [], "opened") }),
  ("a download that fails, breaks off or hangs changes nothing, and the reason is written down", {
    let m = try await Mac(); try m.release("0.9.1"); let good = m.github.has["/FM27-Access-Mac-new.zip"]!; m.github.has["/FM27-Access-Mac-new.zip"] = nil; _ = try await m.problem(); try m.untouched("not there"); try same((try String(contentsOf: m.logs.appending(path: "Update.log"), encoding: .utf8)).contains("404"), true, "written down")
    m.github.has["/FM27-Access-Mac-new.zip"] = Data("not a zip".utf8); _ = try await m.problem(); try m.untouched("something else"); m.github.has["/FM27-Access-Mac-new.zip"] = good; m.github.pieces = 3; m.github.stops = true; m.it.silence = 1
    let since = Date(); _ = try await m.problem(); try same(-since.timeIntervalSinceNow < 4, true, "gave up after \(-since.timeIntervalSinceNow) s"); try m.untouched("in the middle"); try same(m.opened, [], "opened")
  }),
  ("lets a slow download take its time, and says how far it is", {
    let m = try await Mac(); try m.release("0.9.1"); m.github.pieces = 12; m.github.pause = 0.25; m.it.silence = 1; m.it.pause = 0.5; let since = Date(); try same(try await m.look(), true, "done"); try same(-since.timeIntervalSinceNow > 2, true, "it took \(-since.timeIntervalSinceNow) s"); let how = m.said.compactMap { $0.firstMatch(of: #/(\d+) percent/#).flatMap { Int($0.1) } }
    try same(how.count >= 2 && how == how.sorted() && how.allSatisfy { $0 > 0 && $0 < 100 }, true, "told: \(m.said)")
  }),
  ("says so when it cannot change its own folder, before it downloads anything", {
    let m = try await Mac(), folder = m.mine.deletingLastPathComponent().path; try m.release("0.9.1"); chmod(folder, 0o555); defer { chmod(folder, 0o755) }; let p = try await m.problem(); try same(p.text.contains("Applications"), true, "told: \(p.text)"); try same(p.buttons, ["Open the Download Page", "Play Now"], "buttons"); try same(m.github.asked, ["/latest"], "asked of GitHub"); try same(m.questions, [], "questions"); try m.untouched("without the right to")
  }),
  ("takes the old one back when the new one does not open", { let m = try await Mac(); try m.release("0.9.1"); m.opens = false; _ = try await m.problem(); try same(m.opened, ["this is 0.9.1"], "tried"); try m.untouched("after that") }),
]

@main struct Run {
  static func main() async {
    let only = CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "", some = await MainActor.run { tests.filter { only.isEmpty || $0.0.contains(only) } }; var failed = 0
    await withTaskGroup(of: String?.self) { g in for t in some { g.addTask { @MainActor in do { try await t.1(); return nil } catch { return "FAILED \(t.0)\n       \((error as? Failed)?.why ?? "\(error)")" } } }; for await r in g { if let r { failed += 1; print(r) } } }
    try? files.removeItem(at: all); print("\(some.count - failed) of \(some.count) passed"); exit(failed == 0 ? 0 : 1)
  }
}
