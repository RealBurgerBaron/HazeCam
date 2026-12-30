import Foundation
// Only the shapes of Apple's calls that Sense.swift uses, to catch typing mistakes without a Mac
struct MLModelMetadataKey: Hashable { let s: String; static let creatorDefinedKey = MLModelMetadataKey(s: "c") }
class MLModelDescription { var metadata: [MLModelMetadataKey: Any] = [:] }
class MLModel { var modelDescription = MLModelDescription(); init(contentsOf: URL) throws {}; class func compileModel(at: URL) throws -> URL { at } }
class VNCoreMLModel { init(for: MLModel) throws {} }
enum VNImageCropAndScaleOption { case centerCrop, scaleFit, scaleFill }
class VNObservation {}
class VNClassificationObservation: VNObservation { var identifier = "", confidence: Float = 0 }
class VNCoreMLRequest { init(model: VNCoreMLModel) {}; var imageCropAndScaleOption = VNImageCropAndScaleOption.centerCrop, regionOfInterest = CGRect.zero, results: [VNObservation]? }
enum Finder { static func flip(_ b: CGRect) -> CGRect { b } }
