import SwiftUI

/// Judgy: a smug little ring with a face. Expression follows the mood of the data.
struct Mascot: View {
    var mood: Mood
    var size: CGFloat = 140
    @State private var blink = false
    @State private var bob = false

    var body: some View {
        Canvas { ctx, sz in
            draw(ctx: ctx, size: sz)
        }
        .frame(width: size, height: size * 1.08)
        .offset(y: bob ? -3 : 3)
        .animation(.easeInOut(duration: 1.6).repeatForever(autoreverses: true), value: bob)
        .onAppear { bob = true }
        .task {
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: UInt64.random(in: 2_000_000_000...5_000_000_000))
                blink = true
                try? await Task.sleep(nanoseconds: 140_000_000)
                blink = false
            }
        }
        .accessibilityLabel("Judgy looks \(mood.rawValue)")
    }

    private var ink: Color { Color(hex: 0x1B1820) }

    private func draw(ctx: GraphicsContext, size sz: CGSize) {
        let w = sz.width
        let lw = w * 0.035
        let gemH = w * 0.2
        let center = CGPoint(x: w / 2, y: gemH + (sz.height - gemH) / 2)
        let r = min(w, sz.height - gemH) / 2 - lw

        // Gem on top
        var gem = Path()
        let gx = w / 2, gy = gemH * 0.15
        gem.move(to: CGPoint(x: gx - gemH * 0.55, y: gy + gemH * 0.35))
        gem.addLine(to: CGPoint(x: gx - gemH * 0.3, y: gy))
        gem.addLine(to: CGPoint(x: gx + gemH * 0.3, y: gy))
        gem.addLine(to: CGPoint(x: gx + gemH * 0.55, y: gy + gemH * 0.35))
        gem.addLine(to: CGPoint(x: gx, y: gy + gemH * 1.05))
        gem.closeSubpath()
        ctx.fill(gem, with: .color(Theme.oxygen))
        ctx.stroke(gem, with: .color(ink), lineWidth: lw * 0.8)

        // Ring band (outer) and face (inner)
        let outer = Path(ellipseIn: CGRect(x: center.x - r, y: center.y - r, width: r * 2, height: r * 2))
        ctx.fill(outer, with: .color(Theme.score))
        ctx.stroke(outer, with: .color(ink), lineWidth: lw)
        let ir = r * 0.8
        let inner = Path(ellipseIn: CGRect(x: center.x - ir, y: center.y - ir, width: ir * 2, height: ir * 2))
        ctx.fill(inner, with: .color(Color(hex: 0xFFF1C7)))
        ctx.stroke(inner, with: .color(ink), lineWidth: lw * 0.7)

        // Shine
        var shine = Path()
        shine.addArc(center: center, radius: r * 0.9, startAngle: .degrees(200), endAngle: .degrees(245), clockwise: false)
        ctx.stroke(shine, with: .color(.white.opacity(0.85)), style: StrokeStyle(lineWidth: lw * 0.9, lineCap: .round))

        // Cheeks
        for dx in [-1.0, 1.0] {
            let c = CGRect(x: center.x + dx * ir * 0.55 - ir * 0.14, y: center.y + ir * 0.12, width: ir * 0.28, height: ir * 0.16)
            ctx.fill(Path(ellipseIn: c), with: .color(Theme.heart.opacity(0.35)))
        }

        let eyeY = center.y - ir * 0.15
        let eyeDX = ir * 0.38
        let eyeR = ir * 0.13

        // Eyes
        for (i, dx) in [-eyeDX, eyeDX].enumerated() {
            let ec = CGPoint(x: center.x + dx, y: eyeY)
            let closed = blink || mood == .sleepy
            if closed {
                var p = Path()
                p.addArc(center: CGPoint(x: ec.x, y: ec.y - eyeR * 0.2), radius: eyeR, startAngle: .degrees(20), endAngle: .degrees(160), clockwise: false)
                ctx.stroke(p, with: .color(ink), style: StrokeStyle(lineWidth: lw * 0.8, lineCap: .round))
                continue
            }
            let scale: CGFloat = (mood == .horrified || mood == .impressed || mood == .party) ? 1.25 : 1
            let er = eyeR * scale
            ctx.fill(Path(ellipseIn: CGRect(x: ec.x - er, y: ec.y - er, width: er * 2, height: er * 2)), with: .color(.white))
            ctx.stroke(Path(ellipseIn: CGRect(x: ec.x - er, y: ec.y - er, width: er * 2, height: er * 2)), with: .color(ink), lineWidth: lw * 0.6)
            let pupilShift: CGFloat = mood == .smug ? er * 0.35 : 0
            let pr = mood == .horrified ? er * 0.3 : er * 0.55
            ctx.fill(Path(ellipseIn: CGRect(x: ec.x - pr + pupilShift, y: ec.y - pr, width: pr * 2, height: pr * 2)), with: .color(ink))
            // Half-lidded for smug / unimpressed
            if mood == .smug || mood == .unimpressed {
                var lid = Path()
                lid.addRect(CGRect(x: ec.x - er - 1, y: ec.y - er - 1, width: er * 2 + 2, height: er + 1))
                ctx.fill(lid, with: .color(Color(hex: 0xFFF1C7)))
                var line = Path()
                line.move(to: CGPoint(x: ec.x - er, y: ec.y))
                line.addLine(to: CGPoint(x: ec.x + er, y: ec.y))
                ctx.stroke(line, with: .color(ink), style: StrokeStyle(lineWidth: lw * 0.8, lineCap: .round))
            }
            // Brows
            var brow = Path()
            let by = ec.y - er - ir * 0.1
            let side: CGFloat = i == 0 ? -1 : 1
            switch mood {
            case .smug:
                let lift: CGFloat = i == 1 ? ir * 0.12 : 0
                brow.move(to: CGPoint(x: ec.x - er, y: by - lift))
                brow.addLine(to: CGPoint(x: ec.x + er, y: by - lift - side * ir * 0.03))
            case .unimpressed:
                brow.move(to: CGPoint(x: ec.x - er, y: by + ir * 0.04))
                brow.addLine(to: CGPoint(x: ec.x + er, y: by + ir * 0.04))
            case .horrified, .impressed, .party:
                brow.move(to: CGPoint(x: ec.x - er, y: by - ir * 0.08))
                brow.addQuadCurve(to: CGPoint(x: ec.x + er, y: by - ir * 0.08), control: CGPoint(x: ec.x, y: by - ir * 0.2))
            case .concerned:
                brow.move(to: CGPoint(x: ec.x - side * er, y: by + ir * 0.02))
                brow.addLine(to: CGPoint(x: ec.x + side * er, y: by - ir * 0.1))
            default:
                brow.move(to: CGPoint(x: ec.x - er, y: by))
                brow.addQuadCurve(to: CGPoint(x: ec.x + er, y: by), control: CGPoint(x: ec.x, y: by - ir * 0.06))
            }
            if mood != .sleepy {
                ctx.stroke(brow, with: .color(ink), style: StrokeStyle(lineWidth: lw * 0.9, lineCap: .round))
            }
        }

        // Mouth
        let my = center.y + ir * 0.38
        let mw = ir * 0.5
        var mouth = Path()
        switch mood {
        case .impressed, .party:
            mouth.move(to: CGPoint(x: center.x - mw, y: my - ir * 0.05))
            mouth.addQuadCurve(to: CGPoint(x: center.x + mw, y: my - ir * 0.05), control: CGPoint(x: center.x, y: my + ir * 0.42))
            mouth.closeSubpath()
            ctx.fill(mouth, with: .color(ink))
        case .smug:
            mouth.move(to: CGPoint(x: center.x - mw * 0.7, y: my + ir * 0.02))
            mouth.addQuadCurve(to: CGPoint(x: center.x + mw * 0.8, y: my - ir * 0.1), control: CGPoint(x: center.x + mw * 0.2, y: my + ir * 0.12))
            ctx.stroke(mouth, with: .color(ink), style: StrokeStyle(lineWidth: lw, lineCap: .round))
        case .unimpressed:
            mouth.move(to: CGPoint(x: center.x - mw * 0.6, y: my))
            mouth.addLine(to: CGPoint(x: center.x + mw * 0.6, y: my))
            ctx.stroke(mouth, with: .color(ink), style: StrokeStyle(lineWidth: lw, lineCap: .round))
        case .horrified:
            let o = CGRect(x: center.x - ir * 0.16, y: my - ir * 0.12, width: ir * 0.32, height: ir * 0.36)
            ctx.fill(Path(ellipseIn: o), with: .color(ink))
        case .concerned:
            mouth.move(to: CGPoint(x: center.x - mw * 0.55, y: my + ir * 0.08))
            mouth.addQuadCurve(to: CGPoint(x: center.x + mw * 0.55, y: my + ir * 0.08), control: CGPoint(x: center.x, y: my - ir * 0.1))
            ctx.stroke(mouth, with: .color(ink), style: StrokeStyle(lineWidth: lw, lineCap: .round))
        case .sleepy:
            let o = CGRect(x: center.x - ir * 0.08, y: my - ir * 0.04, width: ir * 0.16, height: ir * 0.14)
            ctx.fill(Path(ellipseIn: o), with: .color(ink))
            ctx.draw(Text("z").font(.judgy(r * 0.35)).foregroundStyle(ink), at: CGPoint(x: center.x + r * 0.95, y: center.y - r * 0.85))
            ctx.draw(Text("z").font(.judgy(r * 0.25)).foregroundStyle(ink), at: CGPoint(x: center.x + r * 1.15, y: center.y - r * 1.1))
        case .neutral:
            mouth.move(to: CGPoint(x: center.x - mw * 0.55, y: my - ir * 0.02))
            mouth.addQuadCurve(to: CGPoint(x: center.x + mw * 0.55, y: my - ir * 0.02), control: CGPoint(x: center.x, y: my + ir * 0.12))
            ctx.stroke(mouth, with: .color(ink), style: StrokeStyle(lineWidth: lw, lineCap: .round))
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
