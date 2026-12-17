// Renders the Swaprr window, piece by piece, as transparent PNGs for the launch film.
// Every "window" asset shares one canvas (the window plus a margin for shadows), so in
// After Effects they all sit at the same position and only their animation differs.
//
//   swiftc -O make-assets.swift -o /tmp/make-assets && /tmp/make-assets samples assets

import AppKit
import ImageIO

let args = CommandLine.arguments
let samples = URL(fileURLWithPath: args[1])
let out = URL(fileURLWithPath: args[2])
try? FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)

let K: CGFloat = 3.5            // pixels per point (the film shows the window at 1.75 px/pt, rendered at 2x)
let M: CGFloat = 60             // margin around the window, in points, for soft shadows
let W: CGFloat = 760, H: CGFloat = 440

// MARK: Colors (light appearance)

func gray(_ a: CGFloat) -> NSColor { NSColor(white: 0, alpha: a) }
let label = gray(0.85), secondary = gray(0.5), tertiary = gray(0.26)
let accent = NSColor(srgbRed: 0, green: 0.478, blue: 1, alpha: 1)
let green = NSColor(srgbRed: 0.2, green: 0.78, blue: 0.35, alpha: 1)

// MARK: Drawing

func render(_ name: String, size: CGSize = CGSize(width: W + 2 * M, height: H + 2 * M), margin: CGFloat = M,
            _ draw: () -> Void) {
    let px = (Int(size.width * K), Int(size.height * K))
    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: px.0, pixelsHigh: px.1, bitsPerSample: 8,
                               samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB,
                               bytesPerRow: 0, bitsPerPixel: 0)!
    let ctx = NSGraphicsContext(bitmapImageRep: rep)!
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = ctx
    let cg = ctx.cgContext
    cg.translateBy(x: 0, y: CGFloat(px.1))
    cg.scaleBy(x: K, y: -K)                  // top-left origin, in points
    cg.translateBy(x: margin, y: margin)     // window coordinates
    let flipped = NSGraphicsContext(cgContext: cg, flipped: true)
    NSGraphicsContext.current = flipped
    NSAppearance(named: .aqua)!.performAsCurrentDrawingAppearance { draw() }
    NSGraphicsContext.restoreGraphicsState()
    try! rep.representation(using: .png, properties: [:])!.write(to: out.appendingPathComponent(name + ".png"))
}

func rrect(_ r: CGRect, _ radius: CGFloat, fill: NSColor? = nil, stroke: NSColor? = nil, width: CGFloat = 1,
           dash: [CGFloat] = [], shadow: NSShadow? = nil) {
    let inset = stroke != nil ? width / 2 : 0
    let p = NSBezierPath(roundedRect: r.insetBy(dx: inset, dy: inset), xRadius: radius - inset, yRadius: radius - inset)
    if let fill {
        NSGraphicsContext.saveGraphicsState()
        shadow?.set()
        fill.setFill(); p.fill()
        NSGraphicsContext.restoreGraphicsState()
    }
    if let stroke {
        stroke.setStroke(); p.lineWidth = width
        if !dash.isEmpty { p.setLineDash(dash, count: dash.count, phase: 0) }
        p.stroke()
    }
}

func font(_ size: CGFloat, _ weight: NSFont.Weight = .regular, mono: Bool = false) -> NSFont {
    mono ? .monospacedDigitSystemFont(ofSize: size, weight: weight) : .systemFont(ofSize: size, weight: weight)
}

/// Draws text with its left edge at x (or right edge, or centre) and its line box centred on cy.
@discardableResult
func text(_ s: NSAttributedString, x: CGFloat, cy: CGFloat, align: NSTextAlignment = .left) -> CGFloat {
    let size = s.size()
    let ox = align == .left ? x : align == .right ? x - size.width : x - size.width / 2
    s.draw(at: CGPoint(x: ox, y: cy - size.height / 2))
    return size.width
}

