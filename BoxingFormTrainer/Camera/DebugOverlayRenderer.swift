import CoreGraphics
import CoreText
import CoreVideo
import Foundation

/// Burns the analyzer's view of each frame into the recorded video, so a
/// round can be reviewed frame by frame: what Vision detected, what the
/// analyzer measured against which threshold, and what it decided.
///
/// Uses Core Graphics and Core Text only (no UIKit), so it is safe on the
/// camera queue. Confined to that queue.
final class DebugOverlayRenderer: @unchecked Sendable {
    private let thresholds: FormThresholds
    private let drill: Drill
    private var events: [(t: Double, code: FaultCode)] = []
    private var lastCue: (t: Double, code: FaultCode)?
    /// Fonts by size and weight. Creating a CTFont is slow, so each is made
    /// once and reused for every frame.
    private var fonts: [String: CTFont] = [:]

    private static let bones: [(Joint, Joint)] = [
        (.leftShoulder, .rightShoulder), (.leftHip, .rightHip),
        (.leftShoulder, .leftHip), (.rightShoulder, .rightHip),
        (.leftHip, .leftKnee), (.leftKnee, .leftAnkle),
        (.rightHip, .rightKnee), (.rightKnee, .rightAnkle),
    ]

    init(drill: Drill, thresholds: FormThresholds) {
        self.drill = drill
        self.thresholds = thresholds
    }

    /// Loads the fonts ahead of the first frame (called during the countdown).
    func warmUp() {
        for height in [1280.0, 1920.0] {
            _ = font(size: height * 0.016, bold: false)
            _ = font(size: height * 0.016 * 1.6, bold: true)
            _ = font(size: height * 0.012, bold: false)
        }
    }

    private func font(size: CGFloat, bold: Bool) -> CTFont {
        let key = "\(bold)-\(Int(size * 10))"
        if let cached = fonts[key] { return cached }
        let font = CTFontCreateWithName((bold ? "Menlo-Bold" : "Menlo-Regular") as CFString, size, nil)
        fonts[key] = font
        return font
    }

    func draw(on pixelBuffer: CVPixelBuffer, index: Int, t: Double, pose: PoseFrame?, result: FrameResult) {
        if let diagnostics = result.diagnostics {
            for code in diagnostics.newFaults { events.append((t, code)) }
            if events.count > 6 { events.removeFirst(events.count - 6) }
        }
        if let cue = result.cue { lastCue = (t, cue) }

        CVPixelBufferLockBaseAddress(pixelBuffer, [])
        defer { CVPixelBufferUnlockBaseAddress(pixelBuffer, []) }
        guard
            CVPixelBufferGetPixelFormatType(pixelBuffer) == kCVPixelFormatType_32BGRA,
            let base = CVPixelBufferGetBaseAddress(pixelBuffer),
            let context = CGContext(
                data: base,
                width: CVPixelBufferGetWidth(pixelBuffer),
                height: CVPixelBufferGetHeight(pixelBuffer),
                bitsPerComponent: 8,
                bytesPerRow: CVPixelBufferGetBytesPerRow(pixelBuffer),
                space: CGColorSpace(name: CGColorSpace.sRGB)!,
                bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue
            )
        else { return }

        let canvas = Canvas(
            context: context,
            width: CGFloat(CVPixelBufferGetWidth(pixelBuffer)),
            height: CGFloat(CVPixelBufferGetHeight(pixelBuffer)),
            font: { [unowned self] size, bold in self.font(size: size, bold: bold) }
        )
        if let diagnostics = result.diagnostics {
            drawReferenceLines(canvas, diagnostics)
            drawSkeleton(canvas, diagnostics, faulted: !diagnostics.newFaults.isEmpty)
        }
        if let pose { drawDetections(canvas, pose) }
        drawPanel(canvas, index: index, t: t, result: result)
        drawEvents(canvas, t: t)
        drawCue(canvas, t: t)
    }

    // MARK: - Layers

