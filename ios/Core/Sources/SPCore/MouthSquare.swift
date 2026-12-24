import Foundation

/// The part of the frame worth uploading: a square around the mouth. Everything else is sent flat black, which makes the
/// upload about 5x smaller without changing the pixels the model reads. Port of mouthSquare in web/uplink.js.
enum MouthSquare {
    static let reach = 1.3  // half-side of the square, in face units

    /// `pts` = [right eye, left eye, nose, mouth] in frame pixels (top-left origin); the result is clipped to the frame.
    static func rect(_ pts: [[Double]], width w: Double, height h: Double) -> (x: Double, y: Double, w: Double, h: Double) {
        func dist(_ a: [Double], _ b: [Double]) -> Double { hypot(a[0] - b[0], a[1] - b[1]) }
        let re = pts[0], le = pts[1], m = pts[3]
        // Eye distance shrinks when the head turns and eye-mouth distance when it tilts: use the larger one.
        let unit = max(dist(re, le), dist([(re[0] + le[0]) / 2, (re[1] + le[1]) / 2], m))
        let r = reach * unit
        let x = max(0, (m[0] - r).rounded(.down)), y = max(0, (m[1] - r).rounded(.down))
        return (x, y, max(1, min(w, (m[0] + r).rounded(.up)) - x), max(1, min(h, (m[1] + r).rounded(.up)) - y))
    }
}
