import SwiftUI

/// One complete meter: bezel, dial face, scale, needle, glass. Pure drawing —
/// `position` is the needle's arc position (0…1, 0 VU at ~0.708) and `lamp`
/// is the overload lamp brightness (0…1).
struct VUMeterFace: View {
    let theme: VUTheme
    let position: Double
    let lamp: Double

    private static let halfAngle = 45.0 // needle sweep is ±45° from vertical
    private static let majorTicks: [Double] = [-20, -10, -7, -5, -3, -2, -1, 0, 1, 2, 3]
    private static let minorTicks: [Double] = [-15, -12, -9, -8, -6, -4, -2.5, -1.5, -0.5, 0.5, 1.5, 2.5]

    var body: some View {
        Canvas(rendersAsynchronously: true) { context, size in
            let rect = CGRect(origin: .zero, size: size)
            drawBezel(&context, rect)

            let face = faceRect(in: rect)
            let facePath = Path(roundedRect: face, cornerRadius: face.height * 0.045)

            context.drawLayer { ctx in
                ctx.clip(to: facePath)
                drawFaceBackground(&ctx, face)
                drawScale(&ctx, face)
                drawLettering(&ctx, face)
                drawLamp(&ctx, face)
                drawNeedle(&ctx, face)
                drawGlass(&ctx, face)
            }

            // Recessed window edge on top of everything inside the face.
            drawWindowRim(&context, facePath, face)
        }
        .aspectRatio(1.55, contentMode: .fit)
    }

    // MARK: - Geometry

    private func faceRect(in rect: CGRect) -> CGRect {
        let inset = rect.height * 0.115
        return rect.insetBy(dx: inset, dy: inset)
    }

    private func pivot(for face: CGRect) -> CGPoint {
        CGPoint(x: face.midX, y: face.maxY - face.height * 0.06)
    }

    /// Point on the dial at `pos` (0…1 across the sweep) and radius `r`.
    private func dialPoint(_ face: CGRect, pos: Double, radius: CGFloat) -> CGPoint {
        let p = pivot(for: face)
        let theta = Angle.degrees(-Self.halfAngle + pos * 2 * Self.halfAngle).radians
        return CGPoint(x: p.x + radius * sin(theta), y: p.y - radius * cos(theta))
    }

    private func swiftUIAngle(pos: Double) -> Angle {
        .degrees(-90 - Self.halfAngle + pos * 2 * Self.halfAngle)
    }

    // MARK: - Bezel

    private func drawBezel(_ ctx: inout GraphicsContext, _ rect: CGRect) {
        let radius = rect.height * 0.07
        let bezel = Path(roundedRect: rect, cornerRadius: radius)

        ctx.fill(bezel, with: .linearGradient(
            Gradient(colors: [theme.bezelLight, theme.bezelDark]),
            startPoint: CGPoint(x: rect.minX, y: rect.minY),
            endPoint: CGPoint(x: rect.maxX * 0.4, y: rect.maxY)
        ))

        // Bevel: light catch on top edge, shadow along the bottom.
        let innerTop = Path(roundedRect: rect.insetBy(dx: 1.5, dy: 1.5), cornerRadius: radius)
        ctx.stroke(innerTop, with: .linearGradient(
            Gradient(colors: [.white.opacity(0.28), .white.opacity(0.0), .black.opacity(0.5)]),
            startPoint: CGPoint(x: rect.midX, y: rect.minY),
            endPoint: CGPoint(x: rect.midX, y: rect.maxY)
        ), lineWidth: 2.5)

        // Corner screws.
        let margin = rect.height * 0.058
        let screwRadius = rect.height * 0.026
        let corners: [(CGPoint, Double)] = [
            (CGPoint(x: rect.minX + margin, y: rect.minY + margin), 24),
            (CGPoint(x: rect.maxX - margin, y: rect.minY + margin), -38),
            (CGPoint(x: rect.minX + margin, y: rect.maxY - margin), 71),
            (CGPoint(x: rect.maxX - margin, y: rect.maxY - margin), -63),
        ]
        for (center, slotDegrees) in corners {
            drawScrew(&ctx, at: center, radius: screwRadius, slotDegrees: slotDegrees)
        }
    }

