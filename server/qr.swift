// crewers: draw a QR code for the phone address — in the terminal and as a PNG for the local screen.
// Only the address goes in. Never put codes, passwords or login links in a QR.
// Usage: xcrun swift qr.swift "<https address>" "<out.png>"
import CoreImage
import CoreGraphics
import ImageIO
import UniformTypeIdentifiers

let args = CommandLine.arguments
guard args.count == 3, args[1].hasPrefix("https://") else { print("usage: qr.swift https://… out.png"); exit(1) }
guard let f = CIFilter(name: "CIQRCodeGenerator") else { exit(1) }
f.setValue(args[1].data(using: .utf8), forKey: "inputMessage")
f.setValue("M", forKey: "inputCorrectionLevel")
guard let img = f.outputImage, let cg = CIContext().createCGImage(img, from: img.extent) else { exit(1) }
let n = cg.width
// read modules (1 pixel = 1 module) into a gray buffer
var px = [UInt8](repeating: 255, count: n * n)
let gray = CGColorSpaceCreateDeviceGray()
px.withUnsafeMutableBytes { buf in
    let c = CGContext(data: buf.baseAddress, width: n, height: n, bitsPerComponent: 8, bytesPerRow: n, space: gray, bitmapInfo: CGImageAlphaInfo.none.rawValue)!
    c.draw(cg, in: CGRect(x: 0, y: 0, width: n, height: n))
}
func dark(_ x: Int, _ y: Int) -> Bool { x >= 0 && y >= 0 && x < n && y < n && px[y * n + x] < 128 }
// terminal: two module rows per character line, light background with a quiet zone
let q = 2
var y = -q
while y < n + q {
    var line = ""
    for x in -q..<(n + q) {
        let a = dark(x, y), b = dark(x, y + 1)
        line += a && b ? " " : a ? "▄" : b ? "▀" : "█"
    }
    print(line)
    y += 2
}
// PNG: 12 px per module, 4-module white border
let s = 12, size = (n + 8) * s
var out = [UInt8](repeating: 255, count: size * size)
for yy in 0..<n { for xx in 0..<n where dark(xx, yy) {
    for dy in 0..<s { let row = ((yy + 4) * s + dy) * size
        for dx in 0..<s { out[row + (xx + 4) * s + dx] = 0 } }
} }
let provider = CGDataProvider(data: Data(out) as CFData)!
let pimg = CGImage(width: size, height: size, bitsPerComponent: 8, bitsPerPixel: 8, bytesPerRow: size, space: gray,
                   bitmapInfo: CGBitmapInfo(rawValue: 0), provider: provider, decode: nil, shouldInterpolate: false, intent: .defaultIntent)!
let dest = CGImageDestinationCreateWithURL(URL(fileURLWithPath: args[2]) as CFURL, UTType.png.identifier as CFString, 1, nil)!
CGImageDestinationAddImage(dest, pimg, nil)
guard CGImageDestinationFinalize(dest) else { exit(1) }
