import CoreGraphics
import CoreText
import Foundation
import ImageIO
import UniformTypeIdentifiers

/// Draws the app icon at 1024 pixels. `build-app.sh` scales it with `sips` and packs an `.icns`.
let destination = CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "AppIcon.png"
let size = 1024
let space = CGColorSpaceCreateDeviceRGB()

func rgba(_ red: CGFloat, _ green: CGFloat, _ blue: CGFloat, _ alpha: CGFloat = 1) -> CGColor {
    CGColor(colorSpace: space, components: [red, green, blue, alpha])!
}

func fill(_ context: CGContext, _ path: CGPath, _ color: CGColor) {
    context.addPath(path)
    context.setFillColor(color)
    context.fillPath()
}

func heart(in rect: CGRect) -> CGPath {
    let path = CGMutablePath()
    let width = rect.width
    let height = rect.height
    path.move(to: CGPoint(x: rect.midX, y: rect.minY + height * 0.06))
    path.addCurve(
        to: CGPoint(x: rect.minX + width * 0.02, y: rect.minY + height * 0.58),
        control1: CGPoint(x: rect.midX - width * 0.02, y: rect.minY + height * 0.32),
        control2: CGPoint(x: rect.minX - width * 0.02, y: rect.minY + height * 0.34)
    )
    path.addArc(
        center: CGPoint(x: rect.minX + width * 0.27, y: rect.minY + height * 0.72),
        radius: width * 0.25,
        startAngle: .pi,
        endAngle: 0,
        clockwise: false
    )
    path.addArc(
        center: CGPoint(x: rect.maxX - width * 0.27, y: rect.minY + height * 0.72),
        radius: width * 0.25,
        startAngle: .pi,
        endAngle: 0,
        clockwise: false
    )
    path.addCurve(
        to: CGPoint(x: rect.midX, y: rect.minY + height * 0.06),
        control1: CGPoint(x: rect.maxX + width * 0.02, y: rect.minY + height * 0.34),
        control2: CGPoint(x: rect.midX + width * 0.02, y: rect.minY + height * 0.32)
    )
    path.closeSubpath()
    return path
}

func card(_ context: CGContext, rect: CGRect, rotation: CGFloat, fillColor: CGColor) {
    context.saveGState()
    context.translateBy(x: rect.midX, y: rect.midY)
    context.rotate(by: rotation)
    context.translateBy(x: -rect.midX, y: -rect.midY)
    context.setShadow(offset: CGSize(width: 0, height: -18), blur: 28, color: rgba(0, 0, 0, 0.35))
    let shape = CGPath(roundedRect: rect, cornerWidth: rect.width * 0.08, cornerHeight: rect.width * 0.08, transform: nil)
    fill(context, shape, fillColor)
    context.restoreGState()
}

guard let context = CGContext(
    data: nil,
    width: size,
    height: size,
    bitsPerComponent: 8,
    bytesPerRow: 0,
    space: space,
    bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
) else {
    fputs("Could not create the icon context.\n", stderr)
    exit(1)
}

let canvas = CGRect(x: 0, y: 0, width: size, height: size)
context.clear(canvas)

let felt = CGPath(roundedRect: canvas.insetBy(dx: 24, dy: 24), cornerWidth: 220, cornerHeight: 220, transform: nil)
fill(context, felt, rgba(0.05, 0.34, 0.23))
let inner = CGPath(
    roundedRect: canvas.insetBy(dx: 58, dy: 58),
    cornerWidth: 190,
    cornerHeight: 190,
    transform: nil
)
context.addPath(inner)
context.setStrokeColor(rgba(0.85, 0.74, 0.38, 0.85))
context.setLineWidth(18)
context.strokePath()

let cardSize = CGSize(width: 470, height: 660)
let cardRect = CGRect(
    x: (CGFloat(size) - cardSize.width) / 2,
    y: (CGFloat(size) - cardSize.height) / 2 - 10,
    width: cardSize.width,
    height: cardSize.height
)
card(context, rect: cardRect.offsetBy(dx: -150, dy: 36), rotation: -0.18, fillColor: rgba(0.10, 0.22, 0.42))
card(context, rect: cardRect.offsetBy(dx: 150, dy: 28), rotation: 0.16, fillColor: rgba(0.93, 0.94, 0.91))
card(context, rect: cardRect, rotation: -0.04, fillColor: rgba(0.98, 0.97, 0.94))

let heartRect = cardRect.insetBy(dx: 130, dy: 210).offsetBy(dx: -8, dy: -20)
fill(context, heart(in: heartRect), rgba(0.78, 0.12, 0.18))

let indexFont = CTFontCreateWithName("Times-Bold" as CFString, 92, nil)
let indexText = CFAttributedStringCreate(
    nil,
    "A" as CFString,
    [
        kCTFontAttributeName: indexFont,
        kCTForegroundColorAttributeName: rgba(0.78, 0.12, 0.18)
    ] as CFDictionary
)!
let line = CTLineCreateWithAttributedString(indexText)
context.saveGState()
context.textMatrix = CGAffineTransform(translationX: cardRect.minX + 36, y: cardRect.maxY - 130)
CTLineDraw(line, context)
context.restoreGState()

guard let image = context.makeImage() else {
    fputs("Could not read the icon bitmap.\n", stderr)
    exit(1)
}
let url = URL(fileURLWithPath: destination) as CFURL
guard let writer = CGImageDestinationCreateWithURL(url, UTType.png.identifier as CFString, 1, nil) else {
    fputs("Could not open the icon file.\n", stderr)
    exit(1)
}
CGImageDestinationAddImage(writer, image, nil)
guard CGImageDestinationFinalize(writer) else {
    fputs("Could not write the icon file.\n", stderr)
    exit(1)
}
