import SwiftUI

/// A circular 0-100 form score.
struct ScoreRing: View {
    let score: Int
    var size: CGFloat = 160

    private var color: Color {
        switch score {
        case 80...: .green
        case 60..<80: .yellow
        default: .red
        }
    }

    var body: some View {
        ZStack {
            Circle().stroke(.quaternary, lineWidth: size / 12)
            Circle()
                .trim(from: 0, to: CGFloat(score) / 100)
                .stroke(color, style: StrokeStyle(lineWidth: size / 12, lineCap: .round))
                .rotationEffect(.degrees(-90))
            VStack(spacing: 0) {
                Text("\(score)")
                    .font(.system(size: size / 3, weight: .black, design: .rounded))
                Text("FORM").font(.system(size: size / 12, weight: .bold)).foregroundStyle(.secondary)
            }
        }
        .frame(width: size, height: size)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Form score \(score) out of 100")
    }
}
