import Foundation

public struct Point2D: Equatable, Sendable {
    public let x: Float
    public let y: Float

    public init(x: Float, y: Float) {
        self.x = x
        self.y = y
    }
}

public struct CubicSegment: Equatable, Sendable {
    public let c1x: Float
    public let c1y: Float
    public let c2x: Float
    public let c2y: Float
    public let x1: Float
    public let y1: Float

    public init(c1x: Float, c1y: Float, c2x: Float, c2y: Float, x1: Float, y1: Float) {
        self.c1x = c1x
        self.c1y = c1y
        self.c2x = c2x
        self.c2y = c2y
        self.x1 = x1
        self.y1 = y1
    }
}

/// Smooth curve through chart points that never overshoots them (Fritsch-Carlson monotone cubic interpolation).
/// Exact port of Android `MonotoneCubic.kt` plus chart axis/hit-testing math.
public enum MonotoneCubic {
    /// Sorts points by x and merges any that share an x position within `minGap` (averaging their y).
    public static func prepare(_ points: [Point2D], minGap: Float = 1e-3) -> [Point2D] {
        let sorted = points.filter { $0.x.isFinite && $0.y.isFinite }.sorted { $0.x < $1.x }
        var out: [Point2D] = []
        var i = 0
        while i < sorted.count {
            var j = i
            var sum: Float = 0
            while j < sorted.count && abs(sorted[j].x - sorted[i].x) < minGap {
                sum += sorted[j].y
                j += 1
            }
            out.append(Point2D(x: sorted[i].x, y: sum / Float(j - i)))
            i = j
        }
        return out
    }

    /// Bezier segments between consecutive prepared points (strictly increasing x).
    public static func segments(_ points: [Point2D]) -> [CubicSegment] {
        let n = points.count
        guard n >= 2 else { return [] }
        var dx = Array(repeating: Float(0), count: n - 1)
        var m = Array(repeating: Float(0), count: n - 1)
        for i in 0..<(n - 1) {
            dx[i] = points[i + 1].x - points[i].x
            m[i] = (points[i + 1].y - points[i].y) / dx[i]
        }

        var t = Array(repeating: Float(0), count: n)
        t[0] = m[0]
        t[n - 1] = m[n - 2]
        if n > 2 {
            for i in 1..<(n - 1) {
                t[i] = (m[i - 1] * m[i] <= 0) ? 0 : (m[i - 1] + m[i]) / 2
            }
        }

        for i in 0..<(n - 1) {
            if m[i] == 0 {
                t[i] = 0
                t[i + 1] = 0
                continue
            }
            let a = t[i] / m[i]
            let b = t[i + 1] / m[i]
            let s = a * a + b * b
            if s > 9 {
                let k = 3 / sqrt(s)
                t[i] = k * a * m[i]
                t[i + 1] = k * b * m[i]
            }
        }

        return (0..<(n - 1)).map { i in
            let h = dx[i] / 3
            return CubicSegment(
                c1x: points[i].x + h,
                c1y: points[i].y + t[i] * h,
                c2x: points[i + 1].x - h,
                c2y: points[i + 1].y - t[i + 1] * h,
                x1: points[i + 1].x,
                y1: points[i + 1].y
            )
        }
    }

    /// Evaluates a cubic bezier curve segment starting at `(x0, y0)` at parameter `u` in `0...1`.
    public static func evaluate(start: Point2D, segment: CubicSegment, u: Float) -> Point2D {
        let inv = 1 - u
        let inv2 = inv * inv
        let inv3 = inv2 * inv
        let u2 = u * u
        let u3 = u2 * u
        let x = inv3 * start.x + 3 * inv2 * u * segment.c1x + 3 * inv * u2 * segment.c2x + u3 * segment.x1
        let y = inv3 * start.y + 3 * inv2 * u * segment.c1y + 3 * inv * u2 * segment.c2y + u3 * segment.y1
        return Point2D(x: x, y: y)
    }

    /// A round step (1, 2, 2.5, 5 or 10 times a power of ten) at or above `raw`.
    public static func niceStep(_ raw: Double) -> Double {
        guard raw > 0, raw.isFinite else { return 1.0 }
        let p = pow(10.0, floor(log10(raw)))
        let frac = raw / p
        let mult: Double
        if frac <= 1 { mult = 1.0 }
        else if frac <= 2 { mult = 2.0 }
        else if frac <= 2.5 { mult = 2.5 }
        else if frac <= 5 { mult = 5.0 }
        else { mult = 10.0 }
        return p * mult
    }

    /// Multiples of `step` that fall inside `lo...hi` (at most 6 lines).
    public static func gridValues(lo: Double, hi: Double, step: Double) -> [Double] {
        guard step > 0, lo.isFinite, hi.isFinite, hi >= lo else { return [] }
        var out: [Double] = []
        var current = ceil(lo / step - 1e-9) * step
        while current <= hi + 1e-9 && out.count < 6 {
            out.append(current)
            current += step
        }
        return out
    }

    /// Index of the point with a tip closest horizontally to `touchX`.
    public static func nearestTipIndex(xs: [Float], hasTip: [Bool], touchX: Float) -> Int? {
        var best: (idx: Int, dist: Float)? = nil
        for i in xs.indices {
            guard i < hasTip.count && hasTip[i] else { continue }
            let d = abs(xs[i] - touchX)
            if best == nil || d < best!.dist {
                best = (i, d)
            }
        }
        return best?.idx
    }

    /// Column index for a touch at `touchX` across `count` columns of width `slot` starting at `left`.
    public static func columnAt(touchX: Float, left: Float, slot: Float, count: Int) -> Int {
        guard count > 0, slot > 0, touchX.isFinite else { return 0 }
        let idx = Int(floor((touchX - left) / slot))
        return max(0, min(count - 1, idx))
    }
}
