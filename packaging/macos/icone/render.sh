#!/bin/bash
# Renders the alternative icons (Icon Composer files in this folder) into png/, with the margin
# and shadow macOS adds only to the main icon. Run it after changing one.
set -e
cd "$(dirname "$0")"
ICTOOL="/Applications/Xcode.app/Contents/Applications/Icon Composer.app/Contents/Executables/ictool"
TMP=$(mktemp -d)
# The other styles of Settings › Appearance; tinted is made by IconKeeper from the clear ones.
for icon in *.icon; do
  for style in Default: Dark:-dark ClearLight:-clear-light ClearDark:-clear-dark; do
    "$ICTOOL" "$icon" --export-image --output-file "$TMP/${icon%.icon}${style#*:}.png" --platform macOS --rendition "${style%%:*}" --width 824 --height 824 --scale 1 >/dev/null
  done
done
swift - "$TMP" png <<'SWIFT'
import AppKit
let from = CommandLine.arguments[1], to = CommandLine.arguments[2]
for file in try! FileManager.default.contentsOfDirectory(atPath: from) where file.hasSuffix(".png") {
    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: 512, pixelsHigh: 512, bitsPerSample: 8, samplesPerPixel: 4,
                               hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    let context = NSGraphicsContext(bitmapImageRep: rep)!
    NSGraphicsContext.current = context
    context.imageInterpolation = .high
    let shadow = NSShadow()
    shadow.shadowColor = .black.withAlphaComponent(0.3)
    shadow.shadowBlurRadius = 10
    shadow.shadowOffset = NSSize(width: 0, height: -5)
    shadow.set()
    NSImage(contentsOfFile: "\(from)/\(file)")!.draw(in: NSRect(x: 50, y: 50, width: 412, height: 412))
    context.flushGraphics()
    let name = "\(to)/icon-" + file.dropLast(4)
    if ["-dark", "-clear-light"].contains(where: name.hasSuffix) {
        // HEIC: a tenth of the weight.
        let heic = CGImageDestinationCreateWithURL(URL(fileURLWithPath: name + ".heic") as CFURL, "public.heic" as CFString, 1, nil)!
        CGImageDestinationAddImage(heic, rep.cgImage!, [kCGImageDestinationLossyCompressionQuality: 0.9] as CFDictionary)
        precondition(CGImageDestinationFinalize(heic))
    } else {
        try! rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: name + ".png"))
    }
}
SWIFT
