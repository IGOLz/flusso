#!/usr/bin/env swift
// Builds the iOS App Store icon (1024×1024, opaque, full bleed, no alpha)
// from the Android adaptive icon layers:
//   Android/app/src/main/res/drawable-nodpi/ic_launcher_bg.png
//   Android/app/src/main/res/drawable-nodpi/ic_launcher_fg.png
// An adaptive icon is a 108 dp canvas whose visible part is the middle 72 dp;
// that middle part, composited, is the full-bleed iOS icon. The glyph then
// covers the same share of the icon as in the Mac icon (scripts/icon/AppIcon-1024.png).
//
// Usage: swift iOS/scripts/make-icon.swift [bg.png fg.png out.png]
import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

let root = URL(filePath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
let args = CommandLine.arguments
let drawables = root.appending(path: "Android/app/src/main/res/drawable-nodpi")
let bgURL = args.count > 3 ? URL(filePath: args[1]) : drawables.appending(path: "ic_launcher_bg.png")
let fgURL = args.count > 3 ? URL(filePath: args[2]) : drawables.appending(path: "ic_launcher_fg.png")
let outURL = args.count > 3 ? URL(filePath: args[3])
    : root.appending(path: "iOS/Flusso/Resources/Assets.xcassets/AppIcon.appiconset/AppIcon-1024.png")
let logoURL = root.appending(path: "iOS/Flusso/Resources/Assets.xcassets/Logo.imageset/Logo.png")

func load(_ url: URL) -> CGImage {
    guard let source = CGImageSourceCreateWithURL(url as CFURL, nil),
          let image = CGImageSourceCreateImageAtIndex(source, 0, nil) else {
        FileHandle.standardError.write("Can't read \(url.path)\n".data(using: .utf8)!)
        exit(1)
    }
    return image
}

let bg = load(bgURL)
let fg = load(fgURL)
let size = 1024
let space = CGColorSpace(name: CGColorSpace.sRGB)!
// noneSkipLast: RGB without an alpha channel, as App Store icons require.
guard let context = CGContext(data: nil, width: size, height: size, bitsPerComponent: 8, bytesPerRow: 0,
                              space: space, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue) else { exit(1) }
context.interpolationQuality = .high

// Draw each 108 dp layer so its middle 72 dp fills the canvas.
let scale = 108.0 / 72.0
let full = CGFloat(size) * scale
let offset = (full - CGFloat(size)) / 2
let rect = CGRect(x: -offset, y: -offset, width: full, height: full)
context.setFillColor(CGColor(srgbRed: 0.36, green: 0.30, blue: 0.94, alpha: 1))
context.fill(CGRect(x: 0, y: 0, width: size, height: size))
context.draw(bg, in: rect)
context.draw(fg, in: rect)

guard let icon = context.makeImage() else { exit(1) }

func write(_ image: CGImage, to url: URL) {
    try? FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
    guard let dest = CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil) else { exit(1) }
    CGImageDestinationAddImage(dest, image, nil)
    guard CGImageDestinationFinalize(dest) else { exit(1) }
    print("Wrote \(url.path)")
}

write(icon, to: outURL)
if args.count <= 3 { write(icon, to: logoURL) }
