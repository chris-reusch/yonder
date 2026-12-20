// Draws Yonder's app icon (an eye whose iris is a far horizon at sunset, on
// a deep-sea gradient) at every size and packs them into AppIcon.icns.
// Same tile, shadow and 1024 grid as Peek's and Lumen's icons.
//   swift Icon/make-icon.swift Icon/AppIcon.icns [preview.png]
import AppKit

let args = CommandLine.arguments
guard args.count >= 2 else {
    FileHandle.standardError.write("usage: make-icon.swift <out.icns> [preview.png]\n".data(using: .utf8)!)
    exit(1)
}

func rounded(_ r: NSRect, _ radius: CGFloat) -> NSBezierPath {
    NSBezierPath(roundedRect: r, xRadius: radius, yRadius: radius)
}

func color(_ r: CGFloat, _ g: CGFloat, _ b: CGFloat, _ a: CGFloat = 1) -> NSColor {
    NSColor(srgbRed: r, green: g, blue: b, alpha: a)
}

/// Draws the icon into the current context, in a `side`×`side` square.
func draw(side: CGFloat) {
    let ctx = NSGraphicsContext.current!.cgContext
    let u = side / 1024 // design units: a 1024 grid
    let tile = NSRect(x: 100 * u, y: 100 * u, width: 824 * u, height: 824 * u)
    let shape = rounded(tile, 185 * u)

    // Soft drop shadow under the tile.
    NSGraphicsContext.saveGraphicsState()
    let shadow = NSShadow()
    shadow.shadowColor = NSColor(white: 0, alpha: 0.35)
    shadow.shadowBlurRadius = 28 * u
    shadow.shadowOffset = NSSize(width: 0, height: -12 * u)
    shadow.set()
    color(0.05, 0.20, 0.30).setFill()
    shape.fill()
    NSGraphicsContext.restoreGraphicsState()

    NSGraphicsContext.saveGraphicsState()
    shape.addClip()
    // Deep sea: navy at the bottom to teal at the top.
    NSGradient(colors: [color(0.04, 0.12, 0.26), color(0.06, 0.36, 0.52), color(0.20, 0.72, 0.74)],
               atLocations: [0, 0.55, 1], colorSpace: .sRGB)!.draw(in: tile, angle: 70)
    // A glow behind the eye.
    let center = CGPoint(x: 512 * u, y: 512 * u)
    let glow = CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB),
                          colors: [CGColor(srgbRed: 0.75, green: 1, blue: 0.97, alpha: 0.4),
                                   CGColor(srgbRed: 0.5, green: 0.9, blue: 0.9, alpha: 0)] as CFArray,
                          locations: [0, 1])!
    ctx.drawRadialGradient(glow, startCenter: center, startRadius: 0, endCenter: center, endRadius: 400 * u, options: [])
    NSGraphicsContext.restoreGraphicsState()

    // The eye: an almond, corner to corner across the tile.
    let eye = NSBezierPath()
    eye.move(to: NSPoint(x: 178 * u, y: 512 * u))
    eye.curve(to: NSPoint(x: 846 * u, y: 512 * u),
              controlPoint1: NSPoint(x: 352 * u, y: 760 * u), controlPoint2: NSPoint(x: 672 * u, y: 760 * u))
    eye.curve(to: NSPoint(x: 178 * u, y: 512 * u),
              controlPoint1: NSPoint(x: 672 * u, y: 264 * u), controlPoint2: NSPoint(x: 352 * u, y: 264 * u))
    eye.close()
    NSGraphicsContext.saveGraphicsState()
    let eyeShadow = NSShadow()
    eyeShadow.shadowColor = NSColor(white: 0, alpha: 0.35)
    eyeShadow.shadowBlurRadius = 30 * u
    eyeShadow.shadowOffset = NSSize(width: 0, height: -10 * u)
    eyeShadow.set()
    color(0.97, 0.99, 1.0).setFill()
    eye.fill()
    NSGraphicsContext.restoreGraphicsState()

    // The iris: a far horizon. Sky from dusk blue to peach, a sun on the
    // horizon with its path on the sea.
    let r: CGFloat = 158 * u
    let irisRect = NSRect(x: center.x - r, y: center.y - r, width: 2 * r, height: 2 * r)
    let iris = NSBezierPath(ovalIn: irisRect)
    NSGraphicsContext.saveGraphicsState()
    eye.addClip()
    iris.addClip()
    let horizon = center.y - 18 * u
    NSGradient(colors: [color(0.98, 0.72, 0.52), color(0.55, 0.55, 0.78), color(0.16, 0.24, 0.52)],
               atLocations: [0, 0.45, 1], colorSpace: .sRGB)!
        .draw(in: NSRect(x: irisRect.minX, y: horizon, width: irisRect.width, height: irisRect.maxY - horizon), angle: 90)
    let sun = NSRect(x: center.x - 56 * u, y: horizon - 56 * u, width: 112 * u, height: 112 * u)
    NSGradient(colors: [color(1.0, 0.95, 0.78), color(1.0, 0.78, 0.48)], atLocations: [0, 1], colorSpace: .sRGB)!
        .draw(in: NSBezierPath(ovalIn: sun), relativeCenterPosition: NSPoint(x: 0, y: 0.3))
    NSGradient(colors: [color(0.10, 0.30, 0.48), color(0.04, 0.14, 0.30)], atLocations: [0, 1], colorSpace: .sRGB)!
        .draw(in: NSRect(x: irisRect.minX, y: irisRect.minY, width: irisRect.width, height: horizon - irisRect.minY), angle: -90)
    // The sun's path on the water.
    for (i, w) in [CGFloat(118), 86, 58, 34].enumerated() {
        color(1.0, 0.84, 0.6, 0.85 - CGFloat(i) * 0.16).setFill()
        rounded(NSRect(x: center.x - w / 2 * u, y: horizon - (26 + CGFloat(i) * 26) * u, width: w * u, height: 9 * u),
                4.5 * u).fill()
    }
    NSGraphicsContext.restoreGraphicsState()

    // The iris's rim, and a glint.
    NSGraphicsContext.saveGraphicsState()
    eye.addClip()
    color(0.04, 0.14, 0.28).setStroke()
    let rim = NSBezierPath(ovalIn: irisRect.insetBy(dx: 5 * u, dy: 5 * u))
    rim.lineWidth = 12 * u
    rim.stroke()
    NSColor(white: 1, alpha: 0.9).setFill()
    NSBezierPath(ovalIn: NSRect(x: center.x - 92 * u, y: center.y + 52 * u, width: 40 * u, height: 40 * u)).fill()
    NSGraphicsContext.restoreGraphicsState()
}

func render(_ px: Int) -> NSBitmapImageRep {
    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: px, pixelsHigh: px, bitsPerSample: 8,
                               samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                               colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    draw(side: CGFloat(px))
    NSGraphicsContext.restoreGraphicsState()
    return rep
}

let set = URL(fileURLWithPath: NSTemporaryDirectory()).appendingPathComponent("YonderIcon-\(getpid()).iconset")
try? FileManager.default.removeItem(at: set)
try! FileManager.default.createDirectory(at: set, withIntermediateDirectories: true)
for pt in [16, 32, 128, 256, 512] {
    for scale in [1, 2] {
        let name = scale == 1 ? "icon_\(pt)x\(pt).png" : "icon_\(pt)x\(pt)@2x.png"
        try! render(pt * scale).representation(using: .png, properties: [:])!.write(to: set.appendingPathComponent(name))
    }
}
if args.count >= 3 {
    try! render(1024).representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: args[2]))
}
let p = Process()
p.executableURL = URL(fileURLWithPath: "/usr/bin/iconutil")
p.arguments = ["-c", "icns", set.path, "-o", args[1]]
try! p.run()
p.waitUntilExit()
try? FileManager.default.removeItem(at: set)
exit(p.terminationStatus)
