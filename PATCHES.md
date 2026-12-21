# What this fork changes

Everything in this repository is the official Flutter `camera` plugin code, unchanged, except for the changes listed here. This is the full list: 37 files across 3 packages (including generated Pigeon code and tests), 2225 added lines, 42 replaced.

| Package | Upstream version |
|---|---|
| `camera_platform_interface` | 2.13.0 |
| `camera_android_camerax` | 0.7.2 |
| `camera_avfoundation` | 0.10.3+1 |

Every change in the code is marked with a `Hauseful patch` comment, so this works to find them:

```bash
grep -rn "Hauseful patch" --include='*.dart' --include='*.swift' --include='*.java' --include='*.kt' --include='*.kts' --include='*.yaml' .
```

To see the exact diff against the official code, compare the two branches. `upstream` holds the untouched pub.dev releases; `main` has our changes on top.

```bash
git diff upstream main -- camera_platform_interface camera_android_camerax camera_avfoundation
```

## In short

1. **Three new 4:3 resolution presets:** `high4x3`, `veryHigh4x3` and `ultraHigh4x3`. The official plugin has no 4:3 option below `max`.
2. **4:3 video on Android**, for those presets.
3. **iOS picks a full-detail 4:3 camera format** for them, skipping the soft "binned" ones.
4. **Android preview stabilization** (Android 13+) offered as a second stabilization level.
5. **Android honors the video bitrate** passed in `MediaSettings.videoBitrate`.
6. **Photo capture options:** a photo can come out of the camera already final, with a largest side, a JPEG quality, an orientation and a GPS position, written to disk once.
7. **Photo capture readiness on iOS 17+:** an app can tell when the camera can start another photo right away (section 6).
8. **Photo capture readiness on Android, emulated:** the same signal from CameraX's capture start, which also runs `onPhotoCaptured` earlier (section 7).
9. **A cancelled Camera2 options change is answered as done on Android** (section 8), like `CameraControl`'s own calls.

Nothing else is changed: focus, zoom, flash and every other behavior are the official code. `takePicture` works as before, except that on Android it shares the photo output settings of change 6 (see there).

## 1. The new presets: `camera_platform_interface`

The official `ResolutionPreset` has `low`, `medium`, `high` (16:9), `veryHigh` (16:9), `ultraHigh` (16:9) and `max`. We add three values:

| New value | 16:9 counterpart | Target size |
|---|---|---|
| `high4x3` | `high` | ~1280×960 |
| `veryHigh4x3` | `veryHigh` | ~1920×1440 |
| `ultraHigh4x3` | `ultraHigh` | ~3264×2448 (8 MP, the pixel count of 4K) |

| File | Change |
|---|---|
| `lib/src/types/resolution_preset.dart` | The three enum values, with doc comments. |
| `lib/src/method_channel/method_channel_camera.dart` | `_serializeResolutionPreset` returns `'high4x3'`, `'veryHigh4x3'` and `'ultraHigh4x3'` for them. Without this, the switch wouldn't compile. |

These sizes are targets. Each platform picks the closest size the device has, and nothing is resized after capture.

## 2. Android: `camera_android_camerax`

For the changes below, one file changed, `lib/src/android_camera_camerax.dart`, in Dart only. The photo capture options (section 4) also touch Java, the Pigeon files and Gradle.

**Photos: the preset's size, at a 4:3 aspect ratio** (`_getResolutionSelectorFromPreset`)
- Official: `high` asks CameraX for 1280×720 with a 16:9 aspect ratio strategy.
- Patched: each 4:3 preset asks for its size (1280×960, 1920×1440 or 3264×2448) with `AspectRatio.ratio4To3`, using the same mechanism the official `high` and `low` presets use. CameraX returns the closest 4:3 size the phone lists.
- This selector also drives preview and image analysis, so the preview is 4:3 too.

