import Cocoa

MainActor.assumeIsolated {
  let library = URL.applicationSupportDirectory
  var setup = Setup(steam: library.appending(path: "Steam"), home: library.appending(path: "FM27 Access"), contents: Bundle.main.bundleURL.appending(path: "Contents"))
  setup.openSteam = { if let steam = NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.valvesoftware.steam") { NSWorkspace.shared.openApplication(at: steam, configuration: .init()) } }
  let companion = Companion(address: Setup.address, start: setup.start), app = NSApplication.shared
  companion.report = { setup.report }
  companion.logs = setup.logs
  companion.runs = { setup.runs }
  companion.playing = { NSWorkspace.shared.runningApplications.first { $0.executableURL?.path == setup.mine } }
  // mac/release.sh writes this address into the app. One that was built for your own Mac has none and stays as it is.
  if let page = (Bundle.main.object(forInfoDictionaryKey: "Updates") as? String).flatMap(URL.init(string:)) {
    companion.update = Update(app: Bundle.main.bundleURL, page: page, logs: library.appending(path: "FM27 Access/logs")) { new in
      let how = NSWorkspace.OpenConfiguration()
      how.createsNewApplicationInstance = true
      let it = try await NSWorkspace.shared.openApplication(at: new, configuration: how)
      try? await Task.sleep(for: .seconds(3))
      if it.isTerminated { throw CocoaError(.executableLoad, userInfo: [NSDebugDescriptionErrorKey: "it closed again at once"]) }
    }.run
  }
  app.setActivationPolicy(.regular)
  app.delegate = companion
  withExtendedLifetime(companion) { app.run() }
}
