import Vision
import ImageIO
import CoreML
import UIKit
import UniformTypeIdentifiers

/// One analysed frame: the JPEG the server wants (320 px wide) and the four anchor points its alignment uses
/// (subject's right eye, left eye, nose tip, mouth centre, in the sent frame's pixels), plus the lip opening ratio.
struct AnalysedFrame {
    let jpeg: String
    let points: [[Double]]
    let lipOpen: Double
    var luma = 0.5   // mean brightness of the mouth area, 0...1, as the camera saw it (before any lift)
}

/// Apple Vision face landmarks standing in for the MediaPipe points the web page sends. The anchors are chosen to
/// match MediaPipe's: eye = midpoint of the eye corners, nose = lowest point of the nose crest, mouth = centre of the lips.
final class FaceTracker {
    static let sendWidth: CGFloat = 320
    var quality = 0.7            // lowered by the session when the upload backs up
    var lift = false             // set by the session in low light: brighten the mouth crop (see LowLight.gamma)
    private var luma = 0.5
    private var cpuOnly = false  // iOS can refuse GPU work while another app is in front
    private let space = CGColorSpace(name: CGColorSpace.sRGB)!

    private var smoothed: [[Double]]?

    /// Vision's points jitter more than MediaPipe's. Unsmoothed, that makes the aligned mouth crop shake, which the
    /// server reads as constant motion (its end-of-speech detector never fires) and which hurts the reading itself.
    func analyse(_ px: CVPixelBuffer) -> AnalysedFrame? {
        guard let f = detect(px) else { smoothed = nil; return nil }
        var pts = f.points
        if let old = smoothed, old.count == pts.count {
            pts = zip(pts, old).map { n, o in [0.5 * n[0] + 0.5 * o[0], 0.5 * n[1] + 0.5 * o[1]] }
        }
        smoothed = pts
        guard let jpeg = encode(px, pts) else { return nil }
        return AnalysedFrame(jpeg: jpeg, points: pts, lipOpen: f.lipOpen, luma: luma)
    }

    /// Scaled JPEG with only the mouth area drawn. CoreGraphics and ImageIO run on the CPU, so this also works behind
    /// another app, where a Core Image (GPU) render may be refused.
    private func encode(_ px: CVPixelBuffer, _ pts: [[Double]]) -> String? {
        CVPixelBufferLockBaseAddress(px, .readOnly)
        defer { CVPixelBufferUnlockBaseAddress(px, .readOnly) }
        let w = CVPixelBufferGetWidth(px), h = CVPixelBufferGetHeight(px)
        let info = CGImageAlphaInfo.noneSkipFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue
        let outW = Int(Self.sendWidth), outH = Int((Self.sendWidth * CGFloat(h) / CGFloat(w)).rounded())
        guard let src = CGContext(data: CVPixelBufferGetBaseAddress(px), width: w, height: h, bitsPerComponent: 8,
                                  bytesPerRow: CVPixelBufferGetBytesPerRow(px), space: space, bitmapInfo: info)?.makeImage(),
              let dst = CGContext(data: nil, width: outW, height: outH, bitsPerComponent: 8, bytesPerRow: 0, space: space, bitmapInfo: info)
        else { return nil }
        let r = MouthSquare.rect(pts, width: Double(outW), height: Double(outH))
        dst.setFillColor(red: 0, green: 0, blue: 0, alpha: 1)
        dst.fill(CGRect(x: 0, y: 0, width: outW, height: outH))
        dst.clip(to: CGRect(x: r.x, y: Double(outH) - r.y - r.h, width: r.w, height: r.h))  // CoreGraphics' origin is bottom-left
        dst.interpolationQuality = .medium
        dst.draw(src, in: CGRect(x: 0, y: 0, width: outW, height: outH))
        let sc = Double(w) / Double(outW)
        luma = LowLight.meanLuma(bgra: CVPixelBufferGetBaseAddress(px)!, bytesPerRow: CVPixelBufferGetBytesPerRow(px),
                                 x: Int(r.x * sc), y: Int(r.y * sc), w: max(1, Int(r.w * sc) - 1), h: max(1, Int(r.h * sc) - 1))
        if lift { brighten(dst, rect: r, gamma: LowLight.gamma(forLuma: luma)) }
        let data = NSMutableData()
        guard let img = dst.makeImage(),
              let to = CGImageDestinationCreateWithData(data, UTType.jpeg.identifier as CFString, 1, nil) else { return nil }
        CGImageDestinationAddImage(to, img, [kCGImageDestinationLossyCompressionQuality: quality] as CFDictionary)
        return CGImageDestinationFinalize(to) ? (data as Data).base64EncodedString() : nil
    }

