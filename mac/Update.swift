// Looks on GitHub for a newer version of this app, before anything else happens. If the player wants it, it gets it and puts it in
// this one's place. The new one has to be signed by the same developer. Tests: tests/mac/update.sh
import Foundation
import Security

struct Update {
  let app: URL    // this app
  let page: URL   // what GitHub says about the newest version
  let logs: URL
  let open: (URL) async throws -> Void
  var wait = 5.0       // seconds until GitHub has to answer
  var silence = 20.0   // seconds a download may stand still
  var pause = 10.0     // seconds until the player hears again how far it is
  var memory = UserDefaults.standard

  private struct Release: Decodable {
    struct File: Decodable { let name: String, browser_download_url: URL }
    let tag_name: String, assets: [File]
  }
  private struct Broken: Error { let why: String }

  /// Whether the new version is open now, so that this one can go. Throws what the player should know. say gets what is going on,
  /// and whether the player can have the game at once instead. For that the task is cancelled. may asks the player.
  func run(_ say: @escaping @MainActor (String, Bool) -> Void, _ may: @escaping @MainActor (Problem) -> Bool) async throws(Problem) -> Bool {
    await say("Looking for a new version of FM27 Access.", false)
    guard let mine = facts(app)["CFBundleShortVersionString"] as? String, let (newer, file) = await newest(), newer.compare(mine, options: .numeric) == .orderedDescending else { return false }
    if let needs = memory.dictionary(forKey: "needs")?[newer] as? String, !fits(needs) { return false }   // the player knows
    guard [app, app.deletingLastPathComponent()].allSatisfy({ FileManager.default.isWritableFile(atPath: $0.path) }) else {
      throw problem(newer, "FM27 Access can't change the folder it is in. If that isn't your Applications folder, move the app there. Otherwise download the new version yourself.")
    }
    guard await may(Problem(title: "There's a new version of FM27 Access", text: "Version \(newer) is out. You have \(mine). If you update, the app downloads it and restarts.", button: "Update", other: "Not Now")) else { return false }
    await say("Downloading version \(newer). When it's done, the app restarts by itself. If you don't want to wait, press Play Now.", true)
    do { try await install(newer, file, say) } catch let known as Problem { throw known } catch {
      if Task.isCancelled { return false }
      try? FileManager.default.createDirectory(at: logs, withIntermediateDirectories: true)
      try? "\(Date()) \(newer): \(error)\n".write(to: logs.appending(path: "Update.log"), atomically: true, encoding: .utf8)
      throw problem(newer, "It couldn't be installed. You can download it yourself, or play now with the version you have. FM27 Access tries again the next time you open it.")
    }
    return true
  }

  private func problem(_ newer: String, _ text: String) -> Problem {
    Problem(title: "FM27 Access couldn't update itself", text: "Version \(newer) is out. " + text, button: "Open the Download Page", opens: URL(string: Setup.site + "/releases/latest"), other: "Play Now")
  }

  private func facts(_ app: URL) -> NSDictionary { NSDictionary(contentsOf: app.appending(path: "Contents/Info.plist")) ?? [:] }

  // Whether this Mac has the macOS that a new version needs.
  private func fits(_ needs: String) -> Bool {
    let mac = ProcessInfo.processInfo.operatingSystemVersion
    return "\(mac.majorVersion).\(mac.minorVersion).\(mac.patchVersion)".compare(needs, options: .numeric) != .orderedAscending
  }

  // A release has its version in its tag, as in mac-v0.9.0. Without an answer the player just goes on.
  private func newest() async -> (String, URL)? {
    let session = session(wait, wait)
    defer { session.finishTasksAndInvalidate() }
    guard let (data, _) = try? await session.data(from: page), let release = try? JSONDecoder().decode(Release.self, from: data),
      let file = release.assets.first(where: { $0.name.hasPrefix("FM27-Access-Mac") && $0.name.hasSuffix(".zip") }) else { return nil }
    return (String(release.tag_name.drop { !$0.isNumber }), file.browser_download_url)
  }

