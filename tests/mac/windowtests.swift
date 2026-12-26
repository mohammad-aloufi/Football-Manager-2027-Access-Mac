// Tests the mod's window for the Mac (mac/Window.swift), off screen and with a pretend game. window.sh builds and runs them.
import Cocoa
import Network
import WebKit

struct Failed: Error { let why: String }
func same<T: Equatable>(_ got: T, _ want: T, _ what: String) throws { if got != want { throw Failed(why: "\(what): expected \(want), got \(got)") } }
@MainActor func until(_ what: String, _ ready: () async -> Bool) async throws {
  let end = Date().addingTimeInterval(20); while Date() < end { if await ready() { return }; await rest(10) }; throw Failed(why: "never happened: \(what)")
}
func rest(_ ms: UInt64) async { try? await Task.sleep(nanoseconds: ms * 1_000_000) }

// The pretend game: its page, its process number, and what was asked of it. Only this Mac can reach it.
@MainActor final class Game {
  var asked: [String] = [], pid = getpid(), page = "<title>Staff</title><p>Hello</p>", files: [String: Data] = [:], events: NWConnection?; let listener: NWListener
  init(_ port: UInt16) {
    let p = NWParameters.tcp; p.requiredLocalEndpoint = .hostPort(host: "127.0.0.1", port: NWEndpoint.Port(rawValue: port)!); p.allowLocalEndpointReuse = true
    listener = try! NWListener(using: p)
    listener.newConnectionHandler = { c in MainActor.assumeIsolated { c.start(queue: .main); self.answer(c) } }; listener.start(queue: .main)
  }
  func answer(_ c: NWConnection) {
    c.receive(minimumIncompleteLength: 1, maximumLength: 65536) { data, _, _, _ in MainActor.assumeIsolated {
      let line = String(decoding: data ?? Data(), as: UTF8.self).split(separator: " "); guard line.count > 1 else { c.cancel(); return }
      let path = String(line[1]), body = self.files[path] ?? Data((path == "/health" ? "{\"protocol\":1,\"pid\":\(self.pid)}" : self.page).utf8); self.asked.append(path)
      if path == "/events" { self.events = c; c.send(content: Data("HTTP/1.1 200 OK\r\nContent-Type: text/event-stream\r\n\r\n".utf8), completion: .idempotent); return }
      c.send(content: Data("HTTP/1.1 200 OK\r\nContent-Type: \(path == "/" ? "text/html; charset=utf-8" : "application/json")\r\nContent-Length: \(body.count)\r\nConnection: close\r\n\r\n".utf8) + body, completion: .contentProcessed { _ in c.cancel() })
    } }
  }
  // What the game sends by itself, as during a match.
  func send(_ event: String, _ data: String) { events!.send(content: Data("event: \(event)\ndata: \(data)\n\n".utf8), completion: .idempotent) }
}

// A port nobody uses.
func freePort() -> UInt16 {
  let s = socket(AF_INET, SOCK_STREAM, 0); var a = sockaddr_in(), n = socklen_t(MemoryLayout<sockaddr_in>.size); defer { close(s) }
  a.sin_family = sa_family_t(AF_INET); a.sin_addr.s_addr = inet_addr("127.0.0.1")
  return withUnsafeMutablePointer(to: &a) { $0.withMemoryRebound(to: sockaddr.self, capacity: 1) { bind(s, $0, n); getsockname(s, $0, &n) } ; return UInt16(bigEndian: $0.pointee.sin_port) }
}

// An app as macOS reports it when it comes to the front.
final class Other: NSRunningApplication, @unchecked Sendable { let pid: pid_t, id: String?; init(_ pid: pid_t, _ id: String?) { self.pid = pid; self.id = id; super.init() }; override var processIdentifier: pid_t { pid }; override var bundleIdentifier: String? { id } }
// The game as macOS lists it. It counts how often it was asked to quit. Like the real one it does not have to do so.
final class Playing: NSRunningApplication, @unchecked Sendable { var asked = 0, hears = true; override func terminate() -> Bool { asked += 1; return hears } }
// Stands in for macOS, which asks an app to quit and says why when the Mac shuts down.
final class Mac: NSObject { var hears: () -> Void = {}; @objc func quit(_ e: NSAppleEventDescriptor, _ reply: NSAppleEventDescriptor) { hears() } }
// A process that nobody has seen before.
func process() throws -> Process { let p = Process(); p.executableURL = URL(filePath: "/bin/sleep"); p.arguments = ["60"]; p.standardOutput = FileHandle.nullDevice; p.standardError = FileHandle.nullDevice; try p.run(); return p }

