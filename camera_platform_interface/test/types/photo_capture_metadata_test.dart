// Copyright 2013 The Flutter Authors
// Use of this source code is governed by a BSD-style license that can be
// found in the LICENSE file.

// Hauseful patch: photo capture options.

import 'package:camera_platform_interface/camera_platform_interface.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('defaults to no rotation and no location', () {
    final metadata = PhotoCaptureMetadata();

    expect(metadata.rotationDegrees, 0);
    expect(metadata.latitude, isNull);
    expect(metadata.longitude, isNull);
  });

  test('keeps the given values, negative rotations included', () {
    final metadata = PhotoCaptureMetadata(
      rotationDegrees: -90,
      latitude: -23.5,
      longitude: -46.6,
    );

    expect(metadata.rotationDegrees, -90);
    expect(metadata.latitude, -23.5);
    expect(metadata.longitude, -46.6);
  });

  test('accepts coordinates at the edges of their range', () {
    expect(
      () => PhotoCaptureMetadata(latitude: 90, longitude: -180),
      returnsNormally,
    );
    expect(
      () => PhotoCaptureMetadata(latitude: -90, longitude: 180),
      returnsNormally,
    );
  });

  test('throws ArgumentError for a rotation that is not a multiple of 90', () {
    expect(
      () => PhotoCaptureMetadata(rotationDegrees: 45),
      throwsArgumentError,
    );
  });

  test('throws ArgumentError when only one coordinate is given', () {
    expect(() => PhotoCaptureMetadata(latitude: 1), throwsArgumentError);
    expect(() => PhotoCaptureMetadata(longitude: 1), throwsArgumentError);
  });

  test('throws ArgumentError for an out of range coordinate', () {
    expect(
      () => PhotoCaptureMetadata(latitude: 90.1, longitude: 0),
      throwsArgumentError,
    );
    expect(
      () => PhotoCaptureMetadata(latitude: 0, longitude: -180.1),
      throwsArgumentError,
    );
    expect(
      () => PhotoCaptureMetadata(latitude: double.nan, longitude: 0),
      throwsArgumentError,
    );
    expect(
      () => PhotoCaptureMetadata(latitude: 0, longitude: double.nan),
      throwsArgumentError,
    );
  });

  test('equality and hashCode follow the values', () {
    final a = PhotoCaptureMetadata(
      rotationDegrees: 90,
      latitude: 1,
      longitude: 2,
    );
    final b = PhotoCaptureMetadata(
      rotationDegrees: 90,
      latitude: 1,
      longitude: 2,
    );
    final c = PhotoCaptureMetadata(
      rotationDegrees: 180,
      latitude: 1,
      longitude: 2,
    );

    expect(a, b);
    expect(a.hashCode, b.hashCode);
    expect(a, isNot(c));
  });
}
