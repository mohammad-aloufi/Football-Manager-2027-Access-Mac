// Gets this Mac ready for the mod and starts the game with it. The game in Steam's folder is only read: the mod starts a copy of
// its small launcher, which lies in a folder of its own beside links to the real game. Tests: tests/mac/setup.sh
import Foundation

/// What is in the way, in words for the player. The button opens a page, or goes on once the player has put it right. Also a question,
/// and then the button is the yes.
struct Problem: Error, Equatable {
  let title: String, text: String
  var button: String?, opens: URL?, other = "Quit"
  var buttons: [String] { [button, other].compactMap { $0 } }
}

struct Setup {
  static let site = "https://github.com/mohammad-aloufi/Football-Manager-2027-Access-Mac"
  static let number = "4530370"   // the full game in Steam
  static let launcher = "fm.app/Contents/MacOS/Football Manager 27"

  let steam: URL      // Steam's own folder. It knows where the games are.
  let home: URL       // where the mod keeps its files
  let contents: URL   // this app's Contents
  // The tests put something else in the place of these.
  var programs: () -> [String] = Setup.running
  var openSteam: () -> Void = {}
  var pageUp: () async -> Bool = { await Setup.page() }
  var wait = 180      // seconds until the mod's page has to be there
  var limit = 600.0   // seconds a helper may take, with its downloads
  var extra: [String: String] = [:]

  private var files: FileManager { .default }
  private var run: URL { home.appending(path: "run") }
  var mine: String { run.appending(path: Setup.launcher).path }   // the game with the mod
  var runs: Bool { programs().contains(mine) }
  private var records: URL { home.appending(path: "logs") }
  private var settings: [String] { ["bookmarks.json", "soundsettings.json"].map { "BepInEx/plugins/FM27Access/\($0)" } }

  /// Comes back when the mod's page is there. say gets what is going on, for the player.
  func start(_ say: @escaping @MainActor (String) -> Void) async throws(Problem) {
    do { try await begin(say) } catch let known as Problem { throw known } catch { throw reported("FM27 Access couldn't start the game", error.localizedDescription) }
  }

  private func begin(_ say: @escaping @MainActor (String) -> Void) async throws {
    if await pageUp() { return }
    let open = programs().filter { $0.hasSuffix("/" + Setup.launcher) }
    var game: Process?
    if open.isEmpty {
      let (app, done) = try find()
      guard programs().contains(where: { $0.hasSuffix("/steam_osx") }) else {
        openSteam()
        throw Problem(title: "Steam wasn't open", text: "FM27 Access has opened it. Sign in if Steam asks you to. When Steam is ready, press Start Game.", button: "Start Game")
      }
      guard done else { throw Problem(title: "Steam hasn't finished with Football Manager", text: "It still has to install or update the game. Let it finish, then press Try Again.", button: "Try Again") }
      try files.createDirectory(at: records, withIntermediateDirectories: true)
      try await prepare(app, say)
      await say("Football Manager is starting. This takes about a minute.")
      game = try launch()
    } else if open.contains(mine) {
      await say("Football Manager is open. The mod is still loading.")
    } else {
      throw Problem(title: "Football Manager is already open", text: "It was started without the mod. Close it, then press Try Again.", button: "Try Again")
    }
    let end = Date().addingTimeInterval(Double(wait))
    while Date() < end {
      if await pageUp() { return }
      if let game, !game.isRunning { throw reported("Football Manager closed before it was ready", "Check that you're signed in to Steam, then open FM27 Access again.") }
      if game == nil, !runs { return try await begin(say) }   // it was closing, so now it's time for a new one
      try await Task.sleep(for: .milliseconds(300))
    }
    throw reported("The mod didn't get ready", "Close Football Manager if it's still open, then open FM27 Access again.")
  }

