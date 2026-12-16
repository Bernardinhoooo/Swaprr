// Draws the app icon in light and dark. Run: scripts/make-icon.sh
import AppKit
import CoreGraphics

func color(_ hex: UInt32, _ a: CGFloat = 1) -> CGColor {
    CGColor(srgbRed: CGFloat(hex >> 16 & 0xFF) / 255, green: CGFloat(hex >> 8 & 0xFF) / 255, blue: CGFloat(hex & 0xFF) / 255, alpha: a)
}

func card(_ ctx: CGContext, center: CGPoint, size: CGSize, angle: CGFloat, fill: (CGContext, CGRect) -> Void, glyph: CGColor, shadow: CGFloat) {
    ctx.saveGState()
    ctx.translateBy(x: center.x, y: center.y)
    ctx.rotate(by: angle * .pi / 180)
    let r = CGRect(x: -size.width / 2, y: -size.height / 2, width: size.width, height: size.height)
    let path = CGPath(roundedRect: r, cornerWidth: 46, cornerHeight: 46, transform: nil)
    ctx.saveGState()
    ctx.setShadow(offset: CGSize(width: 0, height: -14), blur: 40, color: color(0x0B1A33, shadow))
    ctx.addPath(path); ctx.setFillColor(color(0x808080)); ctx.fillPath()
    ctx.restoreGState()
    ctx.addPath(path); ctx.clip()
    fill(ctx, r)
    // mountains + sun
    ctx.setFillColor(glyph)
    let m = CGMutablePath()
    m.move(to: CGPoint(x: r.minX, y: r.minY + r.height * 0.18))
    m.addLine(to: CGPoint(x: r.minX + r.width * 0.36, y: r.minY + r.height * 0.58))
    m.addLine(to: CGPoint(x: r.minX + r.width * 0.56, y: r.minY + r.height * 0.36))
    m.addLine(to: CGPoint(x: r.minX + r.width * 0.70, y: r.minY + r.height * 0.48))
    m.addLine(to: CGPoint(x: r.maxX, y: r.minY + r.height * 0.14))
    m.addLine(to: CGPoint(x: r.maxX, y: r.minY)); m.addLine(to: CGPoint(x: r.minX, y: r.minY)); m.closeSubpath()
    ctx.addPath(m); ctx.fillPath()
    ctx.fillEllipse(in: CGRect(x: r.minX + r.width * 0.66, y: r.minY + r.height * 0.62, width: r.width * 0.14, height: r.width * 0.14))
    ctx.restoreGState()
}

func draw(_ ctx: CGContext, dark: Bool) {
    let body = CGRect(x: 100, y: 100, width: 824, height: 824)
    let squircle = CGPath(roundedRect: body, cornerWidth: 185, cornerHeight: 185, transform: nil)
    ctx.saveGState()
    ctx.setShadow(offset: CGSize(width: 0, height: -10), blur: 28, color: color(0x000000, 0.28))
    ctx.addPath(squircle); ctx.setFillColor(dark ? color(0x1C1C1E) : color(0xF4F5F7)); ctx.fillPath()
    ctx.restoreGState()
    ctx.saveGState()
    ctx.addPath(squircle); ctx.clip()
    let bg = CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB), colors: (dark ? [color(0x3A3A3E), color(0x1C1C1F)] : [color(0xFFFFFF), color(0xE6E9EF)]) as CFArray, locations: [0, 1])!
    ctx.drawLinearGradient(bg, start: CGPoint(x: 512, y: 924), end: CGPoint(x: 512, y: 100), options: [])
    if dark { // a hairline of light along the edge, like Apple's dark icons
        ctx.addPath(squircle); ctx.setStrokeColor(color(0xFFFFFF, 0.10)); ctx.setLineWidth(4); ctx.strokePath()
    }
    ctx.restoreGState()

    card(ctx, center: CGPoint(x: 420, y: 600), size: CGSize(width: 390, height: 300), angle: -7, fill: { c, r in
        c.setFillColor(dark ? color(0x4A4A4F) : color(0xDCE0E7)); c.fill(r)
    }, glyph: dark ? color(0x77777E) : color(0xB7BEC9), shadow: dark ? 0.5 : 0.18)

    card(ctx, center: CGPoint(x: 600, y: 420), size: CGSize(width: 410, height: 316), angle: 4, fill: { c, r in
        let g = CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB), colors: (dark ? [color(0x3D9BFF), color(0x0A58D6)] : [color(0x4AA8FF), color(0x0A64F0)]) as CFArray, locations: [0, 1])!
        c.drawLinearGradient(g, start: CGPoint(x: r.midX, y: r.maxY), end: CGPoint(x: r.midX, y: r.minY), options: [])
    }, glyph: color(0xFFFFFF, dark ? 0.88 : 0.92), shadow: dark ? 0.6 : 0.30)
}

let root = URL(fileURLWithPath: CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : ".")
for (name, dark) in [("AppIcon", false), ("AppIcon-Dark", true)] {
    let master = CGContext(data: nil, width: 1024, height: 1024, bitsPerComponent: 8, bytesPerRow: 0,
                           space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    draw(master, dark: dark)
    let image = master.makeImage()!
    let iconset = root.appendingPathComponent("\(name).iconset")
    try? FileManager.default.removeItem(at: iconset)
    try! FileManager.default.createDirectory(at: iconset, withIntermediateDirectories: true)
    for size in [16, 32, 128, 256, 512] {
        for scale in [1, 2] {
            let px = size * scale
            let ctx = CGContext(data: nil, width: px, height: px, bitsPerComponent: 8, bytesPerRow: 0,
                                space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
            ctx.interpolationQuality = .high
            ctx.draw(image, in: CGRect(x: 0, y: 0, width: px, height: px))
            let rep = NSBitmapImageRep(cgImage: ctx.makeImage()!)
            let file = scale == 1 ? "icon_\(size)x\(size).png" : "icon_\(size)x\(size)@2x.png"
            try! rep.representation(using: .png, properties: [:])!.write(to: iconset.appendingPathComponent(file))
        }
    }
}
