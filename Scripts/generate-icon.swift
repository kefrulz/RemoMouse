#!/usr/bin/env swift

import AppKit

let arguments = CommandLine.arguments
guard arguments.count == 3 else {
    fputs("Usage: generate-icon.swift <source.png> <iconset-directory>\n", stderr)
    exit(64)
}

let sourceURL = URL(fileURLWithPath: arguments[1])
let iconsetURL = URL(fileURLWithPath: arguments[2], isDirectory: true)
guard let source = NSImage(contentsOf: sourceURL) else {
    fputs("Unable to read source image at \(sourceURL.path)\n", stderr)
    exit(66)
}

try FileManager.default.createDirectory(at: iconsetURL, withIntermediateDirectories: true)

func pngData(size: Int, rounded: Bool) -> Data? {
    guard let bitmap = NSBitmapImageRep(
        bitmapDataPlanes: nil,
        pixelsWide: size,
        pixelsHigh: size,
        bitsPerSample: 8,
        samplesPerPixel: 4,
        hasAlpha: true,
        isPlanar: false,
        colorSpaceName: .deviceRGB,
        bytesPerRow: 0,
        bitsPerPixel: 0
    ) else { return nil }

    bitmap.size = NSSize(width: size, height: size)
    NSGraphicsContext.saveGraphicsState()
    guard let context = NSGraphicsContext(bitmapImageRep: bitmap) else { return nil }
    NSGraphicsContext.current = context
    context.imageInterpolation = .high
    NSColor.clear.setFill()
    NSRect(x: 0, y: 0, width: size, height: size).fill()

    let bounds = NSRect(x: 0, y: 0, width: size, height: size)
    if rounded {
        NSBezierPath(
            roundedRect: bounds,
            xRadius: CGFloat(size) * 0.215,
            yRadius: CGFloat(size) * 0.215
        ).addClip()
    }
    source.draw(in: bounds, from: .zero, operation: .sourceOver, fraction: 1)
    context.flushGraphics()
    NSGraphicsContext.restoreGraphicsState()
    return bitmap.representation(using: .png, properties: [:])
}

let variants: [(String, Int)] = [
    ("icon_16x16.png", 16),
    ("icon_16x16@2x.png", 32),
    ("icon_32x32.png", 32),
    ("icon_32x32@2x.png", 64),
    ("icon_128x128.png", 128),
    ("icon_128x128@2x.png", 256),
    ("icon_256x256.png", 256),
    ("icon_256x256@2x.png", 512),
    ("icon_512x512.png", 512),
    ("icon_512x512@2x.png", 1024),
]

for (name, size) in variants {
    guard let data = pngData(size: size, rounded: true) else {
        fputs("Unable to render \(name)\n", stderr)
        exit(70)
    }
    try data.write(to: iconsetURL.appendingPathComponent(name), options: .atomic)
}