  // What the player can do nothing about, or not much.
  private func reported(_ title: String, _ text: String) -> Problem { Problem(title: title, text: text + " If it keeps happening, press Report a Problem.", button: "Report a Problem", opens: report) }

  /// The form for a report, with the versions filled in.
  var report: URL {
    let mac = ProcessInfo.processInfo.operatingSystemVersion
    func version(_ of: URL, _ key: String = "CFBundleShortVersionString") -> String? { NSDictionary(contentsOf: of.appending(path: "Info.plist"))?[key] as? String }
    let mod = version(contents).map { "\($0) (\(version(contents, "CFBundleVersion") ?? "?"))" }
    var form = URLComponents(string: Setup.site + "/issues/new")!
    form.queryItems = [("template", "01-bug-report.yml"), ("macos-version", "\(mac.majorVersion).\(mac.minorVersion)"), ("game-version", (try? find()).flatMap { version($0.app) }), ("mod-version", mod)].compactMap { name, value in value.map { URLQueryItem(name: name, value: $0) } }
    return form.url!
  }

  // --- the game in Steam ---
  // Steam's lists have lines like "path"  "/Users/…/Steam".
  private func values(_ key: String, _ list: URL) -> [String] {
    guard let text = try? String(contentsOf: list, encoding: .utf8), let line = try? Regex("\"\(key)\"\\s+\"([^\"]*)\"", as: (Substring, Substring).self) else { return [] }
    return text.matches(of: line).map { String($0.output.1) }
  }

  // The game, and whether Steam is done with it.
  private func find() throws -> (app: URL, done: Bool) {
    for place in [steam.path] + values("path", steam.appending(path: "steamapps/libraryfolders.vdf")) {
      let library = URL(filePath: place).appending(path: "steamapps"), entry = library.appending(path: "appmanifest_\(Setup.number).acf")
      guard let folder = values("installdir", entry).first else { continue }
      let app = library.appending(path: "common/\(folder)/fm.app/Contents")
      // 4 is installed and up to date, 64 is running
      let state = values("StateFlags", entry).first.flatMap { Int($0) } ?? 0
      return (app, state | 64 == 68 && parts.allSatisfy { files.fileExists(atPath: app.appending(path: $0).path) })
    }
    throw Problem(title: "Football Manager 2027 isn't on this Mac", text: "FM27 Access needs the full game from Steam. Install it in Steam, then open FM27 Access again.")
  }

  // What the mod is made to fit. When one of these changes, it has to be done again.
  private let parts = ["Info.plist", "MacOS/Football Manager 27", "Frameworks/GameAssembly.dylib", "Resources/Data/il2cpp_data/Metadata/global-metadata.dat"]

