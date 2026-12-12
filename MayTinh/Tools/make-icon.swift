// Icon app Máy Tính: 4 dấu + − × ÷ màu cam, lưới 2×2 trên nền đen.
// Xuất ra Resources/AppIcon.png (1024×1024). Chạy: swift Tools/make-icon.swift
import AppKit

let S: CGFloat = 1024
func c(_ h: UInt32, _ a: CGFloat = 1) -> NSColor {
    NSColor(srgbRed: CGFloat((h >> 16) & 0xFF) / 255, green: CGFloat((h >> 8) & 0xFF) / 255,
            blue: CGFloat(h & 0xFF) / 255, alpha: a)
}
func rr(_ r: NSRect, _ rad: CGFloat) -> NSBezierPath { NSBezierPath(roundedRect: r, xRadius: rad, yRadius: rad) }

let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(S), pixelsHigh: Int(S), bitsPerSample: 8,
                           samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB,
                           bytesPerRow: 0, bitsPerPixel: 0)!
NSGraphicsContext.saveGraphicsState()
NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)

// Nền đen theo khung chuẩn macOS
let body = NSRect(x: 100, y: 100, width: 824, height: 824)
let bodyPath = rr(body, 185)
NSGraphicsContext.saveGraphicsState()
let sh = NSShadow(); sh.shadowColor = c(0, 0.5); sh.shadowBlurRadius = 28; sh.shadowOffset = NSSize(width: 0, height: -14)
sh.set(); c(0x1c1c1e).setFill(); bodyPath.fill()
NSGraphicsContext.restoreGraphicsState()
NSGradient(colors: [c(0x2c2c2e), c(0x0c0c0c)])!.draw(in: bodyPath, angle: -90)
c(0xffffff, 0.12).setStroke(); bodyPath.lineWidth = 4; bodyPath.stroke()

// Đường chia mảnh giữa 4 ô
c(0xffffff, 0.08).setFill()
rr(NSRect(x: 510, y: 230, width: 4, height: 564), 2).fill()
rr(NSRect(x: 230, y: 510, width: 564, height: 4), 2).fill()

// Vẽ dấu bằng các thanh bo tròn (nét dày, rõ khi icon nhỏ)
let L: CGFloat = 200, T: CGFloat = 46
let orange = NSGradient(colors: [c(0xffb04a), c(0xff8a00)])!
// Một dấu gồm 1 hoặc 2 thanh, gộp thành một hình để màu chuyển liền mạch
func bar(_ cx: CGFloat, _ cy: CGFloat, angles: [CGFloat]) {
    let path = NSBezierPath()
    path.windingRule = .nonZero
    for a in angles {
        let p = rr(NSRect(x: -L / 2, y: -T / 2, width: L, height: T), T / 2)
        var t = AffineTransform(); t.translate(x: cx, y: cy); t.rotate(byDegrees: a)
        p.transform(using: t)
        path.append(p)
    }
    orange.draw(in: path, angle: -90)
}
func dot(_ cx: CGFloat, _ cy: CGFloat) {
    let r: CGFloat = 30
    orange.draw(in: NSBezierPath(ovalIn: NSRect(x: cx - r, y: cy - r, width: 2 * r, height: 2 * r)), angle: -90)
}
let left: CGFloat = 370, right: CGFloat = 654, top: CGFloat = 654, bottom: CGFloat = 370
bar(left, top, angles: [0, 90])         // +
bar(right, top, angles: [0])            // −
bar(left, bottom, angles: [45, -45])    // ×
bar(right, bottom, angles: [0]); dot(right, bottom + 72); dot(right, bottom - 72)   // ÷

NSGraphicsContext.restoreGraphicsState()
let out = URL(fileURLWithPath: CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "Resources/AppIcon.png")
try! rep.representation(using: .png, properties: [:])!.write(to: out)
print("Đã lưu \(out.path)")
