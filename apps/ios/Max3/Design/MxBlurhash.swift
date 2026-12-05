import SwiftUI
import UIKit

/// Decodes a blurhash (https://blurha.sh) into a tiny image that SwiftUI
/// stretches into a soft placeholder. Decoded images are cached by hash, so a
/// grid scrolling back over the same tiles decodes nothing.
enum MxBlurhash {
  // NSCache is thread safe; Swift cannot see that.
  nonisolated(unsafe) private static let cache: NSCache<NSString, UIImage> = {
    let cache = NSCache<NSString, UIImage>()
    cache.countLimit = 600
    return cache
  }()

  static func image(_ hash: String, width: Int = 24, height: Int = 24) -> UIImage? {
    let key = "\(hash)#\(width)x\(height)" as NSString
    if let hit = cache.object(forKey: key) { return hit }
    guard let image = decode(hash, width: width, height: height) else { return nil }
    cache.setObject(image, forKey: key)
    return image
  }

  private static let alphabet = Array("0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz#$%*+,-.:;=?@[]^_{|}~")
  private static let lookup: [Character: Int] = {
    var map: [Character: Int] = [:]
    for (index, character) in alphabet.enumerated() { map[character] = index }
    return map
  }()

  private static func decode83(_ characters: ArraySlice<Character>) -> Int? {
    var value = 0
    for character in characters {
      guard let digit = lookup[character] else { return nil }
      value = value * 83 + digit
    }
    return value
  }

  static func decode(_ hash: String, width: Int, height: Int, punch: Double = 1) -> UIImage? {
    let characters = Array(hash)
    guard characters.count >= 6, let sizeFlag = decode83(characters[0..<1]) else { return nil }
    let componentsY = sizeFlag / 9 + 1
    let componentsX = sizeFlag % 9 + 1
    guard characters.count == 4 + 2 * componentsX * componentsY,
          let quantisedMax = decode83(characters[1..<2]),
          let dcValue = decode83(characters[2..<6]) else { return nil }
    let maximum = Double(quantisedMax + 1) / 166 * punch

    var colors: [(Double, Double, Double)] = [(
      srgbToLinear(dcValue >> 16), srgbToLinear((dcValue >> 8) & 255), srgbToLinear(dcValue & 255)
    )]
    for index in 1..<(componentsX * componentsY) {
      let start = 4 + index * 2
      guard let value = decode83(characters[start..<(start + 2)]) else { return nil }
      func unquant(_ q: Int) -> Double {
        let v = (Double(q) - 9) / 9
        return copysign(pow(abs(v), 2), v) * maximum
      }
      colors.append((unquant(value / (19 * 19)), unquant((value / 19) % 19), unquant(value % 19)))
    }

    var pixels = [UInt8](repeating: 255, count: width * height * 4)
    for y in 0..<height {
      for x in 0..<width {
        var r = 0.0, g = 0.0, b = 0.0
        for j in 0..<componentsY {
          for i in 0..<componentsX {
            let basis = cos(Double.pi * Double(x) * Double(i) / Double(width))
              * cos(Double.pi * Double(y) * Double(j) / Double(height))
            let color = colors[i + j * componentsX]
            r += color.0 * basis
            g += color.1 * basis
            b += color.2 * basis
          }
        }
        let offset = (y * width + x) * 4
        pixels[offset] = UInt8(linearToSRGB(r))
        pixels[offset + 1] = UInt8(linearToSRGB(g))
        pixels[offset + 2] = UInt8(linearToSRGB(b))
      }
    }
    let data = Data(pixels) as CFData
    guard let provider = CGDataProvider(data: data),
          let cgImage = CGImage(
            width: width, height: height, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: width * 4,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.noneSkipLast.rawValue),
            provider: provider, decode: nil, shouldInterpolate: true, intent: .defaultIntent
          ) else { return nil }
    return UIImage(cgImage: cgImage)
  }

  private static func srgbToLinear(_ value: Int) -> Double {
    let v = Double(value) / 255
    return v <= 0.04045 ? v / 12.92 : pow((v + 0.055) / 1.055, 2.4)
  }

  private static func linearToSRGB(_ value: Double) -> Int {
    let v = max(0, min(1, value))
    return v <= 0.0031308 ? Int(v * 12.92 * 255 + 0.5) : Int((1.055 * pow(v, 1 / 2.4) - 0.055) * 255 + 0.5)
  }
}

/// The blurhash as a view, stretched to fill.
struct MxBlurhashView: View {
  let hash: String

  var body: some View {
    if let image = MxBlurhash.image(hash) {
      Image(uiImage: image)
        .resizable()
        .interpolation(.medium)
    } else {
      Color.secondary.opacity(0.2)
    }
  }
}
