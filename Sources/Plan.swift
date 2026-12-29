import CoreGraphics
import Foundation

/// All points and boxes run 0...1 from the top left of the frame as seen: 3:4, or 4:3 when wide.

enum ShotKind: String, CaseIterable {
    // People
    case halfBody, wallLean, lookAway, fullBody, tiltedFull, doorway, fromAbove, closeUp, seated, sitAlone, pair
    case railing, hood, crouch, sitStep
    // Scenes
    case shelves, shopWindow, trainWindow, sign, treat, station, corridor, street, view, mirror
}

/// What the user wants ideas for.
enum GuideMode: Int { case any, pose, scene }

/// A shot worth recreating, measured from the references.
struct Recipe {
    let kind: ShotKind
    let title: String            // "Lean on the wall"
    let pose: String             // One line to say to the person, or a tip for a scene
    let head: CGRect?            // Usual head box, nil for scenes
    let feet: CGPoint?           // Middle of the feet or lowest visible body point
    let lean: Double             // Body angle in degrees, + means the head is to the right of the feet
    let tilt: ClosedRange<Double> // Good camera roll in degrees, either direction
    let look: String             // Name of the best look in Look.all
    var wide = false             // Made for the phone held sideways
}

/// The shot chosen for this background, with the exact spot.
struct Plan {
    let recipe: Recipe
    var head: CGRect?            // Put the head here
    var feet: CGPoint?
    var target: CGRect?          // Scenes: put the subject in this box
}

/// Everything the camera knows about the current view.
struct Reading {
    var luma: [Double]           // Coach.cols * Coach.rows (48 x 64) over the whole picture, 0...255, top row first
    var faces: [CGRect] = []
    var bodies: [CGRect] = []    // Upper bodies
    var salient: [CGRect] = []
    var salientName: String?     // What the biggest salient box holds, such as "palm tree"
    var labels: [String: Double] = [:] // Vision classification: name to confidence
    var roll: Double?            // Camera roll in degrees, 0 = level
    var pitch: Double?           // 0 = level, + = pointing down
    var shake: Double = 0        // 0 = still, 1 = very shaky
    var front = false
    var people = false           // Only poses
    var time: Double = 0         // Seconds, always rising
    var wide = false             // Phone held sideways, frame is 4:3
    var scenes = false           // Only pictures without people
    var solo = false             // Phone is propped up, the person poses alone
}

struct Part {
    let name: String             // One or two words, such as "Head spot"
    let value: Double            // 0...1
}
