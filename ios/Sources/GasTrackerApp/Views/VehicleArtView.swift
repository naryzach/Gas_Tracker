import SwiftUI
#if canImport(GasTrackerKit)
import GasTrackerKit
#endif

/// Vector cartoon vehicle silhouettes drawn on a 240 x 130 grid (exact port of Android `VehicleArt.kt`).
public struct VehicleArtView: View {
    public let type: VehicleType
    public let color: Color
    public let electric: Bool

    public init(type: VehicleType, color: Color, electric: Bool = false) {
        self.type = type
        self.color = color
        self.electric = electric
    }

    public var body: some View {
        Canvas { context, size in
            let scale = size.width / 240.0
            context.scaleBy(x: scale, y: scale)
            let dark = color.darkened(keep: 0.68)
            for shape in VehicleArtData.shapes(for: type) {
                draw(shape: shape, in: &context, body: color, dark: dark)
            }
            if electric {
                drawElectricBadge(in: &context)
            }
        }
        .aspectRatio(240.0 / 130.0, contentMode: .fit)
        // The name or the type is always written beside it.
        .accessibilityHidden(true)
    }

    private func resolve(_ tone: ArtTone, body: Color, dark: Color) -> Color {
        switch tone {
        case .body: return body
        case .dark: return dark
        case .fixed(let c): return c
        }
    }

    private func draw(shape: ArtShape, in context: inout GraphicsContext, body: Color, dark: Color) {
        switch shape {
        case .fillPath(let path, let tone, let alpha):
            let c = resolve(tone, body: body, dark: dark).opacity(alpha)
            context.fill(path, with: .color(c))
        case .strokePath(let path, let tone, let width, let round, let alpha):
            let c = resolve(tone, body: body, dark: dark).opacity(alpha)
            let style = StrokeStyle(
                lineWidth: width,
                lineCap: round ? .round : .butt,
                lineJoin: .round
            )
            context.stroke(path, with: .color(c), style: style)
        case .dot(let cx, let cy, let r, let tone):
            let rect = CGRect(x: cx - r, y: cy - r, width: r * 2, height: r * 2)
            context.fill(Path(ellipseIn: rect), with: .color(resolve(tone, body: body, dark: dark)))
        case .oval(let cx, let cy, let rx, let ry, let tone, let alpha):
            let rect = CGRect(x: cx - rx, y: cy - ry, width: rx * 2, height: ry * 2)
            context.fill(Path(ellipseIn: rect), with: .color(resolve(tone, body: body, dark: dark).opacity(alpha)))
        case .box(let x, let y, let w, let h, let rx, let tone, let alpha):
            let rect = CGRect(x: x, y: y, width: w, height: h)
            let p = Path(roundedRect: rect, cornerRadius: rx)
            context.fill(p, with: .color(resolve(tone, body: body, dark: dark).opacity(alpha)))
        case .seg(let x1, let y1, let x2, let y2, let tone, let width):
            var p = Path()
            p.move(to: CGPoint(x: x1, y: y1))
            p.addLine(to: CGPoint(x: x2, y: y2))
            context.stroke(p, with: .color(resolve(tone, body: body, dark: dark)), style: StrokeStyle(lineWidth: width, lineCap: .round))
        }
    }

    private func drawElectricBadge(in context: inout GraphicsContext) {
        let cx: CGFloat = 213, cy: CGFloat = 27
        context.fill(Path(ellipseIn: CGRect(x: cx - 21, y: cy - 21, width: 42, height: 42)), with: .color(.white))
        context.fill(Path(ellipseIn: CGRect(x: cx - 18.5, y: cy - 18.5, width: 37, height: 37)), with: .color(Color(hex: 0x12B886)))
        let bolt: [(CGFloat, CGFloat)] = [(13, 2), (4, 14), (11, 14), (10, 22), (19, 10), (12, 10)]
        var p = Path()
        for (i, pt) in bolt.enumerated() {
            let px = cx + (pt.0 - 11.5) * 0.82
            let py = cy + (pt.1 - 12.0) * 0.82
            if i == 0 { p.move(to: CGPoint(x: px, y: py)) }
            else { p.addLine(to: CGPoint(x: px, y: py)) }
        }
        p.closeSubpath()
        context.fill(p, with: .color(.white))
    }
}

