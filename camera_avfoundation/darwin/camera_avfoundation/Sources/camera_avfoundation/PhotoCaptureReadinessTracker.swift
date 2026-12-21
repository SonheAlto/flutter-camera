// Copyright 2013 The Flutter Authors
// Use of this source code is governed by a BSD-style license that can be
// found in the LICENSE file.

import AVFoundation

// Hauseful patch: reports whether the photo output can start another photo right away.

/// Tracks the photo output's readiness to start another photo and reports each change.
protocol PhotoCaptureReadinessTracker: AnyObject {
  /// Tells the tracker a photo is about to be requested with `settings`. Call it right before
  /// `capturePhoto(with:delegate:)`, with the same settings.
  func startTrackingCaptureRequest(using settings: AVCapturePhotoSettings)
}

/// Builds the readiness tracker of `photoOutput`, which reports the current readiness and each
/// change to `onChange`, or returns nil when the OS can't report readiness (before iOS 17).
typealias PhotoCaptureReadinessTrackerFactory = (
  _ photoOutput: AVCapturePhotoOutput,
  _ onChange: @escaping (PlatformPhotoCaptureReadiness) -> Void
) -> PhotoCaptureReadinessTracker?

/// The default `PhotoCaptureReadinessTrackerFactory`: AVFoundation's readiness coordinator on
/// iOS 17+, nothing before.
func makeDefaultPhotoCaptureReadinessTracker(
  photoOutput: AVCapturePhotoOutput,
  onChange: @escaping (PlatformPhotoCaptureReadiness) -> Void
) -> PhotoCaptureReadinessTracker? {
  if #available(iOS 17.0, *) {
    return CoordinatorPhotoCaptureReadinessTracker(photoOutput: photoOutput, onChange: onChange)
  }
  return nil
}

/// A `PhotoCaptureReadinessTracker` backed by `AVCapturePhotoOutputReadinessCoordinator`.
@available(iOS 17.0, *)
final class CoordinatorPhotoCaptureReadinessTracker: NSObject, PhotoCaptureReadinessTracker,
  AVCapturePhotoOutputReadinessCoordinatorDelegate
{
  private let coordinator: AVCapturePhotoOutputReadinessCoordinator
  private let onChange: (PlatformPhotoCaptureReadiness) -> Void

  init(
    photoOutput: AVCapturePhotoOutput,
    onChange: @escaping (PlatformPhotoCaptureReadiness) -> Void
  ) {
    coordinator = AVCapturePhotoOutputReadinessCoordinator(photoOutput: photoOutput)
    self.onChange = onChange
    super.init()
    coordinator.delegate = self
    onChange(Self.platformReadiness(coordinator.captureReadiness))
  }

  func startTrackingCaptureRequest(using settings: AVCapturePhotoSettings) {
    coordinator.startTrackingCaptureRequest(using: settings)
  }

  func readinessCoordinator(
    _ coordinator: AVCapturePhotoOutputReadinessCoordinator,
    captureReadinessDidChange captureReadiness: AVCapturePhotoOutput.CaptureReadiness
  ) {
    onChange(Self.platformReadiness(captureReadiness))
  }

  static func platformReadiness(
    _ readiness: AVCapturePhotoOutput.CaptureReadiness
  ) -> PlatformPhotoCaptureReadiness {
    switch readiness {
    case .sessionNotRunning:
      return .sessionNotRunning
    case .ready:
      return .ready
    case .notReadyMomentarily:
      return .notReadyMomentarily
    case .notReadyWaitingForCapture:
      return .notReadyWaitingForCapture
    case .notReadyWaitingForProcessing:
      return .notReadyWaitingForProcessing
    @unknown default:
      return .notReadyMomentarily
    }
  }
}
