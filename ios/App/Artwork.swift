import ImageIO
import UIKit
import UniformTypeIdentifiers

enum Artwork {
    static func square(_ image: UIImage, _ side: CGFloat) -> UIImage {
        let format = UIGraphicsImageRendererFormat(); format.scale = 1; format.opaque = true
        return UIGraphicsImageRenderer(size: CGSize(width: side, height: side), format: format).image { _ in
            let k = side / min(image.size.width, image.size.height), w = image.size.width * k, h = image.size.height * k
            image.draw(in: CGRect(x: (side - w) / 2, y: (side - h) / 2, width: w, height: h))
        }
    }

    /// 4 KB sınırına sığan en büyük küçük resim
    static func tiny(_ image: UIImage) -> Data? {
        for side in [112, 96, 80, 64, 48] as [CGFloat] {
            guard let cg = square(image, side).cgImage else { continue }
            for type in [UTType.heic, .jpeg] {
                let out = NSMutableData()
                guard let to = CGImageDestinationCreateWithData(out, type.identifier as CFString, 1, nil) else { continue }
                CGImageDestinationAddImage(to, cg, [kCGImageDestinationLossyCompressionQuality: 0.45] as CFDictionary)
                if CGImageDestinationFinalize(to), out.length <= 1900 { return out as Data }
            }
        }
        return nil
    }

    /// Kapağın renginden, üstünde beyaz yazı okunacak kadar koyu bir zemin
    static func tint(_ image: UIImage) -> (Double, Double, Double) {
        let n = 12; var px = [UInt8](repeating: 0, count: n * n * 4)
        guard let cg = image.cgImage, let ctx = CGContext(data: &px, width: n, height: n, bitsPerComponent: 8, bytesPerRow: n * 4, space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue) else { return (0.1, 0.1, 0.16) }
        ctx.draw(cg, in: CGRect(x: 0, y: 0, width: n, height: n))
        var sum = (0.0, 0.0, 0.0, 0.001)
        for i in stride(from: 0, to: px.count, by: 4) {
            let r = Double(px[i]) / 255, g = Double(px[i + 1]) / 255, b = Double(px[i + 2]) / 255, w = max(r, g, b) - min(r, g, b) + 0.02
            sum.0 += r * w; sum.1 += g * w; sum.2 += b * w; sum.3 += w
        }
        let r = sum.0 / sum.3, g = sum.1 / sum.3, b = sum.2 / sum.3, k = 0.26 / max(r, g, b, 0.05)
        return (min(r * k, 0.3), min(g * k, 0.3), min(b * k, 0.3))
    }
}
