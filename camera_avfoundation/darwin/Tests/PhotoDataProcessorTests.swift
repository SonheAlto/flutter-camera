// Copyright 2013 The Flutter Authors
// Use of this source code is governed by a BSD-style license that can be
// found in the LICENSE file.

// Hauseful patch: photo capture options.

import AVFoundation
import ImageIO
import XCTest

@testable import camera_avfoundation

final class PhotoDataProcessorTests: XCTestCase {
  private func options(
    maxLongSide: Int? = nil, jpegQuality: Int = 90, rotationDegrees: Int = 0,
    latitude: Double? = nil, longitude: Double? = nil
  ) -> PhotoCaptureOptions {
    PhotoCaptureOptions(
      maxLongSide: maxLongSide, jpegQuality: jpegQuality, rotationDegrees: rotationDegrees,
      latitude: latitude, longitude: longitude)
  }

  /// A JPEG of `width` by `height` pixels.
  private func makeJPEG(width: Int, height: Int) -> Data {
    let context = CGContext(
      data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
      space: CGColorSpaceCreateDeviceRGB(),
      bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
    context.setFillColor(red: 0.2, green: 0.6, blue: 0.4, alpha: 1)
    context.fill(CGRect(x: 0, y: 0, width: width, height: height))
    let output = NSMutableData()
    let destination = CGImageDestinationCreateWithData(
      output as CFMutableData, "public.jpeg" as CFString, 1, nil)!
    CGImageDestinationAddImage(destination, context.makeImage()!, nil)
    XCTAssertTrue(CGImageDestinationFinalize(destination))
    return output as Data
  }

  private func properties(of data: Data) -> [String: Any] {
    let source = CGImageSourceCreateWithData(data as CFData, nil)!
    return CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as! [String: Any]
  }

  // MARK: - orientationWithRotation

  func testOrientationWithRotation_addsTheRotationToTheExifOrientation() {
    XCTAssertEqual(PhotoDataProcessor.orientationWithRotation(1, rotationDegrees: 0), 1)
    XCTAssertEqual(PhotoDataProcessor.orientationWithRotation(1, rotationDegrees: 90), 6)
    XCTAssertEqual(PhotoDataProcessor.orientationWithRotation(6, rotationDegrees: 90), 3)
    XCTAssertEqual(PhotoDataProcessor.orientationWithRotation(3, rotationDegrees: 90), 8)
    XCTAssertEqual(PhotoDataProcessor.orientationWithRotation(8, rotationDegrees: 90), 1)
    XCTAssertEqual(PhotoDataProcessor.orientationWithRotation(6, rotationDegrees: -90), 1)
    XCTAssertEqual(PhotoDataProcessor.orientationWithRotation(1, rotationDegrees: -90), 8)
    XCTAssertEqual(PhotoDataProcessor.orientationWithRotation(6, rotationDegrees: 360), 6)
    XCTAssertEqual(PhotoDataProcessor.orientationWithRotation(1, rotationDegrees: -540), 3)
  }

  func testOrientationWithRotation_countsMirroredOrientationsAsNoRotation() {
    XCTAssertEqual(PhotoDataProcessor.orientationWithRotation(2, rotationDegrees: 90), 6)
    XCTAssertEqual(PhotoDataProcessor.orientationWithRotation(5, rotationDegrees: 180), 3)
    XCTAssertEqual(PhotoDataProcessor.orientationWithRotation(0, rotationDegrees: 0), 1)
  }

  // MARK: - metadataApplying

  func testMetadataApplying_turnsTheTopLevelOrientationAndTheTIFFOne() {
    let metadata: [String: Any] = [
      kCGImagePropertyOrientation as String: 6,
      kCGImagePropertyTIFFDictionary as String: [kCGImagePropertyTIFFOrientation as String: 6],
    ]

    let result = PhotoDataProcessor.metadataApplying(
      options(rotationDegrees: 90), to: metadata)

    XCTAssertEqual(result[kCGImagePropertyOrientation as String] as? Int, 3)
    let tiff = result[kCGImagePropertyTIFFDictionary as String] as? [String: Any]
    XCTAssertEqual(tiff?[kCGImagePropertyTIFFOrientation as String] as? Int, 3)
  }

  func testMetadataApplying_readsTheTIFFOrientationWhenTheTopLevelOneIsMissing() {
    let metadata: [String: Any] = [
      kCGImagePropertyTIFFDictionary as String: [kCGImagePropertyTIFFOrientation as String: 8]
    ]

    let result = PhotoDataProcessor.metadataApplying(
      options(rotationDegrees: 90), to: metadata)

    XCTAssertEqual(result[kCGImagePropertyOrientation as String] as? Int, 1)
  }

  func testMetadataApplying_startsFromNoRotationWithoutAnyOrientation() {
    let result = PhotoDataProcessor.metadataApplying(options(rotationDegrees: 90), to: [:])

    XCTAssertEqual(result[kCGImagePropertyOrientation as String] as? Int, 6)
    XCTAssertNil(result[kCGImagePropertyGPSDictionary as String])
  }

  func testMetadataApplying_writesTheLocationWithItsReferences() {
    let south = PhotoDataProcessor.metadataApplying(
      options(latitude: -23.5, longitude: -46.6), to: [:])
    let southGPS = south[kCGImagePropertyGPSDictionary as String] as? [String: Any]
    XCTAssertEqual(southGPS?[kCGImagePropertyGPSLatitude as String] as? Double, 23.5)
    XCTAssertEqual(southGPS?[kCGImagePropertyGPSLatitudeRef as String] as? String, "S")
    XCTAssertEqual(southGPS?[kCGImagePropertyGPSLongitude as String] as? Double, 46.6)
    XCTAssertEqual(southGPS?[kCGImagePropertyGPSLongitudeRef as String] as? String, "W")

    let north = PhotoDataProcessor.metadataApplying(
      options(latitude: 48.8, longitude: 2.3), to: [:])
    let northGPS = north[kCGImagePropertyGPSDictionary as String] as? [String: Any]
    XCTAssertEqual(northGPS?[kCGImagePropertyGPSLatitudeRef as String] as? String, "N")
    XCTAssertEqual(northGPS?[kCGImagePropertyGPSLongitudeRef as String] as? String, "E")
  }

  // MARK: - scaledJPEGData

  func testScaledJPEGData_scalesTheLongestSideAndKeepsTheMetadata() throws {
    let metadata = PhotoDataProcessor.metadataApplying(
      options(rotationDegrees: 90, latitude: -23.5, longitude: -46.6), to: [:])

    let data = PhotoDataProcessor.scaledJPEGData(
      from: makeJPEG(width: 400, height: 300), maxLongSide: 100, jpegQuality: 90,
      metadata: metadata)

    let result = properties(of: try XCTUnwrap(data))
    XCTAssertEqual(result[kCGImagePropertyPixelWidth as String] as? Int, 100)
    XCTAssertEqual(result[kCGImagePropertyPixelHeight as String] as? Int, 75)
    XCTAssertEqual(result[kCGImagePropertyOrientation as String] as? Int, 6)
    let gps = result[kCGImagePropertyGPSDictionary as String] as? [String: Any]
    XCTAssertEqual(gps?[kCGImagePropertyGPSLatitudeRef as String] as? String, "S")
  }

  func testScaledJPEGData_usesTheJPEGQuality() throws {
    let original = makeJPEG(width: 400, height: 300)

    let low = try XCTUnwrap(
      PhotoDataProcessor.scaledJPEGData(
        from: original, maxLongSide: 200, jpegQuality: 10, metadata: [:]))
    let high = try XCTUnwrap(
      PhotoDataProcessor.scaledJPEGData(
        from: original, maxLongSide: 200, jpegQuality: 100, metadata: [:]))

    XCTAssertLessThan(low.count, high.count)
  }

  func testScaledJPEGData_returnsNilForDataThatIsNotAnImage() {
    XCTAssertNil(
      PhotoDataProcessor.scaledJPEGData(
        from: Data([1, 2, 3]), maxLongSide: 100, jpegQuality: 90, metadata: [:]))
  }

  // MARK: - fileData

  func testFileData_replacesTheMetadataOfAPhotoWithinTheLongestSide() {
    let replaced = Data([9])
    var receivedMetadata: [String: Any]?

    let data = PhotoDataProcessor.fileData(
      options: options(maxLongSide: 1920, rotationDegrees: 90),
      metadata: [kCGImagePropertyOrientation as String: 1],
      dimensions: CMVideoDimensions(width: 1920, height: 1440),
      originalData: {
        XCTFail("A photo within the longest side isn't scaled.")
        return nil
      },
      dataReplacingMetadata: { metadata in
        receivedMetadata = metadata
        return replaced
      })

    XCTAssertEqual(data, replaced)
    XCTAssertEqual(receivedMetadata?[kCGImagePropertyOrientation as String] as? Int, 6)
  }

  func testFileData_scalesAPhotoLargerThanTheLongestSide() throws {
    let data = PhotoDataProcessor.fileData(
      options: options(maxLongSide: 100),
      metadata: [:],
      dimensions: CMVideoDimensions(width: 400, height: 300),
      originalData: { self.makeJPEG(width: 400, height: 300) },
      dataReplacingMetadata: { _ in
        XCTFail("A scaled photo doesn't need its metadata replaced.")
        return nil
      })

    let result = properties(of: try XCTUnwrap(data))
    XCTAssertEqual(result[kCGImagePropertyPixelWidth as String] as? Int, 100)
  }

  func testFileData_keepsThePhotoUnscaledWhenScalingFails() {
    let replaced = Data([9])

    let data = PhotoDataProcessor.fileData(
      options: options(maxLongSide: 100),
      metadata: [:],
      dimensions: CMVideoDimensions(width: 400, height: 300),
      originalData: { Data([1, 2, 3]) },
      dataReplacingMetadata: { _ in replaced })

    XCTAssertEqual(data, replaced)
  }

  func testFileData_reencodesWithTheMetadataWhenItCannotBeReplacedInPlace() throws {
    let data = PhotoDataProcessor.fileData(
      options: options(rotationDegrees: 90, latitude: -23.5, longitude: -46.6),
      metadata: [kCGImagePropertyOrientation as String: 1],
      dimensions: CMVideoDimensions(width: 400, height: 300),
      originalData: { self.makeJPEG(width: 400, height: 300) },
      dataReplacingMetadata: { _ in nil })

    let result = properties(of: try XCTUnwrap(data))
    XCTAssertEqual(result[kCGImagePropertyPixelWidth as String] as? Int, 400)
    XCTAssertEqual(result[kCGImagePropertyOrientation as String] as? Int, 6)
    let gps = result[kCGImagePropertyGPSDictionary as String] as? [String: Any]
    XCTAssertEqual(gps?[kCGImagePropertyGPSLatitudeRef as String] as? String, "S")
  }

  func testFileData_fallsBackToTheOriginalDataWhenNothingElseWorks() {
    let original = Data([1, 2, 3])

    let data = PhotoDataProcessor.fileData(
      options: options(),
      metadata: [:],
      dimensions: CMVideoDimensions(width: 400, height: 300),
      originalData: { original },
      dataReplacingMetadata: { _ in nil })

    XCTAssertEqual(data, original)
  }

  func testFileData_isNilWhenThePhotoHasNoData() {
    let data = PhotoDataProcessor.fileData(
      options: options(),
      metadata: [:],
      dimensions: CMVideoDimensions(width: 400, height: 300),
      originalData: { nil },
      dataReplacingMetadata: { _ in nil })

    XCTAssertNil(data)
  }
}
