// Draws the app icon into an .iconset folder: graphite squircle, warm-to-cool gauge, white needle.
import AppKit

let out = CommandLine.arguments[1]
try? FileManager.default.createDirectory(atPath: out, withIntermediateDirectories: true)

func draw(_ px: Int) -> Data {
    let s = CGFloat(px)
    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: px, pixelsHigh: px, bitsPerSample: 8, samplesPerPixel: 4,
                               hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    let ctx = NSGraphicsContext.current!.cgContext

    // macOS icon grid: 824/1024 body with soft shadow
    let inset = s * 100 / 1024
    let body = CGRect(x: inset, y: inset, width: s - 2 * inset, height: s - 2 * inset)
    let path = CGPath(roundedRect: body, cornerWidth: body.width * 0.225, cornerHeight: body.width * 0.225, transform: nil)
    ctx.saveGState()
    ctx.setShadow(offset: CGSize(width: 0, height: -s * 0.012), blur: s * 0.03, color: NSColor.black.withAlphaComponent(0.35).cgColor)
    ctx.addPath(path); ctx.setFillColor(NSColor.black.cgColor); ctx.fillPath()
    ctx.restoreGState()

    ctx.saveGState()
    ctx.addPath(path); ctx.clip()
    let bg = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(),
                        colors: [NSColor(red: 0.20, green: 0.22, blue: 0.27, alpha: 1).cgColor,
                                 NSColor(red: 0.07, green: 0.08, blue: 0.10, alpha: 1).cgColor] as CFArray, locations: [0, 1])!
    ctx.drawLinearGradient(bg, start: CGPoint(x: 0, y: body.maxY), end: CGPoint(x: 0, y: body.minY), options: [])

    // gauge arc: 220° sweep, green → yellow → red
    let c = CGPoint(x: body.midX, y: body.midY - body.height * 0.04)
    let r = body.width * 0.30
    let lw = body.width * 0.085
    let start = CGFloat.pi * (90 + 110) / 180, end = CGFloat.pi * (90 - 110) / 180
    let stops: [(CGFloat, NSColor)] = [(0, .systemGreen), (0.5, .systemYellow), (1, .systemRed)]
    let steps = 120
    for i in 0..<steps {
        let t0 = CGFloat(i) / CGFloat(steps), t1 = CGFloat(i + 1) / CGFloat(steps)
        let a0 = start + (end - start) * t0, a1 = start + (end - start) * t1
        let col: NSColor = {
            let t = t0
            let (lo, hi) = t < 0.5 ? (stops[0], stops[1]) : (stops[1], stops[2])
            let k = (t - lo.0) / (hi.0 - lo.0)
            return lo.1.usingColorSpace(.deviceRGB)!.blended(withFraction: k, of: hi.1.usingColorSpace(.deviceRGB)!)!
        }()
        ctx.setStrokeColor(col.cgColor)
        ctx.setLineWidth(lw)
        ctx.setLineCap(i == 0 || i == steps - 1 ? .round : .butt)
        ctx.addArc(center: c, radius: r, startAngle: a0, endAngle: a1 - 0.001, clockwise: true)
        ctx.strokePath()
    }

    // needle pointing into the warm side
    let na = CGFloat.pi * (90 - 55) / 180
    let tip = CGPoint(x: c.x + cos(na) * r * 0.92, y: c.y + sin(na) * r * 0.92)
    ctx.setStrokeColor(NSColor.white.cgColor)
    ctx.setLineWidth(body.width * 0.035)
    ctx.setLineCap(.round)
    ctx.move(to: c); ctx.addLine(to: tip); ctx.strokePath()
    ctx.setFillColor(NSColor.white.cgColor)
    let hub = body.width * 0.045
    ctx.fillEllipse(in: CGRect(x: c.x - hub, y: c.y - hub, width: hub * 2, height: hub * 2))

    // subtle top sheen
    let sheen = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(),
                           colors: [NSColor.white.withAlphaComponent(0.10).cgColor, NSColor.white.withAlphaComponent(0).cgColor] as CFArray,
                           locations: [0, 1])!
    ctx.drawLinearGradient(sheen, start: CGPoint(x: 0, y: body.maxY), end: CGPoint(x: 0, y: body.midY), options: [])
    ctx.restoreGState()

    NSGraphicsContext.restoreGraphicsState()
    return rep.representation(using: .png, properties: [:])!
}

for base in [16, 32, 128, 256, 512] {
    try! draw(base).write(to: URL(fileURLWithPath: "\(out)/icon_\(base)x\(base).png"))
    try! draw(base * 2).write(to: URL(fileURLWithPath: "\(out)/icon_\(base)x\(base)@2x.png"))
}
