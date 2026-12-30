import Foundation
// Lets the choosing and scoring code run on Linux, where Apple's frameworks are missing
enum Coach { static let cols = 48, rows = 64 }
class VNGenerateImageFeaturePrintRequest { var revision = 1, imageCropAndScaleOption = Crop.scaleFill, results: [VNFeaturePrintObservation]?; enum Crop { case scaleFill } }
class VNFeaturePrintObservation { enum Element { case float }; var elementType = Element.float, elementCount = 0, data = Data() }
let VNGenerateImageFeaturePrintRequestRevision1 = 1
