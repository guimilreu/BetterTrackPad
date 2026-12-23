// Desenha o ícone do app: a malha de pontos do trackpad com um dedo na borda direita.
// Uso: swift scripts/make-icon.swift Resources/AppIcon.icns
import AppKit

func draw(_ pixels: Int) -> Data {
    let context = CGContext(data: nil, width: pixels, height: pixels, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    let k = CGFloat(pixels) / 1024
    context.scaleBy(x: k, y: k)
    func color(_ hex: UInt32, _ alpha: CGFloat = 1) -> CGColor {
        CGColor(red: CGFloat(hex >> 16 & 255) / 255, green: CGFloat(hex >> 8 & 255) / 255, blue: CGFloat(hex & 255) / 255, alpha: alpha)
    }
    let box = CGRect(x: 100, y: 100, width: 824, height: 824)
    let shape = CGPath(roundedRect: box, cornerWidth: 186, cornerHeight: 186, transform: nil)
    context.saveGState()
    context.setShadow(offset: CGSize(width: 0, height: -12 * k), blur: 28 * k, color: color(0, 0.32))
    context.addPath(shape)
    context.setFillColor(color(0x15181F))
    context.fillPath()
    context.restoreGState()
    context.addPath(shape)
    context.clip()
    let gradient = CGGradient(colorsSpace: nil, colors: [color(0x353E4C), color(0x15181F)] as CFArray, locations: nil)!
    context.drawLinearGradient(gradient, start: CGPoint(x: 512, y: 924), end: CGPoint(x: 512, y: 100), options: [])

    // Em tamanhos pequenos, menos pontos e maiores.
    let count = pixels <= 32 ? 4 : pixels <= 64 ? 5 : 8
    let inset: CGFloat = count > 5 ? 150 : 120, step = (1024 - inset * 2) / CGFloat(count), finger = CGPoint(x: 1024 - inset - step * (count > 5 ? 1.5 : 0.5), y: 512 + (count > 5 ? step * 0.5 : count == 4 ? step * 0.5 : 0))
    let ramp: [(CGFloat, UInt32)] = [(0, 0xEDF0F5), (0.14, 0xBE2864), (0.4, 0xF03E30), (0.66, 0xFF841C), (0.86, 0xFFD054), (1, 0xFFF6D2)]
    for row in 0..<count {
        for column in 0..<count {
            let x = inset + (CGFloat(column) + 0.5) * step, y = inset + (CGFloat(row) + 0.5) * step
            let reach: CGFloat = 235, distance = hypot(x - finger.x, y - finger.y), heat = exp(-distance * distance / (2 * reach * reach * 0.42))
            let hot = heat > 0.14, stop = ramp.last { $0.0 <= heat } ?? ramp[0]
            let radius = step * (0.1 + heat * 0.34)
            context.setFillColor(color(hot ? stop.1 : 0xEDF0F5, hot ? 1 : 0.42))
            context.fillEllipse(in: CGRect(x: x - radius, y: y - radius, width: radius * 2, height: radius * 2))
        }
    }
    return NSBitmapImageRep(cgImage: context.makeImage()!).representation(using: .png, properties: [:])!
}

let output = URL(fileURLWithPath: CommandLine.arguments[1])
let set = FileManager.default.temporaryDirectory.appending(path: "\(UUID().uuidString).iconset")
try FileManager.default.createDirectory(at: set, withIntermediateDirectories: true)
for size in [16, 32, 128, 256, 512] {
    try draw(size).write(to: set.appending(path: "icon_\(size)x\(size).png"))
    try draw(size * 2).write(to: set.appending(path: "icon_\(size)x\(size)@2x.png"))
}
let tool = Process()
tool.executableURL = URL(fileURLWithPath: "/usr/bin/iconutil")
tool.arguments = ["-c", "icns", set.path, "-o", output.path]
try tool.run()
tool.waitUntilExit()
try FileManager.default.removeItem(at: set)
exit(tool.terminationStatus)
