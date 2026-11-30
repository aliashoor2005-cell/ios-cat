import UIKit
import CoreImage
import CoreImage.CIFilterBuiltins

// A receipt is a list of blocks drawn top to bottom on a 384-dot wide image
// (the Cat Printer head width), then turned into printer packets.

enum Block {
    case text(String, size: CGFloat, bold: Bool, center: Bool)
    case row(String, String, size: CGFloat, bold: Bool)     // name at the start, value at the end
    case line
    case space(CGFloat)
    case image(UIImage, width: CGFloat)
    case qr(String, size: CGFloat)
}

enum Receipt {
    static let width: CGFloat = 384
    static let margin: CGFloat = 8

    /// Returns the rendered receipt and the rectangles that hold pictures
    /// (pictures are dithered, text is thresholded).
    static func render(_ blocks: [Block], rtl: Bool) -> (CGImage, [CGRect])? {
        let height = ceil(layout(blocks, rtl: rtl, draw: false).height)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        let renderer = UIGraphicsImageRenderer(size: CGSize(width: width, height: max(height, 10)), format: format)
        var rects: [CGRect] = []
        let img = renderer.image { ctx in
            UIColor.white.setFill()
            ctx.fill(CGRect(x: 0, y: 0, width: width, height: height))
            rects = layout(blocks, rtl: rtl, draw: true).images
        }
        guard let cg = img.cgImage else { return nil }
        return (cg, rects)
    }

    private static func attrs(_ size: CGFloat, _ bold: Bool, _ align: NSTextAlignment, _ rtl: Bool) -> [NSAttributedString.Key: Any] {
        let p = NSMutableParagraphStyle()
        p.alignment = align
        p.baseWritingDirection = rtl ? .rightToLeft : .leftToRight
        p.lineBreakMode = .byWordWrapping
        return [.font: UIFont.systemFont(ofSize: size, weight: bold ? .bold : .regular),
                .foregroundColor: UIColor.black,
                .paragraphStyle: p]
    }

    private static func textHeight(_ s: String, _ a: [NSAttributedString.Key: Any], _ w: CGFloat) -> CGFloat {
        let r = (s as NSString).boundingRect(with: CGSize(width: w, height: .greatestFiniteMagnitude),
                                             options: [.usesLineFragmentOrigin, .usesFontLeading], attributes: a, context: nil)
        return ceil(r.height)
    }

    private static func layout(_ blocks: [Block], rtl: Bool, draw: Bool) -> (height: CGFloat, images: [CGRect]) {
        let W = width, M = margin
        var y: CGFloat = 6
        var images: [CGRect] = []
        let start: NSTextAlignment = rtl ? .right : .left
        let end: NSTextAlignment = rtl ? .left : .right

        for b in blocks {
            switch b {
            case .space(let h):
                y += h
            case .line:
                y += 8
                if draw { UIColor.black.setFill(); UIRectFill(CGRect(x: M, y: y, width: W - 2 * M, height: 2)) }
                y += 10
            case .text(let s, let size, let bold, let center):
                let a = attrs(size, bold, center ? .center : start, rtl)
                let h = textHeight(s, a, W - 2 * M)
                if draw { (s as NSString).draw(with: CGRect(x: M, y: y, width: W - 2 * M, height: h), options: [.usesLineFragmentOrigin, .usesFontLeading], attributes: a, context: nil) }
                y += h + 2
            case .row(let left, let right, let size, let bold):
                let ra = attrs(size, bold, end, rtl)
                let rw = ceil((right as NSString).size(withAttributes: ra).width)
                let la = attrs(size, bold, start, rtl)
                let lw = max(40, W - 2 * M - rw - 14)
                let lh = textHeight(left, la, lw)
                let rh = textHeight(right, ra, rw + 2)
                if draw {
                    let lx = rtl ? W - M - lw : M
                    let rx = rtl ? M : W - M - rw - 2
                    (left as NSString).draw(with: CGRect(x: lx, y: y, width: lw, height: lh), options: [.usesLineFragmentOrigin, .usesFontLeading], attributes: la, context: nil)
                    (right as NSString).draw(with: CGRect(x: rx, y: y, width: rw + 2, height: rh), options: [.usesLineFragmentOrigin, .usesFontLeading], attributes: ra, context: nil)
                }
                y += max(lh, rh) + 2
            case .image(let img, let w):
                guard img.size.width > 0 else { continue }
                let iw = min(W - 2 * M, w), ih = round(img.size.height * iw / img.size.width)
                let r = CGRect(x: round((W - iw) / 2), y: y, width: iw, height: ih)
                if draw { img.draw(in: r); images.append(r) }
                y += ih + 8
            case .qr(let text, let size):
                guard let qr = qrImage(text) else { continue }
                let n = CGFloat(qr.width)
                let cell = max(2, floor(size / n)), qs = cell * n
                let r = CGRect(x: round((W - qs) / 2), y: y, width: qs, height: qs)
                if draw, let ctx = UIGraphicsGetCurrentContext() {
                    ctx.interpolationQuality = .none
                    UIImage(cgImage: qr).draw(in: r)
                }
                y += qs + 10
            }
        }
        return (y + 8, images)
    }

