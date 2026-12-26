import AppKit
import CoreGraphics
import Foundation

func drawIcon(size: Int) -> NSBitmapImageRep {
    let rep = NSBitmapImageRep(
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
    )!
    rep.size = NSSize(width: size, height: size)

    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    let ctx = NSGraphicsContext.current!.cgContext
    let s = CGFloat(size)
    let cs = CGColorSpaceCreateDeviceRGB()

    ctx.clear(CGRect(x: 0, y: 0, width: s, height: s))
    ctx.setAllowsAntialiasing(true)
    ctx.setShouldAntialias(true)

    // macOS HIG icon body geometry (824/1024 = 80.5%)
    let pad = s * 0.097
    let box = CGRect(x: pad, y: pad, width: s - pad * 2, height: s - pad * 2)
    let cornerRadius = box.width * 0.225

    // Outer subtle drop shadow
    ctx.saveGState()
    ctx.setShadow(offset: CGSize(width: 0, height: -s * 0.018), blur: s * 0.042, color: CGColor(colorSpace: cs, components: [0, 0, 0, 0.55])!)
    let squircle = CGPath(roundedRect: box, cornerWidth: cornerRadius, cornerHeight: cornerRadius, transform: nil)
    ctx.addPath(squircle)
    ctx.setFillColor(CGColor(colorSpace: cs, components: [0.06, 0.08, 0.11, 1.0])!)
    ctx.fillPath()
    ctx.restoreGState()

    // Clip to squircle body
    ctx.saveGState()
    ctx.addPath(squircle)
    ctx.clip()

    // Background rich metallic obsidian gradient
    let bgColors = [
        CGColor(colorSpace: cs, components: [0.155, 0.195, 0.270, 1.0])!,
        CGColor(colorSpace: cs, components: [0.075, 0.098, 0.145, 1.0])!,
        CGColor(colorSpace: cs, components: [0.040, 0.052, 0.082, 1.0])!
    ] as CFArray
    let bgGrad = CGGradient(colorsSpace: cs, colors: bgColors, locations: [0.0, 0.55, 1.0])!
    ctx.drawLinearGradient(bgGrad, start: CGPoint(x: s * 0.5, y: box.maxY), end: CGPoint(x: s * 0.5, y: box.minY), options: [])

    // Subtle radial electric cyan-blue ambient glow behind emblem
    let glowColors = [
        CGColor(colorSpace: cs, components: [0.16, 0.62, 0.98, 0.34])!,
        CGColor(colorSpace: cs, components: [0.10, 0.36, 0.84, 0.10])!,
        CGColor(colorSpace: cs, components: [0.05, 0.12, 0.28, 0.0])!
    ] as CFArray
    let glowGrad = CGGradient(colorsSpace: cs, colors: glowColors, locations: [0.0, 0.5, 1.0])!
    ctx.drawRadialGradient(
        glowGrad,
        startCenter: CGPoint(x: s * 0.50, y: s * 0.54),
        startRadius: 0,
        endCenter: CGPoint(x: s * 0.50, y: s * 0.54),
        endRadius: box.width * 0.52,
        options: []
    )

    // Subtle brushed grid micro-texture (very low opacity)
    ctx.saveGState()
    ctx.setStrokeColor(CGColor(colorSpace: cs, components: [1, 1, 1, 0.025])!)
    ctx.setLineWidth(max(1.0, s * 0.0015))
    let step = box.width / 12.0
    for i in 1..<12 {
        let x = box.minX + step * CGFloat(i)
        ctx.move(to: CGPoint(x: x, y: box.minY))
        ctx.addLine(to: CGPoint(x: x, y: box.maxY))
        let y = box.minY + step * CGFloat(i)
        ctx.move(to: CGPoint(x: box.minX, y: y))
        ctx.addLine(to: CGPoint(x: box.maxX, y: y))
    }
    ctx.strokePath()
    ctx.restoreGState()

    // Iconic universal BB10 7-tile sculpted berry/key cluster (precision-machined metallic silver + cyan edge)
    // Coordinates normalized in [0, 1] relative to full canvas (Origin bottom-left)
    let tiles: [(cx: CGFloat, cy: CGFloat, accent: Bool)] = [
        // Left column (2 tiles)
        (0.325, 0.665, false),
        (0.305, 0.535, false),
        // Middle column (2 tiles, shifted slightly up/right)
        (0.495, 0.665, false),
        (0.475, 0.535, false),
        // Lower-center tile (completing iconic cluster)
        (0.455, 0.405, false),
        // Right column (2 offset tiles - highlighted subtle cyan-silver)
        (0.675, 0.600, true),
        (0.655, 0.470, true)
    ]

    let tileW = s * 0.132
    let tileH = s * 0.088
    let tileR = tileH * 0.42
    let skewAngle: CGFloat = 0.08 // subtle dynamic tilt

    for t in tiles {
        ctx.saveGState()
        ctx.translateBy(x: s * t.cx, y: s * t.cy)
        ctx.rotate(by: -skewAngle)

        let rect = CGRect(x: -tileW / 2, y: -tileH / 2, width: tileW, height: tileH)
        let path = CGPath(roundedRect: rect, cornerWidth: tileR, cornerHeight: tileR, transform: nil)

        // Tile shadow
        ctx.saveGState()
        ctx.setShadow(offset: CGSize(width: 0, height: -s * 0.012), blur: s * 0.022, color: CGColor(colorSpace: cs, components: [0, 0, 0, 0.65])!)
        ctx.addPath(path)
        ctx.setFillColor(CGColor(colorSpace: cs, components: [0.1, 0.1, 0.14, 1])!)
        ctx.fillPath()
        ctx.restoreGState()

        // Tile metallic gradient fill
        ctx.saveGState()
        ctx.addPath(path)
        ctx.clip()
        let tileColors: CFArray
        if t.accent {
            tileColors = [
                CGColor(colorSpace: cs, components: [0.46, 0.87, 1.00, 1.0])!,
                CGColor(colorSpace: cs, components: [0.14, 0.58, 0.96, 1.0])!,
                CGColor(colorSpace: cs, components: [0.08, 0.34, 0.76, 1.0])!
            ] as CFArray
        } else {
            tileColors = [
                CGColor(colorSpace: cs, components: [0.97, 0.98, 1.00, 1.0])!,
                CGColor(colorSpace: cs, components: [0.80, 0.84, 0.90, 1.0])!,
                CGColor(colorSpace: cs, components: [0.58, 0.63, 0.72, 1.0])!
            ] as CFArray
        }
        let tileGrad = CGGradient(colorsSpace: cs, colors: tileColors, locations: [0.0, 0.52, 1.0])!
        ctx.drawLinearGradient(tileGrad, start: CGPoint(x: 0, y: tileH / 2), end: CGPoint(x: 0, y: -tileH / 2), options: [])
        ctx.restoreGState()

        // Specular bevel stroke
        ctx.addPath(path)
        ctx.setStrokeColor(CGColor(colorSpace: cs, components: [1, 1, 1, t.accent ? 0.55 : 0.70])!)
        ctx.setLineWidth(max(1.0, s * 0.003))
        ctx.strokePath()

        ctx.restoreGState()
    }

    // Sleek glowing Dock Tray / Connection Base at bottom
    let dockW = box.width * 0.66
    let dockH = box.height * 0.105
    let dockRect = CGRect(x: s * 0.5 - dockW / 2, y: box.minY + box.height * 0.115, width: dockW, height: dockH)
    let dockPath = CGPath(roundedRect: dockRect, cornerWidth: dockH * 0.5, cornerHeight: dockH * 0.5, transform: nil)

    // Dock soft glow underneath
    ctx.saveGState()
    ctx.setShadow(offset: .zero, blur: s * 0.032, color: CGColor(colorSpace: cs, components: [0.22, 0.74, 0.98, 0.60])!)
    ctx.addPath(dockPath)
    ctx.setFillColor(CGColor(colorSpace: cs, components: [0.12, 0.18, 0.28, 0.92])!)
    ctx.fillPath()
    ctx.restoreGState()

    // Dock glass fill
    ctx.saveGState()
    ctx.addPath(dockPath)
    ctx.clip()
    let dockColors = [
        CGColor(colorSpace: cs, components: [0.22, 0.30, 0.44, 0.95])!,
        CGColor(colorSpace: cs, components: [0.10, 0.15, 0.24, 0.98])!
    ] as CFArray
    let dockGrad = CGGradient(colorsSpace: cs, colors: dockColors, locations: [0.0, 1.0])!
    ctx.drawLinearGradient(dockGrad, start: CGPoint(x: 0, y: dockRect.maxY), end: CGPoint(x: 0, y: dockRect.minY), options: [])
    ctx.restoreGState()

    // Dock glowing cyan accent line + subtle BB10 badge inside dock
    let barW = dockW * 0.34
    let barH = max(2.0, dockH * 0.22)
    let barRect = CGRect(x: s * 0.5 - barW / 2, y: dockRect.midY - barH / 2, width: barW, height: barH)
    let barPath = CGPath(roundedRect: barRect, cornerWidth: barH / 2, cornerHeight: barH / 2, transform: nil)
    ctx.saveGState()
    ctx.addPath(barPath)
    ctx.clip()
    let barColors = [
        CGColor(colorSpace: cs, components: [0.22, 0.85, 1.0, 1.0])!,
        CGColor(colorSpace: cs, components: [0.24, 0.56, 1.0, 1.0])!
    ] as CFArray
    let barGrad = CGGradient(colorsSpace: cs, colors: barColors, locations: [0.0, 1.0])!
    ctx.drawLinearGradient(barGrad, start: CGPoint(x: barRect.minX, y: 0), end: CGPoint(x: barRect.maxX, y: 0), options: [])
    ctx.restoreGState()

    // Small glowing connection status dot on left of dock pill
    let dotR = dockH * 0.14
    let dotCenter = CGPoint(x: dockRect.minX + dockH * 0.65, y: dockRect.midY)
    ctx.setFillColor(CGColor(colorSpace: cs, components: [0.20, 0.90, 0.55, 1.0])!)
    ctx.fillEllipse(in: CGRect(x: dotCenter.x - dotR, y: dotCenter.y - dotR, width: dotR * 2, height: dotR * 2))

    // Dock subtle glass border
    ctx.addPath(dockPath)
    ctx.setStrokeColor(CGColor(colorSpace: cs, components: [0.65, 0.85, 1.0, 0.35])!)
    ctx.setLineWidth(max(1.0, s * 0.0025))
    ctx.strokePath()

    // Inner squircle bezel rim (top specular highlight)
    let innerBox = box.insetBy(dx: max(1.0, s * 0.003), dy: max(1.0, s * 0.003))
    let innerPath = CGPath(roundedRect: innerBox, cornerWidth: cornerRadius - s * 0.003, cornerHeight: cornerRadius - s * 0.003, transform: nil)
    ctx.addPath(innerPath)
    ctx.setStrokeColor(CGColor(colorSpace: cs, components: [1, 1, 1, 0.16])!)
    ctx.setLineWidth(max(1.0, s * 0.004))
    ctx.strokePath()

    ctx.restoreGState()
    NSGraphicsContext.restoreGraphicsState()
    return rep
}

let args = CommandLine.arguments
guard args.count >= 3 else {
    fputs("Usage: make_bb10_icon <iconset_dir> <preview_png>\n", stderr)
    exit(1)
}
let iconsetDir = args[1]
let previewPath = args[2]
try FileManager.default.createDirectory(atPath: iconsetDir, withIntermediateDirectories: true)

let specs: [(String, Int)] = [
    ("icon_16x16.png", 16),
    ("icon_16x16@2x.png", 32),
    ("icon_32x32.png", 32),
    ("icon_32x32@2x.png", 64),
    ("icon_128x128.png", 128),
    ("icon_128x128@2x.png", 256),
    ("icon_256x256.png", 256),
    ("icon_256x256@2x.png", 512),
    ("icon_512x512.png", 512),
    ("icon_512x512@2x.png", 1024)
]

for (name, px) in specs {
    let rep = drawIcon(size: px)
    let data = rep.representation(using: .png, properties: [:])!
    try data.write(to: URL(fileURLWithPath: "\(iconsetDir)/\(name)"))
    if px == 1024 {
        try data.write(to: URL(fileURLWithPath: previewPath))
    }
}
print("Generated universal BB10 iconset at \(iconsetDir)")
