import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers
import CWebP

/// Reads and writes images with ImageIO. Everything here is synchronous and
/// safe to call from a background task.
enum Converter {
    struct SourceInfo {
        let typeIdentifier: String
        let width: Int
        let height: Int
        let thumbnail: CGImage?
        var label: String { SourceFormat.label(for: typeIdentifier) }
    }

    struct Output {
        /// The converted file in Swaprr's temporary folder, or the original
        /// when it was already in the chosen format.
        let url: URL
        let byteCount: Int
        let thumbnail: CGImage?
        let alreadyInFormat: Bool
    }

    enum Failure: LocalizedError {
        case unreadable, encodeFailed
        var errorDescription: String? {
            switch self {
            case .unreadable: "Não foi possível abrir este ficheiro"
            case .encodeFailed: "Não foi possível converter esta imagem"
            }
        }
    }

    // MARK: Reading

    static func inspect(_ url: URL) -> SourceInfo? {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil),
              CGImageSourceGetCount(source) > 0,
              let type = CGImageSourceGetType(source) as String?
        else { return nil }

        let props = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any] ?? [:]
        var width = props[kCGImagePropertyPixelWidth] as? Int ?? 0
        var height = props[kCGImagePropertyPixelHeight] as? Int ?? 0
        if (props[kCGImagePropertyOrientation] as? Int ?? 1) >= 5 { swap(&width, &height) }

        let thumb = thumbnail(of: source, maxPixelSize: 96)
        if width == 0, let thumb { width = thumb.width; height = thumb.height }
        guard width > 0 || thumb != nil else { return nil }
        return SourceInfo(typeIdentifier: type, width: width, height: height, thumbnail: thumb)
    }

    private static func thumbnail(of source: CGImageSource, maxPixelSize: Int) -> CGImage? {
        CGImageSourceCreateThumbnailAtIndex(source, 0, [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: maxPixelSize,
        ] as CFDictionary)
    }

    /// Full-resolution image with the EXIF orientation applied.
    private static func uprightImage(from source: CGImageSource) -> CGImage? {
        let props = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any] ?? [:]
        let orientation = props[kCGImagePropertyOrientation] as? Int ?? 1
        if orientation == 1, let image = CGImageSourceCreateImageAtIndex(source, 0, nil) {
            return image // untouched: keeps bit depth and colour profile exactly
        }
        let w = props[kCGImagePropertyPixelWidth] as? Int ?? 0
        let h = props[kCGImagePropertyPixelHeight] as? Int ?? 0
        return thumbnail(of: source, maxPixelSize: max(w, h, 1))
            ?? CGImageSourceCreateImageAtIndex(source, 0, nil)
    }

    /// EXIF, GPS, IPTC and DPI travel with the picture; orientation is reset
    /// because it has already been applied to the pixels.
    private static func metadata(from source: CGImageSource) -> [CFString: Any] {
        let props = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any] ?? [:]
        var out: [CFString: Any] = [kCGImagePropertyOrientation: 1]
        for key in [kCGImagePropertyExifDictionary, kCGImagePropertyGPSDictionary,
                    kCGImagePropertyIPTCDictionary, kCGImagePropertyDPIWidth, kCGImagePropertyDPIHeight] {
            if let value = props[key] { out[key] = value }
        }
        if var tiff = props[kCGImagePropertyTIFFDictionary] as? [CFString: Any] {
            tiff[kCGImagePropertyTIFFOrientation] = 1
            out[kCGImagePropertyTIFFDictionary] = tiff
        }
        return out
    }

    // MARK: Converting

    static func convert(_ url: URL, to format: ImageFormat, in folder: URL) throws -> Output {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil),
              let type = CGImageSourceGetType(source) as String?
        else { throw Failure.unreadable }

        // Already in that format: keep the file as it is, never re-compress it.
        if let sourceType = UTType(type), sourceType.conforms(to: format.utType) {
            return Output(url: url, byteCount: fileSize(url), thumbnail: nil, alreadyInFormat: true)
        }

        guard var image = uprightImage(from: source) else { throw Failure.unreadable }
        if let side = format.iconSide { image = try squareIcon(image, side: side) }
        if !format.supportsAlpha, image.hasAlpha { image = try flattened(image) }

        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let name = url.deletingPathExtension().lastPathComponent + "." + format.fileExtension
        let destination = folder.appendingPathComponent(name)

        switch format {
        case .webp: try writeWebP(image, to: destination)
        case .pdf: try writePDF(image, to: destination)
        default: try writeImageIO(image, format: format, metadata: metadata(from: source), to: destination)
        }

        return Output(url: destination, byteCount: fileSize(destination),
                      thumbnail: scaled(image, maxSide: 96), alreadyInFormat: false)
    }

    // MARK: Writers

    private static func writeImageIO(_ image: CGImage, format: ImageFormat,
                                     metadata: [CFString: Any], to url: URL) throws {
        guard let dest = CGImageDestinationCreateWithURL(url as CFURL, format.utType.identifier as CFString, 1, nil)
        else { throw Failure.encodeFailed }
        var props = metadata
        props[kCGImageDestinationLossyCompressionQuality] = format.compressionQuality
        CGImageDestinationAddImage(dest, image, props as CFDictionary)
        guard CGImageDestinationFinalize(dest) else { throw Failure.encodeFailed }
    }

    private static func writePDF(_ image: CGImage, to url: URL) throws {
        var box = CGRect(x: 0, y: 0, width: image.width, height: image.height)
        guard let ctx = CGContext(url as CFURL, mediaBox: &box, nil) else { throw Failure.encodeFailed }
        ctx.beginPDFPage(nil)
        ctx.draw(image, in: box)
        ctx.endPDFPage()
        ctx.closePDF()
    }

    /// Lossless WebP: no quality is lost, whatever the source was.
    private static func writeWebP(_ image: CGImage, to url: URL) throws {
        let w = image.width, h = image.height, stride = w * 4
        var pixels = [UInt8](repeating: 0, count: stride * h)
        let drawn = pixels.withUnsafeMutableBytes { buffer -> Bool in
            guard let ctx = CGContext(data: buffer.baseAddress, width: w, height: h, bitsPerComponent: 8,
                                      bytesPerRow: stride, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
            else { return false }
            ctx.draw(image, in: CGRect(x: 0, y: 0, width: w, height: h))
            return true
        }
        guard drawn else { throw Failure.encodeFailed }

        // CoreGraphics hands back premultiplied colour; WebP wants straight alpha.
        for i in Swift.stride(from: 0, to: pixels.count, by: 4) {
            let a = Int(pixels[i + 3])
            guard a > 0, a < 255 else { continue }
            for c in 0..<3 { pixels[i + c] = UInt8(min(255, (Int(pixels[i + c]) * 255 + a / 2) / a)) }
        }

        var output: UnsafeMutablePointer<UInt8>?
        let size = pixels.withUnsafeBufferPointer {
            WebPEncodeLosslessRGBA($0.baseAddress, Int32(w), Int32(h), Int32(stride), &output)
        }
        guard size > 0, let output else { throw Failure.encodeFailed }
        defer { WebPFree(output) }
        try Data(bytes: output, count: size).write(to: url)
    }

    // MARK: Pixels

    private static func flattened(_ image: CGImage) throws -> CGImage {
        let space = image.colorSpace?.model == .rgb ? image.colorSpace! : CGColorSpace(name: CGColorSpace.sRGB)!
        guard let ctx = CGContext(data: nil, width: image.width, height: image.height, bitsPerComponent: 8,
                                  bytesPerRow: 0, space: space,
                                  bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)
        else { throw Failure.encodeFailed }
        let rect = CGRect(x: 0, y: 0, width: image.width, height: image.height)
        ctx.setFillColor(.white)
        ctx.fill(rect)
        ctx.draw(image, in: rect)
        guard let out = ctx.makeImage() else { throw Failure.encodeFailed }
        return out
    }

    private static func squareIcon(_ image: CGImage, side: Int) throws -> CGImage {
        guard let ctx = CGContext(data: nil, width: side, height: side, bitsPerComponent: 8, bytesPerRow: 0,
                                  space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
        else { throw Failure.encodeFailed }
        let scale = Double(side) / Double(max(image.width, image.height))
        let w = Double(image.width) * scale, h = Double(image.height) * scale
        ctx.interpolationQuality = .high
        ctx.draw(image, in: CGRect(x: (Double(side) - w) / 2, y: (Double(side) - h) / 2, width: w, height: h))
        guard let out = ctx.makeImage() else { throw Failure.encodeFailed }
        return out
    }

    private static func scaled(_ image: CGImage, maxSide: Int) -> CGImage? {
        let scale = min(1, Double(maxSide) / Double(max(image.width, image.height)))
        let w = max(1, Int(Double(image.width) * scale)), h = max(1, Int(Double(image.height) * scale))
        guard let ctx = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: 0,
                                  space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
        else { return nil }
        ctx.interpolationQuality = .high
        ctx.draw(image, in: CGRect(x: 0, y: 0, width: w, height: h))
        return ctx.makeImage()
    }

    static func fileSize(_ url: URL) -> Int {
        (try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0
    }
}

private extension CGImage {
    var hasAlpha: Bool {
        switch alphaInfo {
        case .none, .noneSkipFirst, .noneSkipLast: false
        default: true
        }
    }
}