@discardableResult
func text(_ s: String, _ f: NSFont, _ c: NSColor, x: CGFloat, cy: CGFloat, align: NSTextAlignment = .left) -> CGFloat {
    text(NSAttributedString(string: s, attributes: [.font: f, .foregroundColor: c]), x: x, cy: cy, align: align)
}

func symbol(_ name: String, _ size: CGFloat, _ weight: NSFont.Weight, _ colors: [NSColor], center: CGPoint) {
    var config = NSImage.SymbolConfiguration(pointSize: size, weight: weight)
    config = config.applying(.init(paletteColors: colors))
    let img = NSImage(systemSymbolName: name, accessibilityDescription: nil)!.withSymbolConfiguration(config)!
    let s = img.size
    img.draw(in: CGRect(x: center.x - s.width / 2, y: center.y - s.height / 2, width: s.width, height: s.height),
             from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: true, hints: nil)
}

func shadow(_ blur: CGFloat, y: CGFloat, alpha: CGFloat) -> NSShadow {
    let s = NSShadow()
    s.shadowBlurRadius = blur
    s.shadowOffset = NSSize(width: 0, height: -y)   // flipped context: negative is down
    s.shadowColor = gray(alpha)
    return s
}

// MARK: Images

func load(_ file: String) -> CGImage {
    let src = CGImageSourceCreateWithURL(samples.appendingPathComponent(file) as CFURL, nil)!
    return CGImageSourceCreateThumbnailAtIndex(src, 0, [kCGImageSourceCreateThumbnailFromImageAlways: true,
                                                       kCGImageSourceCreateThumbnailWithTransform: true,
                                                       kCGImageSourceThumbnailMaxPixelSize: 600] as CFDictionary)!
}

func drawFill(_ img: CGImage, in r: CGRect) {
    let cg = NSGraphicsContext.current!.cgContext
    let iw = CGFloat(img.width), ih = CGFloat(img.height)
    let s = max(r.width / iw, r.height / ih)
    let dw = iw * s, dh = ih * s
    cg.saveGState()
    cg.translateBy(x: r.midX - dw / 2, y: r.midY + dh / 2)
    cg.scaleBy(x: 1, y: -1)
    cg.draw(img, in: CGRect(x: 0, y: 0, width: dw, height: dh))
    cg.restoreGState()
}

func thumbnail(_ img: CGImage, _ r: CGRect, radius: CGFloat = 5, flatten: Bool = false) {
    NSGraphicsContext.saveGraphicsState()
    NSBezierPath(roundedRect: r, xRadius: radius, yRadius: radius).addClip()
    if flatten { NSColor.white.setFill(); r.fill() } else {
        // Checkerboard, like the app shows behind transparent images.
        NSColor.white.setFill(); r.fill()
        gray(0.06).setFill()
        let cell: CGFloat = 4
        for row in 0..<Int(r.height / cell) + 1 {
            for col in 0..<Int(r.width / cell) + 1 where (row + col) % 2 == 0 {
                CGRect(x: r.minX + CGFloat(col) * cell, y: r.minY + CGFloat(row) * cell, width: cell, height: cell).fill()
            }
        }
    }
    drawFill(img, in: r)
    NSGraphicsContext.restoreGraphicsState()
    rrect(r, radius, stroke: gray(0.12), width: 0.5)
}

// MARK: Content

