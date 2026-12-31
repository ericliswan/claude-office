import AppKit
import Testing
@testable import ClaudeOffice

// OFFICE_ICON=/tmp/icon.png swift test draws the app icon, scripts/make-icon.sh does the rest
@Test(.enabled(if: ProcessInfo.processInfo.environment["OFFICE_ICON"] != nil))
func icon() throws {
    let context = try #require(CGContext(
        data: nil, width: 1024, height: 1024, bitsPerComponent: 8, bytesPerRow: 0,
        space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
    // apples grid, the shape doesnt fill the whole canvas
    let shape = CGRect(x: 100, y: 100, width: 824, height: 824)
    context.addPath(CGPath(roundedRect: shape, cornerWidth: 185, cornerHeight: 185, transform: nil))
    context.clip()
    context.setFillColor(.hex(0xE9D8BC))
    context.fill(shape)
    context.setFillColor(.hex(0xA97F56))
    context.fill(CGRect(x: 100, y: 100, width: 824, height: 250))
    context.setFillColor(.hex(0xC9A57B))
    context.fill(CGRect(x: 100, y: 350, width: 824, height: 40))
    context.interpolationQuality = .none
    context.draw(Sprite.editing[0].image(body: 0xD97757, scale: 40), in: CGRect(x: 192, y: 210, width: 640, height: 640))
    let bitmap = NSBitmapImageRep(cgImage: try #require(context.makeImage()))
    try #require(bitmap.representation(using: .png, properties: [:]))
        .write(to: URL(filePath: ProcessInfo.processInfo.environment["OFFICE_ICON"]!))
}
