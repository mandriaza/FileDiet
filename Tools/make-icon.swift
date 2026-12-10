// Gera Resources/AppIcon.icns (via iconutil do macOS) e, opcionalmente, uma prévia PNG 1024×1024.
// O desenho fica em Tools/IconArt.swift, por isso os dois arquivos são concatenados:
//
//   cat Tools/IconArt.swift Tools/make-icon.swift | swift - [--preview docs/icon.png] [--sizes pasta]
//
// --sizes pasta  grava também prévias em 16, 32, 64 e 128 px para conferir a legibilidade.
import AppKit

func png(pixels: Int) -> Data {
    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: pixels, pixelsHigh: pixels,
                               bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                               colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    let ctx = NSGraphicsContext(bitmapImageRep: rep)!
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = ctx
    let cg = ctx.cgContext
    cg.interpolationQuality = .high
    let k = CGFloat(pixels) / 1024
    cg.scaleBy(x: k, y: k)
    drawIcon(cg)
    NSGraphicsContext.restoreGraphicsState()
    return rep.representation(using: .png, properties: [:])!
}

func argument(after flag: String) -> String? {
    let args = CommandLine.arguments
    guard let i = args.firstIndex(of: flag), i + 1 < args.count else { return nil }
    return args[i + 1]
}

let fm = FileManager.default
let root = URL(fileURLWithPath: fm.currentDirectoryPath)
let iconset = fm.temporaryDirectory.appendingPathComponent("AppIcon-\(ProcessInfo.processInfo.processIdentifier).iconset")
try? fm.removeItem(at: iconset)
try fm.createDirectory(at: iconset, withIntermediateDirectories: true)
defer { try? fm.removeItem(at: iconset) }

for base in [16, 32, 128, 256, 512] {
    try png(pixels: base).write(to: iconset.appendingPathComponent("icon_\(base)x\(base).png"))
    try png(pixels: base * 2).write(to: iconset.appendingPathComponent("icon_\(base)x\(base)@2x.png"))
}

let out = root.appendingPathComponent("Resources/AppIcon.icns")
let p = Process()
p.executableURL = URL(fileURLWithPath: "/usr/bin/iconutil")
p.arguments = ["-c", "icns", iconset.path, "-o", out.path]
try p.run()
p.waitUntilExit()
guard p.terminationStatus == 0 else { fatalError("iconutil falhou") }

if let preview = argument(after: "--preview") {
    try png(pixels: 1024).write(to: URL(fileURLWithPath: preview))
}
if let dir = argument(after: "--sizes") {
    try fm.createDirectory(atPath: dir, withIntermediateDirectories: true)
    for s in [16, 32, 64, 128] {
        try png(pixels: s).write(to: URL(fileURLWithPath: dir).appendingPathComponent("icon-\(s).png"))
    }
}
print("OK: \(out.path)")
