import SwiftUI

/// Draws the detected skeleton over an aspect-filled camera preview.
struct SkeletonOverlay: View {
    let pose: PoseFrame?
    /// Camera frame size in pixels.
    let frameSize: CGSize
    var color: Color = .green

    private static let bones: [(Joint, Joint)] = [
        (.leftShoulder, .rightShoulder), (.leftHip, .rightHip),
        (.leftShoulder, .leftElbow), (.leftElbow, .leftWrist),
        (.rightShoulder, .rightElbow), (.rightElbow, .rightWrist),
        (.leftShoulder, .leftHip), (.rightShoulder, .rightHip),
        (.leftHip, .leftKnee), (.leftKnee, .leftAnkle),
        (.rightHip, .rightKnee), (.rightKnee, .rightAnkle),
    ]

    var body: some View {
        Canvas { context, size in
            guard let pose, frameSize.width > 0, frameSize.height > 0 else { return }
            // Match AVLayerVideoGravity.resizeAspectFill.
            let scale = max(size.width / frameSize.width, size.height / frameSize.height)
            let drawn = CGSize(width: frameSize.width * scale, height: frameSize.height * scale)
            let origin = CGPoint(x: (size.width - drawn.width) / 2, y: (size.height - drawn.height) / 2)
            let aspect = frameSize.width / frameSize.height

            func screen(_ joint: Joint) -> CGPoint? {
                guard let p = pose[joint] else { return nil }
                return CGPoint(x: origin.x + p.x / aspect * drawn.width, y: origin.y + p.y * drawn.height)
            }

            var path = Path()
            for (a, b) in Self.bones {
                if let p = screen(a), let q = screen(b) {
                    path.move(to: p)
                    path.addLine(to: q)
                }
            }
            context.stroke(path, with: .color(color.opacity(0.8)), style: StrokeStyle(lineWidth: 4, lineCap: .round))
            for joint in Joint.allCases {
                if let p = screen(joint) {
                    context.fill(Path(ellipseIn: CGRect(x: p.x - 5, y: p.y - 5, width: 10, height: 10)), with: .color(.white))
                }
            }
        }
        .allowsHitTesting(false)
    }
}