private enum ArtTone {
    case body
    case dark
    case fixed(Color)
}

private enum ArtShape {
    case fillPath(Path, ArtTone, Double)
    case strokePath(Path, ArtTone, CGFloat, Bool, Double)
    case dot(CGFloat, CGFloat, CGFloat, ArtTone)
    case oval(CGFloat, CGFloat, CGFloat, CGFloat, ArtTone, Double)
    case box(CGFloat, CGFloat, CGFloat, CGFloat, CGFloat, ArtTone, Double)
    case seg(CGFloat, CGFloat, CGFloat, CGFloat, ArtTone, CGFloat)
}

private enum VehicleArtData {
    static let glass = ArtTone.fixed(Color(hex: 0xCDE9F2))
    static let tire = ArtTone.fixed(Color(hex: 0x1D2127))
    static let arch = ArtTone.fixed(Color(hex: 0x14181D))
    static let rim = ArtTone.fixed(Color(hex: 0xC9D1D9))
    static let rimLight = ArtTone.fixed(Color(hex: 0xE7ECF0))
    static let hub = ArtTone.fixed(Color(hex: 0x6B7480))
    static let headlight = ArtTone.fixed(Color(hex: 0xFFE9A8))
    static let taillight = ArtTone.fixed(Color(hex: 0xFF6B5E))
    static let seat = ArtTone.fixed(Color(hex: 0x2A2F36))
    static let engine = ArtTone.fixed(Color(hex: 0x3A4048))
    static let engineLight = ArtTone.fixed(Color(hex: 0x58606A))
    static let chrome = ArtTone.fixed(Color(hex: 0xB8C0C9))
    static let chromeFork = ArtTone.fixed(Color(hex: 0xAEB6BF))
    static let forkShade = ArtTone.fixed(Color(hex: 0x8D97A3))
    static let spoke = ArtTone.fixed(Color(hex: 0xB9C1CA))
    static let lens = ArtTone.fixed(Color(hex: 0xD9DEE3))
    static let white = ArtTone.fixed(.white)
    static let black = ArtTone.fixed(.black)

    static func shapes(for type: VehicleType) -> [ArtShape] {
        switch type {
        case .car: return sedan
        case .suv: return suv
        case .truck: return truck
        case .van: return van
        case .motorcycle: return motorcycle
        case .scooter: return scooter
        }
    }

    private final class SceneBuilder {
        var shapes: [ArtShape] = []
        func shadow(_ rx: CGFloat) { shapes.append(.oval(120, 114, rx, 5, black, 0.12)) }
        func path(_ d: String, _ tone: ArtTone, alpha: Double = 1.0) { shapes.append(.fillPath(SVGPathParser.parse(d), tone, alpha)) }
        func stroke(_ d: String, _ tone: ArtTone, width: CGFloat, round: Bool = true, alpha: Double = 1.0) { shapes.append(.strokePath(SVGPathParser.parse(d), tone, width, round, alpha)) }
        func dot(_ cx: CGFloat, _ cy: CGFloat, _ r: CGFloat, _ tone: ArtTone) { shapes.append(.dot(cx, cy, r, tone)) }
        func box(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, _ rx: CGFloat, _ tone: ArtTone, alpha: Double = 1.0) { shapes.append(.box(x, y, w, h, rx, tone, alpha)) }
        func line(_ x1: CGFloat, _ y1: CGFloat, _ x2: CGFloat, _ y2: CGFloat, _ tone: ArtTone, _ width: CGFloat) { shapes.append(.seg(x1, y1, x2, y2, tone, width)) }

        func carWheel(cx: CGFloat, archR: CGFloat, tireR: CGFloat, rimR: CGFloat, hubR: CGFloat, cy: CGFloat = 96) {
            var archPath = Path()
            archPath.move(to: CGPoint(x: cx - archR, y: cy))
            archPath.addArc(center: CGPoint(x: cx, y: cy), radius: archR, startAngle: .degrees(180), endAngle: .degrees(0), clockwise: false)
            archPath.closeSubpath()
            shapes.append(.fillPath(archPath, arch, 1.0))
            dot(cx, cy, tireR, tire)
            dot(cx, cy, rimR, rim)
            dot(cx, cy, hubR, hub)
        }

