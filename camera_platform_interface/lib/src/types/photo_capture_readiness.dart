// Copyright 2013 The Flutter Authors
// Use of this source code is governed by a BSD-style license that can be
// found in the LICENSE file.

// Hauseful patch: whether the camera can start another photo right away.

/// Whether the camera can start capturing another photo right away.
///
/// Mirrors the states of iOS's `AVCapturePhotoOutput.CaptureReadiness`,
/// reported by [CameraPlatform.onPhotoCaptureReadinessChanged]. A photo
/// requested while the camera isn't [ready] still gets taken, but later than
/// requested.
enum PhotoCaptureReadiness {
  /// The capture session isn't running, so no photo can be taken.
  sessionNotRunning,

  /// A photo requested now starts right away.
  ready,

  /// The camera is briefly busy, such as right after a photo was requested.
  notReadyMomentarily,

  /// The camera is waiting for an earlier photo's capture to finish, such as
  /// a flash firing.
  notReadyWaitingForCapture,

  /// The camera is waiting for earlier photos to finish processing before it
  /// can start another one.
  notReadyWaitingForProcessing,
}
