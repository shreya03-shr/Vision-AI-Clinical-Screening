import Foundation

// MARK: - Test Data Models

struct TestResults: Hashable, Codable {
    var acuityLevelsOD: Int = 0 // Right
    var acuityLevelsOS: Int = 0 // Left
    var contrastGrade: String = "A"
    var nearVisionScore: String = "N6"
    var acuityLevelsReached: Int = 0 // Global/combined
    var contrastLevelsReached: Int = 0
    var nearLevelsReached: Int = 0
    var amslerGrade: String = "Normal"
    var gazeStabilityScore: Double = 0.0
}

enum TestingEye: String, CaseIterable {
    case right = "Right Eye (OD)"
    case left = "Left Eye (OS)"
    case none = "Select Eye"
}

struct EyeTestPhase {
    let display: String   // What to show on screen
    let expect: String    // Expected keyword for voice
    let level: String     // Clinical label e.g. "20/40"
}

struct EyeTest {
    let id: String
    let title: String
    let subtitle: String
    let targetDistanceCm: Double
    let toleranceCm: Double
    let phases: [EyeTestPhase]
    let icon: String
    let accentColor: String // "cyan", "purple", "emerald"
}

// MARK: - Test Configuration

let allTests: [EyeTest] = [
    EyeTest(
        id: "ACUITY",
        title: "Visual Acuity",
        subtitle: "Standard Snellen Chart",
        targetDistanceCm: 35,
        toleranceCm: 12,
        phases: [
            EyeTestPhase(display: "E", expect: "e", level: "20/70"),
            EyeTestPhase(display: "F P", expect: "fp", level: "20/55"),
            EyeTestPhase(display: "T O Z", expect: "toz", level: "20/40"),
            EyeTestPhase(display: "L P E D", expect: "lped", level: "20/25"),
        ],
        icon: "eye",
        accentColor: "cyan"
    ),
    EyeTest(
        id: "CONTRAST",
        title: "Contrast Sensitivity",
        subtitle: "Low-Contrast Letter Detection",
        targetDistanceCm: 35,
        toleranceCm: 12,
        phases: [
            EyeTestPhase(display: "C", expect: "c", level: "Grade A"),
            EyeTestPhase(display: "O", expect: "o", level: "Grade B"),
            EyeTestPhase(display: "V", expect: "v", level: "Grade C"),
            EyeTestPhase(display: "K", expect: "k", level: "Grade D"),
        ],
        icon: "sun.max",
        accentColor: "purple"
    ),
    EyeTest(
        id: "NEAR_VISION",
        title: "Near Vision",
        subtitle: "Reading Distance Test",
        targetDistanceCm: 35,
        toleranceCm: 12,
        phases: [
            EyeTestPhase(display: "The quick brown fox.", expect: "fox", level: "N8"),
            EyeTestPhase(display: "A journey of a thousand miles.", expect: "journey", level: "N6"),
            EyeTestPhase(display: "To be or not to be.", expect: "question", level: "N5"),
        ],
        icon: "book.pages",
        accentColor: "emerald"
    ),
    EyeTest(
        id: "AMSLER",
        title: "Amsler Grid",
        subtitle: "Macular Function Test",
        targetDistanceCm: 35,
        toleranceCm: 12,
        phases: [
            EyeTestPhase(display: "GRID", expect: "normal", level: "Macular Screen"),
        ],
        icon: "square.grid.3x3",
        accentColor: "orange"
    ),
]
