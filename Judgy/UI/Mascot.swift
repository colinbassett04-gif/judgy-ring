import SwiftUI

/// Judgy: a squishy bubblegum blob with a curly goo tuft.
/// Expression follows the mood of the data. It wobbles, breathes and blinks.
struct Mascot: View {
    var mood: Mood
    var size: CGFloat = 140
    @State private var seed = Double.random(in: 0..<4)
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30.0, paused: reduceMotion)) { timeline in
            let t = reduceMotion ? 0.8 : timeline.date.timeIntervalSinceReferenceDate
            let blink = (t + seed).truncatingRemainder(dividingBy: 4.3) < 0.14
            Canvas { ctx, sz in
                BlobPainter(ctx: ctx, w: sz.width, h: sz.height, mood: mood, t: t, blink: blink).draw()
            }
        }
        .frame(width: size, height: size * 1.1)
        .accessibilityLabel("Judgy looks \(mood.rawValue)")
    }
}

private struct BlobPainter {
    let ctx: GraphicsContext
    let w: CGFloat
    let h: CGFloat
    let mood: Mood
    let t: Double
    let blink: Bool

    static let ink = Color(hex: 0x1B1820)
    static let top = Color(hex: 0xFFB8E8)
    static let bottom = Color(hex: 0xB07CFF)
    static let feet = Color(hex: 0x9A63F2)
    static let cheek = Color(hex: 0xFF4F8B)
    static let gold = Color(hex: 0xFFD23F)
    static let blue = Color(hex: 0x2EC4E6)
    static let drop = Color(hex: 0x9BE3FF)

    var ink: Color { Self.ink }
    var lw: CGFloat { w * 0.03 }
    var r: CGFloat { w * 0.36 }
    var breathe: CGFloat { CGFloat(sin(t * 2.4)) }
    var cx: CGFloat { w / 2 }
    var cy: CGFloat { h * 0.6 + CGFloat(sin(t * 1.8)) * h * 0.012 }
    var rx: CGFloat { r * (1 + 0.02 * breathe) }
    var ry: CGFloat { r * 0.9 * (1 - 0.02 * breathe) }
    var eyeX: CGFloat { r * 0.36 }
    var eyeY: CGFloat { cy - ry * 0.1 }
    var ew: CGFloat { r * 0.13 }
    var eh: CGFloat { r * 0.17 }

    // MARK: helpers

    func ellipse(_ x: CGFloat, _ y: CGFloat, _ erx: CGFloat, _ ery: CGFloat) -> Path {
        Path(ellipseIn: CGRect(x: x - erx, y: y - ery, width: erx * 2, height: ery * 2))
    }

    func line(_ path: Path, _ width: CGFloat, _ color: Color? = nil) {
        ctx.stroke(path, with: .color(color ?? ink), style: StrokeStyle(lineWidth: width, lineCap: .round, lineJoin: .round))
    }

    func fillStroke(_ path: Path, _ fill: Color, _ width: CGFloat) {
        ctx.fill(path, with: .color(fill))
        ctx.stroke(path, with: .color(ink), lineWidth: width)
    }

    func blobPath() -> Path {
        let n = 14
        var pts: [CGPoint] = []
        for k in 0..<n {
            let a = 2 * Double.pi * Double(k) / Double(n)
            let f = CGFloat(1 + 0.035 * sin(3 * a + t * 2.1) + 0.025 * sin(2 * a - t * 1.7 + 1))
            let yr = ry * (sin(a) > 0 ? 0.94 : 1.0)
            pts.append(CGPoint(x: cx + CGFloat(cos(a)) * rx * f, y: cy + CGFloat(sin(a)) * yr * f))
        }
        var p = Path()
        p.move(to: pts[0])
        for i in 0..<n {
            let p0 = pts[(i - 1 + n) % n], p1 = pts[i], p2 = pts[(i + 1) % n], p3 = pts[(i + 2) % n]
            let c1 = CGPoint(x: p1.x + (p2.x - p0.x) / 6, y: p1.y + (p2.y - p0.y) / 6)
            let c2 = CGPoint(x: p2.x - (p3.x - p1.x) / 6, y: p2.y - (p3.y - p1.y) / 6)
            p.addCurve(to: p2, control1: c1, control2: c2)
        }
        p.closeSubpath()
        return p
    }

