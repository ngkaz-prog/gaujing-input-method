import Cocoa
import InputMethodKit

/// 九形 — a standalone Q9-style 字形 Chinese input method for macOS.
///
/// This is a personal-use rebuild of a Q9-style code table from published
/// decomposition rules. It is NOT Q9 / 九方: no Q9 branding, no Q9 logo,
/// no Q9 dictionary file. Neutral name 「九形」.
///
/// The app is a background agent (LSUIElement in Info.plist): it shows no
/// Dock icon and no main window. On launch it registers with Input Method
/// Kit; the system then creates a GaujingInputController for each client
/// (text field) the user types in.
///
/// How IMK finds the controller: Info.plist declares
/// InputMethodServerControllerClass = GaujingInputController, and the
/// Swift class carries @objc(GaujingInputController) so its Objective-C
/// runtime name matches that string exactly (without the annotation the
/// runtime name would be Gaujing.GaujingInputController and the lookup
/// would fail silently — that was the run #10 inert-typing bug).

/// File logger for field diagnosis: appends timestamped lines to
/// ~/Library/Logs/Gaujing.log so launch / server / controller / key
/// handling can be verified after the fact without Console or Terminal.
/// Also mirrors to NSLog (unified log).
enum GLog {
    private static let url: URL = {
        let dir = FileManager.default.urls(for: .libraryDirectory, in: .userDomainMask).first!
            .appendingPathComponent("Logs", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir.appendingPathComponent("Gaujing.log")
    }()

    private static let formatter: DateFormatter = {
        let f = DateFormatter()
        f.dateFormat = "yyyy-MM-dd HH:mm:ss.SSS"
        return f
    }()

    static func log(_ message: String) {
        NSLog("[Gaujing] %@", message)
        let line = "[\(formatter.string(from: Date()))] \(message)\n"
        guard let data = line.data(using: .utf8) else { return }
        if FileManager.default.fileExists(atPath: url.path),
           let handle = try? FileHandle(forWritingTo: url) {
            handle.seekToEndOfFile()
            handle.write(data)
            try? handle.close()
        } else {
            try? data.write(to: url)
        }
    }
}

@main
class AppDelegate: NSObject, NSApplicationDelegate {
    /// The connection name MUST match `InputMethodConnectionName` in Info.plist.
    static let connectionName = "Gaujing_Connection"

    private var server: IMKServer?

    func applicationDidFinishLaunching(_ notification: Notification) {
        GLog.log("launched; bundleID=\(Bundle.main.bundleIdentifier ?? "nil") connection=\(AppDelegate.connectionName)")
        GLog.log("NSClassFromString GaujingInputController: \(NSClassFromString("GaujingInputController") != nil); Gaujing.GaujingInputController: \(NSClassFromString("Gaujing.GaujingInputController") != nil)")
        server = IMKServer(
            name: AppDelegate.connectionName,
            bundleIdentifier: Bundle.main.bundleIdentifier ?? "ai.muse.gaujing"
        )
        GLog.log("IMKServer created: \(server != nil)")
        if server == nil {
            GLog.log("Failed to create IMKServer — check InputMethodConnectionName in Info.plist")
        }
    }

    func applicationWillTerminate(_ notification: Notification) {
        GLog.log("terminating")
        server = nil
    }
}
