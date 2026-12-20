// Renders every SVG in architecture/diagrams/ to a PNG (2x scale) using macOS AppKit.
// Usage: swift architecture/render.swift            (run from the project root)
import AppKit

let dir = URL(fileURLWithPath: "architecture/diagrams")
let scale: CGFloat = 2.0
let files = try FileManager.default.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil)
    .filter { $0.pathExtension == "svg" }
    .sorted { $0.lastPathComponent < $1.lastPathComponent }

for svg in files {
    guard let image = NSImage(contentsOf: svg) else {
        print("skip (cannot load): \(svg.lastPathComponent)"); continue
    }
    let w = Int(image.size.width * scale), h = Int(image.size.height * scale)
    guard let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: w, pixelsHigh: h,
                                     bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                                     colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0) else { continue }
    rep.size = image.size
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    NSColor.white.setFill()
    NSRect(origin: .zero, size: image.size).fill()
    image.draw(in: NSRect(origin: .zero, size: image.size))
    NSGraphicsContext.restoreGraphicsState()
    let out = svg.deletingPathExtension().appendingPathExtension("png")
    try rep.representation(using: .png, properties: [:])!.write(to: out)
    print("rendered \(out.lastPathComponent) (\(w)x\(h))")
}