    /// The shoulder line guard heights are measured from, the "hands low"
    /// line below it, and the reach thresholds that start, count, and end a
    /// punch, measured from the lead shoulder.
    private func drawReferenceLines(_ c: Canvas, _ d: FrameDiagnostics) {
        guard let y = d.shoulderLine else { return }
        let lowY = y - thresholds.handsLowHeight * d.torso
        c.dashedLine(from: Point2(x: 0, y: y), to: Point2(x: 10, y: y), color: Palette.gray)
        c.text("shoulder (guard 0)", at: c.point(Point2(x: 0, y: y)).offset(x: 8, y: -22), size: c.small, color: Palette.gray)
        c.dashedLine(from: Point2(x: 0, y: lowY), to: Point2(x: 10, y: lowY), color: Palette.red.copy(alpha: 0.7)!)
        c.text(String(format: "hands low (%.2f)", thresholds.handsLowHeight), at: c.point(Point2(x: 0, y: lowY)).offset(x: 8, y: 4), size: c.small, color: Palette.red)

        let leadShoulder: Joint = d.leadSide == "left" ? .leftShoulder : .rightShoulder
        let shoulderX = (d.joints[leadShoulder] ?? d.joints[.leftShoulder] ?? d.joints[.rightShoulder])?.x
        guard let shoulderX else { return }
        let marks: [(Double, String)] = [
            (thresholds.punchEndReach, "end"),
            (thresholds.punchStartReach, "start"),
            (thresholds.punchMinPeakReach, "count"),
        ]
        for (reach, label) in marks {
            let x = shoulderX + Double(d.facing) * reach * d.torso
            c.dashedLine(from: Point2(x: x, y: y - 0.6 * d.torso), to: Point2(x: x, y: y + 0.3 * d.torso), color: Palette.yellow.copy(alpha: 0.6)!)
            c.text(label, at: c.point(Point2(x: x, y: y + 0.3 * d.torso)).offset(x: -20, y: 6), size: c.small, color: Palette.yellow)
        }
    }

    private func drawSkeleton(_ c: Canvas, _ d: FrameDiagnostics, faulted: Bool) {
        let body = faulted ? Palette.red : Palette.green
        for (a, b) in Self.bones {
            if let p = d.joints[a], let q = d.joints[b] { c.line(from: p, to: q, color: body, width: 5) }
        }
        // Lead arm orange, rear arm cyan, so the hand roles are visible.
        let leadIsLeft = d.leadSide == "left"
        let arms: [(Side, CGColor)] = [
            (leadIsLeft ? .left : .right, Palette.orange),
            (leadIsLeft ? .right : .left, Palette.cyan),
        ]
        for (side, color) in arms {
            if let s = d.joints[side.shoulder], let e = d.joints[side.elbow] { c.line(from: s, to: e, color: color, width: 6) }
            if let e = d.joints[side.elbow], let w = d.joints[side.wrist] { c.line(from: e, to: w, color: color, width: 6) }
        }
        // Estimated fists (what guard height is measured from).
        for hand in [d.lead, d.rear] {
            guard let hand, let fist = hand.fist else { continue }
            c.ring(fist, radius: 14, color: hand.guardHeight < thresholds.handsLowHeight ? Palette.red : Palette.yellow)
        }
        if let nose = d.joints[.nose], let left = d.joints[.leftShoulder] ?? d.joints[.rightShoulder] {
            c.line(from: nose, to: left, color: body, width: 3)
        }
    }

    /// Raw detector output: accepted joints as white dots, rejected
    /// (low-confidence) joints as red rings, each with its confidence.
    private func drawDetections(_ c: Canvas, _ pose: PoseFrame) {
        for (joint, point) in pose.joints {
            c.dot(point, radius: 6, color: Palette.white)
            if let confidence = pose.confidence[joint], confidence < 0.6 {
                c.text(String(format: "%.2f", confidence), at: c.point(point).offset(x: 8, y: -8), size: c.small, color: Palette.white)
            }
        }
        for (joint, point) in pose.rejected {
            c.ring(point, radius: 9, color: Palette.red)
            let confidence = pose.confidence[joint] ?? 0
            c.text("\(joint.rawValue) \(String(format: "%.2f", confidence))", at: c.point(point).offset(x: 10, y: -8), size: c.small, color: Palette.red)
        }
    }

