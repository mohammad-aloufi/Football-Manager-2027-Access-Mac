// Runs Prepare.dll with the .NET that comes with the mod, so that nobody has to install one. mac/Setup.swift starts it with the
// mod's folder and the list of what the mod needs of the game.
import Foundation

typealias Text = UnsafePointer<CChar>
typealias Start = @convention(c) (Text, Text, Int32, UnsafePointer<Text?>, UnsafePointer<Text?>, UnsafeMutablePointer<UnsafeMutableRawPointer?>, UnsafeMutablePointer<UInt32>) -> Int32
typealias Run = @convention(c) (UnsafeMutableRawPointer?, UInt32, Int32, UnsafePointer<Text?>, Text, UnsafeMutablePointer<UInt32>) -> Int32

let words = Array(CommandLine.arguments.dropFirst())
guard let run = words.first, let program = Bundle.main.path(forResource: "Prepare", ofType: "dll") else { exit(1) }
let libraries = ["dotnet", "BepInEx/core", "BepInEx/plugins/FM27Access"].flatMap { folder in
  ((try? FileManager.default.contentsOfDirectory(atPath: "\(run)/\(folder)")) ?? []).filter { $0.hasSuffix(".dll") }.map { "\(run)/\(folder)/\($0)" }
}
let settings = ["TRUSTED_PLATFORM_ASSEMBLIES": ([program] + libraries).joined(separator: ":"), "NATIVE_DLL_SEARCH_DIRECTORIES": "\(run)/dotnet/", "System.GC.Concurrent": "false"]

func texts(_ of: [String]) -> UnsafePointer<Text?> { let all = UnsafeMutablePointer<Text?>.allocate(capacity: of.count + 1); for (i, t) in of.enumerated() { all[i] = Text(strdup(t)) }; return UnsafePointer(all) }
guard let net = dlopen("\(run)/dotnet/libcoreclr.dylib", RTLD_NOW), let start = dlsym(net, "coreclr_initialize"), let execute = dlsym(net, "coreclr_execute_assembly") else { print(String(cString: dlerror())); exit(1) }
var host: UnsafeMutableRawPointer?, domain: UInt32 = 0, code: UInt32 = 0
let started = unsafeBitCast(start, to: Start.self)(program, "Prepare", Int32(settings.count), texts(Array(settings.keys)), texts(Array(settings.values)), &host, &domain)
guard started == 0 else { print(".NET did not start: \(started)"); exit(1) }
let done = unsafeBitCast(execute, to: Run.self)(host, domain, Int32(words.count), texts(words), program, &code)
exit(done == 0 ? Int32(bitPattern: code) : 1)
