import Cocoa

MainActor.assumeIsolated {
  let library = URL.applicationSupportDirectory
  var setup = Setup(steam: library.appending(path: "Steam"), home: library.appending(path: "FM27 Access"), contents: Bundle.main.bundleURL.appending(path: "Contents"))
  setup.openSteam = { if let steam = NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.valvesoftware.steam") { NSWorkspace.shared.openApplication(at: steam, configuration: .init()) } }
  let companion = Companion(address: Setup.address, start: setup.start), app = NSApplication.shared
  companion.report = { setup.report }
  companion.logs = setup.logs
  app.setActivationPolicy(.regular)
  app.delegate = companion
  withExtendedLifetime(companion) { app.run() }
}
