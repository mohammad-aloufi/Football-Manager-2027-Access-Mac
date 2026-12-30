// The finished app gets a clean Mac ready. app.sh runs this.
import Foundation

@main struct Run {
  @MainActor static func main() async throws {
    let files = FileManager.default, all = URL(filePath: CommandLine.arguments[1]), real = URL(filePath: CommandLine.arguments[2]).appending(path: "Contents"), steam = all.appending(path: "Steam"), home = all.appending(path: "Application Support/FM27 Access"), run = home.appending(path: "run")
    let game = steam.appending(path: "steamapps/common/Football Manager 27/fm.app/Contents"), started = all.appending(path: "started"), contents = all.appending(path: "FM27 Access.app/Contents"); var failed = 0
    func check(_ what: String, _ ok: Bool, _ why: Any = "") { print(ok ? "ok      \(what)" : "FAILED  \(what) \(why)"); if !ok { failed += 1 } }
    func count(_ folder: String, _ end: String) -> Int { (try? files.contentsOfDirectory(atPath: run.appending(path: folder).path).filter { $0.hasSuffix(end) }.count) ?? 0 }

    try files.createDirectory(at: game.appending(path: "MacOS"), withIntermediateDirectories: true); try files.copyItem(at: real.appending(path: "Info.plist"), to: game.appending(path: "Info.plist")); try files.copyItem(at: all.appending(path: "game"), to: game.appending(path: "MacOS/Football Manager 27"))
    for part in ["Frameworks", "PlugIns", "Resources"] { try files.createSymbolicLink(at: game.appending(path: part), withDestinationURL: real.appending(path: part)) }
    try "\"path\" \"\(steam.path)\"".write(to: steam.appending(path: "steamapps/libraryfolders.vdf"), atomically: false, encoding: .utf8); try "\"StateFlags\" \"4\" \"installdir\" \"Football Manager 27\"".write(to: steam.appending(path: "steamapps/appmanifest_4530370.acf"), atomically: false, encoding: .utf8)
    func setup(_ contents: URL) -> Setup { var it = Setup(steam: steam, home: home, contents: contents); it.programs = { ["/x/steam_osx"] }; it.pageUp = { files.fileExists(atPath: started.path) }; it.wait = 20; it.extra = ["PRETEND": all.path]; return it }
    var it = setup(contents)
    func play(_ told: Int) async -> Double {
      let then = Date(); var said = 0; try? files.removeItem(at: started)
      do { try await it.start { _ in said += 1 } } catch { check("starts", false, "\(error.title): \(error.text)\n\((try? String(contentsOf: home.appending(path: "logs/Setup.log"), encoding: .utf8))?.suffix(1500) ?? "")") }
      check("tells the player \(told) times", said == told, said); let took = Date().timeIntervalSince(then); try? "".write(to: all.appending(path: "end"), atomically: false, encoding: .utf8); try? await Task.sleep(for: .milliseconds(200)); try? files.removeItem(at: all.appending(path: "end")); return took
    }
    let mod = "BepInEx/plugins/FM27Access", marks = run.appending(path: "\(mod)/bookmarks.json"), older = CommandLine.arguments.dropFirst(3).first
    if let older { it = setup(URL(filePath: older).appending(path: "Contents")); _ = await play(2); try "mine".write(to: marks, atomically: false, encoding: .utf8); it = setup(contents) }
    let first = await play(2); print("        first start: \(Int(first)) seconds until the game opens")
    check("made the files from the game", count("BepInEx/interop", ".dll") > 150, count("BepInEx/interop", ".dll")); check("has the loader", count("BepInEx/core", ".dll") > 30 && count("dotnet", ".dll") > 160 && count("dotnet", ".dylib") > 10)
    for f in try files.contentsOfDirectory(atPath: contents.appending(path: "Resources/Loader/\(mod)").path) { check("has the app's own \(f)", files.contentsEqual(atPath: contents.appending(path: "Resources/Loader/\(mod)/\(f)").path, andPath: run.appending(path: "\(mod)/\(f)").path)) }
    if older != nil { check("the player's bookmarks stay", (try? String(contentsOf: marks, encoding: .utf8)) == "mine") }
    let how = (try? String(contentsOf: started, encoding: .utf8)) ?? ""; check("starts the copy of the launcher with the loader", how.contains("DYLD_INSERT_LIBRARIES=\(run.path)/libdoorstop.dylib") && how.contains("/run/fm.app/Contents/MacOS/Football Manager 27"), how)
    let second = await play(1); print("        second start: \(String(format: "%.1f", second)) seconds"); check("the second start is quick", second < 4, second)
    var marked = 0; for case let f as URL in files.enumerator(at: home, includingPropertiesForKeys: nil)! where getxattr(f.path, "com.apple.quarantine", nil, 0, 0, XATTR_NOFOLLOW) >= 0 { marked += 1 }; check("no copy has the browser's mark", marked == 0, marked)
    exit(failed == 0 ? 0 : 1)
  }
}