    private func drawPanel(_ c: Canvas, index: Int, t: Double, result: FrameResult) {
        var lines: [(String, CGColor)] = [
            (String(format: "%@  t %6.2fs  #%d", drill.rawValue, t, index), Palette.white),
        ]
        guard let d = result.diagnostics else {
            lines.append(("BODY NOT VISIBLE", Palette.red))
            c.panel(lines: lines, at: CGPoint(x: 16, y: 16), size: c.body)
            return
        }
        let th = thresholds
        lines.append((String(format: "punches %d  clean %d", d.punchCount, d.cleanPunchCount), Palette.white))
        lines.append((String(format: "facing %@  lead %@  torso %.3f", d.facing > 0 ? "->" : "<-", d.leadSide, d.torso), Palette.gray))

        for (label, hand, color) in [("LEAD", d.lead, Palette.orange), ("REAR", d.rear, Palette.cyan)] {
            guard let hand else {
                lines.append(("\(label) not visible", Palette.gray))
                continue
            }
            let elbow = hand.elbowAngle.map { String(format: "%3.0f°", $0) } ?? "  - "
            lines.append((
                String(format: "%@ %@ reach %5.2f guard %5.2f elbow %@", label, hand.phase.padding(toLength: 4, withPad: " ", startingAt: 0), hand.reach, hand.guardHeight, elbow),
                hand.guardHeight < th.guardDropHeight ? Palette.red : color
            ))
        }

        func value(_ name: String, _ v: Double?, _ format: String, bad: (Double) -> Bool, limit: String) -> (String, CGColor) {
            guard let v else { return ("\(name) -", Palette.gray) }
            return ("\(name) \(String(format: format, v))  [\(limit)]", bad(v) ? Palette.red : Palette.green)
        }
        lines.append(value("stance", d.stanceWidth, "%.2f", bad: { $0 < th.stanceNarrow || $0 > th.stanceWide },
                           limit: String(format: "%.2f-%.2f", th.stanceNarrow, th.stanceWide)))
        lines.append(value("knee  ", d.kneeAngle, "%.0f°", bad: { $0 > th.lockedKneeAngle },
                           limit: String(format: "<%.0f°", th.lockedKneeAngle)))
        lines.append(value("lean  ", d.lean, "%.2f", bad: { $0 > th.maxLean },
                           limit: String(format: "<%.2f", th.maxLean)))

        if !d.postureJudged {
            lines.append(("posture: skipped (punching)", Palette.gray))
        } else if d.postureConditions.isEmpty {
            lines.append(("posture: ok", Palette.green))
        } else {
            lines.append(("posture: " + d.postureConditions.map(\.rawValue).joined(separator: " "), Palette.red))
        }
        c.panel(lines: lines, at: CGPoint(x: 16, y: 16), size: c.body)
    }

    private func drawEvents(_ c: Canvas, t: Double) {
        guard !events.isEmpty else { return }
        let lines = events.reversed().map { event in
            (String(format: "%6.2fs  %@", event.t, event.code.rawValue), t - event.t < 1 ? Palette.red : Palette.white)
        }
        let height = CGFloat(lines.count) * c.body * 1.35 + 20
        c.panel(lines: [("FAULTS", Palette.gray)] + lines, at: CGPoint(x: 16, y: c.height - height - 60), size: c.body)
    }

    private func drawCue(_ c: Canvas, t: Double) {
        guard let lastCue, t - lastCue.t < 1.5 else { return }
        let text = "CUE: \(lastCue.code.cue.uppercased())"
        let size = c.body * 1.6
        let width = c.textWidth(text, size: size)
        let origin = CGPoint(x: (c.width - width) / 2, y: c.height * 0.42)
        c.fill(CGRect(x: origin.x - 20, y: origin.y - 14, width: width + 40, height: size + 28), color: Palette.red.copy(alpha: 0.85)!)
        c.text(text, at: origin, size: size, color: Palette.white, bold: true)
    }
}

// MARK: - Drawing helpers

private enum Palette {
    static let white = CGColor(srgbRed: 1, green: 1, blue: 1, alpha: 1)
    static let gray = CGColor(srgbRed: 0.75, green: 0.75, blue: 0.75, alpha: 1)
    static let green = CGColor(srgbRed: 0.2, green: 0.9, blue: 0.4, alpha: 1)
    static let red = CGColor(srgbRed: 1, green: 0.25, blue: 0.2, alpha: 1)
    static let orange = CGColor(srgbRed: 1, green: 0.6, blue: 0.1, alpha: 1)
    static let cyan = CGColor(srgbRed: 0.2, green: 0.8, blue: 1, alpha: 1)
    static let yellow = CGColor(srgbRed: 1, green: 0.9, blue: 0.2, alpha: 1)
    static let panel = CGColor(srgbRed: 0, green: 0, blue: 0, alpha: 0.6)
}

