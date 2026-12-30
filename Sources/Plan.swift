import CoreGraphics
import Foundation

/// All points and boxes run 0...1 from the top left of the frame as seen: 3:4, or 4:3 when wide.

enum ShotKind: String, CaseIterable {
    // People
    case halfBody, lookAway, wallLean, railing, sitStep, hood, closeUp, fullBody, crouch, pair
    // Pictures without people
    case treat, sign, shopWindow, trainWindow, corridor, mirror, vending, lantern, detail
    case shelves, station, street, view, crosswalk
}

/// What the user wants ideas for.
enum GuideMode: Int { case any, pose, scene }

struct Recipe {
    let kind: ShotKind
    let title: String
    let say: String              // The one sentence: "Put the food in the box"
    let pose: String             // People only: what the person does
    let box: CGRect?             // Stays still. Nil: the subject fills the whole picture
    let head: CGRect?            // People only: a head of the right size in its usual place
    let look: String             // Name of the usual look in Look.all
    let words: [String]          // People only: Vision labels of a fitting place. Things are in Evidence
    var wide = false
}

struct Plan {
    let recipe: Recipe
    var head: CGRect?            // Set for people
}

/// One thing the camera can name, and where it is.
struct Found {
    var name: String
    var box: CGRect
    var confidence: Double
}

/// Everything the camera knows about the current view.
struct Reading {
    var luma: [Double]           // Coach.cols * Coach.rows (48 x 64) over the whole picture, 0...255, top row first
    var faces: [CGRect] = []
    var bodies: [CGRect] = []    // Upper bodies
    var salient: [CGRect] = []
    var labels: [String: Double] = [:] // Vision classification: name to confidence
    var inBox: [String: Double]? // The same, for only what is inside the box on screen. Nil: not looked at yet
    var fits: [ShotKind: Double]? // The trained classifier's view. Nil: use the rules in Evidence
    var boxFits: [ShotKind: Double]? // The same for only the inside of the box
    var things: [Found] = []     // From the object detector
    var texts: [CGRect] = []     // Writing
    var roll: Double?
    var pitch: Double?
    var shake: Double = 0        // 0 = still, 1 = very shaky
    var front = false
    var people = false           // Only poses
    var time: Double = 0         // Seconds, always rising
    var wide = false             // Phone held sideways, frame is 4:3
    var scenes = false           // Only pictures without people
    var solo = false             // Phone is propped up, the person poses alone
}

struct Part {
    let name: String
    let value: Double            // 0...1
}
