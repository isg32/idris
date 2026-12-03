import Cocoa
import FlutterMacOS

class MainFlutterWindow: NSWindow {
  override func awakeFromNib() {
    let flutterViewController = FlutterViewController()
    self.contentViewController = flutterViewController
    // As on Linux: 1280 × 800, the desktop layout, centred on first launch
    // (macOS remembers where it was moved after that).
    self.title = "Idris"
    self.minSize = NSSize(width: 360, height: 560)
    self.setContentSize(NSSize(width: 1280, height: 800))
    self.center()
    self.setFrameAutosaveName("Idris")

    RegisterGeneratedPlugins(registry: flutterViewController)

    super.awakeFromNib()
  }
}
