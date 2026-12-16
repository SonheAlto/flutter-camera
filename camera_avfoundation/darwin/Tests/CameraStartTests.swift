// Copyright 2013 The Flutter Authors
// Use of this source code is governed by a BSD-style license that can be
// found in the LICENSE file.

import AVFoundation
import XCTest

@testable import camera_avfoundation

/// Includes test cases related to the `start` method of the Camera class.
final class CameraStartTests: XCTestCase {
  func testStart_setsMaxPhotoDimensionsToTheLargestSupportedByTheActiveFormat() throws {
    guard #available(iOS 16.0, *) else {
      throw XCTSkip("maxPhotoDimensions requires iOS 16.")
    }

    let activeFormatMock = MockCaptureDeviceFormat()
    activeFormatMock.supportedMaxPhotoDimensions = [
      CMVideoDimensions(width: 1920, height: 1080),
      CMVideoDimensions(width: 4032, height: 3024),
      CMVideoDimensions(width: 3264, height: 2448),
    ]
    let captureDeviceMock = MockCaptureDevice()
    captureDeviceMock.activeFormatStub = { activeFormatMock }

    let configuration = CameraTestUtils.createTestCameraConfiguration()
    configuration.videoCaptureDeviceFactory = { _ in captureDeviceMock }
    let cam = CameraTestUtils.createTestCamera(configuration)

    let mockOutput = MockCapturePhotoOutput()
    cam.capturePhotoOutput = mockOutput

    cam.start()

    XCTAssertEqual(mockOutput.maxPhotoDimensions.width, 4032)
    XCTAssertEqual(mockOutput.maxPhotoDimensions.height, 3024)
  }

  // Hauseful patch: enables non-lossy responsive capture on iOS 17+ when supported.
  func testStart_enablesResponsiveCaptureWhenSupported() throws {
    guard #available(iOS 17.0, *) else {
      throw XCTSkip("isResponsiveCaptureEnabled requires iOS 17.")
    }

    let configuration = CameraTestUtils.createTestCameraConfiguration()
    let cam = CameraTestUtils.createTestCamera(configuration)

    let mockOutput = MockCapturePhotoOutput()
    mockOutput.isResponsiveCaptureSupported = true
    cam.capturePhotoOutput = mockOutput

    cam.start()

    XCTAssertTrue(mockOutput.isResponsiveCaptureEnabled)
  }

  func testStart_leavesResponsiveCaptureDisabledWhenUnsupported() throws {
    guard #available(iOS 17.0, *) else {
      throw XCTSkip("isResponsiveCaptureEnabled requires iOS 17.")
    }

    let configuration = CameraTestUtils.createTestCameraConfiguration()
    let cam = CameraTestUtils.createTestCamera(configuration)

    let mockOutput = MockCapturePhotoOutput()
    mockOutput.isResponsiveCaptureSupported = false
    mockOutput.isResponsiveCaptureEnabled = true
    cam.capturePhotoOutput = mockOutput

    cam.start()

    XCTAssertFalse(mockOutput.isResponsiveCaptureEnabled)
  }

  // Hauseful patch: switching cameras while recording keeps responsive capture.
  func testSetDescriptionWhileRecording_enablesResponsiveCaptureWhenSupported() throws {
    guard #available(iOS 17.0, *) else {
      throw XCTSkip("isResponsiveCaptureEnabled requires iOS 17.")
    }

    let cam = CameraTestUtils.createCameraWithCaptureSessionQueue(DispatchQueue(label: "testing"))
    cam.startVideoRecording(completion: { _ in }, messengerForStreaming: nil)

    let mockOutput = MockCapturePhotoOutput()
    mockOutput.isResponsiveCaptureSupported = true
    cam.capturePhotoOutput = mockOutput

    var results: [Result<Void, any Error>] = []
    cam.setDescriptionWhileRecording("other_camera") { results.append($0) }

    XCTAssertEqual(results.count, 1)
    XCTAssertNoThrow(try results.first?.get())
    XCTAssertTrue(mockOutput.isResponsiveCaptureEnabled)
  }

  // Hauseful patch: photo capture readiness.
  func testStart_startsReadinessTrackingOnceAndReportsReadinessOnMainQueue() {
    final class SpyCameraEventApi: CameraEventApi {
      var onReadiness: ((PlatformPhotoCaptureReadiness) -> Void)?
      override func photoCaptureReadinessChanged(
        readiness readinessArg: PlatformPhotoCaptureReadiness,
        completion: @escaping (Result<Void, PigeonError>) -> Void
      ) {
        XCTAssertTrue(Thread.isMainThread)
        onReadiness?(readinessArg)
        completion(.success(()))
      }
    }

    let configuration = CameraTestUtils.createTestCameraConfiguration()
    var factoryCalls = 0
    var trackedOutput: AVCapturePhotoOutput?
    var reportReadiness: ((PlatformPhotoCaptureReadiness) -> Void)?
    configuration.photoCaptureReadinessTrackerFactory = { output, onChange in
      factoryCalls += 1
      trackedOutput = output
      reportReadiness = onChange
      return MockPhotoCaptureReadinessTracker()
    }
    let cam = CameraTestUtils.createTestCamera(configuration)
    let mockOutput = MockCapturePhotoOutput()
    cam.capturePhotoOutput = mockOutput

    let reported = expectation(description: "Readiness reaches dartAPI on the main queue.")
    let spyDartApi = SpyCameraEventApi(
      binaryMessenger: MockFlutterBinaryMessenger(), messageChannelSuffix: "1")
    spyDartApi.onReadiness = { readiness in
      XCTAssertEqual(readiness, .notReadyWaitingForProcessing)
      reported.fulfill()
    }
    cam.dartAPI = spyDartApi

    cam.start()
    cam.start()

    XCTAssertEqual(factoryCalls, 1)
    XCTAssertTrue(trackedOutput === mockOutput.avOutput)
    DispatchQueue.global().async {
      reportReadiness?(.notReadyWaitingForProcessing)
    }
    waitForExpectations(timeout: 30, handler: nil)
  }
}