**Video: 4:3 recording** (`_getQualitySelectorFromPreset` and the `Recorder` setup)
- Official: video quality comes from the preset (`high` → HD, `veryHigh` → FHD, `ultraHigh` → UHD), and the recorder uses CameraX's default 16:9.
- Patched: each 4:3 preset uses its 16:9 counterpart's quality (so HD, FHD and UHD), and the `Recorder` is created with the 4:3 aspect ratio (`_isFourByThreePreset` decides). The video comes out as CameraX's 4:3 size for that quality, e.g. 960×720 for HD.

**Stabilization: Android 13+ preview stabilization as `level2`** (`_getSupportedVideoStabilizationModeMap`)
- Official: of Camera2's stabilization modes, only "on" (value 1) is exposed, as `level1`.
- Patched: Camera2's `PREVIEW_STABILIZATION` (value 2) is also exposed, as `level2`, on phones that list it. It steadies the preview as well as the recording, more strongly than "on".
- Only modes the phone itself lists are exposed, so phones without it are unaffected.

**Video bitrate** (the `Recorder` setup)
- Official 0.7.2: `MediaSettings.videoBitrate` is never passed on, so CameraX uses the bitrate of the phone's own recording profile for the chosen quality.
- Patched: it is passed to the `Recorder` as `targetVideoEncodingBitRate`, the same one-line change the official plugin made in 0.7.5. Without a bitrate, nothing changes. `audioBitrate` is still ignored on Android.

## 3. iOS: `camera_avfoundation`

**Choosing the camera format** (`DefaultCamera.swift`)

On iOS, the official presets set an `AVCaptureSession` preset, such as `.hd1280x720`, which are all 16:9. Our presets pick a camera format directly instead:

- **`setCaptureSessionPreset`:** for a 4:3 preset, it picks a format with `smallestFourByThreeFormat`, uses `sessionPreset = .inputPriority` (the same way the official `max` does) and sets the format as the camera's active one. Photos and video then come out at that format's own size.
- **`fourByThreeTarget(for:)`:** the smallest size each preset accepts, and which 16:9 preset to fall back to.

  | Preset | Smallest size accepted | Falls back to |
  |---|---|---|
  | `high4x3` | 1280×960 | `high` |
  | `veryHigh4x3` | 1920×1440 | `veryHigh` |
  | `ultraHigh4x3` | 3264×2448 | `ultraHigh` |

- **`smallestFourByThreeFormat`:** from the camera's formats it keeps those that are exactly 4:3, at least the minimum size, and **not binned** (binned formats merge sensor pixels and look soft, e.g. 1440×1080 on the iPhone 17 main camera). From those it picks the one with the fewest pixels, preferring the same pixel format subtype as the current one. It skips the compressed `btp2` format the Flutter engine can't use, as the official code does.
- **Fallback:** if no format qualifies, the camera uses the 16:9 counterpart instead, so it keeps working.
- **Frame rate:** when a frame rate is set, the official startup code locks the camera device before applying the preset, then sets the frame duration. `setCaptureSessionPreset` takes a `deviceIsLocked` flag, and the 4:3 branch skips its own lock/unlock when the caller already holds the lock. Locking twice could release the device early, before the frame duration is set. The format search for the frame rate only considers formats of the same size, so it never swaps in a binned one.

**Generated files** (`Messages.swift`, `lib/src/messages.g.dart`, `pigeons/messages.dart`, plus the mapping in `lib/src/avfoundation_camera.dart`)
- `PlatformResolutionPreset` gets the three new values (`high4x3 = 6`, `veryHigh4x3 = 7`, `ultraHigh4x3 = 8`), and `_pigeonResolutionPreset` maps the Dart presets to them.
- `Messages.swift` and `messages.g.dart` are generated from `pigeons/messages.dart`. All three were edited by hand to match, so running Pigeon again produces the same code.

## 4. Photo capture options (all three packages)

An app that takes hundreds of photos in a row shouldn't have to read each one back, rewrite its metadata and re-encode it. These options make the camera write the photo once, already final.

