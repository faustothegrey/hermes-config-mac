import Cocoa
import ScreenSaver

// Offscreen probe: loads a .saver bundle, drives its animation, renders a frame to PNG.
// Never launches ScreenSaverEngine (which would hijack the display).
//
// build:  swiftc -O saver-probe.swift -o probe -framework ScreenSaver -framework Cocoa
// usage:  ./probe "/Users/<you>/Library/Screen Savers/Foo.saver" out.png [seconds]

let args = CommandLine.arguments
guard args.count >= 3 else { print("usage: probe <saver> <out.png> [secs]"); exit(64) }
let saverPath = args[1]
let outPath = args[2]
let seconds = args.count > 3 ? Double(args[3]) ?? 1.2 : 1.2

guard let bundle = Bundle(path: saverPath) else { print("PROBE: cannot open bundle"); exit(2) }
do { try bundle.loadAndReturnError() } catch {
    print("PROBE: load failed: \(error)")
    exit(3)
}
guard let anyCls = bundle.principalClass else { print("PROBE: no principalClass"); exit(4) }
print("PROBE: principalClass = \(anyCls)")
guard let cls = anyCls as? ScreenSaverView.Type else {
    print("PROBE: principalClass is not a ScreenSaverView subclass")
    exit(5)
}

let size = NSSize(width: 1920, height: 1080)
guard let view = cls.init(frame: NSRect(origin: .zero, size: size), isPreview: false) else {
    print("PROBE: init failed")
    exit(6)
}

let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: size.width, height: size.height),
                      styleMask: [.borderless], backing: .buffered, defer: false)
window.setFrameOrigin(NSPoint(x: -20000, y: -20000))   // park offscreen: nothing flashes on the user's display
window.contentView = view
view.startAnimation()
RunLoop.main.run(until: Date().addingTimeInterval(seconds))
view.displayIfNeeded()

guard let rep = view.bitmapImageRepForCachingDisplay(in: view.bounds) else {
    print("PROBE: no bitmap rep"); exit(7)
}
view.cacheDisplay(in: view.bounds, to: rep)
guard let png = rep.representation(using: .png, properties: [:]) else {
    print("PROBE: png encode failed"); exit(8)
}
try png.write(to: URL(fileURLWithPath: outPath))
print("PROBE: wrote \(outPath) (\(png.count) bytes, \(rep.pixelsWide)x\(rep.pixelsHigh))")
exit(0)