struct Sample {
    let file: String, name: String, out: String, meta: String, outMeta: String, saving: String?
}
let rows: [Sample] = [
    .init(file: "Dunes.webp", name: "Dunes.webp", out: "Dunes.jpg", meta: "WebP · 29 KB · 1,600 × 1,067", outMeta: "JPEG · 460 KB", saving: nil),
    .init(file: "Forest.tiff", name: "Forest.tiff", out: "Forest.jpg", meta: "TIFF · 6.8 MB · 1,600 × 1,067", outMeta: "JPEG · 405 KB", saving: "−94%"),
    .init(file: "Logo.png", name: "Logo.png", out: "Logo.jpg", meta: "PNG · 40 KB · 1,024 × 1,024", outMeta: "JPEG · 71 KB", saving: nil),
    .init(file: "Ocean.png", name: "Ocean.png", out: "Ocean.jpg", meta: "PNG · 307 KB · 1,600 × 1,067", outMeta: "JPEG · 644 KB", saving: nil),
    .init(file: "Sunset.heic", name: "Sunset.heic", out: "Sunset.jpg", meta: "HEIC · 120 KB · 1,600 × 1,067", outMeta: "JPEG · 239 KB", saving: nil),
]
let images = rows.map { load($0.file) }

let leftPanel = CGRect(x: 16, y: 66, width: 342, height: 296)
let rightPanel = CGRect(x: 402, y: 66, width: 342, height: 296)
func rowCenter(_ i: Int) -> CGFloat { 125 + 48 * CGFloat(i) }

// Window body: chrome, the right-hand well, footer label. Things that change are separate files.
render("window_base") {
    let frame = CGRect(x: 0, y: 0, width: W, height: H)
    rrect(frame, 12, fill: .white, shadow: shadow(46, y: 24, alpha: 0.16))
    rrect(frame, 12, stroke: gray(0.12), width: 0.5)
    for (i, c) in [0xFF5F57, 0xFEBC2E, 0x28C840].enumerated() {
        let col = NSColor(srgbRed: CGFloat(c >> 16 & 255) / 255, green: CGFloat(c >> 8 & 255) / 255,
                          blue: CGFloat(c & 255) / 255, alpha: 1)
        let r = CGRect(x: 20 + 23 * CGFloat(i), y: 20, width: 12, height: 12)
        col.setFill(); NSBezierPath(ovalIn: r).fill()
        gray(0.12).setStroke(); let p = NSBezierPath(ovalIn: r.insetBy(dx: 0.25, dy: 0.25)); p.lineWidth = 0.5; p.stroke()
    }
    gray(0.08).setFill(); CGRect(x: 0, y: 52, width: W, height: 0.5).fill()
    rrect(rightPanel, 10, fill: gray(0.04))
    rrect(rightPanel, 10, stroke: gray(0.06), width: 1)
    symbol("arrow.right", 15, .medium, [secondary], center: CGPoint(x: 380, y: 214))
    gray(0.08).setFill(); CGRect(x: 0, y: 380, width: W, height: 0.5).fill()
    text("Convert to", font(13), secondary, x: 16, cy: 407)
}

render("title_center") { text("Swaprr", font(13, .bold), label, x: 108, cy: 26) }
render("title_top") {
    text("Swaprr", font(13, .bold), label, x: 108, cy: 19)
    text("5 images", font(11), secondary, x: 108, cy: 35)
}

func toolbar(full: Bool) {
    let x: CGFloat = full ? 641 : 713
    rrect(CGRect(x: x, y: 8, width: 753 - x, height: 36), 18, fill: gray(0.035))
    rrect(CGRect(x: x, y: 8, width: 753 - x, height: 36), 18, stroke: gray(0.07), width: 0.5)
    if full {
        symbol("plus", 15, .regular, [gray(0.7)], center: CGPoint(x: 661, y: 26))
        symbol("trash", 15, .regular, [gray(0.7)], center: CGPoint(x: 697, y: 26))
    }
    symbol("sun.max", 15, .regular, [gray(0.7)], center: CGPoint(x: 733, y: 26))
}
render("toolbar_empty") { toolbar(full: false) }
render("toolbar_full") { toolbar(full: true) }