        func spokeWheel(cx: CGFloat, cy: CGFloat) {
            dot(cx, cy, 21, tire)
            dot(cx, cy, 14, rimLight)
            line(cx, cy - 12, cx, cy + 12, spoke, 2)
            line(cx - 12, cy, cx + 12, cy, spoke, 2)
            line(cx - 8.5, cy - 8.5, cx + 8.5, cy + 8.5, spoke, 2)
            line(cx + 8.5, cy - 8.5, cx - 8.5, cy + 8.5, spoke, 2)
            dot(cx, cy, 4.5, hub)
        }

        func plainWheel(cx: CGFloat, cy: CGFloat) {
            dot(cx, cy, 16, tire)
            dot(cx, cy, 9, rimLight)
            dot(cx, cy, 3, hub)
        }
    }

    private static func build(_ block: (SceneBuilder) -> Void) -> [ArtShape] {
        let s = SceneBuilder()
        block(s)
        return s.shapes
    }

    static let sedan: [ArtShape] = build { s in
        s.shadow(104)
        s.path("M12 94 C10 82 14 77 26 75 L56 71 C62 70 66 66 72 59 L84 45 C88 41 92 40 98 40 L146 40 C152 40 157 42 161 47 L176 66 C178 69 181 70 185 71 L210 76 C222 78 228 84 228 94 L228 98 C228 100 226 101 224 101 L16 101 C13 101 12 99 12 96 Z", .body)
        s.path("M13 92 H227 V98 C227 100 225 101 223 101 H17 C14 101 13 99 13 97 Z", .dark, alpha: 0.6)
        s.path("M91 49 Q93 45 99 45 L118 45 L118 66 L74 66 Z", glass)
        s.path("M124 45 L145 45 Q150 45 153 49 L167 66 L124 66 Z", glass)
        s.path("M96 47 L118 47 L118 52 L90 52 Z", white, alpha: 0.35)
        s.box(104, 73, 11, 2.6, 1.3, .dark)
        s.box(135, 73, 11, 2.6, 1.3, .dark)
        s.path("M219 78 L227 80 L227 86 L218 85 Z", headlight)
        s.path("M13 79 L20 78 L20 85 L13 86 Z", taillight)
        s.carWheel(cx: 60, archR: 22, tireR: 16, rimR: 8.5, hubR: 3)
        s.carWheel(cx: 182, archR: 22, tireR: 16, rimR: 8.5, hubR: 3)
    }

    static let suv: [ArtShape] = build { s in
        s.shadow(104)
        s.box(84, 34, 84, 3.4, 1.7, .dark)
        s.box(92, 36, 3, 5, 0, .dark)
        s.box(156, 36, 3, 5, 0, .dark)
        s.path("M12 94 C10 80 14 74 26 72 L50 70 L66 48 C69 43 73 41 78 41 L168 41 C174 41 178 43 181 47 L194 68 L212 72 C223 74 228 82 228 94 L228 98 C228 100 226 101 224 101 L16 101 C13 101 12 99 12 96 Z", .body)
        s.path("M13 92 H227 V98 C227 100 225 101 223 101 H17 C14 101 13 99 13 97 Z", .dark, alpha: 0.6)
        s.path("M72 66 L83 50 Q85 46 90 46 L163 46 Q167 46 169 50 L183 66 Z", glass)
        s.box(109, 46, 6, 20, 0, .body)
        s.box(139, 46, 6, 20, 0, .body)
        s.box(94, 74, 11, 2.6, 1.3, .dark)
        s.box(152, 74, 11, 2.6, 1.3, .dark)
        s.path("M219 76 L227 78 L227 85 L218 84 Z", headlight)
        s.path("M13 77 L20 76 L20 84 L13 85 Z", taillight)
        s.carWheel(cx: 58, archR: 24, tireR: 18, rimR: 9.5, hubR: 3.4)
        s.carWheel(cx: 184, archR: 24, tireR: 18, rimR: 9.5, hubR: 3.4)
    }