    private func drawScrew(_ ctx: inout GraphicsContext, at center: CGPoint,
                           radius: CGFloat, slotDegrees: Double) {
        let circle = Path(ellipseIn: CGRect(
            x: center.x - radius, y: center.y - radius,
            width: radius * 2, height: radius * 2
        ))
        // Recess shadow behind the head.
        var shadow = ctx
        shadow.addFilter(.blur(radius: radius * 0.3))
        shadow.fill(circle.applying(.init(translationX: 0, y: radius * 0.18)),
                    with: .color(.black.opacity(0.55)))

        ctx.fill(circle, with: .radialGradient(
            Gradient(colors: [
                Color(white: 0.82), Color(white: 0.55), Color(white: 0.28),
            ]),
            center: CGPoint(x: center.x - radius * 0.35, y: center.y - radius * 0.4),
            startRadius: 0, endRadius: radius * 1.7
        ))

        let angle = Angle.degrees(slotDegrees).radians
        var slot = Path()
        slot.move(to: CGPoint(x: center.x - cos(angle) * radius * 0.78,
                              y: center.y - sin(angle) * radius * 0.78))
        slot.addLine(to: CGPoint(x: center.x + cos(angle) * radius * 0.78,
                                 y: center.y + sin(angle) * radius * 0.78))
        ctx.stroke(slot, with: .color(.black.opacity(0.75)), lineWidth: radius * 0.24)
        ctx.stroke(slot.applying(.init(translationX: 0, y: radius * 0.1)),
                   with: .color(.white.opacity(0.25)), lineWidth: radius * 0.1)
    }

    // MARK: - Face

    private func drawFaceBackground(_ ctx: inout GraphicsContext, _ face: CGRect) {
        let facePath = Path(roundedRect: face, cornerRadius: face.height * 0.045)
        ctx.fill(facePath, with: .radialGradient(
            Gradient(colors: [theme.faceCenter, theme.faceEdge]),
            center: CGPoint(x: face.midX, y: face.midY - face.height * 0.1),
            startRadius: face.height * 0.15,
            endRadius: face.width * 0.72
        ))

        // Warm backlight pooling at the top of the dial.
        let glow = CGRect(x: face.midX - face.width * 0.42,
                          y: face.minY - face.height * 0.30,
                          width: face.width * 0.84,
                          height: face.height * 0.75)
        ctx.fill(Path(ellipseIn: glow), with: .radialGradient(
            Gradient(colors: [
                theme.backlight.opacity(theme.backlightOpacity),
                theme.backlight.opacity(0),
            ]),
            center: CGPoint(x: glow.midX, y: glow.midY),
            startRadius: 0, endRadius: glow.width * 0.5
        ))

        // Paper grain: sparse deterministic specks.
        for i in 0..<90 {
            let fx = fract(sin(Double(i) * 12.9898) * 43758.5453)
            let fy = fract(sin(Double(i) * 78.233) * 12543.879)
            let fs = fract(sin(Double(i) * 3.7) * 9631.113)
            let d = face.height * (0.004 + 0.006 * fs)
            let speck = CGRect(x: face.minX + fx * face.width,
                               y: face.minY + fy * face.height,
                               width: d, height: d)
            ctx.fill(Path(ellipseIn: speck),
                     with: .color(theme.ink.opacity(0.028 + 0.03 * fs)))
        }
    }

    private func fract(_ x: Double) -> Double { x - floor(x) }

    // MARK: - Scale

