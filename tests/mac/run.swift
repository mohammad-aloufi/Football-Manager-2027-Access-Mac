// Runs game.js, lists.js and keys.js in Safari's engine, off screen, one fresh page per test.
//   swiftc run.swift -o run && ./run <Server folder | page made by the mod.html> [words of a test name]
// Keys go to the kind of view Safari uses. macOS lets no program press things in that one the way VoiceOver does without
// the user's approval, so those tests use Apple's older view, which runs the same engine inside this program.
import Cocoa
import WebKit

let server = CommandLine.arguments[1], only = CommandLine.arguments.count > 2 ? CommandLine.arguments[2] : ""
let here = URL(fileURLWithPath: #filePath).deletingLastPathComponent().path
func text(_ path: String) -> String { ((try? String(contentsOfFile: path, encoding: .utf8)) ?? "").replacingOccurrences(of: "</script", with: "<\\/script") }
let tests = ["game", "lists", "keys"].map { text(here + "/\($0).js") }.joined(separator: "\n"), morph = text(server + "/idiomorph.min.js"), app = text(server + "/app.js"), mac = text(server + "/mac.js")
if tests.isEmpty || tests.hasPrefix("\n") { print("cannot read the tests in \(here)"); exit(2) }
let made = server.hasSuffix(".html") ? (try! String(contentsOfFile: server, encoding: .utf8)) : ""

func page(_ withMac: Bool) -> String {
  let start = "<script>\(tests)\ndocument.getElementById('fmroot').innerHTML = bodyHtml();</script>"
  if !made.isEmpty { return made.replacingOccurrences(of: "<div id=\"fmroot\"></div>", with: "<div id=\"fmroot\"></div>" + start) }
  return "<!doctype html><html lang=en><meta charset=utf-8><title>t</title><body><p id=fmlive aria-live=polite></p><div id=fmroot></div>"
    + start + [morph, "var FMTOKEN = 'screen1';", app, withMac ? mac : ""].map { "<script>\($0)</script>" }.joined()
}

// Safari's own menus are caught before they reach the screen. With the Mac part there should be none.
var caught: [String] = []
func catchMenus() {
  let show = NSSelectorFromString("popUpMenu:atLocation:width:forView:withSelectedItem:withFont:withFlags:withOptions:")
  let instead: @convention(block) (AnyObject, NSMenu) -> Void = { _, m in caught.append(m.items.map(\.title).joined(separator: ", ")) }
  var n: UInt32 = 0, done = 0; let all = objc_copyClassNamesForImage(class_getImageName(NSMenu.self)!, &n)!
  for i in 0..<Int(n) { let name = String(cString: all[i]); guard name.contains("Menu"), let c = NSClassFromString(name) else { continue }
    var k: UInt32 = 0; let l = class_copyMethodList(c, &k); for j in 0..<Int(k) where method_getName(l![j]) == show { method_setImplementation(l![j], imp_implementationWithBlock(instead)); done += 1 } }
  if done == 0 { print("cannot catch menus on this macOS, so nothing was run"); exit(3) }
}

let keys: [String: (String, UInt16)] = ["Space": (" ", 49), "Enter": ("\r", 36), "Escape": ("\u{1B}", 53), "Tab": ("\t", 48), "ArrowUp": ("\u{F700}", 126), "ArrowDown": ("\u{F701}", 125), "Home": ("\u{F729}", 115), "End": ("\u{F72B}", 119), "KeyL": ("l", 37), "KeyF": ("f", 3),
  "ArrowLeft": ("\u{F702}", 123), "ArrowRight": ("\u{F703}", 124), "KeyC": ("c", 8), "KeyH": ("h", 4), "KeyI": ("i", 34), "KeyM": ("m", 46), "KeyP": ("p", 35), "KeyS": ("s", 1), "BracketLeft": ("[", 33), "BracketRight": ("]", 30),
  "Backslash": ("\\", 42), "Backquote": ("`", 50), "Digit0": ("0", 29), "Digit1": ("1", 18), "Digit2": ("2", 19), "Digit3": ("3", 20), "Digit4": ("4", 21), "Digit5": ("5", 23), "Digit6": ("6", 22), "Digit7": ("7", 26), "Digit8": ("8", 28), "Digit9": ("9", 25), "Minus": ("-", 27), "Equal": ("=", 24)]

// Says it is on the screen. In a hidden page Safari's engine lets timers wait for a second and more.
class Window: NSWindow {
  override var isVisible: Bool { true }
  override var occlusionState: NSWindow.OcclusionState { .visible }
}

@MainActor class Page {
  let new = WKWebView(frame: NSRect(x: 0, y: 0, width: 1000, height: 1400)); var old: WebView?
  // Never shown, but without a window the page hears nothing about focus. Tall enough that nothing scrolls.
  let window = Window(contentRect: NSRect(x: -9000, y: -9000, width: 1000, height: 1400), styleMask: .borderless, backing: .buffered, defer: true)
  var view: NSView { old?.mainFrame.frameView.documentView ?? new }

  init(_ html: String, voiceOver: Bool) {
    window.isReleasedWhenClosed = false; let url = URL(string: "http://127.0.0.1:9/")
    if voiceOver { old = WebView(frame: new.frame, frameName: nil, groupName: nil); window.contentView = old; old!.mainFrame.loadHTMLString(html, baseURL: url) } else { window.contentView = new; new.loadHTMLString(html, baseURL: url) }
  }
  func js(_ t: String) async -> String { if let o = old { return o.stringByEvaluatingJavaScript(from: t) ?? "" }; return "\((try? await new.evaluateJavaScript(t)) ?? "")" }
  func key(_ name: String) {
    var held = name.components(separatedBy: "+"); let (c, code) = keys[held.removeLast()]!, arrow = code > 114
    var flags: NSEvent.ModifierFlags = arrow ? [.function, .numericPad] : []; for h in held { flags.insert(["Option": .option, "Control": .control, "Command": .command, "Shift": .shift, "Held": []][h]!) }
    // With Option a key types another character.
    let other = ["c": "ç", "s": "ß", "i": "ˆ", "p": "π"][c] ?? "¡", typed = !held.contains("Option") || arrow || code == 36 ? c : held.contains("Shift") ? other.uppercased() : other
    for t in [NSEvent.EventType.keyDown, .keyUp] {
      let e = NSEvent.keyEvent(with: t, location: .zero, modifierFlags: flags, timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber, context: nil, characters: typed, charactersIgnoringModifiers: c, isARepeat: held.contains("Held"), keyCode: code)!
      if t == .keyUp { view.keyUp(with: e) } else if flags.isDisjoint(with: [.control, .command]) || !window.performKeyEquivalent(with: e) { view.keyDown(with: e) }
    }
  }
  func click(_ on: String) async {
    let at = await js("(function(){var r=document.querySelector('\(on)').getBoundingClientRect();return (r.left+9)+' '+(r.top+9)})()").split(separator: " ").map { Double($0)! }
    for t in [NSEvent.EventType.leftMouseDown, .leftMouseUp] {
      let e = NSEvent.mouseEvent(with: t, location: NSPoint(x: at[0], y: 1400 - at[1]), modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber, context: nil, eventNumber: 1, clickCount: 1, pressure: 1)!
      if t == .leftMouseDown { view.mouseDown(with: e) } else { view.mouseUp(with: e) }
    }
  }
  func get(_ e: AnyObject, _ a: String) -> Any? { let s = NSSelectorFromString("accessibilityAttributeValue:"); return e.responds(to: s) ? e.perform(s, with: a)?.takeUnretainedValue() : nil }
  func find(_ e: AnyObject, _ role: String, _ name: String) -> AnyObject? {
    if get(e, "AXRole") as? String == role, [get(e, "AXTitle"), get(e, "AXDescription")].contains(where: { $0 as? String == name }) { return e }
    for k in get(e, "AXChildren") as? [AnyObject] ?? [] { if let f = find(k, role, name) { return f } }; return nil
  }
  // Safari keeps a copy of the page for VoiceOver. What a list shows is renewed there only when the engine reports it, and a new
  // list comes with what it shows. This does the same with the engine's reports.
  var copy: [(list: AnyObject, shows: String)] = [], reports: NSObjectProtocol?
  func shows(_ e: AnyObject) -> String { "\(get(e, "AXValue") ?? "")" }
  func listen(_ e: AnyObject) {
    let all: AnyClass = object_getClass(e)!, on = NSSelectorFromString("accessibilitySetShouldRepostNotifications:")
    unsafeBitCast(method_getImplementation(class_getClassMethod(all, on)!), to: (@convention(c) (AnyClass, Selector, Bool) -> Void).self)(all, on, true)
    reports = NotificationCenter.default.addObserver(forName: nil, object: nil, queue: nil) { [weak self] n in
      guard ["AXMenuItemSelected", "AXValueChanged"].contains(n.userInfo?["notificationName"] as? String), let e = n.object as AnyObject? else { return }
      MainActor.assumeIsolated { if let self, let i = self.copy.firstIndex(where: { $0.list === e }) { self.copy[i].shows = self.shows(e) } }
    }
  }
  func read(_ name: String) -> String {
    guard let e = find(view, "AXPopUpButton", name) else { return "nothing with that name" }
    if reports == nil { listen(e) }
    if !copy.contains(where: { $0.list === e }) { copy.append((e, shows(e))) }
    return copy.first { $0.list === e }!.shows
  }
  func voiceOver(_ role: String, _ name: String, _ action: String) -> Bool { guard let e = find(view, role, name) else { return false }; _ = e.perform(NSSelectorFromString("accessibilityPerformAction:"), with: action); return true }

  func run(_ name: String, _ way: String) async -> String {
    let end = Date().addingTimeInterval(20); while await js("document.readyState+typeof runOne") != "completefunction" { if Date() > end { return "the page did not load" }; await rest(10) }
    window.makeFirstResponder(view); let q = String(data: try! JSONEncoder().encode([name, way]), encoding: .utf8)!; _ = await js("runOne.apply(null,\(q));0")
    while Date() < end {
      let r = await js("RESULT"); if !r.isEmpty { return r }
      for a in (try? JSONSerialization.jsonObject(with: Data((await js("JSON.stringify(REAL.splice(0))")).utf8)) as? [[Any]]) ?? [] {
        let what = a[1] as! String, on = a[2] as! String; var answer = ""
        switch what { case "read": answer = String(data: try! JSONEncoder().encode([read(on)]), encoding: .utf8)! + "[0]"; case "key": key(on); case "click": await click(on); default: if !voiceOver(what == "entry" ? "AXMenuItem" : "AXPopUpButton", on, what == "menu" ? "AXShowMenu" : "AXPress") { return "VoiceOver finds no \(what) \"\(on)\"" } }
        await rest(15); _ = await js("DONE[\(a[0])](\(answer));0")
      }
      await rest(5)
    }
    return "no answer"
  }
  func rest(_ ms: UInt64) async { try? await Task.sleep(nanoseconds: ms * 1_000_000) }
}

NSApplication.shared.setActivationPolicy(.prohibited); catchMenus()
Task { @MainActor in
  let first = Page(page(false), voiceOver: false); _ = await first.run("", "")
  let all = (try? JSONSerialization.jsonObject(with: Data((await first.js("JSON.stringify(plan())")).utf8)) as? [[Any]]) ?? []
  var left = all.filter { (only.isEmpty || ($0[0] as! String).contains(only)) && (made.isEmpty || $0[2] as! Bool) }
  let count = left.count; var failed = 0; if count == 0 { print("no tests found"); exit(2) }
  await withTaskGroup(of: Void.self) { group in
    for _ in 0..<10 { group.addTask { @MainActor in
      while !left.isEmpty {
        let t = left.removeFirst(), name = t[0] as! String, way = t[1] as! String, withMac = t[2] as! Bool
        let r = await Page(page(withMac), voiceOver: way == "voiceover").run(name, way)
        if r != "ok" { failed += 1; print("FAILED \(name) [\(withMac ? "Mac, " + way : "without the Mac part")]\n       \(r)") }
      } } }
  }
  if !caught.isEmpty { failed += 1; print("FAILED: Safari opened a menu of its own \(caught.count) times, first with: \(caught[0])") }
  print("\(max(0, count - failed)) of \(count) passed"); exit(failed == 0 ? 0 : 1)
}
DispatchQueue.main.asyncAfter(deadline: .now() + 100) { print("timed out"); exit(2) }
NSApplication.shared.run()
