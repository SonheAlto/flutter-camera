// Copyright 2013 The Flutter Authors
// Use of this source code is governed by a BSD-style license that can be
// found in the LICENSE file.

// Hauseful patch: how photos come out of the camera, so the app doesn't have
// to shrink or re-encode them after capture.

/// How still photos are produced.
///
/// Used in [CameraPlatform.setPhotoOutputSettings].
class PhotoOutputSettings {
  /// Creates a [PhotoOutputSettings].
  ///
  /// Throws an [ArgumentError] when [maxLongSide] isn't greater than zero or
  /// [jpegQuality] isn't between 1 and 100.
  PhotoOutputSettings({
    this.maxLongSide,
    this.jpegQuality = defaultJpegQuality,
    this.preferZeroShutterLag = false,
  }) {
    if (maxLongSide != null && maxLongSide! <= 0) {
      throw ArgumentError.value(
        maxLongSide,
        'maxLongSide',
        'must be null or greater than zero',
      );
    }
    RangeError.checkValueInInterval(jpegQuality, 1, 100, 'jpegQuality');
  }

  /// The JPEG quality used when none is given, the same on every platform.
  static const int defaultJpegQuality = 90;

  /// The largest side, in pixels, a photo may have.
  ///
  /// A photo whose longer side is larger comes out scaled down to it, keeping
  /// its aspect ratio. Android picks the photo size at the source, so the
  /// photo may come out somewhat smaller than this (or, on a camera with no
  /// size that small, the smallest larger one); iOS scales the captured photo
  /// before it is written. Null keeps the size the preset gives.
  final int? maxLongSide;

  /// The JPEG quality photos are encoded at, from 1 (lowest) to 100 (highest).
  final int jpegQuality;

  /// Hauseful patch: requests Zero-Shutter-Lag (`CAPTURE_MODE_ZERO_SHUTTER_LAG`)
  /// on Android CameraX when supported by the camera, falling back to
  /// `CAPTURE_MODE_MINIMIZE_LATENCY` otherwise.
  ///
  /// Defaults to `false` so CameraX preserves upstream defaults unless the
  /// caller explicitly opts in; ignored on iOS.
  final bool preferZeroShutterLag;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is PhotoOutputSettings &&
          maxLongSide == other.maxLongSide &&
          jpegQuality == other.jpegQuality &&
          preferZeroShutterLag == other.preferZeroShutterLag;

  @override
  int get hashCode => Object.hash(maxLongSide, jpegQuality, preferZeroShutterLag);

  @override
  String toString() =>
      'PhotoOutputSettings{maxLongSide: $maxLongSide, jpegQuality: $jpegQuality, preferZeroShutterLag: $preferZeroShutterLag}';
}
