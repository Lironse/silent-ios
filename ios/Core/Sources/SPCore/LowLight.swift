import Foundation

/// Decides when the room is too dark to read lips and when it is bright enough again. The input is the mean brightness
/// (0...1) of the mouth area of each camera frame. A hysteresis band and a frame count keep a passing shadow, or the
/// camera's own exposure settling, from flipping the boost on and off.
struct LowLight {
    static let darkBelow = 0.20     // the mouth area averages darker than this: dark
    static let brightAbove = 0.30   // ...brighter than this: fine again (the camera's own boost raises it, so leave a gap)
    static let framesToSwitch = 12  // about half a second at 25 fps

    private(set) var dark = false
    private var run = 0

    /// Feed one frame. Returns true when the state just changed.
    @discardableResult
    mutating func feed(_ luma: Double) -> Bool {
        let against = dark ? luma > Self.brightAbove : luma < Self.darkBelow
        run = against ? run + 1 : 0
        guard run >= Self.framesToSwitch else { return false }
        dark.toggle()
        run = 0
        return true
    }

    mutating func reset() { dark = false; run = 0 }

    /// Gamma for the software lift on the mouth crop: 1 = leave it alone. Aims at the brightness the reader was
    /// trained on (about 0.42) but never goes below 0.6, because stronger lifts amplify sensor noise (docs/quality_experiments.md).
    static func gamma(forLuma luma: Double) -> Double {
        let m = max(luma, 0.01)
        return min(1, max(0.6, log(0.42) / log(m)))
    }

    /// Mean brightness (0...1) of a BGRA pixel buffer region, sampled every `step` pixels. Rec. 601 weights.
    static func meanLuma(bgra base: UnsafeRawPointer, bytesPerRow: Int, x: Int, y: Int, w: Int, h: Int, step: Int = 4) -> Double {
        var sum = 0.0, n = 0.0
        var row = y
        while row < y + h {
            let p = base.advanced(by: row * bytesPerRow).assumingMemoryBound(to: UInt8.self)
            var col = x
            while col < x + w {
                let o = col * 4
                sum += 0.114 * Double(p[o]) + 0.587 * Double(p[o + 1]) + 0.299 * Double(p[o + 2])
                n += 1
                col += step
            }
            row += step
        }
        return n > 0 ? sum / n / 255 : 0.5
    }
}
