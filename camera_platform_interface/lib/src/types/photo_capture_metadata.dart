// Copyright 2013 The Flutter Authors
// Use of this source code is governed by a BSD-style license that can be
// found in the LICENSE file.

// Hauseful patch: metadata written into a photo at capture, so the app
// doesn't rewrite the file afterwards.

/// Metadata written into one photo when it is taken.
///
/// Used in [CameraPlatform.takePictureWithMetadata].
class PhotoCaptureMetadata {
  /// Creates a [PhotoCaptureMetadata].
  ///
  /// Throws an [ArgumentError] when [rotationDegrees] isn't a multiple of 90,
  /// when only one of [latitude] and [longitude] is given, or when either is
  /// out of range.
  PhotoCaptureMetadata({
    this.rotationDegrees = 0,
    this.latitude,
    this.longitude,
  }) {
    if (rotationDegrees % 90 != 0) {
      throw ArgumentError.value(
        rotationDegrees,
        'rotationDegrees',
        'must be a multiple of 90',
      );
    }
    if ((latitude == null) != (longitude == null)) {
      throw ArgumentError('latitude and longitude must be given together');
    }
    // Written as "not within" so NaN is rejected too.
    if (latitude != null && !(latitude! >= -90 && latitude! <= 90)) {
      throw RangeError.range(latitude!, -90, 90, 'latitude');
    }
    if (longitude != null && !(longitude! >= -180 && longitude! <= 180)) {
      throw RangeError.range(longitude!, -180, 180, 'longitude');
    }
  }

  /// Degrees, clockwise and possibly negative, added to the EXIF orientation
  /// the camera writes.
  ///
  /// The EXIF orientations 1, 6, 3 and 8 stand for 0, 90, 180 and 270 degrees;
  /// any other value counts as 0. The sum is written back as one of those four.
  final int rotationDegrees;

  /// The latitude written into the photo's GPS metadata, in degrees.
  final double? latitude;

  /// The longitude written into the photo's GPS metadata, in degrees.
  final double? longitude;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is PhotoCaptureMetadata &&
          rotationDegrees == other.rotationDegrees &&
          latitude == other.latitude &&
          longitude == other.longitude;

  @override
  int get hashCode => Object.hash(rotationDegrees, latitude, longitude);

  @override
  String toString() =>
      'PhotoCaptureMetadata{rotationDegrees: $rotationDegrees, '
      'latitude: $latitude, longitude: $longitude}';
}