    private func drawScale(_ ctx: inout GraphicsContext, _ face: CGRect) {
        let h = face.height
        let p = pivot(for: face)
        let rOuter = h * 0.80
        let zero = VUScale.zeroVUPosition

        // Main arc: thin ink below 0 VU, heavy red band above.
        var inkArc = Path()
        inkArc.addArc(center: p, radius: rOuter,
                      startAngle: swiftUIAngle(pos: 0), endAngle: swiftUIAngle(pos: zero),
                      clockwise: false)
        ctx.stroke(inkArc, with: .color(theme.ink), lineWidth: h * 0.010)

        var redArc = Path()
        redArc.addArc(center: p, radius: rOuter + h * 0.008,
                      startAngle: swiftUIAngle(pos: zero), endAngle: swiftUIAngle(pos: 1),
                      clockwise: false)
        ctx.stroke(redArc, with: .color(theme.redZone), lineWidth: h * 0.030)

        // Ticks.
        for db in Self.minorTicks {
            drawTick(&ctx, face, db: db, length: h * 0.035, width: h * 0.007, radius: rOuter)
        }
        for db in Self.majorTicks {
            drawTick(&ctx, face, db: db, length: h * 0.060, width: h * 0.011, radius: rOuter)
        }

        // Numerals sit just outside the arc, upright.
        let labelRadius = rOuter + h * 0.085
        for db in Self.majorTicks {
            let pos = VUScale.position(db: db)
            let pt = dialPoint(face, pos: pos, radius: labelRadius)
            let color = db >= 0 ? theme.redZone : theme.ink
            let label = Text(String(Int(abs(db))))
                .font(.custom(theme.scaleFont, size: h * 0.088))
                .foregroundColor(color)
            ctx.draw(label, at: pt, anchor: .center)
        }
        // Polarity hints at the ends of the scale.
        ctx.draw(Text("−").font(.custom(theme.scaleFont, size: h * 0.075)).foregroundColor(theme.ink),
                 at: dialPoint(face, pos: -0.075, radius: labelRadius - h * 0.02), anchor: .center)
        ctx.draw(Text("+").font(.custom(theme.scaleFont, size: h * 0.075)).foregroundColor(theme.redZone),
                 at: dialPoint(face, pos: 1.075, radius: labelRadius - h * 0.02), anchor: .center)

        // Secondary percent-modulation scale on an inner arc.
        let rInner = rOuter - h * 0.135
        var innerArc = Path()
        innerArc.addArc(center: p, radius: rInner,
                        startAngle: swiftUIAngle(pos: 0), endAngle: swiftUIAngle(pos: 1),
                        clockwise: false)
        ctx.stroke(innerArc, with: .color(theme.percentScale.opacity(0.85)), lineWidth: h * 0.005)

        for percent in stride(from: 0, through: 100, by: 20) {
            let pos = Double(percent) / 100.0 * zero
            var tick = Path()
            tick.move(to: dialPoint(face, pos: pos, radius: rInner))
            tick.addLine(to: dialPoint(face, pos: pos, radius: rInner - h * 0.022))
            ctx.stroke(tick, with: .color(theme.percentScale), lineWidth: h * 0.006)

            let pt = dialPoint(face, pos: pos, radius: rInner - h * 0.058)
            ctx.draw(Text(String(percent))
                        .font(.custom(theme.scaleFont, size: h * 0.052))
                        .foregroundColor(theme.percentScale),
                     at: pt, anchor: .center)
        }
    }

    private func drawTick(_ ctx: inout GraphicsContext, _ face: CGRect, db: Double,
                          length: CGFloat, width: CGFloat, radius: CGFloat) {
        let pos = VUScale.position(db: db)
        var tick = Path()
        tick.move(to: dialPoint(face, pos: pos, radius: radius + length * 0.5))
        tick.addLine(to: dialPoint(face, pos: pos, radius: radius - length * 0.5))
        let color = db >= 0 ? theme.redZone : theme.ink
        ctx.stroke(tick, with: .color(color), lineWidth: width)
    }

    // MARK: - Lettering

