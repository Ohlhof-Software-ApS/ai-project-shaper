import Cocoa
import FlutterMacOS

@main
class AppDelegate: FlutterAppDelegate {
  override func applicationDidFinishLaunching(_ notification: Notification) {
    super.applicationDidFinishLaunching(notification)

    // Toggle fullscreen once the window exists and is on screen
//    DispatchQueue.main.async {
//      if let window = NSApplication.shared.windows.first(where: { $0 is MainFlutterWindow }) {
//        NSApp.activate(ignoringOtherApps: true)
//        window.makeKeyAndOrderFront(nil)
//        window.toggleFullScreen(nil)
//      }
//    }
  }

  override func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
    return true
  }

  // You can keep this if you want, but it's optional
  override func applicationSupportsSecureRestorableState(_ app: NSApplication) -> Bool {
    return true
  }
}
