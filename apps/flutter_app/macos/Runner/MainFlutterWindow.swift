import Cocoa
import FlutterMacOS

class MainFlutterWindow: NSWindow {
  override func awakeFromNib() {
    let flutterViewController = FlutterViewController()
    self.contentViewController = flutterViewController
    // Open on the desktop layout when the display has room for the coach.
    if let visible = (screen ?? NSScreen.main)?.visibleFrame {
      let size = NSSize(width: min(1280, visible.width * 0.94),
                        height: min(820, visible.height * 0.92))
      setFrame(NSRect(x: visible.midX - size.width / 2, y: visible.midY - size.height / 2,
                      width: size.width, height: size.height), display: false)
    }
    setFrameAutosaveName("SigmaSportsMainWindow")

    RegisterGeneratedPlugins(registry: flutterViewController)

    super.awakeFromNib()
  }
}