    private func drawLettering(_ ctx: inout GraphicsContext, _ face: CGRect) {
        let h = face.height
        let p = pivot(for: face)

        // Script brand — the faux logotype. Sized to fit between the ends of
        // the percent arc, whatever the name's length.
        var brandSize = h * 0.155
        let brandText = { (size: CGFloat) in
            Text(theme.brand)
                .font(.custom(theme.scriptFont, size: size))
                .foregroundColor(theme.ink.opacity(0.92))
        }
        let measured = ctx.resolve(brandText(brandSize))
            .measure(in: CGSize(width: CGFloat.greatestFiniteMagnitude,
                                height: CGFloat.greatestFiniteMagnitude))
        let maxWidth = h * 0.74
        if measured.width > maxWidth {
            brandSize *= maxWidth / measured.width
        }
        ctx.draw(
            brandText(brandSize),
            at: CGPoint(x: face.midX, y: p.y - h * 0.375), anchor: .center
        )

        // The classic bold "VU".
        ctx.draw(
            Text("VU")
                .font(.custom(theme.scaleFont, size: h * 0.150).weight(.bold))
                .foregroundColor(theme.ink)
                .kerning(h * 0.02),
            at: CGPoint(x: face.midX, y: p.y - h * 0.180), anchor: .center
        )

        // Small print, like a real dial.
        ctx.draw(
            Text(theme.model)
                .font(.custom(theme.scaleFont, size: h * 0.042))
                .foregroundColor(theme.ink.opacity(0.65))
                .kerning(1.0),
            at: CGPoint(x: face.minX + h * 0.09, y: face.maxY - h * 0.062), anchor: .leading
        )
        ctx.draw(
            Text("MADE IN U.S.A.")
                .font(.custom(theme.scaleFont, size: h * 0.042))
                .foregroundColor(theme.ink.opacity(0.65))
                .kerning(1.0),
            at: CGPoint(x: face.maxX - h * 0.09, y: face.maxY - h * 0.062), anchor: .trailing
        )
    }

    // MARK: - Overload lamp

    private func drawLamp(_ ctx: inout GraphicsContext, _ face: CGRect) {
        let h = face.height
        let center = CGPoint(x: face.maxX - h * 0.135, y: face.minY + h * 0.135)
        let r = h * 0.036

        if lamp > 0.01 {
            let glow = Path(ellipseIn: CGRect(x: center.x - r * 4, y: center.y - r * 4,
                                              width: r * 8, height: r * 8))
            ctx.fill(glow, with: .radialGradient(
                Gradient(colors: [theme.lampOn.opacity(0.55 * lamp), theme.lampOn.opacity(0)]),
                center: center, startRadius: 0, endRadius: r * 4
            ))
        }

        let jewel = Path(ellipseIn: CGRect(x: center.x - r, y: center.y - r,
                                           width: r * 2, height: r * 2))
        let lit = theme.lampOn.opacity(lamp)
        ctx.fill(jewel, with: .radialGradient(
            Gradient(colors: [
                Color(red: 1, green: 0.75, blue: 0.6).opacity(0.25 + 0.75 * lamp),
                lamp > 0.3 ? lit : theme.lampOff,
                theme.lampOff,
            ]),
            center: CGPoint(x: center.x - r * 0.3, y: center.y - r * 0.35),
            startRadius: 0, endRadius: r * 1.6
        ))
        ctx.stroke(jewel, with: .color(.black.opacity(0.6)), lineWidth: r * 0.22)

        ctx.draw(
            Text("PEAK")
                .font(.custom(theme.scaleFont, size: h * 0.040))
                .foregroundColor(theme.ink.opacity(0.7))
                .kerning(0.8),
            at: CGPoint(x: center.x, y: center.y + r * 2.6), anchor: .center
        )
    }

    // MARK: - Needle

