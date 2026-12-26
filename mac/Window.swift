// The mod's own window: it looks for a new version of the app, starts the game, shows the mod's page and closes with the game.
// Tests: tests/mac/window.sh
import Cocoa
import WebKit

final class Window: NSWindow {
  // Safari's engine holds back a page that nobody can see. This one has to go on while the game covers it.
  override var occlusionState: NSWindow.OcclusionState { .visible }
  // A key that means nothing here makes no sound, as in Safari.
  override func noResponder(for event: Selector) { if event != #selector(keyDown) { super.noResponder(for: event) } }
}

@MainActor final class Companion: NSObject, NSApplicationDelegate, WKNavigationDelegate {
  let window = Window(contentRect: NSRect(x: 0, y: 0, width: 960, height: 760), styleMask: [.titled, .closable, .miniaturizable, .resizable], backing: .buffered, defer: true)
  let web: WKWebView
  private let address: URL
  private var title: NSKeyValueObservation?, awake: NSObjectProtocol?, game: DispatchSourceProcess?, shown = false
  private var since: [pid_t: Date] = [:]   // when an app was in front for the first time; those that were open before this one count as long ago
  private var coming: Task<Void, Never>?, came = Date.distantPast   // when it came forward for the game

  private let start: (@escaping @MainActor (String) -> Void) async throws(Problem) -> Void
  private var starting: Task<Void, Never>?, now = ("", false), listens = false   // what is going on until the game is there, and whether the first page can show it
  private var skip: () -> Void = {}   // ends the update, so that the game can start
  private var closing: Task<Void, Never>?, alone = false   // what Command+Q has set going, and whether this app closes without asking the game

  // main.swift says where these are, and the tests put something else in the place of the rest.
  var update: (@escaping @MainActor (String, Bool) -> Void, @escaping @MainActor (Problem) -> Bool) async throws(Problem) -> Bool = { _, _ throws(Problem) in false }
  var report: () -> URL = { URL(string: Setup.site + "/issues/new/choose")! }
  var logs: () throws -> URL = { throw CocoaError(.fileNoSuchFile) }
  var open: (URL) -> Void = { NSWorkspace.shared.open($0) }
  var quit: () -> Void = { NSApp.terminate(nil) }
  var apps = NSWorkspace.shared.notificationCenter   // tells which app comes to the front
  var runs: () -> Bool = { false }                     // whether the game with the mod runs
  var playing: () -> NSRunningApplication? = { nil }   // that game, as soon as macOS lists it
  lazy var front: () -> Void = { [self] in
    window.makeKeyAndOrderFront(nil)
    // macOS lets an app come forward when it is opened, not when it asks.
    if NSWorkspace.shared.frontmostApplication != .current { NSWorkspace.shared.openApplication(at: Bundle.main.bundleURL, configuration: .init()) }
  }
  // Tells what is in the way and gives back the button that was pressed.
  var ask: (Problem) -> String = { problem in
    let alert = NSAlert()
    alert.alertStyle = .warning
    alert.messageText = problem.title
    alert.informativeText = problem.text
    let buttons = problem.buttons.map(alert.addButton(withTitle:))
    if buttons.count > 1 { buttons.last!.keyEquivalent = "\u{1b}" }
    return problem.buttons[alert.runModal().rawValue - NSApplication.ModalResponse.alertFirstButtonReturn.rawValue]
  }

  // address: the mod's page. start: comes back when it is there.
  init(address: URL, start: @escaping (@escaping @MainActor (String) -> Void) async throws(Problem) -> Void) {
    self.address = address
    self.start = start
    let c = WKWebViewConfiguration()
    c.websiteDataStore = .nonPersistent()
    c.mediaTypesRequiringUserActionForPlayback = []   // the sounds of a match
    c.preferences.tabFocusesLinks = true              // Tab goes to every control, not only to text fields and lists
    web = WKWebView(frame: .zero, configuration: c)
    super.init()
    web.navigationDelegate = self
    web.pageZoom = size
    title = web.observe(\.title) { [weak self] web, _ in MainActor.assumeIsolated { if let t = web.title, !t.isEmpty { self?.window.title = t } } }
    window.title = "FM27 Access"
    window.contentView = web
    window.isReleasedWhenClosed = false
    window.isRestorable = false
    window.tabbingMode = .disallowed
    window.center()
    window.setFrameAutosaveName("window")
  }