    // MARK: drawing

    func draw() {
        drawFeet()
        drawArms()
        if mood != .party { drawTuftOutline() }
        drawBody()
        if mood != .party { drawTuftFill() }
        if mood == .party { drawPartyHat() }
        drawCheeks()
        drawEyes()
        drawMouth()
        drawExtras()
    }

    func drawFeet() {
        for s: CGFloat in [-1, 1] {
            fillStroke(ellipse(cx + s * r * 0.4, cy + ry * 0.9, r * 0.24, r * 0.13), Self.feet, lw)
        }
    }

    func drawArms() {
        let base: Double
        switch mood {
        case .party: base = -55
        case .impressed: base = -35
        case .horrified: base = -25
        default: base = 30
        }
        let wave = (mood == .party || mood == .neutral) ? sin(t * 3) * 8 : 0
        let al = r * 0.42, aw = r * 0.24
        for s: CGFloat in [-1, 1] {
            let th = (base + (s > 0 ? wave : -wave)) * Double.pi / 180
            let phi = s > 0 ? th : Double.pi - th
            let shoulder = CGPoint(x: cx + s * rx * 0.82, y: cy + ry * 0.08)
            let arm = Path(roundedRect: CGRect(x: -aw / 2, y: -aw / 2, width: al, height: aw), cornerRadius: aw / 2)
                .applying(CGAffineTransform(rotationAngle: CGFloat(phi))
                    .concatenating(CGAffineTransform(translationX: shoulder.x, y: shoulder.y)))
            fillStroke(arm, Self.bottom, lw)
        }
    }

    /// The curly goo tuft on its head, as a tube: a thick ink stroke drawn behind the body,
    /// then a body-coloured stroke drawn over it so the tuft melts into the head.
    func tuftPath() -> Path {
        let top = cy - ry * 0.97
        let sway = CGFloat(sin(t * 2.2)) * r * 0.06
        let bx = cx + r * 0.02, by = top + r * 0.07
        let sx = bx + sway
        var p = Path()
        p.move(to: CGPoint(x: bx, y: by))
        p.addCurve(to: CGPoint(x: sx - r * 0.22, y: by - r * 0.62),
                   control1: CGPoint(x: bx - r * 0.02, y: by - r * 0.3), control2: CGPoint(x: sx - r * 0.3, y: by - r * 0.42))
        p.addCurve(to: CGPoint(x: sx + r * 0.13, y: by - r * 0.52),
                   control1: CGPoint(x: sx - r * 0.12, y: by - r * 0.8), control2: CGPoint(x: sx + r * 0.2, y: by - r * 0.72))
        p.addCurve(to: CGPoint(x: sx - r * 0.02, y: by - r * 0.55),
                   control1: CGPoint(x: sx + r * 0.09, y: by - r * 0.42), control2: CGPoint(x: sx - r * 0.04, y: by - r * 0.46))
        return p
    }

    func drawTuftOutline() { line(tuftPath(), r * 0.3) }
    func drawTuftFill() { line(tuftPath(), r * 0.3 - lw * 1.8, Self.top) }

    func drawBody() {
        let body = blobPath()
        ctx.fill(body, with: .linearGradient(Gradient(colors: [Self.top, Self.bottom]),
                                             startPoint: CGPoint(x: cx, y: cy - ry),
                                             endPoint: CGPoint(x: cx, y: cy + ry)))
        ctx.stroke(body, with: .color(ink), lineWidth: lw * 1.1)

        let shine = Path(ellipseIn: CGRect(x: -1, y: -1, width: 2, height: 2))
            .applying(CGAffineTransform(scaleX: r * 0.2, y: r * 0.1)
                .concatenating(CGAffineTransform(rotationAngle: -35 * .pi / 180))
                .concatenating(CGAffineTransform(translationX: cx - rx * 0.48, y: cy - ry * 0.52)))
        ctx.fill(shine, with: .color(.white.opacity(0.75)))
        ctx.fill(ellipse(cx - rx * 0.22, cy - ry * 0.72, r * 0.05, r * 0.05), with: .color(.white.opacity(0.75)))
    }