    static let truck: [ArtShape] = build { s in
        s.shadow(106)
        s.path("M8 100 L8 66 L104 66 L104 48 C104 43 108 40 113 40 L156 40 C161 40 165 42 168 46 L186 64 L214 68 C224 70 230 78 230 90 L230 98 C230 100 228 101 226 101 L12 101 C10 101 8 100 8 98 Z", .body)
        s.path("M14 69 L100 69 L100 77 L14 77 Z", .dark)
        s.path("M9 92 H229 V98 C229 100 227 101 225 101 H13 C10 101 9 99 9 98 Z", .dark, alpha: 0.6)
        s.path("M112 47 L155 47 Q159 47 161 50 L174 63 L112 63 Z", glass)
        s.box(131, 47, 6, 16, 0, .body)
        s.box(118, 73, 11, 2.6, 1.3, .dark)
        s.path("M221 74 L229 76 L229 83 L220 82 Z", headlight)
        s.box(8, 72, 5, 8, 1.5, taillight)
        s.carWheel(cx: 50, archR: 24, tireR: 18, rimR: 9.5, hubR: 3.4)
        s.carWheel(cx: 188, archR: 24, tireR: 18, rimR: 9.5, hubR: 3.4)
    }

    static let van: [ArtShape] = build { s in
        s.shadow(104)
        s.path("M14 100 L14 56 C14 46 20 40 30 40 L150 40 C158 40 164 43 168 48 L188 70 L214 76 C224 78 228 84 228 92 L228 98 C228 100 226 101 224 101 L18 101 C16 101 14 100 14 98 Z", .body)
        s.box(15, 80, 212, 5, 0, white, alpha: 0.28)
        s.path("M15 92 H227 V98 C227 100 225 101 223 101 H19 C16 101 15 99 15 98 Z", .dark, alpha: 0.6)
        s.box(26, 48, 38, 24, 5, glass)
        s.box(70, 48, 38, 24, 5, glass)
        s.path("M120 48 L150 48 Q156 48 159 52 L174 70 L120 70 Z", glass)
        s.box(114, 46, 2.4, 48, 0, .dark, alpha: 0.6)
        s.box(122, 76, 12, 2.8, 1.4, .dark)
        s.path("M219 80 L227 82 L227 88 L218 87 Z", headlight)
        s.box(14, 70, 4, 10, 1.5, taillight)
        s.carWheel(cx: 58, archR: 24, tireR: 18, rimR: 9.5, hubR: 3.4)
        s.carWheel(cx: 186, archR: 24, tireR: 18, rimR: 9.5, hubR: 3.4)
    }

    static let motorcycle: [ArtShape] = build { s in
        s.shadow(104)
        s.stroke("M108 96 C88 101 62 99 34 89", chrome, width: 6.5)
        s.stroke("M34 89 L28 87", hub, width: 7)
        s.line(56, 92, 106, 85, engine, 6)
        s.spokeWheel(cx: 56, cy: 92)
        s.spokeWheel(cx: 188, cy: 92)
        s.line(150, 60, 112, 86, engine, 4.5)
        s.path("M100 74 L134 74 C140 74 143 80 141 86 L137 96 L103 96 C98 96 96 92 98 86 Z", engine)
        s.stroke("M104 78 H132 M103 83 H133 M102 88 H134", engineLight, width: 2, round: false)
        s.dot(121, 90, 7.5, engineLight)
        s.dot(121, 90, 3, engine)
        s.path("M104 62 C108 50 124 47 138 50 L154 58 C158 60 156 68 150 70 L108 72 Z", .body)
        s.stroke("M110 55 C118 51 130 51 142 55", white, width: 2.6, alpha: 0.4)
        s.path("M62 64 C72 58 96 58 106 64 L106 72 L60 72 Z", seat)
        s.path("M34 62 C40 53 54 54 64 58 L62 70 L32 71 Z", .body)
        s.path("M34 62 L28 62 L28 69 L33 69 Z", taillight)
        s.line(160, 62, 188, 92, chromeFork, 6)
        s.line(163, 62, 191, 92, forkShade, 2)
        s.stroke("M172 76 C182 69 199 71 207 82", .body, width: 6)
        s.dot(176, 63, 9, lens)
        s.dot(176, 63, 6, headlight)
        s.stroke("M148 53 L159 46 L170 48", seat, width: 5)
        s.dot(158, 53, 5, seat)
    }

