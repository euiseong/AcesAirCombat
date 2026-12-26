import AppKit
import SkyCore

let options = LaunchOptions(CommandLine.arguments)
// Until the settings have been read.
Language.current = options.language ?? .ofSystem

Posture.tryOut(CommandLine.arguments)
if let code = AircraftSheet.run(CommandLine.arguments) ?? CockpitSheet.run(CommandLine.arguments) { exit(code) }

if let path = options.snapshotPath {
    do {
        try Snapshot.write(to: URL(fileURLWithPath: path), options: options)
        print("snapshot written: \(path)")
        exit(0)
    } catch {
        FileHandle.standardError.write(Data("snapshot failed: \(error)\n".utf8))
        exit(1)
    }
}

// Top-level code already runs on the main thread; this tells the compiler so.
MainActor.assumeIsolated {
    let app = NSApplication.shared
    let delegate = AppDelegate()
    app.delegate = delegate
    app.setActivationPolicy(.regular)
    // NSApplication holds its delegate weakly.
    withExtendedLifetime(delegate) { app.run() }
}