    func drawPartyHat() {
        let top = cy - ry * 0.97
        let hb = top + r * 0.08, ht = top - r * 0.62, hx = cx + r * 0.08
        var hat = Path()
        hat.move(to: CGPoint(x: hx - r * 0.3, y: hb))
        hat.addLine(to: CGPoint(x: hx + r * 0.06, y: ht))
        hat.addLine(to: CGPoint(x: hx + r * 0.36, y: hb + r * 0.04))
        hat.closeSubpath()
        fillStroke(hat, Self.gold, lw)
        fillStroke(ellipse(hx + r * 0.06, ht, r * 0.08, r * 0.08), Self.cheek, lw * 0.7)

        let confetti: [(CGFloat, CGFloat, Color)] = [(-0.95, -0.9, Self.cheek), (0.95, -1.0, Self.blue),
                                                     (-1.1, -0.2, Self.gold), (1.15, -0.35, Color(hex: 0x7DC41F))]
        for (dx, dy, c) in confetti {
            let bit = Path(CGRect(x: -r * 0.05, y: -r * 0.025, width: r * 0.1, height: r * 0.05))
                .applying(CGAffineTransform(rotationAngle: dx + CGFloat(t))
                    .concatenating(CGAffineTransform(translationX: cx + dx * r, y: cy + dy * r)))
            ctx.fill(bit, with: .color(c))
        }
    }

    func drawCheeks() {
        for s: CGFloat in [-1, 1] {
            ctx.fill(ellipse(cx + s * r * 0.58, eyeY + r * 0.28, r * 0.13, r * 0.075), with: .color(Self.cheek.opacity(0.45)))
        }
    }

    // MARK: eyes

    func sparkleEye(_ x: CGFloat, _ y: CGFloat, scale sc: CGFloat = 1, look: CGFloat = 0, in c: GraphicsContext? = nil) {
        let g = c ?? ctx
        g.fill(ellipse(x, y, ew * sc, eh * sc), with: .color(ink))
        g.fill(ellipse(x - ew * sc * 0.3 + look, y - eh * sc * 0.38, ew * sc * 0.42, ew * sc * 0.42), with: .color(.white))
        g.fill(ellipse(x + ew * sc * 0.35 + look, y + eh * sc * 0.32, ew * sc * 0.18, ew * sc * 0.18), with: .color(.white))
    }

    /// `cut` is how much of the eye the lid hides, from the top (0...1).
    func liddedEye(_ x: CGFloat, _ y: CGFloat, cut: CGFloat) {
        let lidY = y - eh + 2 * eh * cut
        var clipped = ctx
        clipped.clip(to: Path(CGRect(x: x - ew * 2, y: lidY, width: ew * 4, height: eh * 3)))
        sparkleEye(x, y, look: ew * 0.25, in: clipped)
        var lid = Path()
        lid.move(to: CGPoint(x: x - ew * 1.25, y: lidY))
        lid.addLine(to: CGPoint(x: x + ew * 1.25, y: lidY))
        line(lid, lw * 0.9)
    }

    func closedEye(_ x: CGFloat, _ y: CGFloat, happy: Bool) {
        var p = Path()
        if happy {
            p.move(to: CGPoint(x: x - ew * 1.1, y: y + eh * 0.3))
            p.addCurve(to: CGPoint(x: x + ew * 1.1, y: y + eh * 0.3),
                       control1: CGPoint(x: x - ew * 0.5, y: y - eh * 0.8), control2: CGPoint(x: x + ew * 0.5, y: y - eh * 0.8))
        } else {
            p.move(to: CGPoint(x: x - ew * 1.1, y: y - eh * 0.1))
            p.addCurve(to: CGPoint(x: x + ew * 1.1, y: y - eh * 0.1),
                       control1: CGPoint(x: x - ew * 0.5, y: y + eh * 0.8), control2: CGPoint(x: x + ew * 0.5, y: y + eh * 0.8))
        }
        line(p, lw)
    }

