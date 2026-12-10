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
/// How IMK finds the controller: IMKServer instantiates the app's
/// IMKInputController subclass automatically for each connected client.
/// (Verify on macOS: if the controller is never created, the server needs
/// an explicit delegate / controller class registration — see STATUS.md.)

@main
class AppDelegate: NSObject, NSApplicationDelegate {
    /// The connection name MUST match `InputMethodConnectionName` in Info.plist.
    static let connectionName = "Gaujing_Connection"

    private var server: IMKServer?

    func applicationDidFinishLaunching(_ notification: Notification) {
        server = IMKServer(
            name: AppDelegate.connectionName,
            bundleIdentifier: Bundle.main.bundleIdentifier ?? "ai.muse.gaujing"
        )
        if server == nil {
            NSLog("[Gaujing] Failed to create IMKServer — check InputMethodConnectionName in Info.plist")
        }
    }

    func applicationWillTerminate(_ notification: Notification) {
        server = nil
    }
}
