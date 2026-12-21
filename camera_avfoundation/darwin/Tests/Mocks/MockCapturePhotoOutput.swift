// Copyright 2013 The Flutter Authors
// Use of this source code is governed by a BSD-style license that can be
// found in the LICENSE file.

import AVFoundation

@testable import camera_avfoundation

/// Mock implementation of `CapturePhotoOutput` protocol which allows injecting a custom
/// implementation.
final class MockCapturePhotoOutput: NSObject, CapturePhotoOutput {
  var avOutput = AVCapturePhotoOutput()
  var availablePhotoCodecTypes: [AVVideoCodecType] = []
  var isHighResolutionCaptureEnabled = false
  var maxPhotoDimensions = CMVideoDimensions()
  var isResponsiveCaptureSupported = false
  var isResponsiveCaptureEnabled = false
  var supportedFlashModes: [AVCaptureDevice.FlashMode] = []

  // Stub that is called when the corresponding public method is called.
  var capturePhotoWithSettingsStub:
    ((_ settings: AVCapturePhotoSettings, _ delegate: AVCapturePhotoCaptureDelegate) -> Void)?

  // Stub that is called when the corresponding public method is called.
  var connectionWithMediaTypeStub: ((_ mediaType: AVMediaType) -> CaptureConnection?)?

  func capturePhoto(with settings: AVCapturePhotoSettings, delegate: AVCapturePhotoCaptureDelegate)
  {
    capturePhotoWithSettingsStub?(settings, delegate)
  }

  func connection(with mediaType: AVMediaType) -> CaptureConnection? {
    return connectionWithMediaTypeStub?(mediaType)
  }
}

// Hauseful patch: kept next to the photo output it tracks, so the example's test target needs no
// new file.
/// Mock implementation of `PhotoCaptureReadinessTracker` that records the requests it is told of.
final class MockPhotoCaptureReadinessTracker: PhotoCaptureReadinessTracker {
  private(set) var trackedSettingsIDs: [Int64] = []

  func startTrackingCaptureRequest(using settings: AVCapturePhotoSettings) {
    trackedSettingsIDs.append(settings.uniqueID)
  }
}
