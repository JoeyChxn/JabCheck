import CoreVideo
import Foundation
import Vision

/// Runs Apple's on-device body pose model on camera frames.
struct PoseDetector: Sendable {
    /// Joints below this confidence are treated as not visible.
    var minimumConfidence: Float = 0.3

    private static let jointNames: [Joint: VNHumanBodyPoseObservation.JointName] = [
        .nose: .nose,
        .leftShoulder: .leftShoulder, .rightShoulder: .rightShoulder,
        .leftElbow: .leftElbow, .rightElbow: .rightElbow,
        .leftWrist: .leftWrist, .rightWrist: .rightWrist,
        .leftHip: .leftHip, .rightHip: .rightHip,
        .leftKnee: .leftKnee, .rightKnee: .rightKnee,
        .leftAnkle: .leftAnkle, .rightAnkle: .rightAnkle,
    ]

    /// Detects the most prominent person in the frame.
    ///
    /// Returned points use `Point2` space: y down from the top, x scaled by
    /// the frame's aspect ratio.
    func detect(in pixelBuffer: CVPixelBuffer, timestamp: TimeInterval) -> PoseFrame? {
        let request = VNDetectHumanBodyPoseRequest()
        let handler = VNImageRequestHandler(cvPixelBuffer: pixelBuffer, orientation: .up)
        do {
            try handler.perform([request])
        } catch {
            return nil
        }
        guard let observation = request.results?.max(by: { $0.confidence < $1.confidence }),
              let points = try? observation.recognizedPoints(.all)
        else { return nil }

        let width = Double(CVPixelBufferGetWidth(pixelBuffer))
        let height = Double(CVPixelBufferGetHeight(pixelBuffer))
        let aspect = height > 0 ? width / height : 1

        var frame = PoseFrame(timestamp: timestamp, joints: [:])
        for (joint, name) in Self.jointNames {
            guard let point = points[name], point.confidence > 0 else { continue }
            // Vision's origin is bottom-left; flip to top-left.
            let location = Point2(x: Double(point.location.x) * aspect, y: 1 - Double(point.location.y))
            frame.confidence[joint] = Double(point.confidence)
            if point.confidence >= minimumConfidence {
                frame.joints[joint] = location
            } else {
                frame.rejected[joint] = location
            }
        }
        return frame
    }
}