  // --- the mod's own folder ---
  private func prepare(_ app: URL, _ say: @MainActor (String) -> Void) async throws {
    let mod = contents.appending(path: "Resources/Loader"), ready = "ready.txt"
    let now = try ([String(contentsOf: mod.appending(path: "made.txt"), encoding: .utf8), app.path] + parts.map {
      let part = try files.attributesOfItem(atPath: app.appending(path: $0).path)
      return "\(part[.size] ?? 0) \((part[.modificationDate] as? Date)?.timeIntervalSince1970 ?? 0) \($0)"
    }).joined(separator: "\n")
    if (try? String(contentsOf: run.appending(path: ready), encoding: .utf8)) == now { return }
    await say("Getting the mod ready for your game. This takes about a minute and only happens the first time and after updates.")

    // Everything is made in a new folder, which takes the old one's place at the end. So nothing is ever half done.
    let new = home.appending(path: "new")
    try? files.removeItem(at: new)
    try files.copyItem(at: mod, to: new)
    for library in try files.contentsOfDirectory(at: contents.appending(path: "Frameworks"), includingPropertiesForKeys: nil) {
      let folder = ["libdoorstop.dylib": "", "libdobby.dylib": "BepInEx/core/"][library.lastPathComponent] ?? "dotnet/"
      try files.copyItem(at: library, to: new.appending(path: folder + library.lastPathComponent))
    }
    for kept in settings + ["BepInEx/unity-libs"] where files.fileExists(atPath: run.appending(path: kept).path) {
      try files.copyItem(at: run.appending(path: kept), to: new.appending(path: kept))
    }
    let copy = new.appending(path: "fm.app/Contents")
    try files.createDirectory(at: copy.appending(path: "MacOS"), withIntermediateDirectories: true)
    for part in parts.prefix(2) { try files.copyItem(at: app.appending(path: part), to: copy.appending(path: part)) }
    unmark(new)
    for part in ["Frameworks", "PlugIns", "Resources"] { try files.createSymbolicLink(at: copy.appending(path: part), withDestinationURL: app.appending(path: part)) }
    // The launcher needs a few more rights than the game gives it. That takes a new signature, made on this Mac. It covers the links too.
    guard try await finish("/usr/bin/codesign", ["--force", "--sign", "-", "--entitlements", contents.appending(path: "Resources/launcher.plist").path, new.appending(path: "fm.app").path]) == 0 else { throw failed }
    try files.createSymbolicLink(at: new.appending(path: "Data"), withDestinationURL: app.appending(path: "Resources/Data"))
    try files.createSymbolicLink(at: new.appending(path: "GameAssembly.dylib"), withDestinationURL: app.appending(path: "Frameworks/GameAssembly.dylib"))
    try Setup.number.write(to: new.appending(path: "steam_appid.txt"), atomically: false, encoding: .utf8)

    switch try await finish(contents.appending(path: "MacOS/prepare").path, [new.path, contents.appending(path: "Resources/required-api.json").path]) {
    case 0: break
    case 2: throw Problem(title: "This FM27 Access doesn't fit your Football Manager", text: "The game was probably updated. Until there is a new version of FM27 Access, you can play without the mod by starting the game in Steam.", button: "Look for a New Version", opens: URL(string: Setup.site + "/releases"))
    case 3: throw Problem(title: "FM27 Access couldn't download its files", text: "It needs a few from the internet the first time. Check your internet connection, then press Try Again.", button: "Try Again")
    default: throw failed
    }
    try now.write(to: new.appending(path: ready), atomically: false, encoding: .utf8)
    // The two change places in one step. So the player's settings are always there, whatever happens in between.
    if renamex_np(new.path, run.path, UInt32(RENAME_SWAP)) == 0 { try? files.removeItem(at: new) } else { try files.moveItem(at: new, to: run) }
  }

  private var failed: Problem { reported("FM27 Access couldn't get ready", "Open FM27 Access again.") }

  // Safari marks what it downloads. The app was checked when it was opened, and macOS would stop its marked copies inside the game.
  private func unmark(_ folder: URL) {
    let inside = files.enumerator(at: folder, includingPropertiesForKeys: nil)?.allObjects as? [URL] ?? []
    for file in [folder] + inside { removexattr(file.path, "com.apple.quarantine", XATTR_NOFOLLOW) }
  }

  // Runs a program to its end. What it says goes to a log. A download can hang. After a while that counts as one that failed.
  private func finish(_ program: String, _ words: [String]) async throws -> Int32 {
    let it = Process()
    it.executableURL = URL(filePath: program)
    it.arguments = words
    try write(it, "Setup.log")
    let end = Date(timeIntervalSinceNow: limit), clock = Task { try await Task.sleep(for: .seconds(limit)); it.terminate() }
    defer { clock.cancel() }
    let result = try await withTaskCancellationHandler {
      try await withCheckedThrowingContinuation { then in
        it.terminationHandler = { then.resume(returning: $0.terminationReason == .exit ? $0.terminationStatus : -1) }
        do { try it.run() } catch { it.terminationHandler = nil; then.resume(throwing: failed) }
      }
    } onCancel: { if it.isRunning { it.terminate() } }
    return result != 0 && Date() > end ? 3 : result
  }