    /// One gamma over the mouth square, by lookup table. Only brightens, and mildly: the camera's own boost does the
    /// real work, this just moves what is left towards the brightness the reader was trained on.
    private func brighten(_ ctx: CGContext, rect r: (x: Double, y: Double, w: Double, h: Double), gamma g: Double) {
        guard g < 0.99, let base = ctx.data?.assumingMemoryBound(to: UInt8.self) else { return }
        let lut = (0..<256).map { UInt8(min(255, 255 * pow(Double($0) / 255, g) + 0.5)) }
        let bpr = ctx.bytesPerRow, h = ctx.height
        for row in Int(r.y)..<min(h, Int(r.y + r.h)) {
            for col in Int(r.x)..<min(ctx.width, Int(r.x + r.w)) {
                let o = row * bpr + col * 4  // top-left origin in memory
                base[o + 1] = lut[Int(base[o + 1])]; base[o + 2] = lut[Int(base[o + 2])]; base[o + 3] = lut[Int(base[o + 3])]
            }
        }
    }

    private func landmarks(_ px: CVPixelBuffer) -> [VNFaceObservation]? {
        let req = VNDetectFaceLandmarksRequest()
        if cpuOnly, let stages = try? req.supportedComputeStageDevices {
            for (stage, devices) in stages {
                if let cpu = devices.first(where: { if case .cpu = $0 { return true } else { return false } }) {
                    req.setComputeDevice(cpu, for: stage)
                }
            }
        }
        do {
            try VNImageRequestHandler(cvPixelBuffer: px, orientation: .up, options: [:]).perform([req])
            return req.results ?? []
        } catch {
            if !cpuOnly { Log.add("face tracking moved to the CPU: \(error.localizedDescription)") }
            return nil
        }
    }

    private func detect(_ px: CVPixelBuffer) -> (points: [[Double]], lipOpen: Double)? {
        let w = CGFloat(CVPixelBufferGetWidth(px)), h = CGFloat(CVPixelBufferGetHeight(px))
        var found = landmarks(px)
        if found == nil, !cpuOnly { cpuOnly = true; found = landmarks(px) }
        guard let face = (found ?? []).max(by: { $0.boundingBox.width < $1.boundingBox.width }),
              let lm = face.landmarks,
              let le = lm.leftEye, let re = lm.rightEye, let crest = lm.noseCrest ?? lm.nose,
              let outer = lm.outerLips, let inner = lm.innerLips else { return nil }
        let size = CGSize(width: w, height: h)
        // Vision's origin is bottom-left; the server's is top-left.
        func pts(_ r: VNFaceLandmarkRegion2D) -> [CGPoint] {
            r.pointsInImage(imageSize: size).map { CGPoint(x: $0.x, y: h - $0.y) }
        }
        func corners(_ p: [CGPoint]) -> CGPoint {
            let lo = p.min { $0.x < $1.x }!, hi = p.max { $0.x < $1.x }!
            return CGPoint(x: (lo.x + hi.x) / 2, y: (lo.y + hi.y) / 2)
        }
        func mean(_ p: [CGPoint]) -> CGPoint {
            CGPoint(x: p.map(\.x).reduce(0, +) / CGFloat(p.count), y: p.map(\.y).reduce(0, +) / CGFloat(p.count))
        }
        let eyes = [corners(pts(le)), corners(pts(re))].sorted { $0.x < $1.x }  // image-left first = subject's right eye
        let nose = pts(crest).max { $0.y < $1.y }!
        let mouth = mean(pts(outer))
        let ip = pts(inner)
        let iw = (ip.map(\.x).max()! - ip.map(\.x).min()!)
        let ih = (ip.map(\.y).max()! - ip.map(\.y).min()!)
        let scale = Self.sendWidth / w
        let anchors = [eyes[0], eyes[1], nose, mouth].map { [Double($0.x * scale), Double($0.y * scale)] }
        return (anchors, iw > 0 ? Double(ih / iw) : 0)
    }
}
