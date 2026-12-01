// Runs AppleScript from a background-only bundle, so macOS shows no Dock icon.
// Usage: spotifyctl '<applescript>'
//        spotifyctl --art <image url> <width>   prints the image as ANSI half-blocks
import CoreGraphics
import Foundation
import ImageIO

func printArt(_ url: String, _ width: Int) -> Int32 {
  guard let u = URL(string: url), let data = try? Data(contentsOf: u),
    let src = CGImageSourceCreateWithData(data as CFData, nil),
    let img = CGImageSourceCreateImageAtIndex(src, 0, nil)
  else { return 1 }
  let h = width - width % 2
  var px = [UInt8](repeating: 0, count: width * h * 4)
  let drawn = px.withUnsafeMutableBytes { buf -> Bool in
    guard let ctx = CGContext(
      data: buf.baseAddress, width: width, height: h, bitsPerComponent: 8,
      bytesPerRow: width * 4, space: CGColorSpaceCreateDeviceRGB(),
      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
    else { return false }
    ctx.interpolationQuality = .high
    ctx.draw(img, in: CGRect(x: 0, y: 0, width: width, height: h))
    return true
  }
  guard drawn else { return 1 }
  var out = ""
  for y in stride(from: 0, to: h, by: 2) {
    for x in 0..<width {
      let a = (y * width + x) * 4, b = ((y + 1) * width + x) * 4
      out += "\u{1b}[38;2;\(px[a]);\(px[a+1]);\(px[a+2])m"
      out += "\u{1b}[48;2;\(px[b]);\(px[b+1]);\(px[b+2])m▀"
    }
    out += "\u{1b}[0m\n"
  }
  print(out, terminator: "")
  return 0
}

let args = CommandLine.arguments
if args.count == 4 && args[1] == "--art" {
  exit(printArt(args[2], Int(args[3]) ?? 6))
}
var err: NSDictionary?
let out = NSAppleScript(source: args.dropFirst().joined(separator: " "))?.executeAndReturnError(&err)
if let s = out?.stringValue { print(s) }
exit(err == nil ? 0 : 1)
