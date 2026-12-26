// Optional macOS interoperability oracle, never part of the application.
// Inputs are restricted to the synthetic fixtures checked into this repository.
import Foundation
import ImageIO
import AVFoundation

enum VerificationError: Error { case identifier, export, input }

let fixtures = URL(fileURLWithPath: "fixtures", isDirectory: true)
let expected = "01900000-0000-4100-8000-000000000001"

func checkImage(_ url: URL, dimensions: (Int,Int)? = nil) throws {
    guard let source = CGImageSourceCreateWithURL(url as CFURL, nil),
          let fields = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [String:Any],
          let maker = fields[kCGImagePropertyMakerAppleDictionary as String] as? [String:Any],
          maker["17"] as? String == expected else {
        throw VerificationError.identifier
    }
    if let (width,height) = dimensions {
        guard let image = CGImageSourceCreateImageAtIndex(source, 0, nil),
              image.width == width, image.height == height else {
            throw VerificationError.input
        }
    }
}

func movieIdentifier(_ url: URL) async throws -> String? {
    let asset = AVURLAsset(url: url)
    let items = try await asset.loadMetadata(for: .quickTimeMetadata)
    let matches = AVMetadataItem.metadataItems(from: items, filteredByIdentifier: .quickTimeMetadataContentIdentifier)
    guard matches.count <= 1 else { throw VerificationError.identifier }
    return try await matches.first?.load(.stringValue)
}

func exportMovie(_ source: URL, to destination: URL) async throws {
    guard let session = AVAssetExportSession(asset: AVURLAsset(url: source), presetName: AVAssetExportPresetPassthrough) else {
        throw VerificationError.export
    }
    let item = AVMutableMetadataItem()
    item.identifier = .quickTimeMetadataContentIdentifier
    item.value = expected as NSString
    item.dataType = kCMMetadataBaseDataType_UTF8 as String
    session.metadata = [item]
    try await session.export(to: destination, as: .mov)
}

do {
    try checkImage(fixtures.appendingPathComponent("original/IMG_001.JPG"))
    try checkImage(fixtures.appendingPathComponent("formats/synthetic.heic"))
    try checkImage(fixtures.appendingPathComponent("grid/synthetic-grid.heic"), dimensions: (1600,1080))
    print("ImageIO confirmed the identifier and 1600 × 1080 image dimensions of the tiled HEIC.")
    guard try await movieIdentifier(fixtures.appendingPathComponent("formats/avfoundation.MOV")) == expected else {
        throw VerificationError.identifier
    }
    let source = fixtures.appendingPathComponent("original/IMG_001.MOV")
    if let nested = try await movieIdentifier(source) {
        guard nested == expected else { throw VerificationError.identifier }
        print("AVFoundation exposed the nested fixture key.")
    } else {
        print("AVFoundation did not expose the nested fixture key on this OS.")
    }
    guard CommandLine.arguments.count == 2 else { throw VerificationError.input }
    let output = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
    let exported = output.appendingPathComponent("direct.MOV")
    try await exportMovie(source, to: exported)
    guard try await movieIdentifier(exported) == expected else { throw VerificationError.identifier }
    print("ImageIO and AVFoundation confirmed the JPEG, HEIC and exported MOV identifiers.")
} catch {
    print("Apple framework fixture check failed.")
    exit(1)
}
