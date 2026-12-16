// Copyright 2013 The Flutter Authors
// Use of this source code is governed by a BSD-style license that can be
// found in the LICENSE file.

import AVFoundation
import Flutter
import Foundation

/// The completion handler block for save photo operations.
/// Can be called from either main queue or IO queue.
/// If success, `path` will be present and `error` will be nil. Otherwise, `path` will be nil and
/// `error` will be present.
/// path - the path for successfully saved photo file.
/// error - photo capture error or IO error.
typealias SavePhotoDelegateCompletionHandler = (String?, Error?) -> Void

/// Delegate object that handles photo capture results.
class SavePhotoDelegate: NSObject, AVCapturePhotoCaptureDelegate {
  /// The file path for the captured photo.
  private let path: String

  /// The queue on which captured photos are written to disk.
  private let ioQueue: DispatchQueue

  /// The completion handler block for capture and save photo operations.
  let completionHandler: SavePhotoDelegateCompletionHandler

  /// Hauseful patch: size, quality and metadata applied to the photo before
  /// it is written; nil writes the camera's data as is.
  private let options: PhotoCaptureOptions?

  /// Hauseful patch: called once AVFoundation finishes capturing the photo on
  /// the sensor (`didCapturePhotoFor`), before post-processing and disk I/O.
  private let onPhotoCaptured: (() -> Void)?

  /// The path for captured photo file.
  /// Exposed for unit tests to verify the captured photo file path.
  var filePath: String {
    path
  }

  /// Initialize a photo capture delegate.
  /// path - the path for captured photo file.
  /// ioQueue - the queue on which captured photos are written to disk.
  /// completionHandler - The completion handler block for save photo operations. Can
  /// be called from either main queue or IO queue.
  init(
    path: String,
    ioQueue: DispatchQueue,
    options: PhotoCaptureOptions? = nil,
    onPhotoCaptured: (() -> Void)? = nil,
    completionHandler: @escaping SavePhotoDelegateCompletionHandler
  ) {
    self.path = path
    self.ioQueue = ioQueue
    self.options = options
    self.onPhotoCaptured = onPhotoCaptured
    self.completionHandler = completionHandler
    super.init()
  }

  /// Handler to write captured photo data into a file.
  /// - Parameters:
  ///   - error: The capture error
  ///   - photoDataProvider: A closure that provides photo data
  func handlePhotoCaptureResult(
    error: Error?,
    photoDataProvider: @escaping () -> WritableData?
  ) {
    if let error = error {
      completionHandler(nil, error)
      return
    }

    ioQueue.async { [weak self] in
      guard let strongSelf = self else { return }

      do {
        // Hauseful patch: no data is a failure, rather than reporting a path
        // where nothing was written.
        guard let data = photoDataProvider() else {
          throw NSError(
            domain: NSCocoaErrorDomain, code: NSFileWriteUnknownError,
            userInfo: [NSLocalizedDescriptionKey: "The captured photo has no data to write."])
        }
        try data.writeToPath(strongSelf.path, options: .atomic)
        strongSelf.completionHandler(strongSelf.path, nil)
      } catch {
        strongSelf.completionHandler(nil, error)
      }
    }
  }

  // Hauseful patch: notify the caller once sensor capture finishes
  // (`didCapturePhotoFor`), before photo processing and atomic disk write.
  func handleDidCapturePhoto() {
    onPhotoCaptured?()
  }

  func photoOutput(
    _ output: AVCapturePhotoOutput,
    didCapturePhotoFor resolvedSettings: AVCaptureResolvedPhotoSettings
  ) {
    handleDidCapturePhoto()
  }

  func photoOutput(
    _ output: AVCapturePhotoOutput,
    didFinishProcessingPhoto photo: AVCapturePhoto,
    error: Error?
  ) {
    // Hauseful patch: with options, the photo is made final in memory (on the
    // IO queue) before it is written.
    let options = self.options
    handlePhotoCaptureResult(error: error) {
      if let options = options {
        return PhotoDataProcessor.fileData(for: photo, options: options)
      }
      return photo.fileDataRepresentation()
    }
  }
}
