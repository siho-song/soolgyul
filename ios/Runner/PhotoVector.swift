import CoreGraphics
import CoreML
import Foundation

/// The picture model's name, as the server names the model its catalog
/// photos were read with (CATALOG_PHOTO_MODEL in
/// supabase/functions/_shared/label_find/photo_alike.ts).
let pictureModelName = "siglip2-base-patch16-224"

/// The side of the square the picture model looks at, in pixels.
private let pictureSide = 224

/// The picture model (SigLIP 2 base, patch 16, 224 px, its image half, with
/// 8-bit weight tables): a bottle's photo in, 768 numbers out, which the
/// server compares with the same model's numbers of every catalog photo
/// (tools/catalog/photo_vectors.py makes those). A photo is prepared here
/// as it is there, so the two compare. The model's file is made by
/// tools/catalog/picture_model_coreml.py and sits in the app as
/// PhotoModel/siglip2-base-patch16-224.mlmodelc.
@available(iOS 16.0, macOS 13.0, *)
final class PictureModel {
  /// The model in the app; `nil` in an app built without its file, where
  /// bottles are found by their label's words alone.
  static let shared: PictureModel? = Bundle.main.url(
    forResource: pictureModelName, withExtension: "mlmodelc", subdirectory: "PhotoModel"
  ).flatMap(PictureModel.init(compiledAt:))

  private static let aheadOnce: Void = DispatchQueue.global(qos: .utility).async { _ = shared }

  /// Loads the model before a photo needs it, off the caller's thread: the
  /// first loading takes longer than reading a photo.
  static func loadAhead() { aheadOnce }

  private let model: MLModel
  private let outputName: String
  private let lock = NSLock()

  /// The model compiled at [url], a .mlmodelc folder; `nil` when it cannot
  /// be loaded.
  init?(compiledAt url: URL) {
    let configuration = MLModelConfiguration()
    // The neural engine, or the processor where there is none. With the
    // graphics chip allowed, the simulator answers all zeros.
    configuration.computeUnits = .cpuAndNeuralEngine
    guard let model = try? MLModel(contentsOf: url, configuration: configuration),
      let outputName = model.modelDescription.outputDescriptionsByName.keys.first
    else { return nil }
    self.model = model
    self.outputName = outputName
  }

  /// [photo] as the model reads it ([vector(pixels:width:height:bytesPerPixel:)]).
  func vector(of photo: CGImage) -> Data? {
    let width = photo.width
    let height = photo.height
    var pixels = [UInt8](repeating: 0, count: width * height * 4)
    let drawn = pixels.withUnsafeMutableBytes { bytes -> Bool in
      guard
        let context = CGContext(
          data: bytes.baseAddress, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
          space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)
      else { return false }
      context.interpolationQuality = .none
      context.draw(photo, in: CGRect(x: 0, y: 0, width: width, height: height))
      return true
    }
    return drawn ? vector(pixels: pixels, width: width, height: height, bytesPerPixel: 4) : nil
  }

  /// The photo held in [pixels] ([width] x [height], [bytesPerPixel] bytes
  /// a pixel beginning red, green, blue) as the model reads it: 768 numbers
  /// of length one, four bytes each, low byte first. `nil` when the model
  /// could not be run.
  func vector(pixels: [UInt8], width: Int, height: Int, bytesPerPixel: Int) -> Data? {
    let values = pictureModelInput(pixels: pixels, width: width, height: height, bytesPerPixel: bytesPerPixel)
    let side = NSNumber(value: pictureSide)
    guard let input = try? MLMultiArray(shape: [1, 3, side, side], dataType: .float32) else { return nil }
    values.withUnsafeBytes { source in
      input.withUnsafeMutableBytes { bytes, _ in bytes.copyMemory(from: source) }
    }
    lock.lock()
    defer { lock.unlock() }
    guard let asked = try? MLDictionaryFeatureProvider(dictionary: ["pixels": input]),
      let answer = try? model.prediction(from: asked),
      let numbers = answer.featureValue(for: outputName)?.multiArrayValue
    else { return nil }
    let vector = (0..<numbers.count).map { numbers[$0].floatValue }
    let length = vector.reduce(0) { $0 + $1 * $1 }.squareRoot()
    guard length > 0, length.isFinite else { return nil }
    return vector.map { $0 / length }.withUnsafeBufferPointer { Data(buffer: $0) }
  }
}

