import Foundation
import ImageIO
import Vision

// On a Mac: Vision itself must give the same answers as the layer-by-layer reading on Linux. Usage: folder with Scenes.mlmodelc, a picture, expected numbers
let sense = Sense(folder: URL(fileURLWithPath: CommandLine.arguments[1]))
let source = CGImageSourceCreateWithURL(URL(fileURLWithPath: CommandLine.arguments[2]) as CFURL, nil)!, picture = CGImageSourceCreateImageAtIndex(source, 0, nil)!
let want = try! JSONDecoder().decode([String: Double].self, from: Data(contentsOf: URL(fileURLWithPath: CommandLine.arguments[3])))
guard let r = sense.request() else { print("BAD no scene network"); exit(1) }
let began = Date()
try! VNImageRequestHandler(cgImage: picture, options: [:]).perform([r])
print("took", Int(Date().timeIntervalSince(began) * 1000), "ms on this Mac")
var worst = 0.0
for case let o as VNClassificationObservation in (r.results as [Any]?) ?? [] { worst = max(worst, abs(Double(o.confidence) - (want[o.identifier] ?? 9))) }
print(worst < 0.08 ? "ok " : "BAD", "Vision against Linux, largest difference", worst, sense.fits(r) ?? [:])
