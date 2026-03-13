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
//TODO Implement startup native fullscreen behavior in `AppDelegate` by adding `override func applicationDidFinishLaunching(_ notification: Notification)` and call `super.applicationDidFinishLaunching(notification)` first. Then defer fullscreen activation with `DispatchQueue.main.async` (or equivalent post-launch deferral). In the deferred block, resolve a target window from `NSApp`/`NSApplication.shared` using fallback order: `mainWindow`, then `keyWindow`, then `windows.first`. If no window exists, safely return. Before toggling, ensure native fullscreen support by inserting `.fullScreenPrimary` into `window.collectionBehavior`. Only call `window.toggleFullScreen(nil)` when `!window.styleMask.contains(.fullScreen)` to avoid accidental toggle-out. Keep all startup fullscreen logic in `AppDelegate.swift` and do not add any startup fullscreen code to `MainFlutterWindow.swift`. Remove the existing TODO comment once implemented.