  // --- the game and its page ---
  func begin() {
    // Without this macOS slows an app down whose window is covered.
    awake = ProcessInfo.processInfo.beginActivity(options: .userInitiatedAllowingIdleSystemSleep, reason: "The mod's page follows the game")
    web.loadHTMLString(Companion.first, baseURL: nil)
    front()
    for app in NSWorkspace.shared.runningApplications { since[app.processIdentifier] = .distantPast }
    apps.addObserver(self, selector: #selector(cameUp), name: NSWorkspace.didActivateApplicationNotification, object: nil)
    starting = Task { await run() }
  }

  private func run() async {
    let looking = Task { () async -> Result<Bool, Problem> in do throws(Problem) { return .success(try await update(tell, asks)) } catch { return .failure(error) } }
    skip = looking.cancel
    switch await looking.value {
    case .success(true): return leave()
    case _ where closing != nil: return
    case .success(false): break
    case .failure(let problem):
      if asks(problem), let page = problem.opens { open(page); return leave() }
    }
    while true {
      do { try await start(tell); return load() } catch {
        if closing != nil { return }
        guard asks(error) else { return leave() }
        if let page = error.opens { open(page); return leave() }
      }
    }
  }

  // Whether the player presses the first button. VoiceOver reads the alert and then the window again, and until then the page is quiet.
  private func asks(_ problem: Problem) -> Bool {
    tell("")
    front()
    let yes = ask(problem) == problem.button
    web.evaluateJavaScript("from = Date.now() + 1000")
    return yes
  }

  // The page until the game's own is there. VoiceOver says each new word on it, the first one when it is done with the window.
  private static let first = """
    <!doctype html><html lang="en"><title>FM27 Access</title><h1>FM27 Access</h1><p id="now"></p><button id="skip" onclick="location = 'skip:'" hidden>Play Now</button>
    <script>
    let soon, from;
    function tell(text, may, wait) {
      now.textContent = text; skip.hidden = !may; from ??= Date.now() + wait;
      clearTimeout(soon); if (text) soon = setTimeout(() => document.ariaNotify(text), from - Date.now());
    }
    </script>
    """
  private func tell(_ text: String) { tell(text, false) }
  // may: whether the player can have the game at once
  private func tell(_ text: String, _ may: Bool) {
    now = (text, may)
    if listens { show(after: 0) }
  }
  private func show(after wait: Int) { web.evaluateJavaScript("tell(\(String(decoding: try! JSONEncoder().encode(now.0), as: UTF8.self)), \(now.1), \(wait))") }

  private func load() { web.load(URLRequest(url: address, cachePolicy: .reloadIgnoringLocalCacheData)) }

  func webView(_ web: WKWebView, didFinish navigation: WKNavigation!) {
    guard ours(web.url) else { listens = true; if !now.0.isEmpty { show(after: 1000) }; return }
    guard !shown else { return }
    shown = true
    window.makeFirstResponder(web)
    Task { await follow() }
  }

  func webView(_ web: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) { again(error) }
  func webView(_ web: WKWebView, didFail navigation: WKNavigation!, withError error: Error) { again(error) }
  func webViewWebContentProcessDidTerminate(_ web: WKWebView) { load() }

  private func again(_ error: Error) {
    guard (error as NSError).domain == NSURLErrorDomain, (error as NSError).code != NSURLErrorCancelled else { return }
    DispatchQueue.main.asyncAfter(deadline: .now() + 2) { self.load() }
  }

  private func ours(_ u: URL?) -> Bool { u?.scheme == address.scheme && u?.host() == address.host() && u?.port == address.port }
  func webView(_ web: WKWebView, decidePolicyFor action: WKNavigationAction) async -> WKNavigationActionPolicy {
    if action.request.url?.scheme == "skip" { skip() }
    return ours(action.request.url) || action.request.url?.scheme == "about" ? .allow : .cancel
  }

  // The game's own window opens at about the time its page is ready. macOS brings it to the front then, and once more when it
  // has filled the screen. The mod comes forward a second after the last of these. Later the game stays when the player goes there.
  // For the mod macOS leaves the game's screen, and then Finder can put itself in front. The mod comes back from that once.
  @objc private func cameUp(_ note: Notification) {
    guard let app = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication else { return }
    let pid = app.processIdentifier, first = since[pid] ?? .now
    since[pid] = first
    if let game, pid == pid_t(game.handle), first.timeIntervalSinceNow > -5 { forward() }
    if app.bundleIdentifier == "com.apple.finder", came.timeIntervalSinceNow > -3 { forward(again: true) }
  }

  private func forward(again: Bool = false) {
    coming?.cancel()
    coming = Task {
      try? await Task.sleep(for: .seconds(again ? 0.2 : 1))
      if Task.isCancelled { return }
      came = again ? .distantPast : .now
      front()
    }
  }

  // The window comes forward when the page is ready and closes with the game.
  private func follow() async {
    while true {
      if let pid = await Setup.game(address) {
        let source = DispatchSource.makeProcessSource(identifier: pid, eventMask: .exit, queue: .main)
        source.setEventHandler { MainActor.assumeIsolated { self.leave() } }
        source.activate()
        game = source
        forward()
        return
      }
      try? await Task.sleep(for: .seconds(2))
    }
  }

  // --- the app ---
  func applicationDidFinishLaunching(_ notification: Notification) { NSApp.mainMenu = menu(); begin() }
  // Command+Q quits the game. It asks the player first, and this app closes with it. When the Mac shuts down, macOS asks the game itself.
  func applicationShouldTerminate(_ app: NSApplication) -> NSApplication.TerminateReply {
    let shutsDown = NSAppleEventManager.shared().currentAppleEvent?.attributeDescriptor(forKeyword: AEKeyword(kAEQuitReason)) != nil
    guard !alone, !shutsDown, runs() else { return .terminateNow }
    closing?.cancel()
    closing = Task { await close() }
    starting?.cancel()
    skip()
    return .terminateCancel
  }
  private func close() async {
    var sent = false
    if !shown { tell("Football Manager is closing.") }
    while !Task.isCancelled, !sent || game == nil {   // from then on follow() waits for the end of the game
      if !runs() { return leave() }
      // macOS lists the game a few seconds after its start, and only then it can be asked.
      if !sent, let it = playing() {
        guard it.terminate() else { return leave() }
        sent = true
        if !shown { load() }   // the game asks the player on its page
      }
      try? await Task.sleep(for: .milliseconds(200))
    }
  }
  private func leave() {
    alone = true
    quit()
  }
  func applicationWillTerminate(_ notification: Notification) { starting?.cancel() }
  func applicationShouldTerminateAfterLastWindowClosed(_ app: NSApplication) -> Bool {
    alone = true   // the game goes on
    return true
  }
  func applicationShouldHandleReopen(_ app: NSApplication, hasVisibleWindows: Bool) -> Bool {
    if window.isMiniaturized { window.deminiaturize(nil) }
    window.makeKeyAndOrderFront(nil)
    return false
  }

  // The page gets every key first, so a menu command only works with keys the mod does not use.
  func menu() -> NSMenu {
    let bar = NSMenu(), name = "FM27 Access"
    func add(_ title: String, _ items: [NSMenuItem]) {
      let holder = NSMenuItem(), menu = NSMenu(title: title)
      items.forEach(menu.addItem)
      holder.submenu = menu
      bar.addItem(holder)
    }
    func item(_ title: String, _ action: Selector, _ key: String = "", _ held: NSEvent.ModifierFlags = .command) -> NSMenuItem {
      let i = NSMenuItem(title: title, action: action, keyEquivalent: key)
      i.keyEquivalentModifierMask = held
      if responds(to: action) { i.target = self }
      return i
    }
    let equals = item("Zoom In", #selector(zoomIn), "=")   // the plus key without Shift
    equals.isHidden = true
    equals.allowsKeyEquivalentWhenHidden = true
    add(name, [item("About \(name)", #selector(NSApplication.orderFrontStandardAboutPanel(_:))), .separator(),
      item("Hide \(name)", #selector(NSApplication.hide(_:)), "h"), item("Hide Others", #selector(NSApplication.hideOtherApplications(_:)), "h", [.command, .option]), item("Show All", #selector(NSApplication.unhideAllApplications(_:))), .separator(),
      item("Quit \(name)", #selector(NSApplication.terminate(_:)), "q")])
    add("Edit", [item("Undo", Selector(("undo:")), "z"), item("Redo", Selector(("redo:")), "Z"), .separator(),
      item("Cut", #selector(NSText.cut(_:)), "x"), item("Copy", #selector(NSText.copy(_:)), "c"), item("Paste", #selector(NSText.paste(_:)), "v"), item("Select All", #selector(NSText.selectAll(_:)), "a")])
    add("View", [item("Reload Page", #selector(reloadPage), "r"), .separator(), item("Actual Size", #selector(actualSize), "0"), item("Zoom In", #selector(zoomIn), "+"), equals, item("Zoom Out", #selector(zoomOut), "-")])
    add("Window", [item("Minimize", #selector(NSWindow.performMiniaturize(_:)), "m"), item("Zoom", #selector(NSWindow.performZoom(_:))), .separator(), item("Close", #selector(NSWindow.performClose(_:)), "w")])
    add("Help", [item("How to Play and All Commands", #selector(howToPlay)), item("Report a Problem…", #selector(reportProblem)), item("Show Log Files", #selector(showLogs))])
    return bar
  }

  @objc private func howToPlay() { open(URL(string: Setup.site + "#how-to-play")!) }
  @objc private func reportProblem() { open(report()) }
  @objc private func showLogs() { if let folder = try? logs() { open(folder) } }

  @objc private func reloadPage() { if shown { load() } }

  // The size of the page is kept for the next time.
  private var size: Double {
    get { let s = UserDefaults.standard.double(forKey: "size"); return s == 0 ? 1 : s }
    set { let s = min(max(newValue, 0.5), 3); UserDefaults.standard.set(s, forKey: "size"); web.pageZoom = s }
  }
  @objc private func zoomIn() { size *= 1.2 }
  @objc private func zoomOut() { size /= 1.2 }
  @objc private func actualSize() { size = 1 }
}