    func shookEye(_ x: CGFloat, _ y: CGFloat) {
        fillStroke(ellipse(x, y, ew * 1.35, eh * 1.25), .white, lw * 0.8)
        ctx.fill(ellipse(x, y, ew * 0.35, ew * 0.35), with: .color(ink))
    }

    func drawEyes() {
        for s: CGFloat in [-1, 1] {
            let x = cx + s * eyeX
            if blink && mood != .sleepy && mood != .party && mood != .horrified {
                closedEye(x, eyeY, happy: mood == .impressed)
                continue
            }
            switch mood {
            case .sleepy: closedEye(x, eyeY + eh * 0.2, happy: false)
            case .party: closedEye(x, eyeY, happy: true)
            case .smug: liddedEye(x, eyeY, cut: 0.45)
            case .unimpressed: liddedEye(x, eyeY + eh * 0.1, cut: 0.62)
            case .horrified: shookEye(x, eyeY)
            case .impressed: sparkleEye(x, eyeY, scale: 1.25)
            case .concerned, .neutral: sparkleEye(x, eyeY)
            }
            drawBrow(x: x, side: s)
        }
    }

    func drawBrow(x: CGFloat, side s: CGFloat) {
        let by = eyeY - eh * 1.55
        var brow = Path()
        switch mood {
        case .smug where s > 0:
            brow.move(to: CGPoint(x: x - ew, y: by - r * 0.02))
            brow.addLine(to: CGPoint(x: x + ew, y: by - r * 0.07))
        case .concerned:
            // Inner end raised: worried, not angry.
            brow.move(to: CGPoint(x: x - s * ew, y: by - r * 0.06))
            brow.addLine(to: CGPoint(x: x + s * ew * 1.1, y: by + r * 0.03))
        case .horrified:
            brow.move(to: CGPoint(x: x - ew, y: by - r * 0.04))
            brow.addCurve(to: CGPoint(x: x + ew, y: by - r * 0.04),
                          control1: CGPoint(x: x - ew * 0.3, y: by - r * 0.12), control2: CGPoint(x: x + ew * 0.3, y: by - r * 0.12))
        default:
            return
        }
        line(brow, lw * 0.9)
    }

    // MARK: mouth & extras

