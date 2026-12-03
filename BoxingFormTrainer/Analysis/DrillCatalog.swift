import Foundation

/// Drills the app can analyze.
///
/// Raw values must match `DRILLS` in the CDK project
/// (boxing-form-trainer-cdk/lambda/shared/drills.ts).
enum Drill: String, CaseIterable, Identifiable, Codable, Sendable {
    case stanceGuard = "STANCE_GUARD"
    case jab = "JAB"
    case oneTwo = "ONE_TWO"

    var id: String { rawValue }

    var title: String {
        switch self {
        case .stanceGuard: "Stance & Guard"
        case .jab: "Jab"
        case .oneTwo: "1-2 (Jab, Cross)"
        }
    }

    var subtitle: String {
        switch self {
        case .stanceGuard: "Hold your stance with your hands up. The base for everything else."
        case .jab: "Snap the lead hand out and straight back to your chin."
        case .oneTwo: "Jab, then turn the rear hip and throw the cross."
        }
    }

    var symbol: String {
        switch self {
        case .stanceGuard: "figure.stand"
        case .jab: "figure.boxing"
        case .oneTwo: "figure.martial.arts"
        }
    }

    /// Length of one round of this drill.
    var roundSeconds: Int {
        switch self {
        case .stanceGuard: 30
        case .jab, .oneTwo: 60
        }
    }

    /// Whether punches are counted and scored in this drill.
    var countsPunches: Bool { self != .stanceGuard }

    /// Steps shown before the round starts.
    var instructions: [String] {
        let setup = [
            "Prop your phone at waist height, 2 to 3 metres away.",
            "Stand side-on to the camera so it sees your profile.",
            "Make sure your whole body, head to feet, is in the frame.",
        ]
        switch self {
        case .stanceGuard:
            return setup + ["Hold your stance and guard. Shift your weight, but keep your hands up."]
        case .jab:
            return setup + ["Throw relaxed jabs at your own pace. Quality over speed."]
        case .oneTwo:
            return setup + ["Throw 1-2 combinations at your own pace. Reset to guard after each one."]
        }
    }
}

/// Mistakes the analyzer can detect.
///
/// Raw values must match `FAULTS` in the CDK project.
enum FaultCode: String, CaseIterable, Identifiable, Codable, Sendable {
    case handsLow = "HANDS_LOW"
    case rearHandDrop = "REAR_HAND_DROP"
    case noFullExtension = "NO_FULL_EXTENSION"
    case slowRetraction = "SLOW_RETRACTION"
    case lowReturn = "LOW_RETURN"
    case overreaching = "OVERREACHING"
    case stanceTooNarrow = "STANCE_TOO_NARROW"
    case stanceTooWide = "STANCE_TOO_WIDE"
    case lockedKnees = "LOCKED_KNEES"

    var id: String { rawValue }

    var title: String {
        switch self {
        case .handsLow: "Hands dropping"
        case .rearHandDrop: "Guard hand leaving your chin"
        case .noFullExtension: "Short punches"
        case .slowRetraction: "Slow to bring it back"
        case .lowReturn: "Hand returning low"
        case .overreaching: "Leaning over your front foot"
        case .stanceTooNarrow: "Stance too narrow"
        case .stanceTooWide: "Stance too wide"
        case .lockedKnees: "Straight legs"
        }
    }

    /// Short phrase spoken and shown during the drill.
    var cue: String {
        switch self {
        case .handsLow: "Hands up"
        case .rearHandDrop: "Glove on your chin"
        case .noFullExtension: "Reach all the way"
        case .slowRetraction: "Snap it back"
        case .lowReturn: "Come back high"
        case .overreaching: "Stay over your feet"
        case .stanceTooNarrow: "Widen your stance"
        case .stanceTooWide: "Shorten your stance"
        case .lockedKnees: "Bend your knees"
        }
    }

    /// Why it matters and how to fix it, shown on the results screen.
    var fix: String {
        switch self {
        case .handsLow:
            "Low hands leave your chin open. Keep both gloves at cheek height between punches; touch your cheekbones to check."
        case .rearHandDrop:
            "When one hand punches, the other has to stay glued to your chin. Press the rear glove lightly against your cheek as you jab."
        case .noFullExtension:
            "Let the arm straighten fully (without locking the elbow hard) and turn the fist over at the end so the punch lands with reach."
        case .slowRetraction:
            "The punch is only half done at full extension. Bring the hand back along the same line at least as fast as it went out."
        case .lowReturn:
            "Dropping the hand on the way back is when counters land. Retrace the punch's path straight back to your chin."
        case .overreaching:
            "Your head drifting past your front knee costs balance and puts your chin forward. Step in to close distance instead of leaning."
        case .stanceTooNarrow:
            "A narrow stance is easy to push off balance. Feet about shoulder-width apart, lead foot forward, rear heel slightly up."
        case .stanceTooWide:
            "An overly wide stance makes you slow to move. Shorten it until you can step forward and back without lunging."
        case .lockedKnees:
            "Straight legs make you stiff and slow. Keep a slight bend so you can push off and absorb shots."
        }
    }
}

/// Metric names sent to the backend. Must match `METRICS` in the CDK project.
enum MetricName: String, CaseIterable, Codable, Sendable {
    /// Fist height above the shoulder line, in torso lengths. Replaced the
    /// old `guardHeight` (wrist and nose based, a different scale).
    case fistHeight
    case extensionAngle
    case retractionMs
    case stanceWidth
    case kneeAngle
    case punchesPerMinute
}

/// How the boxer stands. Matches `STANCES` in the CDK project.
enum Stance: String, CaseIterable, Identifiable, Codable, Sendable {
    case orthodox = "ORTHODOX"
    case southpaw = "SOUTHPAW"

    var id: String { rawValue }
    var title: String { self == .orthodox ? "Orthodox (left foot forward)" : "Southpaw (right foot forward)" }
}

/// Training experience. Matches `EXPERIENCE_LEVELS` in the CDK project.
enum ExperienceLevel: String, CaseIterable, Identifiable, Codable, Sendable {
    case brandNew = "BRAND_NEW"
    case underSixMonths = "UNDER_6_MONTHS"
    case overSixMonths = "OVER_6_MONTHS"

    var id: String { rawValue }

    var title: String {
        switch self {
        case .brandNew: "Brand new"
        case .underSixMonths: "Under 6 months"
        case .overSixMonths: "Over 6 months"
        }
    }
}
