import UniformTypeIdentifiers

/// The formats Swaprr can write.
enum ImageFormat: String, CaseIterable, Identifiable {
    case jpeg, png, heic, webp, avif, tiff, gif, bmp, ico, icns, pdf

    var id: String { rawValue }

    static let common: [ImageFormat] = [.jpeg, .png, .heic, .webp]
    static let other: [ImageFormat] = [.avif, .tiff, .gif, .bmp, .ico, .icns, .pdf]

    var label: String {
        switch self {
        case .jpeg: "JPEG"
        case .png: "PNG"
        case .heic: "HEIC"
        case .webp: "WebP"
        case .avif: "AVIF"
        case .tiff: "TIFF"
        case .gif: "GIF"
        case .bmp: "BMP"
        case .ico: "ICO"
        case .icns: "ICNS"
        case .pdf: "PDF"
        }
    }

    var menuLabel: String {
        switch self {
        case .ico: "ICO (ícone Windows)"
        case .icns: "ICNS (ícone Mac)"
        default: label
        }
    }

    var fileExtension: String {
        switch self {
        case .jpeg: "jpg"
        default: rawValue
        }
    }

    var utType: UTType {
        switch self {
        case .jpeg: .jpeg
        case .png: .png
        case .heic: .heic
        case .webp: .webP
        case .avif: UTType("public.avif") ?? .image
        case .tiff: .tiff
        case .gif: .gif
        case .bmp: .bmp
        case .ico: .ico
        case .icns: .icns
        case .pdf: .pdf
        }
    }

    /// Formats with no alpha channel get a white background.
    var supportsAlpha: Bool { self != .jpeg && self != .bmp }

    /// Icons are written at one fixed square size.
    var iconSide: Int? {
        switch self {
        case .ico: 256
        case .icns: 512
        default: nil
        }
    }

    /// ImageIO refuses AVIF at exactly 1.0; 0.99 is its highest setting.
    var compressionQuality: Double { self == .avif ? 0.99 : 1.0 }

    var hint: String {
        switch self {
        case .jpeg, .heic, .avif: "Qualidade máxima"
        case .png, .tiff, .webp, .bmp: "Sem perdas"
        case .gif: "Até 256 cores"
        case .ico: "Ícone de 256 × 256"
        case .icns: "Ícone de 512 × 512"
        case .pdf: "Uma página por imagem"
        }
    }
}

enum SourceFormat {
    private static let labels: [String: String] = [
        "public.jpeg": "JPEG", "public.png": "PNG", "org.webmproject.webp": "WebP",
        "public.heic": "HEIC", "public.heif": "HEIF", "public.avif": "AVIF",
        "public.tiff": "TIFF", "com.compuserve.gif": "GIF", "com.microsoft.bmp": "BMP",
        "com.microsoft.ico": "ICO", "com.apple.icns": "ICNS", "com.adobe.pdf": "PDF",
        "public.jpeg-2000": "JPEG 2000", "com.adobe.photoshop-image": "PSD",
    ]

    static func label(for typeIdentifier: String) -> String {
        if let known = labels[typeIdentifier] { return known }
        if let ext = UTType(typeIdentifier)?.preferredFilenameExtension { return ext.uppercased() }
        return typeIdentifier.components(separatedBy: ".").last?.uppercased() ?? "?"
    }
}