func dropZone(targeted: Bool) {
    rrect(leftPanel, 10, fill: targeted ? accent.withAlphaComponent(0.10) : gray(0.03))
    rrect(leftPanel, 10, stroke: targeted ? accent : gray(0.15), width: 1.5, dash: [5, 4])
    symbol("photo", 34, .light, [targeted ? accent : tertiary], center: CGPoint(x: 187, y: targeted ? 173 : 176))
    text("Drop images here", font(14, .semibold), label, x: 187, cy: 215.5, align: .center)
    text("Any image — mix formats freely", font(12), secondary, x: 187, cy: 233.5, align: .center)
    text("Choose Files…", font(13), accent, x: 187, cy: 261, align: .center)
}
render("dropzone") { dropZone(targeted: false) }
render("dropzone_hi") { dropZone(targeted: true) }

render("left_well") {
    rrect(leftPanel, 10, fill: gray(0.04))
    rrect(leftPanel, 10, stroke: gray(0.06), width: 1)
    text("Originals", font(11, .semibold), secondary, x: 30, cy: 83)
    text("5", font(11, mono: true), tertiary, x: 344, cy: 83, align: .right)
}
render("right_header") {
    text("JPEG", font(11, .semibold), secondary, x: 416, cy: 83)
    text("5", font(11, mono: true), tertiary, x: 730, cy: 83, align: .right)
}
render("right_placeholder") {
    text("Your PNG images will appear here", font(12), tertiary, x: 573, cy: 214, align: .center)
}

for (i, r) in rows.enumerated() {
    let cy = rowCenter(i)
    render("left_row_\(i)") {
        thumbnail(images[i], CGRect(x: 30, y: cy - 17, width: 34, height: 34))
        text(r.name, font(13, .medium), label, x: 74, cy: cy - 8)
        text(r.meta, font(11, mono: true), secondary, x: 74, cy: cy + 8)
    }
    for saved in [false, true] {
        render(saved ? "right_row_saved_\(i)" : "right_row_\(i)") {
            thumbnail(images[i], CGRect(x: 416, y: cy - 17, width: 34, height: 34), flatten: true)
            text(r.out, font(13, .medium), label, x: 460, cy: cy - 8)
            let meta = NSMutableAttributedString(string: r.outMeta, attributes: [.font: font(11, mono: true), .foregroundColor: secondary])
            if saved {
                meta.append(NSAttributedString(string: " · saved", attributes: [.font: font(11, mono: true), .foregroundColor: secondary]))
            } else if let saving = r.saving {
                meta.append(NSAttributedString(string: " · ", attributes: [.font: font(11, mono: true), .foregroundColor: secondary]))
                meta.append(NSAttributedString(string: saving, attributes: [.font: font(11, mono: true), .foregroundColor: green]))
            }
            text(meta, x: 460, cy: cy + 8)
        }
    }
    render("check_\(i)") {
        symbol("checkmark.circle.fill", 15, .regular, [.white, green], center: CGPoint(x: 721, y: cy))
    }
}

func popup(_ label_: String) {
    let r = CGRect(x: 90, y: 395, width: 168, height: 23)
    rrect(r, 6, fill: gray(0.055))
    rrect(r, 6, stroke: gray(0.05), width: 0.5)
    text(label_, font(13), label, x: 102, cy: 406.5)
    symbol("chevron.up.chevron.down", 9, .semibold, [secondary], center: CGPoint(x: 245, y: 406.5))
}
render("popup_png") { popup("PNG") }
render("popup_jpeg") { popup("JPEG") }

render("hint_lossless") { text("Lossless", font(11), tertiary, x: 267, cy: 407) }
render("hint_quality") { text("Maximum quality", font(11), tertiary, x: 267, cy: 407) }
render("hint_saved") { text("Saved next to the originals", font(11), tertiary, x: 267, cy: 407) }

func button(_ title: String, enabled: Bool) {
    let f = font(13, enabled ? .medium : .regular)
    let w = NSAttributedString(string: title, attributes: [.font: f]).size().width + 34
    let r = CGRect(x: 744 - w, y: 392, width: w, height: 28)
    rrect(r, 14, fill: enabled ? accent : gray(0.05))
    text(title, f, enabled ? .white : tertiary, x: r.midX, cy: r.midY, align: .center)
}
render("btn_disabled") { button("Save", enabled: false) }
render("btn_save") { button("Save 5", enabled: true) }
render("btn_show") { button("Show in Finder", enabled: true) }