/// [pixels] squashed to the model's square and laid out as it takes them:
/// the red, green and blue planes, each value from -1 to 1. The squash is
/// Pillow's bilinear resize, which the catalog's photos were squashed with:
/// a pixel made from several weighs them by a triangle as wide as the
/// shrink, and the height is shrunk first when it shrinks by more than
/// twice what the width does.
func pictureModelInput(pixels: [UInt8], width: Int, height: Int, bytesPerPixel: Int) -> [Float] {
  var rgb = [UInt8](repeating: 0, count: width * height * 3)
  pixels.withUnsafeBufferPointer { source in
    rgb.withUnsafeMutableBufferPointer { target in
      let from = source.baseAddress!
      let to = target.baseAddress!
      for pixel in 0..<(width * height) {
        to[pixel * 3] = from[pixel * bytesPerPixel]
        to[pixel * 3 + 1] = from[pixel * bytesPerPixel + 1]
        to[pixel * 3 + 2] = from[pixel * bytesPerPixel + 2]
      }
    }
  }
  let downFirst = height > pictureSide && height - pictureSide > 2 * (width - pictureSide)
  let square =
    downFirst
    ? resizedAcross(resizedDown(rgb, width: width, height: height), width: width, height: pictureSide)
    : resizedDown(resizedAcross(rgb, width: width, height: height), width: pictureSide, height: height)
  let plane = pictureSide * pictureSide
  var input = [Float](repeating: 0, count: 3 * plane)
  square.withUnsafeBufferPointer { source in
    input.withUnsafeMutableBufferPointer { target in
      let from = source.baseAddress!
      let to = target.baseAddress!
      for pixel in 0..<plane {
        to[pixel] = Float(from[pixel * 3]) / 127.5 - 1
        to[plane + pixel] = Float(from[pixel * 3 + 1]) / 127.5 - 1
        to[2 * plane + pixel] = Float(from[pixel * 3 + 2]) / 127.5 - 1
      }
    }
  }
  return input
}

// The two passes below walk bare pointers: through array subscripts a build
// that is not optimised spends a second on one photo.

/// [rgb], [width] x [height] at three bytes a pixel, with every row made
/// the model's width.
private func resizedAcross(_ rgb: [UInt8], width: Int, height: Int) -> [UInt8] {
  let made = resizeWeights(from: width, to: pictureSide)
  var out = [UInt8](repeating: 0, count: height * pictureSide * 3)
  rgb.withUnsafeBufferPointer { source in
    out.withUnsafeMutableBufferPointer { target in
      let from = source.baseAddress!
      let to = target.baseAddress!
      for x in 0..<pictureSide {
        made[x].weights.withUnsafeBufferPointer { weights in
          let weight = weights.baseAddress!
          for y in 0..<height {
            let start = from + (y * width + made[x].first) * 3
            for channel in 0..<3 {
              var sum: Float = 0
              for step in 0..<weights.count {
                sum += weight[step] * Float(start[step * 3 + channel])
              }
              to[(y * pictureSide + x) * 3 + channel] = UInt8(max(0, min(255, sum.rounded())))
            }
          }
        }
      }
    }
  }
  return out
}

/// [rgb], [width] x [height] at three bytes a pixel, with every column made
/// the model's height.
private func resizedDown(_ rgb: [UInt8], width: Int, height: Int) -> [UInt8] {
  let made = resizeWeights(from: height, to: pictureSide)
  let row = width * 3
  var out = [UInt8](repeating: 0, count: pictureSide * row)
  rgb.withUnsafeBufferPointer { source in
    out.withUnsafeMutableBufferPointer { target in
      let from = source.baseAddress!
      let to = target.baseAddress!
      for y in 0..<pictureSide {
        made[y].weights.withUnsafeBufferPointer { weights in
          let weight = weights.baseAddress!
          let start = from + made[y].first * row
          // A row's bytes are weighed alike, whichever colour each holds.
          for byte in 0..<row {
            var sum: Float = 0
            for step in 0..<weights.count {
              sum += weight[step] * Float(start[step * row + byte])
            }
            to[y * row + byte] = UInt8(max(0, min(255, sum.rounded())))
          }
        }
      }
    }
  }
  return out
}

/// For each of [outSize] pixels made from a line of [inSize]: the first
/// pixel it is made from and each one's weight, as Pillow's bilinear resize
/// weighs them.
private func resizeWeights(from inSize: Int, to outSize: Int) -> [(first: Int, weights: [Float])] {
  let scale = Double(inSize) / Double(outSize)
  let reach = max(scale, 1)
  return (0..<outSize).map { out in
    let center = (Double(out) + 0.5) * scale
    let first = max(0, Int(center - reach + 0.5))
    let last = min(inSize, Int(center + reach + 0.5))
    let weights = (first..<last).map { max(0, 1 - abs((Double($0) - center + 0.5) / reach)) }
    let total = weights.reduce(0, +)
    return (first, weights.map { Float(total == 0 ? $0 : $0 / total) })
  }
}