**API** (`camera_platform_interface`):
- `PhotoOutputSettings(maxLongSide, jpegQuality)` and `CameraPlatform.setPhotoOutputSettings`: how photos are produced. `jpegQuality` defaults to 90 on both platforms. The settings belong to the plugin, not to a camera: they last until the next call, across cameras being disposed and created, and until the first call photos follow `PhotoOutputSettings()`. Call it before creating the camera:
  - Android reads them when a camera is created (it picks the photo size then), so a change reaches only later cameras. Plain `takePicture` follows them too, because it shares the camera's single `ImageCapture`.
  - iOS reads them at each `takePictureWithMetadata`. Plain `takePicture` keeps its own image format (HEIF included) and `setJpegImageQuality`.
- `PhotoCaptureMetadata(rotationDegrees, latitude, longitude)` and `CameraPlatform.takePictureWithMetadata(cameraId, metadata)`: takes a photo with that metadata written into it. It is always a JPEG.
- Both types check their values when created, in release builds too, and throw an `ArgumentError` for a `maxLongSide` of zero or less, a `jpegQuality` outside 1–100, a rotation that isn't a multiple of 90, only one of latitude and longitude, or a coordinate out of range or NaN.
- Orientation rule: `rotationDegrees` (clockwise, possibly negative) is added to the EXIF orientation the camera wrote. The orientations 1, 6, 3 and 8 stand for 0, 90, 180 and 270 degrees; any other value (a mirrored one) counts as 0. GPS gets latitude, longitude and their N/S, E/W references.
- The `camera` package doesn't expose these; an app calls them through `CameraPlatform.instance` with the controller's `cameraId`.

**Android** (`camera_android_camerax`):
- `ImageCapture` gets its own resolution selector: the preset's one (the same object) when the preset fits `maxLongSide`, otherwise the preset's aspect ratio with the size scaled down to `maxLongSide`. `max`, whose size depends on the camera, is bounded at `maxLongSide` in 4:3. The fallback is the closest lower size the camera has, then, on a camera with none that small, the closest higher one, so binding never fails for lack of a size. The camera pipeline produces the photo at that size, with no CPU work; preview and video keep the preset. CameraX picks among the sizes the phone lists, so the photo can come out somewhat smaller than `maxLongSide` (e.g. 1280 wide for a 1400 limit).
- `jpegQuality` goes to `ImageCapture.Builder.setJpegQuality`, 90 unless set otherwise.
- `takePictureWithMetadata` passes the location through CameraX's `ImageCapture.Metadata`, so CameraX writes it in the same save (it also writes the capture time as the GPS time). The orientation is then updated in the EXIF alone (`androidx.exifinterface`, no pixel re-encode), and only when it changes. Each capture's callback executor is shut down by the callback, so a burst doesn't leave a thread behind per photo (the official `takePicture` still creates one per photo without shutting it down).
- Files: `pigeons/camerax_library.dart` (an `ImageCapture` constructor parameter and one method), the generated `camerax_library.g.dart` (Pigeon 26.1.7, the version upstream used, then `dart format`) and `CameraXLibrary.g.kt` (the generator's new code added by hand in the existing ktfmt style), `ImageCaptureProxyApi.java`, `android_camera_camerax.dart`, `build.gradle.kts`, and the tests that build an `ImageCapture`.

**iOS** (`camera_avfoundation`):
- `takePictureWithOptions` (Pigeon) carries the settings and metadata as plain values, so the message codec is unchanged. `Messages.swift`, `messages.g.dart` and `pigeons/messages.dart` were edited by hand, as for the presets: the pinned Pigeon (27.3.2) doesn't resolve with the Flutter SDK in use.
- `DefaultCamera.captureToFile(options:)` sets the options' JPEG quality on the capture explicitly (100 included, which the official code leaves to the encoder's default) and hands the options to `SavePhotoDelegate`. A photo taken with options is always JPEG.
- `PhotoDataProcessor.swift` (new) runs on the delegate's IO queue, before the file is written:
  - a photo within `maxLongSide` keeps the camera's encoding; only its metadata is replaced (`fileDataRepresentation(with:)`), with no re-encode;
  - a larger one (e.g. the 3840×2160 ultra-wide) is scaled from its in-memory bytes with `CGImageSourceCreateThumbnailAtIndex` (ImageIO decodes the JPEG subsampled, without caching the source) and encoded once at the same JPEG quality, with the metadata. The pixels keep the sensor's orientation; the EXIF orientation still describes them;
  - the work runs in an `autoreleasepool`, so a burst of large photos doesn't pile up image buffers;
  - when a step fails the photo is kept, less processed, rather than lost: unscaled if scaling fails; re-encoded once at full size with the metadata if it can't be replaced in place (so the orientation and location survive); the camera's data as is only if that fails too;
  - the orientation is read from the top-level property, or from the TIFF dictionary when that is missing.