// Format menu, opened from the popup. Two copies: highlight on PNG, then on JPEG.
let menuItems: [String?] = ["#Popular", "JPEG", "PNG", "HEIC", "WebP", nil, "#More", "AVIF", "TIFF", "GIF", "BMP",
                            "ICO (Windows icon)", "ICNS (Mac icon)", "PDF"]
func menu(highlight: String) {
    let width: CGFloat = 206, x: CGFloat = 84
    let height = menuItems.reduce(CGFloat(10)) { $0 + ($1 == nil ? CGFloat(11) : CGFloat(22)) }
    let frame = CGRect(x: x, y: 388 - height, width: width, height: height)
    rrect(frame, 10, fill: NSColor(white: 0.985, alpha: 1), shadow: shadow(24, y: 10, alpha: 0.22))
    rrect(frame, 10, stroke: gray(0.1), width: 0.5)
    var y = frame.minY + 5
    for item in menuItems {
        guard let item else {
            gray(0.1).setFill(); CGRect(x: x + 12, y: y + 5, width: width - 24, height: 0.5).fill()
            y += 11; continue
        }
        let cy = y + 11
        if item.hasPrefix("#") {
            text(String(item.dropFirst()), font(11, .semibold), secondary, x: x + 14, cy: cy)
        } else {
            let on = item == highlight
            if on { rrect(CGRect(x: x + 5, y: y, width: width - 10, height: 22), 5, fill: accent) }
            if item == "PNG" { symbol("checkmark", 11, .semibold, [on ? .white : label], center: CGPoint(x: x + 20, y: cy)) }
            text(item, font(13), on ? .white : label, x: x + 32, cy: cy)
        }
        y += 22
    }
}
render("menu_png") { menu(highlight: "PNG") }
render("menu_jpeg") { menu(highlight: "JPEG") }

// Dragged files: small rounded cards with a white border.
for i in rows.indices {
    render("card_\(i)", size: CGSize(width: 120, height: 120), margin: 20) {
        let r = CGRect(x: 0, y: 0, width: 80, height: 80)
        rrect(r, 10, fill: .white, shadow: shadow(14, y: 6, alpha: 0.22))
        NSGraphicsContext.saveGraphicsState()
        let inner = r.insetBy(dx: 4, dy: 4)
        NSBezierPath(roundedRect: inner, xRadius: 7, yRadius: 7).addClip()
        drawFill(images[i], in: inner)
        NSGraphicsContext.restoreGraphicsState()
    }
}

// Mouse pointer: the macOS arrow, drawn as a vector (hotspot at the canvas origin + margin).
render("cursor", size: CGSize(width: 40, height: 40), margin: 8) {
    let pts: [CGPoint] = [.init(x: 0, y: 0), .init(x: 0, y: 16.6), .init(x: 3.9, y: 12.9), .init(x: 6.5, y: 19),
                          .init(x: 9.3, y: 17.8), .init(x: 6.8, y: 11.9), .init(x: 12.2, y: 11.9)]
    let path = NSBezierPath()
    path.move(to: pts[0]); for pt in pts.dropFirst() { path.line(to: pt) }; path.close()
    path.lineJoinStyle = .round
    NSGraphicsContext.saveGraphicsState()
    shadow(3, y: 1.5, alpha: 0.35).set()
    NSColor.white.setStroke(); path.lineWidth = 2.6; path.stroke()
    NSGraphicsContext.restoreGraphicsState()
    NSColor.white.setStroke(); path.lineWidth = 2.6; path.stroke()
    NSColor.black.setFill(); path.fill()
}

print("assets written to \(out.path)")
