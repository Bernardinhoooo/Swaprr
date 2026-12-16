# Swaprr

A Mac app that changes the format of your images without losing quality.
Drop images on the left, pick a format, and the converted files appear on the right.

**[⬇ Download the latest version](https://github.com/Bernardinhoooo/Swaprr/releases/latest)**

- **In:** any image macOS can open — JPEG, PNG, WebP, HEIC, TIFF, GIF, AVIF… — and you can mix formats.
- **Out:** JPEG, PNG, HEIC, WebP, AVIF, TIFF, GIF, BMP, ICO, ICNS and PDF.
- PNG, TIFF, WebP and BMP are lossless; JPEG, HEIC and AVIF are saved at maximum quality.
- Camera orientation is applied and metadata (EXIF, GPS) travels with the image.
- An image that's already in the chosen format is never re-compressed.
- Files are saved next to the originals, and nothing is ever overwritten.
- Automatic, light or dark appearance.

## Install

1. Go to [Releases](https://github.com/Bernardinhoooo/Swaprr/releases/latest) and download **Swaprr-<version>.dmg** under *Assets*.
2. Open it and drag **Swaprr** into the **Applications** folder.
3. Open Swaprr. Because the app isn't signed by Apple yet, macOS warns you the first time:
   click **Done**, go to **System Settings › Privacy & Security**, scroll down and click **Open Anyway**.
   You only need to do this once.

Works on Apple Silicon and Intel Macs running macOS 14 or later.

## Build

Only the Xcode Command Line Tools are needed (`xcode-select --install`).

```bash
scripts/build-app.sh --open   # builds build/Swaprr.app (Apple Silicon + Intel)
scripts/make-dmg.sh           # builds build/Swaprr-<version>.dmg
```

The first build downloads and compiles [libwebp](https://chromium.googlesource.com/webm/libwebp),
because macOS can read WebP but can't write it. The version number lives in `Resources/Info.plist`.

## Project layout

| Folder | What's in it |
| --- | --- |
| `Sources/Swaprr` | The SwiftUI app: interface (`ContentView`), state (`Store`), conversion (`Converter`) |
| `Resources` | `Info.plist` and the light and dark icons |
| `scripts` | Build the app, the installer and the icons |
| `vendor/CWebP` | Bridge between Swift and libwebp |
| `design` | The original HTML design prototype |