- `SavePhotoDelegate` reports a photo with no data as an error. The official code skips the write and reports success with a path where nothing was written; this applies to plain `takePicture` too.
- `Camera.swift` and the test `MockCamera.swift` gain the `captureToFile(options:)` overload.

**Tests:**
- New: `photo_output_settings_test.dart` and `photo_capture_metadata_test.dart` (interface); the photo selector, JPEG quality and `takePictureWithMetadata` in `android_camera_camerax_test.dart`; `ImageCaptureTest.java` (JPEG quality, orientation rule, EXIF rewrite on a real JPEG, location, executor shutdown, errors); `takePictureWithMetadata` in `avfoundation_camera_test.dart`; `PhotoDataProcessorTests.swift` (orientation, metadata, scaling, fallbacks) and a no-data case in `SavePhotoDelegateTests.swift`. The Mockito mocks gain the new methods.
- So the Dart tests build against the patched interface, `camera_android_camerax` and `camera_avfoundation` override `camera_platform_interface` with the local path in their `pubspec.yaml`. An app depending on these packages ignores their overrides.
- Tests the earlier changes had left out of date are updated: the preset count, the `switch`es over `ResolutionPreset` (which no longer compiled), the `max` case (no longer the last preset), and the stabilization modes (`level2` is now mapped).

## 5. Shot-to-shot photo capture optimizations & sensor-captured callback (all three packages)

Reduce per-shot latency on Android and iOS without degrading photo quality, and expose an iOS sensor-captured signal so apps can dismiss the dark capture overlay once exposure completes rather than waiting for post-processing and disk I/O (while keeping a strict in-flight limit in the app).

**API** (`camera_platform_interface`):
- `PhotoOutputSettings(..., bool preferZeroShutterLag = false)`: adds an opt-in `preferZeroShutterLag` flag (default `false` so CameraX preserves upstream defaults unless the caller explicitly requests ZSL; ignored on iOS).
- `CameraPlatform.takePictureWithMetadata(cameraId, metadata, {void Function()? onPhotoCaptured})`: adds an optional `onPhotoCaptured` callback invoked at most once — guaranteed once before the returned `Future` completes with success (`didCapturePhotoFor` on iOS, or right before returning if the result arrives ahead of the event channel; at `onCaptureStarted` on Android since section 7), and not invoked on error before capture, though it may run before a later processing or save failure. It is not invoked once `dispose` has been called. An error thrown by the callback is reported to `FlutterError.reportError` and does not fail the capture, since the photo is already saved.

