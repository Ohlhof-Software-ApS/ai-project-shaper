import Cocoa
import FlutterMacOS

@main
class AppDelegate: FlutterAppDelegate {
  override func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
    return true
  }

  override func applicationSupportsSecureRestorableState(_ app: NSApplication) -> Bool {
    return true
  }
}
//TODO Add startup fullscreen behavior directly in `AppDelegate`. Implementation requirements: 1. In `AppDelegate`, override `applicationDidFinishLaunching(_ notification: Notification)`. 2. Call `super.applicationDidFinishLaunching(notification)` inside this override so Flutter/macOS app lifecycle remains intact. 3. After launch, defer fullscreen activation once on the main queue (e.g., `DispatchQueue.main.async`) to ensure the app window exists and is ready. 4. Inside the deferred block, resolve a target window from `NSApplication.shared`/`NSApp` (prefer main or key window, otherwise first available window). 5. Before toggling, ensure native fullscreen behavior is allowed by inserting `.fullScreenPrimary` into the window’s `collectionBehavior`. 6. Enter fullscreen using the native API `window.toggleFullScreen(nil)`. 7. Guard against accidental toggle-out: only call `toggleFullScreen` if the window is not already in fullscreen (`!window.styleMask.contains(.fullScreen)`). 8. Keep all fullscreen startup logic in `AppDelegate` (do not move it to `MainFlutterWindow`). Goal: when the app starts, it automatically opens in standard native macOS fullscreen mode.