@MainActor final class Scene {
  let port: UInt16, apps = NotificationCenter(); var it: Companion!, game: Game?, fronts = 0, quits = 0, starts = 0, looks = 0, pages: [String] = [], problems: [Problem] = [], held: Bool, tell: ((String) -> Void)?
  // The start does what mac/Setup.swift does: it comes back when the game's page is there, or throws what is in the way. The player presses the buttons in answers.
  init(held: Bool = false, fails: [Problem] = [], answers: [String] = [], page: String? = nil, up: Bool = true) {
    port = freePort(); self.held = held; var fails = fails, answers = answers
    it = Companion(address: URL(string: "http://127.0.0.1:\(port)/")!) { say throws(Problem) in
      self.starts += 1; self.tell = say; say("Football Manager is starting."); while self.held, !Task.isCancelled { await rest(20) }
      if Task.isCancelled { throw Problem(title: "FM27 Access couldn't start the game", text: "Cancelled.") }
      if !fails.isEmpty { throw fails.removeFirst() }
    }
    if up { game = Game(port) }; if let page { game!.page = page }
    it.apps = apps; it.front = { self.fronts += 1 }; it.quit = { self.quits += 1 }; it.open = { self.pages.append($0.absoluteString) }; it.ask = { self.problems.append($0); return answers.isEmpty ? "Quit" : answers.removeFirst() }
  }
  func js(_ t: String) async -> String { "\((try? await it.web.callAsyncJavaScript(t, contentWorld: .page)) ?? "")" }
  func comesUp(_ pid: pid_t, _ id: String? = nil) { apps.post(name: NSWorkspace.didActivateApplicationNotification, object: nil, userInfo: [NSWorkspace.applicationUserInfoKey: Other(pid, id)]) }
  func opened() async throws { it.begin(); try await until("the game's page") { await js("return document.title") == "Staff" } }
  // Open, but see-through and off the screen. macOS is made to say that it is covered, as it does behind the game.
  func cover() async {
    let w = it.window, covered: @convention(block) (AnyObject) -> UInt = { _ in 0 }; w.alphaValue = 0; w.setFrameOrigin(NSPoint(x: -9000, y: -9000)); w.orderBack(nil)
    method_setImplementation(class_getInstanceMethod(NSWindow.self, #selector(getter: NSWindow.occlusionState))!, imp_implementationWithBlock(covered)); NotificationCenter.default.post(name: NSWindow.didChangeOcclusionStateNotification, object: w); await rest(300)
  }
  func press(_ c: String, _ code: UInt16, _ flags: NSEvent.ModifierFlags = []) async {
    let e = NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: flags, timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: it.window.windowNumber, context: nil, characters: c, charactersIgnoringModifiers: c, isARepeat: false, keyCode: code)!
    if flags.isDisjoint(with: [.command, .control]) || !it.window.performKeyEquivalent(with: e) { it.window.firstResponder?.keyDown(with: e) }; await rest(80)
  }
}

// The real page with the real sounds, which the project file gives their names.
let repo = URL(filePath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
func text(_ path: String) -> String { try! String(contentsOf: repo.appending(path: path), encoding: .utf8) }
@MainActor func match() async throws -> Scene {
  let scripts = ["idiomorph.min", "app", "mac"].map { "<script>" + text("FM27Access.Plugin/Server/\($0).js").replacingOccurrences(of: "</script", with: "<\\/script") + "</script>" }
  let s = Scene(page: "<!doctype html><title>Staff</title><p id=fmlive></p><div id=fmroot><p>Hello</p></div><script>var FMTOKEN = 'match';</script>" + scripts.joined()), game = s.game!
  for m in text("FM27Access.Plugin/FM27Access.Plugin.csproj").matches(of: #/FM27Access\.Sounds\\(.+?\.wav)" LogicalName="FM27Access\.Plugin\.Sounds\.(\w+)\.wav/#) { game.files["/sound?name=\(m.2)"] = try Data(contentsOf: repo.appending(path: "FM27Access.Sounds/\(m.1)")) }
  game.files["/soundsettings"] = Data("{\"wingdrones\":true,\"pressureon\":true}".utf8); game.files["/body?c=1"] = Data("<p>Hello</p>".utf8); game.files["/said"] = Data()
  try await s.opened(); try await until("the page listens") { game.events != nil }
  try await until("all sounds are read") { await s.js("return Object.keys(FM.audio.buffers).length") == "23" }; try same(game.asked.contains("/clientlog"), false, "the page complained"); await s.cover()
  // Measured just before the loudspeakers, which get nothing.
  _ = await s.js("const a = FM.audio, c = a.ctx, out = c.createGain(), sides = c.createChannelSplitter(2); out.gain.value = 0; out.connect(c.destination); a.master.disconnect(); a.master.connect(sides); window.meters = [0, 1].map(i => { const m = c.createAnalyser(); m.fftSize = 8192; sides.connect(m, i); m.connect(out); return m; })")
  return s
}
extension Scene {
  // How loud it is on the left and on the right.
  func loud() async -> [Double] { await js("return meters.map(m => { const d = new Float32Array(m.fftSize); m.getFloatTimeDomainData(d); return Math.sqrt(d.reduce((a, x) => a + x * x, 0) / d.length); }).join(' ')").split(separator: " ").map { Double($0)! } }
}

@MainActor let tests: [(String, () async throws -> Void)] = [
  ("looks for a new version before anything else, and closes when that one is open", {
    let s = Scene(answers: ["Start Game"], up: false); var going = true; s.it.update = { say, _ throws(Problem) in s.looks += 1; say("Looking for a new version.", false); while going { await rest(20) }; return true }; s.it.begin()
    try await until("a word about it") { await s.js("return document.body.innerText").contains("Looking for a new version") }; await rest(300); try same([s.starts, s.quits], [0, 0], "starts, closed while it looks"); going = false
    try await until("closed") { s.quits == 1 }; await rest(300); try same([s.looks, s.starts, s.problems.count], [1, 0, 0], "looked, starts, problems")
  }),
  ("starts the game when there is no new version, and looks only once", {
    let p = Problem(title: "Steam wasn't open", text: "Sign in.", button: "Start Game"), s = Scene(fails: [p, p], answers: ["Start Game", "Start Game"]); s.it.update = { _, _ throws(Problem) in s.looks += 1; try? await Task.sleep(for: .milliseconds(50)); return false }; try await s.opened(); try same([s.looks, s.starts, s.quits], [1, 3, 0], "looked, starts, closed")
  }),
  ("lets the player go on when the new version did not work, or get it by hand", {
    let p = Problem(title: "It didn't work", text: "Version 2 is out.", button: "Open the Download Page", opens: URL(string: "https://example.org/new")!, other: "Play Now"); let s = Scene(answers: ["Play Now"]); s.it.update = { _, _ throws(Problem) in throw p }; try same(p.buttons, ["Open the Download Page", "Play Now"], "buttons")
    try await s.opened(); try same(s.problems, [p], "told"); try same([s.starts, s.pages.count, s.quits], [1, 0, 0], "starts, pages opened, closed"); let t = Scene(answers: ["Open the Download Page"]); t.it.update = { _, _ throws(Problem) in throw p }; t.it.begin()
    try await until("closed") { t.quits == 1 }; await rest(200); try same(t.pages, ["https://example.org/new"], "opened"); try same(t.starts, 0, "starts")
  }),
  ("shows the question about a new version, and starts the game after a no", {
    let q = Problem(title: "Version 2 is out", text: "You have 1.", button: "Update", other: "Not Now"); var said: [Bool] = [], came: [Int] = []; let s = Scene(answers: ["Not Now"]); s.it.update = { _, may throws(Problem) in came.append(s.fronts); said.append(may(q)); came.append(s.fronts); return said[0] }
    try await s.opened(); try same(s.problems, [q], "asked"); try same(said, [false], "the answer"); try same(came[1] - came[0], 1, "to the front for it"); try same([s.starts, s.quits], [1, 0], "starts, closed"); let t = Scene(answers: ["Update"]); t.it.update = { _, may throws(Problem) in may(q) }; t.it.begin(); try await until("closed for the new version") { t.quits == 1 }; try same(t.starts, 0, "starts")
  }),
  // The question comes about half a second after the window. Then VoiceOver reads it, and the window again after it.
  ("says nothing while a question is open, and gives VoiceOver time for the window after it", {
    let s = Scene(held: true); s.it.web.configuration.userContentController.addUserScript(WKUserScript(source: "window.said = []; document.ariaNotify = t => said.push([t, Date.now()])", injectionTime: .atDocumentStart, forMainFrameOnly: true)); var over = 0.0
    s.it.ask = { _ in RunLoop.main.run(until: Date() + 1.5); over = Date().timeIntervalSince1970 * 1000; return "Not Now" }
    s.it.update = { say, may throws(Problem) in say("Looking.", false); await rest(400); return may(Problem(title: "Version 2 is out", text: "You have 1.", button: "Update", other: "Not Now")) }; s.it.begin()
    try await until("said") { await s.js("return said.at(-1)?.[0]") == "Football Manager is starting." }; try same(await s.js("return said.map(t => t[0]).join()"), "Football Manager is starting.", "said"); let gap = Double(await s.js("return said[0][1]"))! - over; try same(gap >= 950, true, "it came \(Int(gap)) ms after the question")
  }),
  ("asks in an alert: Return is its first button, Escape its last", {
    let s = Scene(up: false), real = Companion(address: URL(string: "http://127.0.0.1:9/")!) { _ throws(Problem) in }.ask, q = Problem(title: "Version 2 is out", text: "You have 1.", button: "Update", other: "Not Now"); _ = s
    func buttons(_ v: NSView) -> [NSButton] { v.subviews.flatMap { ($0 as? NSButton).map { [$0] } ?? buttons($0) } }
    for want in q.buttons {
      var seen: [String: String] = [:]; let press = Timer(timeInterval: 0.05, repeats: true) { t in MainActor.assumeIsolated { guard let w = NSApp.modalWindow, let v = w.contentView else { return }; let all = buttons(v).filter { !$0.title.isEmpty }; for b in all { seen[b.title] = b.cell === w.defaultButtonCell ? "Return" : b.keyEquivalent }; t.invalidate(); all.first { $0.title == want }?.performClick(nil) } }
      RunLoop.main.add(press, forMode: .modalPanel); try same(real(q), want, "pressed"); try same(seen, ["Update": "Return", "Not Now": "\u{1b}"], "buttons and their keys")
    }
  }),
  ("has a button to play at once while a new version is on its way, and only then", {
    let s = Scene(held: true), button = { await s.js("const b = [...document.querySelectorAll('button')].find(b => b.checkVisibility()); return b ? b.textContent : 'none'") }; var next = false
    s.it.update = { say, _ throws(Problem) in say("Looking.", false); while !next { await rest(10) }; say("Version 2 is on its way.", true); while !Task.isCancelled { await rest(10) }; return false }; s.it.begin()
    try await until("the first word") { await s.js("return document.body.innerText").contains("Looking.") }; try same(await button(), "none", "button while it looks"); next = true; try await until("the button") { await button() == "Play Now" }; try same(s.starts, 0, "starts before it is pressed")
    _ = await s.js("document.querySelector('button').click()"); try await until("the start") { await s.js("return document.body.innerText").contains("Football Manager is starting.") }; try same(await button(), "none", "button while the game starts"); try same([s.starts, s.quits, s.problems.count], [1, 0, 0], "starts, closed, problems")
    s.held = false; try await until("the game's page") { await s.js("return document.title") == "Staff" }
  }),
  // VoiceOver reads the window first. What comes before it is done with that would get lost.
  ("gives VoiceOver time for the window, however soon the next word comes", {
    let s = Scene(held: true); s.it.web.configuration.userContentController.addUserScript(WKUserScript(source: "window.said = []; document.ariaNotify = t => said.push(t + ' ' + (performance.now() >= 950))", injectionTime: .atDocumentStart, forMainFrameOnly: true))
    s.it.update = { say, _ throws(Problem) in say("Looking.", false); await rest(400); say("Nearly there.", false); await rest(200); return false }; s.it.begin(); try await until("said") { await s.js("return said.at(-1)?.startsWith('Football Manager is starting.')") == "1" }; try same(await s.js("return said.filter(t => t.endsWith('false')).join()"), "", "said too early")
    s.tell!("Getting the mod ready."); try await until("the next word") { await s.js("return said.at(-1)") == "Getting the mod ready. true" }
  }),
  ("says that the game is starting, then shows its page and comes to the front", {
    let s = Scene(held: true); s.it.begin()
    try await until("a word about the start") { await s.js("return document.body.innerText").contains("Football Manager is starting") }
    try same([s.fronts, s.game!.asked.count], [1, 0], "to the front, asked of the game before it is up"); try same(s.it.window.title, "FM27 Access", "title before that"); s.held = false
    try await until("the game's page") { await s.js("return document.body.innerText") == "Hello" }
    try await until("to the front again") { s.fronts == 2 }; try same(s.it.window.title, "Staff", "title"); try same(s.it.window.firstResponder === s.it.web, true, "the page has the keys")
    _ = await s.js("document.title = 'Portal'"); try await until("the new title") { s.it.window.title == "Portal" }
    s.it.web.reload(); try await until("loaded again") { s.game!.asked.filter { $0 == "/" }.count == 2 && s.it.window.title == "Staff" }; await rest(200); try same([s.fronts, s.problems.count, s.quits], [2, 0, 0], "to the front, problems, closed after a reload")
  }),
  // macOS brings the game forward when its window opens, and again about half a second later, when that fills the screen.
  ("comes forward when the game has filled the screen, if that is after its page", {
    let s = Scene(), game = try process(); defer { game.terminate() }; s.game!.pid = game.processIdentifier; try await s.opened(); try await until("to the front") { s.fronts == 2 }
    s.comesUp(getpid()); await rest(1300); try same(s.fronts, 2, "to the front when another app came up")
    s.comesUp(game.processIdentifier); await rest(600); s.comesUp(game.processIdentifier); await rest(600); try same(s.fronts, 2, "to the front while the game still opens"); try await until("to the front after that") { s.fronts == 3 }
    await rest(4500); s.comesUp(game.processIdentifier); await rest(1300); try same(s.fronts, 3, "to the front when the player goes to the game later")
  }),
  ("comes forward once when the game has filled the screen before its page is ready, or was open already", {
    let s = Scene(held: true), game = try process(); defer { game.terminate() }; s.game!.pid = game.processIdentifier; s.it.begin(); s.comesUp(game.processIdentifier); await rest(1300); try same(s.fronts, 1, "to the front before the page"); s.held = false
    try await until("to the front with the page") { s.fronts == 2 }; await rest(4000); s.comesUp(game.processIdentifier); await rest(1300); try same(s.fronts, 2, "to the front when the player goes to the game later")
    let open = NSRunningApplication.runningApplications(withBundleIdentifier: "com.apple.finder")[0].processIdentifier, t = Scene(); t.game!.pid = open; try await t.opened(); try await until("to the front") { t.fronts == 2 }
    t.comesUp(open); await rest(1300); try same(t.fronts, 2, "to the front when the player goes to a game that was open before")
  }),
  // macOS leaves the game's screen when the mod comes forward. With the real game Finder then put itself in front, half a second or a second and a half later, and nobody had pressed a key.
  ("comes back when Finder takes its place right after it came forward, but only once", {
    let s = Scene(held: true), game = try process(), finder = "com.apple.finder"; defer { game.terminate() }; s.game!.pid = game.processIdentifier; s.it.begin(); s.comesUp(2, finder); await rest(700); try same(s.fronts, 1, "to the front when the player goes to Finder before the game is there"); s.held = false
    try await until("to the front with the page") { s.fronts == 2 }; s.comesUp(3, "com.apple.TextEdit"); await rest(700); try same(s.fronts, 2, "to the front when another app came up")
    s.comesUp(2, finder); try await until("back in front") { s.fronts == 3 }; s.comesUp(2, finder); await rest(700); try same(s.fronts, 3, "to the front when Finder comes up once more")
    s.comesUp(game.processIdentifier); try await until("to the front when the game has filled the screen") { s.fronts == 4 }; await rest(1500); s.comesUp(2, finder); try await until("back in front after that too") { s.fronts == 5 }
  }),
  ("leaves the player in Finder later", {
    let s = Scene(); try await s.opened(); try await until("to the front") { s.fronts == 2 }; await rest(3500); s.comesUp(2, "com.apple.finder"); await rest(700); try same(s.fronts, 2, "to the front")
  }),
  ("tells what goes on before the game is there, and VoiceOver says it", {
    let s = Scene(held: true); s.it.web.configuration.userContentController.addUserScript(WKUserScript(source: "window.said = []; document.ariaNotify = t => said.push(t)", injectionTime: .atDocumentStart, forMainFrameOnly: true)); s.it.begin(); try await until("the first word") { await s.js("return document.body.innerText").contains("Football Manager is starting.") }
    try await until("said") { await s.js("return said.join()") == "Football Manager is starting." }; s.tell!("Getting the mod ready."); try await until("the next word") { await s.js("return document.body.innerText").contains("Getting the mod ready.") }
    try await until("said") { await s.js("return said.join()") == "Football Manager is starting.,Getting the mod ready." }; try same(await s.js("return document.body.innerText.includes('Football Manager is starting')"), "0", "the first word is still there")
  }),
  ("a start that fails is told, and the app closes", {
    let p = Problem(title: "The game is not here", text: "Install it."), s = Scene(fails: [p]); s.it.begin(); try await until("closed") { s.quits == 1 }; await rest(200); try same(s.problems, [p], "told")
    try same([s.starts, s.pages.count, s.game!.asked.count], [1, 0, 0], "starts, pages opened, asked of the game"); try same(p.buttons, ["Quit"], "buttons")
  }),
  ("goes on when the player has put it right, as often as it takes", {
    let p = Problem(title: "Steam wasn't open", text: "Sign in.", button: "Start Game"), s = Scene(fails: [p, p], answers: ["Start Game", "Start Game"]); try same(p.buttons, ["Start Game", "Quit"], "buttons"); try await s.opened()
    try same([s.starts, s.problems.count, s.quits], [3, 2, 0], "starts, times told, closed")
  }),
  ("a button for a page opens it, and the app closes", {
    let p = Problem(title: "It closed", text: "Tell us.", button: "Report a Problem", opens: URL(string: "https://example.org/new")), s = Scene(fails: [p, p], answers: ["Report a Problem"]); s.it.begin(); try await until("closed") { s.quits == 1 }
    try same(s.pages, ["https://example.org/new"], "pages opened"); await rest(200); try same(s.starts, 1, "starts"); let t = Scene(fails: [p]); t.it.begin(); try await until("closed") { t.quits == 1 }; try same(t.pages, [], "pages opened by Quit")
  }),
  ("the Help menu leads to the commands, the report and the logs", {
    let s = Scene(), help = s.it.menu().items.last!.submenu!; try same(help.title, "Help", "last menu"); try same(help.items.map(\.title), ["How to Play and All Commands", "Report a Problem…", "Show Log Files"], "help")
    s.it.report = { URL(string: "https://example.org/report")! }; s.it.logs = { URL(filePath: "/tmp/logs") }; for i in help.items { try same(NSApp.sendAction(i.action!, to: i.target, from: i), true, i.title) }
    try same(s.pages, [Setup.site + "#how-to-play", "https://example.org/report", "file:///tmp/logs"], "opened")
  }),
  ("a page that does not answer at first is asked again", {
    let s = Scene(held: true, up: false), says = { await s.js("return document.body.innerText").contains("Football Manager is starting") }; s.it.begin(); try await until("a word about the start") { await says() }
    s.held = false; await rest(700); try same(await says(), true, "still says that the game is starting"); s.game = Game(s.port)
    try await until("the game's page") { await s.js("return document.title") == "Staff" }
  }),
  ("closes with the game", {
    let s = Scene(), game = try process(); defer { game.terminate() }; s.game!.pid = game.processIdentifier
    try await s.opened(); try await until("asked for the game's process") { s.game!.asked.contains("/health") }; await rest(400); try same(s.quits, 0, "closed while the game runs"); game.terminate(); try await until("closed") { s.quits > 0 }
  }),
  ("Command+Q asks the game to quit, and the mod stays until the game is gone", {
    let s = Scene(), game = try process(), it = Playing(); defer { game.terminate() }; s.game!.pid = game.processIdentifier; s.it.runs = { game.isRunning }; s.it.playing = { it }; try await s.opened(); try await until("asked for the game's process") { s.game!.asked.contains("/health") }; await rest(200)
    let key = s.it.menu().items[0].submenu!.items.last!; try same([key.keyEquivalent, NSStringFromSelector(key.action!)], ["q", "terminate:"], "the menu"); try same(key.keyEquivalentModifierMask, .command, "held")
    for n in 1...2 { try same(s.it.applicationShouldTerminate(NSApp), .terminateCancel, "goes at once"); try await until("asked") { it.asked == n }; await rest(100); try same([it.asked, s.quits], [n, 0], "asked, closed") }   // the player said No the first time
    try same(await s.js("return document.title"), "Staff", "the page, where the game asks the player"); game.terminate(); try await until("closed with the game") { s.quits > 0 }; try same(s.it.applicationShouldTerminate(NSApp), .terminateNow, "waits for a game that is gone"); try same([it.asked, s.problems.count], [2, 0], "asked, problems")
  }),
  ("Command+Q closes the mod alone when there is no game, or one that cannot be asked", {
    let s = Scene(held: true); s.it.begin(); try same(s.it.applicationShouldTerminate(NSApp), .terminateNow, "before the game is there"); let t = Scene(), it = Playing(); it.hears = false; t.it.runs = { true }; t.it.playing = { it }; try await t.opened()
    try same(t.it.applicationShouldTerminate(NSApp), .terminateCancel, "asks it first"); try await until("closed") { t.quits == 1 }; try same(it.asked, 1, "asked"); try same(t.it.applicationShouldTerminate(NSApp), .terminateNow, "then closes")
  }),
  // macOS knows a program as an app only a few seconds after its start.
  ("Command+Q right after the start waits until the game can be asked, and the mod closes with it", {
    let s = Scene(held: true, up: false), it = Playing(); var runs = true, known = false; s.it.runs = { runs }; s.it.playing = { known ? it : nil }; s.it.begin(); try await until("the start") { s.starts == 1 }
    for _ in 1...2 { try same(s.it.applicationShouldTerminate(NSApp), .terminateCancel, "goes at once") }; try await until("a word about it") { await s.js("return document.body.innerText").contains("Football Manager is closing.") }; await rest(500); try same([it.asked, s.quits], [0, 0], "asked, closed before macOS knows the game")
    known = true; try await until("asked") { it.asked == 1 }; await rest(300); try same(s.quits, 0, "closed before the game"); runs = false; try await until("closed with the game") { s.quits == 1 }; try same([it.asked, s.problems.count, s.starts], [1, 0, 1], "asked, problems, starts")
  }),
  ("Command+Q while it looks for a new version: a game that was open can still ask the player", {
    let s = Scene(), it = Playing(); var ended = false; s.it.runs = { true }; s.it.playing = { it }; s.it.update = { say, _ throws(Problem) in say("Looking.", false); while !Task.isCancelled { await rest(10) }; ended = true; return false }; s.it.begin(); try await until("a word about it") { await s.js("return document.body.innerText").contains("Looking.") }
    try same(s.it.applicationShouldTerminate(NSApp), .terminateCancel, "goes at once"); try await until("asked") { it.asked == 1 && ended }; try await until("the page with the question") { await s.js("return document.title") == "Staff" }; try same([it.asked, s.quits, s.starts, s.problems.count], [1, 0, 0, 0], "asked, closed, starts, problems")
  }),
  ("Command+W, a new version and a Mac that shuts down leave the game alone", {
    let it = Playing(); @MainActor func scene() -> Scene { let s = Scene(up: false); s.it.runs = { true }; s.it.playing = { it }; return s }
    let s = scene(); try same(s.it.applicationShouldTerminateAfterLastWindowClosed(NSApp), true, "goes with its window"); try same(s.it.applicationShouldTerminate(NSApp), .terminateNow, "after Command+W")
    let t = scene(); t.it.update = { _, _ throws(Problem) in true }; t.it.begin(); try await until("closed for the new version") { t.quits == 1 }; try same(t.it.applicationShouldTerminate(NSApp), .terminateNow, "for the new version")
    let u = scene(), mac = Mac(), core = AEEventClass(kCoreEventClass), quit = AEEventID(kAEQuitApplication); var answers: [NSApplication.TerminateReply] = []; mac.hears = { answers.append(u.it.applicationShouldTerminate(NSApp)) }
    NSAppleEventManager.shared().setEventHandler(mac, andSelector: #selector(Mac.quit), forEventClass: core, andEventID: quit); defer { NSAppleEventManager.shared().removeEventHandler(forEventClass: core, andEventID: quit) }
    for why in [kAEShutDown, kAERestart, kAEReallyLogOut] {
      let e = NSAppleEventDescriptor(eventClass: core, eventID: quit, targetDescriptor: .currentProcess(), returnID: AEReturnID(kAutoGenerateReturnID), transactionID: AETransactionID(kAnyTransactionID))
      e.setAttribute(NSAppleEventDescriptor(enumCode: OSType(why)), forKeyword: AEKeyword(kAEQuitReason)); _ = try e.sendEvent(options: .noReply, timeout: 1)
    }
    try await until("asked three times by macOS") { answers.count == 3 }; try same(answers, [.terminateNow, .terminateNow, .terminateNow], "when the Mac shuts down, restarts or logs out"); await rest(300); try same(it.asked, 0, "the game was asked")
  }),
  ("closes when the game is gone before it could follow it", {
    let s = Scene(), game = Process(); game.executableURL = URL(filePath: "/usr/bin/true"); try game.run(); game.waitUntilExit(); s.game!.pid = game.processIdentifier; try await s.opened(); try await until("closed") { s.quits > 0 }
  }),
  ("shows nothing but the mod's page", {
    let s = Scene(), port = freePort(), other = Game(port); try await s.opened(); _ = await s.js("location.href = 'http://127.0.0.1:\(port)/'"); await rest(400); try same(other.asked, [], "asked elsewhere"); try same(await s.js("return document.title"), "Staff", "page")
  }),
  ("loads the page again when its process is lost", {
    let s = Scene(); try await s.opened(); let page = (s.it.web.value(forKey: "_webProcessIdentifier") as! NSNumber).int32Value; try same(page > 1, true, "has a process"); kill(page, SIGKILL); try await until("loaded again") { s.game!.asked.filter { $0 == "/" }.count == 2 }; try await until("the page") { await s.js("return document.title") == "Staff" }
  }),
  ("Tab goes to every control", {
    let s = Scene(page: "<title>Staff</title><p><button id=a>A</button> <a id=b href='/x'>B</a> <input id=c type=checkbox> <select id=d><option>D</select> <input id=e type=radio> <button id=f>F</button>"); try await s.opened()
    var on: [String] = []; for _ in 0..<6 { await s.press("\t", 48); on.append(await s.js("return document.activeElement.id")) }; try same(on, ["a", "b", "c", "d", "e", "f"], "went to")
  }),
  ("the page gets the mod's Command keys before macOS does", {
    let s = Scene(page: "<title>Staff</title><script>var got = []; addEventListener('keydown', e => { if (e.metaKey) { got.push((e.shiftKey ? 'Shift+' : '') + e.code); e.preventDefault(); } })</script>"); try await s.opened()
    let keys: [(String, UInt16, String)] = [("1", 18, "Digit1"), ("2", 19, "Digit2"), ("3", 20, "Digit3"), ("4", 21, "Digit4"), ("5", 23, "Digit5"), ("6", 22, "Digit6"), ("7", 26, "Digit7"), ("i", 34, "KeyI"), ("p", 35, "KeyP"), ("s", 1, "KeyS"), ("[", 33, "BracketLeft"), ("]", 30, "BracketRight"), ("\\", 42, "Backslash"), ("\r", 36, "Enter")]
    for k in keys { await s.press(k.0, k.1, .command) }; for k in [("c", UInt16(8)), ("h", 4), ("m", 46)] { await s.press(k.0, k.1, [.command, .shift]) }
    try same(await s.js("return got.join(' ')"), (keys.map { $0.2 } + ["Shift+KeyC", "Shift+KeyH", "Shift+KeyM"]).joined(separator: " "), "keys on the page")
  }),
  ("Command with R, Plus, Minus and 0 reloads and zooms, and the size is kept", {
    let s = Scene(); try await s.opened(); NSApp.mainMenu = s.it.menu(); await s.press("+", 24, .command); await s.press("=", 24, .command); try await until("bigger") { s.it.web.pageZoom > 1.3 }; let big = s.it.web.pageZoom; await s.press("-", 27, .command); try await until("smaller again") { s.it.web.pageZoom < big }
    try same(Scene().it.web.pageZoom, s.it.web.pageZoom, "size in a new window"); await s.press("0", 29, .command); try await until("back to normal") { s.it.web.pageZoom == 1 }; await s.press("r", 15, .command); try await until("loaded again") { s.game!.asked.filter { $0 == "/" }.count == 2 }
  }),
  ("the menus have what a Mac user expects", {
    let s = Scene(), all = s.it.menu().items.flatMap { $0.submenu!.items }.filter { !$0.keyEquivalent.isEmpty }.map { "\($0.keyEquivalentModifierMask.contains(.option) ? "Option+" : "")\($0.keyEquivalent) \($0.action!)" }
    for want in ["h hide:", "Option+h hideOtherApplications:", "q terminate:", "z undo:", "Z redo:", "x cut:", "c copy:", "v paste:", "a selectAll:", "m performMiniaturize:", "w performClose:"] { try same(all.contains(want), true, want) }
    for edit in ["cut:", "copy:", "paste:", "selectAll:"] { try same(s.it.web.responds(to: Selector(edit)), true, "the page knows \(edit)") }
  }),
  ("a key that nobody wants makes no sound", {
    let s = Scene(); try await s.opened(); await s.cover(); var beeps = 0; let m = class_getInstanceMethod(NSWindow.self, #selector(NSResponder.noResponder(for:)))!, was = method_getImplementation(m)
    let count: @convention(block) (AnyObject, Selector) -> Void = { w, _ in if w === s.it.window { beeps += 1 } }; method_setImplementation(m, imp_implementationWithBlock(count)); for k in [("k", UInt16(40)), ("\u{F702}", 123), ("\u{F701}", 125)] { await s.press(k.0, k.1) }; await rest(200); method_setImplementation(m, was); try same(beeps, 0, "sounds")
  }),
  ("goes on while the game covers it, and its sounds need no click", {
    let s = Scene(); try await s.opened(); await s.cover(); try await until("visible to the page") { await s.js("return document.visibilityState") == "visible" }
    let late = await s.js("let worst = 0, t = performance.now(); for (let i = 0; i < 30; i++) { await new Promise(r => setTimeout(r, 15)); worst = Math.max(worst, performance.now() - t); t = performance.now(); } return worst < 300"); try same(late, "1", "a wait of 15 ms never takes long")
    try same(await s.js("const a = new AudioContext(); for (let i = 0; i < 100 && a.state !== 'running'; i++) { await new Promise(r => setTimeout(r, 20)); } const s = a.state; await a.close(); return s"), "running", "sound")
  }),
  ("plays every sound of a match without a click or a key", {
    let once = ["touchline", "goalkick", "cornerfor", "corneragainst", "putinplay", "goalfor", "goalagainst", "gooddefence", "oppgooddefence", "shotattempt", "headerattempt"].map { ("sfx", $0, "") }
    let parts = [Array(once[..<5]), Array(once[5...]), [("replay", "replaystart", ""), ("replay", "replayend", ""), ("ff", "on", "off")], [("cue", "middle", "off"), ("oppcue", "middle", "off"), ("contested", "on", "off"), ("air", "on", "off"), ("drone", "-0.9", "0"), ("drone", "0.9", "0"), ("pressure", "0.9", "0")]]
    try await withThrowingTaskGroup(of: Void.self) { g in for part in parts { g.addTask { @MainActor in
      let s = try await match()
      for (event, on, off) in part { try await until("silence before \(event) \(on)") { await s.loud().max()! < 0.0002 }; s.game!.send(event, on); try await until("the sound of \(event) \(on)") { await s.loud().max()! > 0.0005 }; if !off.isEmpty { s.game!.send(event, off) } }
    } }; try await g.waitForAll() }
  }),
  ("the sounds of a match come from where the ball is", {
    let s = try await match(); s.game!.send("contested", "on")
    for (pan, on, off) in [("-1", 0, 1), ("1", 1, 0)] { s.game!.send("pan", pan); try await until("only heard on side \(on)") { let l = await s.loud(); return l[on] > 0.0005 && l[off] < l[on] / 10 } }
  }),
  ("offers what the mod's lists and answers need", { let s = Scene(); try await s.opened(); try same(await s.js("return [CSS.supports('appearance', 'base-select'), typeof document.ariaNotify].join()"), "true,function", "lists inside the page, words for VoiceOver") }),
]

@main struct Run {
  static func main() {
    NSApplication.shared.setActivationPolicy(.prohibited)
    // A key the page does not want goes back to the front window. Here no window is in front, so each gets its own.
    let send = class_getInstanceMethod(NSApplication.self, #selector(NSApplication.sendEvent(_:)))!, was = unsafeBitCast(method_getImplementation(send), to: (@convention(c) (AnyObject, Selector, NSEvent) -> Void).self)
    let deliver: @convention(block) (AnyObject, NSEvent) -> Void = { app, e in if e.type == .keyDown, !e.modifierFlags.contains(.command) { e.window?.sendEvent(e) } else { was(app, #selector(NSApplication.sendEvent(_:)), e) } }
    method_setImplementation(send, imp_implementationWithBlock(deliver))
    let only = CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : ""
    Task { @MainActor in
      var failed = 0; let some = tests.filter { only.isEmpty || $0.0.contains(only) }
      await withTaskGroup(of: Void.self) { g in for t in some { g.addTask { @MainActor in do { try await t.1() } catch { failed += 1; print("FAILED \(t.0)\n       \((error as? Failed)?.why ?? "\(error)")") } } } }
      if let own = Bundle.main.bundleIdentifier, own.hasSuffix(".test") { UserDefaults.standard.removePersistentDomain(forName: own) }
      print("\(some.count - failed) of \(some.count) passed"); exit(failed == 0 ? 0 : 1)
    }
    DispatchQueue.main.asyncAfter(deadline: .now() + 60) { print("timed out"); exit(2) }; NSApplication.shared.run()
  }
}
