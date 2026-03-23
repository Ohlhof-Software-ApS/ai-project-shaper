import Cocoa
import FlutterMacOS

class MainFlutterWindow: NSWindow {
  override func awakeFromNib() {
    let flutterViewController = FlutterViewController()
    let windowFrame = self.frame

    self.contentViewController = flutterViewController
    self.setFrame(windowFrame, display: true)

    RegisterGeneratedPlugins(registry: flutterViewController)

    // Make the window fullscreen-capable and visually “frameless-ish”.
    // IMPORTANT: keep it a *normal* window (titled), not borderless.
    self.styleMask.insert([.titled, .resizable, .fullSizeContentView])
    self.titleVisibility = .hidden
    self.titlebarAppearsTransparent = true

    // Let macOS know this window participates in fullscreen
    self.collectionBehavior.insert([.fullScreenPrimary, .fullScreenAllowsTiling])
    toggleFullScreen(self)
    super.awakeFromNib()
  }
}
