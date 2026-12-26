// Makes the files that connect the mod with this game, and checks that the mod fits the game. The loader can do it when the game
// starts, but then the player waits behind a window that does not answer. prepare.swift runs this, and mac/Setup.swift runs that.
// It ends with 0 when all is well, 2 when the mod does not fit this game, 3 when a download failed and 1 for anything else.
// mac/build.sh runs it without the list of what the mod needs, to only make the files, and with "capture" to write that list.
using System.Reflection;
using System.Text.Json;
using BepInEx;
using BepInEx.Logging;
using BepInEx.Unity.Common;
using FM27Access.Speech;

string run = args[0], made = Path.Combine(run, "BepInEx/interop"), fetched = Path.Combine(run, "BepInEx/unity-libs"), mod = Path.Combine(run, "BepInEx/plugins/FM27Access");
Logger.Listeners.Add(new Lines());

// These are the loader's own steps, which it keeps to itself.
static void Step(string type, string method, params object[] with) =>
    Type.GetType(type, true).GetMethod(method, BindingFlags.Static | BindingFlags.Public | BindingFlags.NonPublic).Invoke(null, with);
Step("BepInEx.Preloader.Core.PlatformUtils, BepInEx.Preloader.Core", "SetPlatform");
Paths.SetExecutablePath(Path.Combine(run, "fm.app/Contents/MacOS/Football Manager 27"), Path.Combine(run, "BepInEx"), Path.Combine(run, "dotnet"));
Step("BepInEx.Unity.Common.UnityInfo, BepInEx.Unity.Common", "Initialize", Paths.ExecutablePath, Paths.GameDataPath);
if (UnityInfo.Version is not { Major: 6000, Minor: 3 }) { Console.WriteLine($"The game is made with Unity {UnityInfo.Version}."); return 2; }

Step("BepInEx.Unity.IL2CPP.Il2CppInteropManager, BepInEx.Unity.IL2CPP", "GenerateInteropAssemblies");
if (!File.Exists(Path.Combine(made, "assembly-hash.txt"))) return Directory.EnumerateFiles(fetched, "*.zip").Any() ? 1 : 3;
if (args.Length < 2) return 0;

string needs = args[1];
if (args.Length > 2 && args[2] == "capture")
{
    var used = new[] { "Host", "Plugin", "Navigation", "Speech" }.Select(name => Path.Combine(mod, $"FM27Access.{name}.dll")).ToArray();
    File.WriteAllText(needs, JsonSerializer.Serialize(ManagedApiContract.Capture(used, made)));
    return 0;
}
var missing = ManagedApiContract.Validate(JsonSerializer.Deserialize<ManagedApiContract.TypeContract[]>(File.ReadAllText(needs)), made);
foreach (var line in missing) Console.WriteLine(line);
return missing.Length == 0 ? 0 : 2;

sealed class Lines : ILogListener
{
    public LogLevel LogLevelFilter => LogLevel.All & ~LogLevel.Debug;
    public void LogEvent(object sender, LogEventArgs e) => Console.WriteLine($"[{e.Level}] {e.Data}");
    public void Dispose() { }
}
