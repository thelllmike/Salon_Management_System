import Cocoa
import FlutterMacOS

class MainFlutterWindow: NSWindow {
  override func awakeFromNib() {
    let flutterViewController = FlutterViewController()
    let windowFrame = self.frame
    self.contentViewController = flutterViewController
    self.setFrame(windowFrame, display: true)

    RegisterGeneratedPlugins(registry: flutterViewController)

    // Files: put a file on the clipboard (to paste into WhatsApp) and show it in Finder.
    let files = FlutterMethodChannel(name: "clever/files", binaryMessenger: flutterViewController.engine.binaryMessenger)
    files.setMethodCallHandler { call, result in
      guard let path = call.arguments as? String else {
        result(false)
        return
      }
      let url = URL(fileURLWithPath: path)
      switch call.method {
      case "copyFile":
        // The file itself plus its PDF content, so apps that do not take
        // file links (like WhatsApp) can still paste the document.
        let pb = NSPasteboard.general
        pb.clearContents()
        let item = NSPasteboardItem()
        item.setString(url.absoluteString, forType: .fileURL)
        if let data = try? Data(contentsOf: url) {
          item.setData(data, forType: .pdf)
        }
        result(pb.writeObjects([item]))
      case "reveal":
        NSWorkspace.shared.activateFileViewerSelecting([url])
        result(true)
      default:
        result(FlutterMethodNotImplemented)
      }
    }

    super.awakeFromNib()
  }
}
