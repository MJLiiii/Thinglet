// Draws Thinglet's app icon: swift Icon/draw.swift Icon/AppIcon.icns
import AppKit
import SwiftUI

func rgb(_ hex: UInt32) -> Color {
    Color(.sRGB, red: Double(hex >> 16 & 0xFF) / 255, green: Double(hex >> 8 & 0xFF) / 255, blue: Double(hex & 0xFF) / 255)
}

struct Star: Shape {
    var inner = 0.5
    var rounding = 0.09

    func path(in rect: CGRect) -> Path {
        let radius = rect.width / 2
        let points = (0..<10).map { i -> CGPoint in
            let r = i.isMultiple(of: 2) ? radius : radius * inner
            let angle = Double(i) * .pi / 5 - .pi / 2
            return CGPoint(x: rect.midX + r * cos(angle), y: rect.midY + r * sin(angle))
        }
        var path = Path()
        path.move(to: CGPoint(x: (points[9].x + points[0].x) / 2, y: (points[9].y + points[0].y) / 2))
        for i in 0..<10 {
            let corner = radius * (i.isMultiple(of: 2) ? rounding : rounding * 0.5)
            path.addArc(tangent1End: points[i], tangent2End: points[(i + 1) % 10], radius: corner)
        }
        path.closeSubpath()
        return path
    }
}

func vertical(_ top: UInt32, _ bottom: UInt32) -> LinearGradient {
    LinearGradient(colors: [rgb(top), rgb(bottom)], startPoint: .top, endPoint: .bottom)
}

/// A checked-off to-do whose check is a star, on paper. Follows Apple's icon grid:
/// an 824-point tile centered on a 1024-point canvas.
struct Icon: View {
    var body: some View {
        let tile = RoundedRectangle(cornerRadius: 185, style: .continuous)
        ZStack {
            tile.fill(vertical(0xFFFFFF, 0xEDF1F7))
                .shadow(color: .black.opacity(0.28), radius: 12, y: 10)
            RoundedRectangle(cornerRadius: 128, style: .continuous)
                .fill(vertical(0x4FA0FF, 0x1B66EA))
                .shadow(color: rgb(0x1B4FA8).opacity(0.28), radius: 22, y: 14)
                .frame(width: 520, height: 520)
            Star().fill(.white).frame(width: 370, height: 370).offset(y: 14)
            tile.strokeBorder(.white.opacity(0.25), lineWidth: 3)
        }
        .frame(width: 824, height: 824)
        .frame(width: 1024, height: 1024)
    }
}

MainActor.assumeIsolated {
    let output = URL(filePath: CommandLine.arguments[1])
    let iconset = FileManager.default.temporaryDirectory.appending(path: "Thinglet-\(UUID().uuidString).iconset")
    try! FileManager.default.createDirectory(at: iconset, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: iconset) }

    for points in [16, 32, 128, 256, 512] {
        for scale in [1, 2] {
            let renderer = ImageRenderer(content: Icon())
            renderer.scale = CGFloat(points * scale) / 1024
            let bitmap = NSBitmapImageRep(cgImage: renderer.cgImage!)
            let name = "icon_\(points)x\(points)\(scale == 2 ? "@2x" : "").png"
            try! bitmap.representation(using: .png, properties: [:])!.write(to: iconset.appending(path: name))
        }
    }
    let iconutil = try! Process.run(URL(filePath: "/usr/bin/iconutil"), arguments: ["-c", "icns", iconset.path, "-o", output.path])
    iconutil.waitUntilExit()
}
