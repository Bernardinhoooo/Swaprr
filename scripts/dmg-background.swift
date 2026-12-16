// Draws the installer window background (640 × 400 pt, at 1× and 2×).
// Usage: dmg-background <output-folder>
import AppKit

let size = NSSize(width: 640, height: 400)
let out = URL(fileURLWithPath: CommandLine.arguments[1])

func render(scale: CGFloat) -> Data {
    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(size.width * scale), pixelsHigh: Int(size.height * scale),
                               bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                               colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    rep.size = size
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)

    // Soft neutral backdrop
    NSGradient(starting: NSColor(srgbRed: 0.985, green: 0.985, blue: 0.99, alpha: 1),
               ending: NSColor(srgbRed: 0.93, green: 0.935, blue: 0.945, alpha: 1))!
        .draw(in: NSRect(origin: .zero, size: size), angle: -90)

    // Arrow from the app to Aplicações (icons sit at y = 190 from the top)
    let y = size.height - 190
    let arrow = NSBezierPath()
    arrow.move(to: NSPoint(x: 262, y: y)); arrow.line(to: NSPoint(x: 372, y: y))
    arrow.move(to: NSPoint(x: 358, y: y + 12)); arrow.line(to: NSPoint(x: 374, y: y)); arrow.line(to: NSPoint(x: 358, y: y - 12))
    arrow.lineWidth = 3; arrow.lineCapStyle = .round; arrow.lineJoinStyle = .round
    NSColor(white: 0, alpha: 0.22).setStroke()
    arrow.stroke()

    let canvasHeight = size.height
    func text(_ s: String, size: CGFloat, weight: NSFont.Weight, alpha: CGFloat, y: CGFloat) {
        let style = NSMutableParagraphStyle(); style.alignment = .center
        let attrs: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: size, weight: weight),
            .foregroundColor: NSColor(white: 0.1, alpha: alpha), .paragraphStyle: style,
        ]
        NSAttributedString(string: s, attributes: attrs)
            .draw(in: NSRect(x: 40, y: canvasHeight - y - size * 1.4, width: 560, height: size * 1.6))
    }
    text("Arraste o Swaprr para a pasta Aplicações", size: 15, weight: .medium, alpha: 0.75, y: 290)
    text("Se o macOS avisar na primeira abertura, vá a", size: 11, weight: .regular, alpha: 0.45, y: 325)
    text("Definições do Sistema › Privacidade e Segurança › Abrir mesmo assim", size: 11, weight: .regular, alpha: 0.45, y: 341)

    NSGraphicsContext.restoreGraphicsState()
    return rep.representation(using: .png, properties: [:])!
}

try! render(scale: 1).write(to: out.appendingPathComponent("background.png"))
try! render(scale: 2).write(to: out.appendingPathComponent("background@2x.png"))
