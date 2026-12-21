// Copyright 2013 The Flutter Authors
// Use of this source code is governed by a BSD-style license that can be
// found in the LICENSE file.

// Hauseful patch: photo capture options.

import 'package:camera_platform_interface/camera_platform_interface.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('defaults to no size limit, JPEG quality 90, and ZSL disabled', () {
    final settings = PhotoOutputSettings();

    expect(settings.maxLongSide, isNull);
    expect(settings.jpegQuality, 90);
    expect(settings.preferZeroShutterLag, isFalse);
    expect(PhotoOutputSettings.defaultJpegQuality, 90);
  });

  test('keeps the given values', () {
    final settings = PhotoOutputSettings(
      maxLongSide: 1400,
      jpegQuality: 75,
      preferZeroShutterLag: true,
    );

    expect(settings.maxLongSide, 1400);
    expect(settings.jpegQuality, 75);
    expect(settings.preferZeroShutterLag, isTrue);
  });

  test('accepts JPEG quality at both ends of 1 to 100', () {
    expect(PhotoOutputSettings(jpegQuality: 1).jpegQuality, 1);
    expect(PhotoOutputSettings(jpegQuality: 100).jpegQuality, 100);
  });

  test('throws ArgumentError for an out of range value', () {
    expect(() => PhotoOutputSettings(maxLongSide: 0), throwsArgumentError);
    expect(() => PhotoOutputSettings(maxLongSide: -1), throwsArgumentError);
    expect(() => PhotoOutputSettings(jpegQuality: 0), throwsArgumentError);
    expect(() => PhotoOutputSettings(jpegQuality: 101), throwsArgumentError);
  });

  test('equality and hashCode follow the values', () {
    final a = PhotoOutputSettings(maxLongSide: 1920, jpegQuality: 90);
    final b = PhotoOutputSettings(maxLongSide: 1920);
    final c = PhotoOutputSettings(maxLongSide: 1400);
    final d = PhotoOutputSettings(
      maxLongSide: 1920,
      preferZeroShutterLag: true,
    );

    expect(a, b);
    expect(a.hashCode, b.hashCode);
    expect(a, isNot(c));
    expect(a, isNot(d));
  });
}