    private static func qrImage(_ text: String) -> CGImage? {
        let f = CIFilter.qrCodeGenerator()
        f.message = Data(text.utf8)
        f.correctionLevel = "M"
        guard let out = f.outputImage else { return nil }
        return CIContext().createCGImage(out, from: out.extent)
    }
}

// MARK: - Cat Printer protocol (same command sequence as the Android app)
// packet = 51 78 CMD 00 LEN 00 DATA... CRC8(DATA) FF

enum CatProtocol {
    private static let crcTable: [UInt8] = (0..<256).map { i -> UInt8 in
        var c = UInt8(i)
        for _ in 0..<8 { c = (c & 0x80) != 0 ? (c << 1) ^ 0x07 : c << 1 }
        return c
    }

    private static func crc8(_ d: [UInt8]) -> UInt8 {
        var crc: UInt8 = 0
        for b in d { crc = crcTable[Int(crc ^ b)] }
        return crc
    }

    private static func packet(_ out: inout [UInt8], _ cmd: UInt8, _ payload: [UInt8]) {
        out += [0x51, 0x78, cmd, 0x00, UInt8(payload.count & 0xFF), UInt8((payload.count >> 8) & 0xFF)]
        out += payload
        out += [crc8(payload), 0xFF]
    }

    private static let latticeStart: [UInt8] = [0xAA, 0x55, 0x17, 0x38, 0x44, 0x5F, 0x5F, 0x5F, 0x44, 0x38, 0x2C]
    private static let latticeEnd: [UInt8] = [0xAA, 0x55, 0x17, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x17]
    private static let depthEnergy: [Int] = [0, 0x2000, 0x4000, 0x6000, 0x8000, 0xA000, 0xD000, 0xFFFF]

    static func job(_ image: CGImage, pictures: [CGRect], depth: Int) -> Data? {
        let w = image.width, h = image.height
        guard w == Int(Receipt.width), h > 0,
              let ctx = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w,
                                  space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue),
              let raw = ctx.data else { return nil }
        ctx.draw(image, in: CGRect(x: 0, y: 0, width: w, height: h))
        let px = raw.bindMemory(to: UInt8.self, capacity: w * h)   // row 0 = top

        // Floyd–Steinberg dithering for pictures
        for r in pictures {
            let x0 = max(0, Int(r.minX)), y0 = max(0, Int(r.minY))
            let rw = min(w - x0, Int(ceil(r.width))), rh = min(h - y0, Int(ceil(r.height)))
            guard rw > 0, rh > 0 else { continue }
            var g = [Float](repeating: 0, count: rw * rh)
            for yy in 0..<rh { for xx in 0..<rw { g[yy * rw + xx] = Float(px[(y0 + yy) * w + x0 + xx]) } }
            for yy in 0..<rh {
                for xx in 0..<rw {
                    let k = yy * rw + xx
                    let old = g[k], nv: Float = old < 128 ? 0 : 255, err = old - nv
                    if xx + 1 < rw { g[k + 1] += err * 7 / 16 }
                    if yy + 1 < rh {
                        if xx > 0 { g[k + rw - 1] += err * 3 / 16 }
                        g[k + rw] += err * 5 / 16
                        if xx + 1 < rw { g[k + rw + 1] += err / 16 }
                    }
                    px[(y0 + yy) * w + x0 + xx] = nv < 128 ? 0 : 255
                }
            }
        }

        let energy = depthEnergy[max(1, min(7, depth))]
        var out: [UInt8] = []
        out.reserveCapacity(h * 56 + 200)
        packet(&out, 0xA3, [0x00])                                            // state
        packet(&out, 0xA4, [0x32])                                            // quality 200 dpi
        packet(&out, 0xAF, [UInt8((energy >> 8) & 0xFF), UInt8(energy & 0xFF)]) // energy
        packet(&out, 0xBE, [0x01])                                            // apply energy
        packet(&out, 0xA6, latticeStart)
        let bytesPerLine = w / 8
        for y in 0..<h {
            var line = [UInt8](repeating: 0, count: bytesPerLine)
            for b in 0..<bytesPerLine {
                var v: UInt8 = 0
                for bit in 0..<8 where px[y * w + b * 8 + bit] < 128 { v |= UInt8(1 << bit) }   // black = 1, LSB = left
                line[b] = v
            }
            packet(&out, 0xA2, line)
        }
        packet(&out, 0xBD, [25])                                              // feed
        for _ in 0..<3 { packet(&out, 0xA1, [0x30, 0x00]) }
        packet(&out, 0xA6, latticeEnd)
        packet(&out, 0xA3, [0x00])
        return Data(out)
    }
}