    func drawMouth() {
        let my = eyeY + r * 0.34
        let mw = r * 0.17
        var m = Path()
        switch mood {
        case .impressed, .party:
            let big: CGFloat = mood == .party ? 1.3 : 1.0
            m.move(to: CGPoint(x: cx - mw * big, y: my - r * 0.03))
            m.addCurve(to: CGPoint(x: cx + mw * big, y: my - r * 0.03),
                       control1: CGPoint(x: cx - mw * big * 0.8, y: my + r * 0.3 * big),
                       control2: CGPoint(x: cx + mw * big * 0.8, y: my + r * 0.3 * big))
            m.closeSubpath()
            ctx.fill(m, with: .color(ink))
            var inside = ctx
            inside.clip(to: m)
            inside.fill(ellipse(cx, my + r * 0.22 * big, mw * 0.65 * big, r * 0.11 * big), with: .color(Self.cheek))
            var lip = Path()
            lip.move(to: CGPoint(x: cx - mw * big, y: my - r * 0.03))
            lip.addLine(to: CGPoint(x: cx + mw * big, y: my - r * 0.03))
            line(lip, lw * 0.8)
        case .smug:
            m.move(to: CGPoint(x: cx - mw * 0.9, y: my + r * 0.02))
            m.addCurve(to: CGPoint(x: cx + mw, y: my - r * 0.07),
                       control1: CGPoint(x: cx - mw * 0.2, y: my + r * 0.12), control2: CGPoint(x: cx + mw * 0.5, y: my + r * 0.06))
            line(m, lw)
        case .unimpressed:
            m.move(to: CGPoint(x: cx - mw * 0.6, y: my + r * 0.03))
            m.addLine(to: CGPoint(x: cx + mw * 0.7, y: my + r * 0.01))
            line(m, lw)
        case .horrified:
            m.move(to: CGPoint(x: cx - mw, y: my + r * 0.06))
            for k in 1...8 {
                let x = cx - mw + 2 * mw * CGFloat(k) / 8
                m.addLine(to: CGPoint(x: x, y: my + r * 0.06 + (k % 2 == 1 ? r * 0.04 : -r * 0.03)))
            }
            line(m, lw * 0.9)
        case .concerned:
            m.move(to: CGPoint(x: cx - mw * 0.6, y: my + r * 0.08))
            m.addCurve(to: CGPoint(x: cx + mw * 0.6, y: my + r * 0.08),
                       control1: CGPoint(x: cx - mw * 0.3, y: my - r * 0.02), control2: CGPoint(x: cx + mw * 0.3, y: my - r * 0.02))
            line(m, lw)
        case .sleepy:
            ctx.fill(ellipse(cx, my + r * 0.04, r * 0.05, r * 0.06), with: .color(ink))
        case .neutral:
            // Cat-ish "w" smile
            m.move(to: CGPoint(x: cx - mw * 0.8, y: my))
            m.addCurve(to: CGPoint(x: cx, y: my + r * 0.02),
                       control1: CGPoint(x: cx - mw * 0.6, y: my + r * 0.12), control2: CGPoint(x: cx - mw * 0.05, y: my + r * 0.12))
            m.addCurve(to: CGPoint(x: cx + mw * 0.8, y: my),
                       control1: CGPoint(x: cx + mw * 0.05, y: my + r * 0.12), control2: CGPoint(x: cx + mw * 0.6, y: my + r * 0.12))
            line(m, lw * 0.9)
        }
    }

    func drawExtras() {
        if mood == .concerned || mood == .horrified {
            let dx = cx + rx * 0.72, dy = cy - ry * 0.5, d = r * 0.1
            var drop = Path()
            drop.move(to: CGPoint(x: dx, y: dy - d * 1.6))
            drop.addCurve(to: CGPoint(x: dx, y: dy + d),
                          control1: CGPoint(x: dx + d * 1.1, y: dy - d * 0.2), control2: CGPoint(x: dx + d * 0.9, y: dy + d))
            drop.addCurve(to: CGPoint(x: dx, y: dy - d * 1.6),
                          control1: CGPoint(x: dx - d * 0.9, y: dy + d), control2: CGPoint(x: dx - d * 1.1, y: dy - d * 0.2))
            drop.closeSubpath()
            fillStroke(drop, Self.drop, lw * 0.7)
        }
        if mood == .sleepy {
            ctx.draw(Text("z").font(.judgy(r * 0.35)).foregroundStyle(ink), at: CGPoint(x: cx + r * 1.0, y: cy - r * 1.0))
            ctx.draw(Text("z").font(.judgy(r * 0.25)).foregroundStyle(ink), at: CGPoint(x: cx + r * 1.2, y: cy - r * 1.3))
        }
    }
}

/// Comic speech bubble.
struct SpeechBubble: View {
    var text: String
    var body: some View {
        Text(text)
            .font(.judgy(18, .bold))
            .foregroundStyle(Color(hex: 0x1B1820))
            .multilineTextAlignment(.leading)
            .fixedSize(horizontal: false, vertical: true)
            .padding(14)
            .background(
                ZStack {
                    RoundedRectangle(cornerRadius: 18, style: .continuous).fill(Theme.ink).offset(x: 3, y: 4)
                    RoundedRectangle(cornerRadius: 18, style: .continuous).fill(Color.white)
                    RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(Theme.ink, lineWidth: 2.5)
                }
            )
    }
}