**Android** (`camera_android_camerax`):
- `android_camera_camerax.dart`:
  - Caches the bound `ImageCapture` instance (`_boundImageCapture`) and clears it on `unbindAll`/`dispose`/unbind or if capture throws, so consecutive shots skip redundant `ProcessCameraProvider.isBound` Pigeon round-trips while still recovering if CameraX self-unbinds.
  - Applies `imageCapture.setFlashMode` immediately inside `setFlashMode` and tracks `_appliedFlashImageCapture` / `_appliedImageCaptureFlashMode`, skipping redundant `setFlashMode` Pigeon calls before each shot.
  - Queries `CameraInfo.isZslSupported()` only when `PhotoOutputSettings.preferZeroShutterLag` is `true` and passes `useZeroShutterLag: true` to `ImageCapture` (`CAPTURE_MODE_ZERO_SHUTTER_LAG`), falling back automatically on `PlatformException` to `CAPTURE_MODE_MINIMIZE_LATENCY` (`useZeroShutterLag: false`) if `bindToLifecycle` fails during `initializeCamera` or `startVideoCapturing`. Any other bind error is rethrown without a fallback. The rebuilt `ImageCapture` keeps a rotation locked by `lockCaptureOrientation`.
  - Called `onPhotoCaptured` after `onImageSaved` (the `takePictureWithMetadata` Future completing); section 7 moves it to `OnImageSavedCallback.onCaptureStarted()`. An error thrown by the callback is reported to `FlutterError.reportError`, and the saved photo is still returned with its binding kept.
- `CameraInfoProxyApi.java` & `ImageCaptureProxyApi.java`:
  - Adds `CameraInfo.isZslSupported()` (opted into `ExperimentalZeroShutterLag`).
  - Accepts `useZeroShutterLag` in `ImageCaptureProxyApi.pigeon_defaultConstructor` (`CAPTURE_MODE_ZERO_SHUTTER_LAG` vs `CAPTURE_MODE_MINIMIZE_LATENCY`).
  - Reuses shared daemon threads (`CAPTURE_CALLBACK_EXECUTOR`, a cached pool whose idle threads end after a minute) across captures instead of allocating and shutting down a thread pool on every photo. Not a single thread: CameraX runs every callback of a capture there, `onCaptureStarted` included, and `onImageSaved` rewrites the EXIF on disk, so a single thread would hold the next photo's `onCaptureStarted` behind the previous photo's save.
- Pigeon bindings: updated `pigeons/camerax_library.dart`, `camerax_library.g.dart`, and `CameraXLibrary.g.kt` in lockstep.

**iOS** (`camera_avfoundation`):
- `DefaultCamera.swift` / `CaptureOutput.swift`: under `if #available(iOS 17.0, *)`, enables `capturePhotoOutput.isResponsiveCaptureEnabled` in `start()` and `setDescriptionWhileRecording()` whenever `isResponsiveCaptureSupported` is `true` (preserving photo quality — `photoQualityPrioritization` is never lowered to `.speed` and `isFastCapturePrioritizationEnabled` stays off).
- `SavePhotoDelegate.swift`, `Camera.swift`, `DefaultCamera.swift`, `CameraPlugin.swift`, `avfoundation_camera.dart`: adds `captureId` to `CameraApi.takePictureWithOptions` and `photoCaptured(captureId)` to `CameraEventApi`. `SavePhotoDelegate.photoOutput(_:didCapturePhotoFor:)` triggers `onPhotoCaptured`, which dispatches `dartAPI?.photoCaptured(captureId:)` on the main queue and invokes `onPhotoCaptured` in `AVFoundationCamera` (after sensor exposure completes, before post-processing and disk I/O), with a post-`await` fallback on success so the callback still runs once even if the host result returns ahead of `CameraEventApi`. `dispose` drops the callbacks of captures still pending, and an error thrown by a callback is reported to `FlutterError.reportError` rather than failing the capture.
- Pigeon bindings: updated `pigeons/messages.dart`, `lib/src/messages.g.dart`, and `Messages.swift` in lockstep.