  private func write(_ program: Process, _ log: String) throws {
    let path = records.appending(path: log)
    files.createFile(atPath: path.path, contents: nil)
    let to = try FileHandle(forWritingTo: path)
    program.standardOutput = to
    program.standardError = to
    program.standardInput = FileHandle.nullDevice
  }

  // --- the start ---
  private func launch() throws -> Process {
    for (log, before) in [(run.appending(path: "BepInEx/LogOutput.log"), "Mod before.log"), (records.appending(path: "Player.log"), "Player before.log")] where files.fileExists(atPath: log.path) {
      try? files.removeItem(at: records.appending(path: before))
      try? files.moveItem(at: log, to: records.appending(path: before))
    }
    let r = run.path, game = Process()
    game.executableURL = run.appending(path: Setup.launcher)
    game.arguments = ["-logFile", records.appending(path: "Player.log").path]
    game.currentDirectoryURL = run
    game.environment = ProcessInfo.processInfo.environment.merging([
      "DOORSTOP_ENABLED": "1", "DOORSTOP_IGNORE_DISABLED_ENV": "0", "DOORSTOP_TARGET_ASSEMBLY": "\(r)/BepInEx/core/BepInEx.Unity.IL2CPP.dll",
      "DOORSTOP_CLR_RUNTIME_CORECLR_PATH": "\(r)/dotnet/libcoreclr.dylib", "DOORSTOP_CLR_CORLIB_DIR": "\(r)/dotnet",
      "BEPINEX_GAME_ASSEMBLY_PATH": "\(r)/fm.app/Contents/Frameworks/GameAssembly.dylib", "BEPINEX_FAIL_FAST": "", "BEPINEX_PRELOADER_LOG": records.appending(path: "Loader-error.log").path,
      "SteamAppId": Setup.number, "SteamGameId": Setup.number, "SteamOverlayGameId": Setup.number,
      "DYLD_LIBRARY_PATH": "\(r)/dotnet", "DYLD_INSERT_LIBRARIES": "\(r)/libdoorstop.dylib",
    ]) { $1 }.merging(extra) { $1 }
    try write(game, "Game.log")
    do { try game.run() } catch { throw failed }
    return game
  }

  /// The folder with the logs, with the mod's newest one in it.
  func logs() throws -> URL {
    try files.createDirectory(at: records, withIntermediateDirectories: true)
    let mod = records.appending(path: "Mod.log")
    try? files.removeItem(at: mod)
    try? files.copyItem(at: run.appending(path: "BepInEx/LogOutput.log"), to: mod)
    return records
  }

  // --- this Mac ---
  static func running() -> [String] {
    let list = Process(), out = Pipe()
    list.executableURL = URL(filePath: "/bin/ps")
    list.arguments = ["-axo", "comm="]
    list.standardOutput = out
    guard (try? list.run()) != nil else { return [] }
    return String(decoding: out.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self).split(separator: "\n").map(String.init)
  }

  static let address = URL(string: "http://127.0.0.1:8787/")!
  private static func get(_ from: URL) async -> Data? {
    let session = URLSession(configuration: .ephemeral)
    defer { session.finishTasksAndInvalidate() }
    let answer = try? await session.data(for: URLRequest(url: from, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 3))
    return (answer?.1 as? HTTPURLResponse)?.statusCode == 200 ? answer?.0 : nil
  }

  /// The number of the game's process, from the mod. Another program may answer at the same address.
  static func game(_ address: URL = Setup.address) async -> pid_t? {
    struct Health: Decodable { let pid: pid_t }
    return await get(address.appending(path: "health")).flatMap { try? JSONDecoder().decode(Health.self, from: $0).pid }
  }
  static func page(_ address: URL = Setup.address) async -> Bool {
    guard await game(address) != nil else { return false }
    return await get(address) != nil
  }
}