    private func drawNeedle(_ ctx: inout GraphicsContext, _ face: CGRect) {
        let h = face.height
        let p = pivot(for: face)
        let length = h * 0.84          // just past the outer arc
        let tail = h * 0.10
        let baseHalf = h * 0.011
        let tipHalf = h * 0.0035

        var needle = Path()
        needle.move(to: CGPoint(x: p.x - baseHalf, y: p.y))
        needle.addLine(to: CGPoint(x: p.x - tipHalf, y: p.y - length))
        needle.addLine(to: CGPoint(x: p.x + tipHalf, y: p.y - length))
        needle.addLine(to: CGPoint(x: p.x + baseHalf, y: p.y))
        // Counterweight tail.
        needle.addLine(to: CGPoint(x: p.x + baseHalf * 1.6, y: p.y + tail))
        needle.addLine(to: CGPoint(x: p.x - baseHalf * 1.6, y: p.y + tail))
        needle.closeSubpath()

        let theta = CGFloat(Angle.degrees(-Self.halfAngle + position * 2 * Self.halfAngle).radians)
        let rotation = CGAffineTransform(translationX: p.x, y: p.y)
            .rotated(by: theta)
            .translatedBy(x: -p.x, y: -p.y)
        let rotated = needle.applying(rotation)

        // Cast shadow on the dial, offset like light from the upper left.
        var shadowCtx = ctx
        shadowCtx.addFilter(.blur(radius: h * 0.008))
        shadowCtx.fill(
            rotated.applying(.init(translationX: h * 0.013, y: h * 0.020)),
            with: .color(.black.opacity(0.30))
        )

        ctx.fill(rotated, with: .color(theme.needle))

        // Pivot hub.
        let hubR = h * 0.055
        let hub = Path(ellipseIn: CGRect(x: p.x - hubR, y: p.y - hubR,
                                         width: hubR * 2, height: hubR * 2))
        ctx.fill(hub, with: .radialGradient(
            Gradient(colors: [theme.needleHub.opacity(0.85), theme.needleHub, .black]),
            center: CGPoint(x: p.x - hubR * 0.3, y: p.y - hubR * 0.35),
            startRadius: 0, endRadius: hubR * 1.5
        ))
        ctx.stroke(hub, with: .color(.white.opacity(0.10)), lineWidth: 1)
    }

    // MARK: - Glass

    private func drawGlass(_ ctx: inout GraphicsContext, _ face: CGRect) {
        // Diagonal reflection sweep across the upper half of the window.
        var sweep = Path()
        sweep.move(to: CGPoint(x: face.minX, y: face.minY))
        sweep.addLine(to: CGPoint(x: face.minX + face.width * 0.55, y: face.minY))
        sweep.addLine(to: CGPoint(x: face.minX + face.width * 0.30, y: face.maxY))
        sweep.addLine(to: CGPoint(x: face.minX, y: face.maxY))
        sweep.closeSubpath()
        ctx.fill(sweep, with: .linearGradient(
            Gradient(colors: [.white.opacity(0.085), .white.opacity(0.015), .white.opacity(0)]),
            startPoint: CGPoint(x: face.minX, y: face.minY),
            endPoint: CGPoint(x: face.minX + face.width * 0.5, y: face.midY)
        ))

        // Slight sheen along the very top of the glass.
        var topSheen = Path()
        topSheen.move(to: CGPoint(x: face.minX, y: face.minY))
        topSheen.addLine(to: CGPoint(x: face.maxX, y: face.minY))
        topSheen.addLine(to: CGPoint(x: face.maxX, y: face.minY + face.height * 0.10))
        topSheen.addLine(to: CGPoint(x: face.minX, y: face.minY + face.height * 0.10))
        topSheen.closeSubpath()
        ctx.fill(topSheen, with: .linearGradient(
            Gradient(colors: [.white.opacity(0.10), .white.opacity(0)]),
            startPoint: CGPoint(x: face.midX, y: face.minY),
            endPoint: CGPoint(x: face.midX, y: face.minY + face.height * 0.10)
        ))
    }

    /// Inner shadow so the dial reads as recessed behind glass.
    private func drawWindowRim(_ ctx: inout GraphicsContext, _ facePath: Path, _ face: CGRect) {
        var rim = ctx
        rim.clip(to: facePath)
        let w = face.height * 0.05
        var inner = ctx
        inner.clip(to: facePath)
        inner.addFilter(.blur(radius: w * 0.5))
        inner.stroke(
            Path(roundedRect: face.insetBy(dx: -w * 0.25, dy: -w * 0.25),
                 cornerRadius: face.height * 0.045),
            with: .color(.black.opacity(0.55)),
            lineWidth: w
        )
        ctx.stroke(facePath, with: .color(.black.opacity(0.8)), lineWidth: 1.5)
    }
}