**Tests:**
- Updated `camera_platform_interface_test.dart`, Mockito mocks (`android_camera_camerax_test.mocks.dart`, `avfoundation_camera_test.mocks.dart`), existing `ImageCapture` test overrides (`android_camera_camerax_test.dart`, `preview_rotation_test.dart`), and Swift mocks (`MockCapturePhotoOutput.swift`, `MockCamera.swift`).
- Added unit tests for `isBound` caching, eager flash sync/dedup (including a redundant torch call), ZSL + bind fallback (in `initializeCamera`, and in `startVideoCapturing` with a locked rotation; a bind error that isn't a `PlatformException` is rethrown), Android `onPhotoCaptured` timing (`onImageSaved`), a throwing `onPhotoCaptured` on both platforms, iOS `photoCaptured` / `didCapturePhotoFor`, a capture still pending at `dispose` on iOS, and responsive capture after switching cameras while recording across Dart (`android_camera_camerax_test.dart`, `avfoundation_camera_test.dart`), Java/Robolectric (`ImageCaptureTest.java`, `CameraInfoTest.java`), and Swift XCTest (`CameraStartTests.swift`, `SavePhotoDelegateTests.swift`, `PhotoCaptureTests.swift`, `CameraPluginDelegatingMethodTests.swift`).

## 6. Photo capture readiness (iOS 17+; all three packages)

Lets an app know when the camera can start another photo right away, so it can accept the next shutter tap while earlier photos are still processing, as iOS's responsive capture allows, without asking for a photo the camera would only take later.

**API** (`camera_platform_interface`):
- `PhotoCaptureReadiness` (`lib/src/types/photo_capture_readiness.dart`): `sessionNotRunning`, `ready`, `notReadyMomentarily`, `notReadyWaitingForCapture` and `notReadyWaitingForProcessing`, mirroring `AVCapturePhotoOutput.CaptureReadiness`.
- `PhotoCaptureReadinessChangedEvent(cameraId, readiness)` (`lib/src/events/camera_event.dart`).
- `CameraPlatform.onPhotoCaptureReadinessChanged(cameraId)`: emits nothing by default, so implementations that can't tell (Android, web) give no basis to start a photo before the previous one finishes.

**iOS** (`camera_avfoundation`):
- `PhotoCaptureReadinessTracker.swift`: a `PhotoCaptureReadinessTracker` protocol and, on iOS 17+, a tracker backed by `AVCapturePhotoOutputReadinessCoordinator`. It reports the current readiness when created and each change after.
- `CameraConfiguration.swift`: `photoCaptureReadinessTrackerFactory`, which builds that tracker on iOS 17+ and nothing before (tests inject a mock).
- `DefaultCamera.swift`: `start()` creates the tracker once (the photo output is never replaced) and forwards each readiness to `CameraEventApi.photoCaptureReadinessChanged` on the main queue. `captureToFile` calls `startTrackingCaptureRequest(using:)` right before `capturePhoto`, with the same settings.
- `avfoundation_camera.dart`: `HostCameraMessageHandler.photoCaptureReadinessChanged` broadcasts the event. `AVFoundationCamera` keeps each camera's latest readiness and gives it first to every new `onPhotoCaptureReadinessChanged` listener, so one added after `initializeCamera` still learns the current state. `dispose` forgets it.
- Pigeon: `PlatformPhotoCaptureReadiness` and `CameraEventApi.photoCaptureReadinessChanged` in `pigeons/messages.dart`. `messages.g.dart` and `Messages.swift` are regenerated with Pigeon 27.3.2, then `dart format --page-width 100` and `swift-format`. Regenerating also replaced earlier hand edits: their doc comments now match `pigeons/messages.dart`, and `takePictureWithOptions`'s `captureId` is a nullable positional parameter, as declared there, rather than optional.

**Android:** unchanged; it inherits the empty stream.

**Tests:** the event and the default stream (`camera_event_test.dart`, `camera_platform_interface_test.dart`); forwarding, the latest readiness for a late listener, and `dispose` (`avfoundation_camera_test.dart`); and in XCTest, one tracker per camera reporting on the main queue (`CameraStartTests.swift`), tracking each request before it is made, and capturing with no tracker as before iOS 17 (`PhotoCaptureTests.swift`). `MockPhotoCaptureReadinessTracker` lives in `MockCapturePhotoOutput.swift`, so the example's test target needs no new file.

## 7. Android photo capture readiness and an earlier `onPhotoCaptured` (`camera_android_camerax`, `camera_platform_interface` docs)

CameraX takes queued pictures "sequentially starting after the previous picture is captured", so a photo can be saved while the next one is captured, but it has no readiness report. This emulates one, so an app gets the same signal as on iOS 17+ (section 6).

- **Native** (`ImageCaptureProxyApi.java`, `pigeons/camerax_library.dart`, regenerated `camerax_library.g.dart` / `CameraXLibrary.g.kt`): `takePictureWithMetadata` takes a `captureId`, and `OnImageSavedCallback.onCaptureStarted()` reports it to Dart on the main thread through the new `ImageCapture.onCaptureStarted` callback. This brings back the plumbing an earlier revision of section 5 had and then removed. The Dart file is regenerated with the package's Pigeon (26.1.7) and `dart format`. The Kotlin file keeps that earlier generated code, since no `ktfmt` was at hand; compared with fresh Pigeon output, ignoring comments, imports and whitespace, it differs only in a construct that was already in the committed file.
- **Dart** (`android_camera_camerax.dart`):
  - each `takePictureWithMetadata` stays "awaiting start" until its `onCaptureStarted`, or until it returns or fails without one. It starts awaiting, and the camera reports not ready, as it is called, before the shot is prepared (binding, flash and rotation each await the platform), so a caller that checks the readiness right after asking never sees a stale `ready`. A `dispose` meanwhile forgets it;
  - while any is awaiting, the camera reports `notReadyMomentarily`, and `ready` once none is;
  - `initializeCamera` reports `ready`;
  - the latest readiness is given first to each new `onPhotoCaptureReadinessChanged` listener, and `dispose` forgets it with the pending captures;
  - `onPhotoCaptured` runs at `onCaptureStarted`, or right before the photo returns when that report never came;
  - plain `takePicture` isn't tracked.
- **Tests:**
  - Dart (`android_camera_camerax_test.dart`): `onPhotoCaptured` and `ready` at capture start, before the save; the fallback on return; not ready until every pending capture has started; ready again after a failure; a late listener and `dispose`; `ready` after `initializeCamera`.
  - Java (`ImageCaptureTest.java`): `onCaptureStarted` is forwarded with its `captureId`, and nothing is forwarded without one.

## 8. A cancelled Camera2 options change (`camera_android_camerax`)

`Camera2CameraControl.addCaptureRequestOptions`, which sets the video stabilization mode, fails with `CameraControl.OperationCanceledException` when the camera closes or a newer set of options replaces it. The official code turned it into an error whose code is the exception's class name, which R8 renames in a minified app, so an app couldn't tell it apart from a real failure.

- `Camera2CameraControlProxyApi.java` answers it as done, as `CameraControlProxyApi.java` already does for zoom, focus and exposure: nothing is lost, and the camera applies the current options when it starts again.

## What is not changed

- **`camera`**, the package the app imports, is untouched. It picks up these three through `dependency_overrides`.
- **`camera_web` and the desktop packages** aren't updated for the new values. `camera_web` has `switch` statements over `ResolutionPreset` without a `default`, so it doesn't compile against the new enum. That's accepted because fhost only builds for Android and iOS.
- **No resizing or re-encoding outside the photo capture options:** video is untouched, and so is `takePicture` on iOS. On Android, `takePicture` gets the settings' size and JPEG quality, because it uses the same `ImageCapture`. With the options, only iOS photos larger than `maxLongSide` are scaled and re-encoded, in memory, before they are written (an earlier version shrank every iOS photo; it was removed because most iOS format sizes are close enough to the targets).

## Updating to a new official release

See the "Updating to a newer upstream release" section of [README.md](README.md). In short: import the new release on `upstream`, merge `upstream` into `main`, and re-check the files above for conflicts. The `Hauseful patch` comments are where Git will conflict if the official code changed there.
