import AppKit

func renderIconPNG(pixelSize: Int) -> Data {
    let size = CGFloat(pixelSize)
    let rep = NSBitmapImageRep(
        bitmapDataPlanes: nil,
        pixelsWide: pixelSize,
        pixelsHigh: pixelSize,
        bitsPerSample: 8,
        samplesPerPixel: 4,
        hasAlpha: true,
        isPlanar: false,
        colorSpaceName: .deviceRGB,
        bytesPerRow: 0,
        bitsPerPixel: 0
    )!

    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)

    let scale = size / 1024.0
    let rect = NSRect(x: 0, y: 0, width: size, height: size)
    let bgRect = rect.insetBy(dx: 72 * scale, dy: 72 * scale)
    let squircle = NSBezierPath(roundedRect: bgRect, xRadius: 205 * scale, yRadius: 205 * scale)

    let grad = NSGradient(colors: [
        NSColor(calibratedRed: 0.07, green: 0.11, blue: 0.19, alpha: 1.0),
        NSColor(calibratedRed: 0.12, green: 0.17, blue: 0.28, alpha: 1.0)
    ])!
    grad.draw(in: squircle, angle: -55)

    squircle.lineWidth = max(1, 8 * scale)
    NSColor.white.withAlphaComponent(0.14).setStroke()
    squircle.stroke()

    let center = NSPoint(x: size / 2, y: size / 2)

    let outerR = 310 * scale
    let track = NSBezierPath()
    track.appendArc(withCenter: center, radius: outerR, startAngle: 0, endAngle: 360, clockwise: false)
    track.lineWidth = max(2, 46 * scale)
    NSColor.white.withAlphaComponent(0.10).setStroke()
    track.stroke()

    let arc1 = NSBezierPath()
    arc1.appendArc(withCenter: center, radius: outerR, startAngle: 90, endAngle: -65, clockwise: true)
    arc1.lineWidth = max(2, 46 * scale)
    arc1.lineCapStyle = .round
    NSColor(calibratedRed: 0.06, green: 0.72, blue: 0.96, alpha: 1.0).setStroke()
    arc1.stroke()

    let innerR = 232 * scale
    let arc2 = NSBezierPath()
    arc2.appendArc(withCenter: center, radius: innerR, startAngle: 90, endAngle: -165, clockwise: true)
    arc2.lineWidth = max(2, 34 * scale)
    arc2.lineCapStyle = .round
    NSColor(calibratedRed: 0.08, green: 0.78, blue: 0.56, alpha: 1.0).setStroke()
    arc2.stroke()

    let hourHand = NSBezierPath()
    hourHand.move(to: center)
    hourHand.line(to: NSPoint(x: center.x - 86 * scale, y: center.y + 72 * scale))
    hourHand.lineWidth = max(1.5, 28 * scale)
    hourHand.lineCapStyle = .round
    NSColor.white.setStroke()
    hourHand.stroke()

    let minHand = NSBezierPath()
    minHand.move(to: center)
    minHand.line(to: NSPoint(x: center.x + 112 * scale, y: center.y + 118 * scale))
    minHand.lineWidth = max(1.5, 20 * scale)
    minHand.lineCapStyle = .round
    NSColor.white.withAlphaComponent(0.92).setStroke()
    minHand.stroke()

    let r = 22 * scale
    let pivot = NSBezierPath(ovalIn: NSRect(x: center.x - r, y: center.y - r, width: r * 2, height: r * 2))
    NSColor(calibratedRed: 0.98, green: 0.45, blue: 0.35, alpha: 1.0).setFill()
    pivot.fill()

    NSGraphicsContext.restoreGraphicsState()
    return rep.representation(using: .png, properties: [:])!
}

func appendUInt32BE(_ data: inout Data, _ value: UInt32) {
    var be = value.bigEndian
    data.append(Data(bytes: &be, count: 4))
}

let outPath = CommandLine.arguments[1]
let entries: [(String, Int)] = [
    ("icp4", 16),
    ("icp5", 32),
    ("icp6", 64),
    ("ic07", 128),
    ("ic08", 256),
    ("ic09", 512),
    ("ic10", 1024)
]

var body = Data()
for (tag, px) in entries {
    let png = renderIconPNG(pixelSize: px)
    body.append(tag.data(using: .ascii)!)
    appendUInt32BE(&body, UInt32(8 + png.count))
    body.append(png)
}

var icns = Data("icns".data(using: .ascii)!)
appendUInt32BE(&icns, UInt32(8 + body.count))
icns.append(body)

try! icns.write(to: URL(fileURLWithPath: outPath))