private extension CGPoint {
    func offset(x dx: CGFloat, y dy: CGFloat) -> CGPoint { CGPoint(x: x + dx, y: y + dy) }
}

/// Wraps a bottom-left-origin bitmap context with top-left-origin helpers.
private struct Canvas {
    let context: CGContext
    let width: CGFloat
    let height: CGFloat
    let font: (CGFloat, Bool) -> CTFont

    var body: CGFloat { height * 0.016 }
    var small: CGFloat { height * 0.012 }

    /// Point2 (y down, x scaled by aspect) to top-left pixel coordinates.
    func point(_ p: Point2) -> CGPoint { CGPoint(x: p.x * height, y: p.y * height) }

    /// Top-left pixel coordinates to the context's bottom-left space.
    private func flip(_ p: CGPoint) -> CGPoint { CGPoint(x: p.x, y: height - p.y) }

    func line(from a: Point2, to b: Point2, color: CGColor, width: CGFloat) {
        context.setStrokeColor(color)
        context.setLineWidth(width)
        context.setLineCap(.round)
        context.setLineDash(phase: 0, lengths: [])
        context.move(to: flip(point(a)))
        context.addLine(to: flip(point(b)))
        context.strokePath()
    }

    func dashedLine(from a: Point2, to b: Point2, color: CGColor) {
        context.setStrokeColor(color)
        context.setLineWidth(2)
        context.setLineDash(phase: 0, lengths: [10, 8])
        context.move(to: flip(point(a)))
        context.addLine(to: flip(point(b)))
        context.strokePath()
        context.setLineDash(phase: 0, lengths: [])
    }

    func dot(_ p: Point2, radius: CGFloat, color: CGColor) {
        let c = flip(point(p))
        context.setFillColor(color)
        context.fillEllipse(in: CGRect(x: c.x - radius, y: c.y - radius, width: radius * 2, height: radius * 2))
    }

    func ring(_ p: Point2, radius: CGFloat, color: CGColor) {
        let c = flip(point(p))
        context.setStrokeColor(color)
        context.setLineWidth(3)
        context.strokeEllipse(in: CGRect(x: c.x - radius, y: c.y - radius, width: radius * 2, height: radius * 2))
    }

    func fill(_ rect: CGRect, color: CGColor) {
        context.setFillColor(color)
        context.fill(CGRect(x: rect.minX, y: height - rect.maxY, width: rect.width, height: rect.height))
    }

    private func makeLine(_ string: String, size: CGFloat, color: CGColor, bold: Bool) -> CTLine {
        let attributed = NSAttributedString(string: string, attributes: [
            NSAttributedString.Key(kCTFontAttributeName as String): font(size, bold),
            NSAttributedString.Key(kCTForegroundColorAttributeName as String): color,
        ])
        return CTLineCreateWithAttributedString(attributed)
    }

    func textWidth(_ string: String, size: CGFloat, bold: Bool = true) -> CGFloat {
        CGFloat(CTLineGetTypographicBounds(makeLine(string, size: size, color: Palette.white, bold: bold), nil, nil, nil))
    }

    /// Draws text with its top-left corner at `origin` (top-left coordinates).
    func text(_ string: String, at origin: CGPoint, size: CGFloat, color: CGColor, bold: Bool = false) {
        let line = makeLine(string, size: size, color: color, bold: bold)
        var ascent: CGFloat = 0
        CTLineGetTypographicBounds(line, &ascent, nil, nil)
        context.textPosition = CGPoint(x: origin.x, y: height - origin.y - ascent)
        CTLineDraw(line, context)
    }

    func panel(lines: [(String, CGColor)], at origin: CGPoint, size: CGFloat) {
        let lineHeight = size * 1.35
        let width = lines.map { textWidth($0.0, size: size, bold: false) }.max() ?? 0
        fill(CGRect(x: origin.x - 10, y: origin.y - 10, width: width + 20, height: CGFloat(lines.count) * lineHeight + 20), color: Palette.panel)
        for (i, line) in lines.enumerated() {
            text(line.0, at: CGPoint(x: origin.x, y: origin.y + CGFloat(i) * lineHeight), size: size, color: line.1)
        }
    }
}