  private func install(_ newer: String, _ file: URL, _ say: @escaping @MainActor (String, Bool) -> Void) async throws {
    // This folder is on the same disk as the app. So the two can change places in one step.
    let files = FileManager.default, folder = try files.url(for: .itemReplacementDirectory, in: .userDomainMask, appropriateFor: app, create: true)
    defer { try? files.removeItem(at: folder) }
    let zip = folder.appending(path: "new.zip"), inside = folder.appending(path: "new")
    try await download(file, zip, say)
    try unpack(zip, inside)
    guard let new = try files.contentsOfDirectory(at: inside, includingPropertiesForKeys: nil).first(where: { $0.pathExtension == "app" }), facts(new)["CFBundleShortVersionString"] as? String == newer else { throw Broken(why: "version \(newer) is not in the file") }
    try check(new)
    // It would be downloaded each time, only to be put away again. So the player hears it once.
    if let needs = facts(new)["LSMinimumSystemVersion"] as? String, !fits(needs) {
      memory.set([newer: needs], forKey: "needs")
      throw Problem(title: "There's a new version of FM27 Access", text: "Version \(newer) needs macOS \(needs). Until you update macOS, you can go on with the version you have.", other: "Play Now")
    }
    try Task.checkCancellation()
    guard renamex_np(new.path, app.path, UInt32(RENAME_SWAP)) == 0 else { throw Broken(why: "the apps could not change places: \(String(cString: strerror(errno)))") }
    do { try await open(app) } catch { renamex_np(new.path, app.path, UInt32(RENAME_SWAP)); throw error }
  }

  private func download(_ file: URL, _ to: URL, _ say: @escaping @MainActor (String, Bool) -> Void) async throws {
    let session = session(silence, 3600), watch = Watch()
    let news = Task {
      while true {
        try await Task.sleep(for: .seconds(pause))
        if let it = watch.task, it.countOfBytesExpectedToReceive > 0 { await say("Downloading the new version: \(it.countOfBytesReceived * 100 / it.countOfBytesExpectedToReceive) percent.", true) }
      }
    }
    defer { news.cancel(); session.finishTasksAndInvalidate() }
    let (got, answer) = try await session.download(from: file, delegate: watch)
    guard let code = (answer as? HTTPURLResponse)?.statusCode, code == 200 else { throw Broken(why: "the download page answered \((answer as? HTTPURLResponse)?.statusCode ?? 0)") }
    try FileManager.default.moveItem(at: got, to: to)
  }

  private final class Watch: NSObject, URLSessionTaskDelegate, @unchecked Sendable {
    var task: URLSessionTask?
    func urlSession(_ session: URLSession, didCreateTask task: URLSessionTask) { self.task = task }
  }

  private func session(_ silence: Double, _ whole: Double) -> URLSession {
    let how = URLSessionConfiguration.ephemeral
    how.timeoutIntervalForRequest = silence
    how.timeoutIntervalForResource = whole
    return URLSession(configuration: how)
  }

  private func unpack(_ zip: URL, _ to: URL) throws {
    let it = try Process.run(URL(filePath: "/usr/bin/ditto"), arguments: ["-x", "-k", zip.path, to.path])
    it.waitUntilExit()
    guard it.terminationStatus == 0 else { throw Broken(why: "the file could not be unpacked") }
  }

  // This app's own signature says who made it. The new one has to have the same maker, and nobody may have changed it since.
  private func check(_ new: URL) throws {
    var mine: SecStaticCode?, maker: SecRequirement?, code: SecStaticCode?
    func ok(_ result: OSStatus) throws { guard result == errSecSuccess else { throw Broken(why: "the signature: \(SecCopyErrorMessageString(result, nil) as String? ?? "\(result)")") } }
    try ok(SecStaticCodeCreateWithPath(app as CFURL, [], &mine))
    try ok(SecCodeCopyDesignatedRequirement(mine!, [], &maker))
    try ok(SecStaticCodeCreateWithPath(new as CFURL, [], &code))
    try ok(SecStaticCodeCheckValidity(code!, SecCSFlags(rawValue: kSecCSCheckAllArchitectures | kSecCSCheckNestedCode | kSecCSStrictValidate), maker))
  }
}
