import Cocoa
import FlutterMacOS

@main
class AppDelegate: FlutterAppDelegate {
    var launched = false;
  override func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
      dummy_method_to_enforce_bundling()
    // https://github.com/leanflutter/window_manager/issues/214
    return false
  }
    
    override func applicationShouldOpenUntitledFile(_ sender: NSApplication) -> Bool {
        if (launched) {
            handle_applicationShouldOpenUntitledFile();
        }
        return true
    }
    
    override func applicationDidFinishLaunching(_ aNotification: Notification) {
        launched = true;
        NSApplication.shared.activate(ignoringOtherApps: true);
    }

    /// Reopen (Dock icon click, Finder double-click, `open -a RustDesk`).
    ///
    /// The main window is hidden with `orderOut` on close (window_manager's
    /// `hide()`), and the app keeps running in the background. Without this
    /// handler a hidden / minimized window can never be brought back: there is
    /// no visible window and `handle_applicationShouldOpenUntitledFile()`
    /// intentionally does nothing in the UI process. Restore it explicitly.
    override func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        if (launched && !flag) {
            if let window = sender.windows.compactMap({ $0 as? MainFlutterWindow }).first {
                if (window.isMiniaturized) {
                    window.deminiaturize(nil)
                }
                window.makeKeyAndOrderFront(nil)
                NSApplication.shared.activate(ignoringOtherApps: true)
            }
        }
        return true
    }
}