    static let scooter: [ArtShape] = build { s in
        s.shadow(100)
        s.plainWheel(cx: 62, cy: 99)
        s.plainWheel(cx: 184, cy: 99)
        s.line(182, 54, 185, 99, chromeFork, 6)
        s.path("M26 82 C26 66 40 60 60 60 L104 60 C112 60 116 65 116 71 L116 84 L100 86 L100 94 L42 94 C32 94 26 90 26 82 Z", .body)
        s.stroke("M30 76 C34 66 44 62 58 62", white, width: 2.6, alpha: 0.35)
        s.path("M40 58 C50 50 96 50 112 56 L112 63 L40 63 Z", seat)
        s.path("M26 78 L19 78 L19 86 L27 86 Z", taillight)
        s.box(104, 88, 64, 8, 4, .dark)
        s.path("M162 94 C153 80 150 64 152 52 C153 46 158 43 164 43 L172 43 C177 43 180 46 181 50 L192 94 Z", .body)
        s.stroke("M158 80 C156 70 156 60 158 52", white, width: 2.6, alpha: 0.35)
        s.path("M150 42 C152 33 168 31 182 37 L182 46 L152 48 Z", seat)
        s.line(156, 38, 150, 30, seat, 5)
        s.dot(186, 53, 7, lens)
        s.dot(186, 53, 4.8, headlight)
        s.path("M172 90 C178 80 202 80 210 91 L210 95 L172 95 Z", .body)
    }
}

/// Minimal SVG path parser supporting absolute M, L, H, V, C, Q, Z commands used by VehicleArt.
private enum SVGPathParser {
    static func parse(_ d: String) -> Path {
        var path = Path()
        let tokens = tokenize(d)
        var i = 0
        var cmd: Character = " "
        var cur = CGPoint.zero

        func nextNum() -> CGFloat {
            guard i < tokens.count, let v = Double(tokens[i]) else { return 0 }
            i += 1
            return CGFloat(v)
        }

        while i < tokens.count {
            let tok = tokens[i]
            if tok.count == 1, let ch = tok.first, ch.isLetter {
                cmd = ch
                i += 1
                if cmd == "Z" || cmd == "z" {
                    path.closeSubpath()
                }
                continue
            }
            switch cmd {
            case "M":
                let x = nextNum(), y = nextNum()
                cur = CGPoint(x: x, y: y)
                path.move(to: cur)
                cmd = "L"
            case "L":
                let x = nextNum(), y = nextNum()
                cur = CGPoint(x: x, y: y)
                path.addLine(to: cur)
            case "H":
                let x = nextNum()
                cur = CGPoint(x: x, y: cur.y)
                path.addLine(to: cur)
            case "V":
                let y = nextNum()
                cur = CGPoint(x: cur.x, y: y)
                path.addLine(to: cur)
            case "C":
                let x1 = nextNum(), y1 = nextNum()
                let x2 = nextNum(), y2 = nextNum()
                let x = nextNum(), y = nextNum()
                cur = CGPoint(x: x, y: y)
                path.addCurve(to: cur, control1: CGPoint(x: x1, y: y1), control2: CGPoint(x: x2, y: y2))
            case "Q":
                let x1 = nextNum(), y1 = nextNum()
                let x = nextNum(), y = nextNum()
                cur = CGPoint(x: x, y: y)
                path.addQuadCurve(to: cur, control: CGPoint(x: x1, y: y1))
            default:
                i += 1
            }
        }
        return path
    }

    private static func tokenize(_ d: String) -> [String] {
        var tokens: [String] = []
        var buf = ""
        for ch in d {
            if ch.isLetter {
                if !buf.isEmpty { tokens.append(buf); buf = "" }
                tokens.append(String(ch))
            } else if ch == " " || ch == "," || ch == "\n" || ch == "\t" {
                if !buf.isEmpty { tokens.append(buf); buf = "" }
            } else if ch == "-" && !buf.isEmpty {
                tokens.append(buf)
                buf = "-"
            } else {
                buf.append(ch)
            }
        }
        if !buf.isEmpty { tokens.append(buf) }
        return tokens
    }
}
