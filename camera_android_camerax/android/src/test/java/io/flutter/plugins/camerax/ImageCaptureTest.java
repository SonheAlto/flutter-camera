// Copyright 2013 The Flutter Authors
// Use of this source code is governed by a BSD-style license that can be
// found in the LICENSE file.

package io.flutter.plugins.camerax;

import static org.junit.Assert.assertArrayEquals;
import static org.junit.Assert.assertEquals;
import static org.junit.Assert.assertNull;
import static org.junit.Assert.assertTrue;
import static org.mockito.ArgumentMatchers.any;
import static org.mockito.ArgumentMatchers.anyString;
import static org.mockito.Mockito.mock;
import static org.mockito.Mockito.mockStatic;
import static org.mockito.Mockito.never;
import static org.mockito.Mockito.verify;
import static org.mockito.Mockito.verifyNoInteractions;
import static org.mockito.Mockito.when;

import android.content.Context;
import android.location.Location;
import android.view.Surface;
import androidx.annotation.NonNull;
import androidx.camera.core.ImageCapture;
import androidx.camera.core.ImageCaptureException;
import androidx.camera.core.resolutionselector.ResolutionSelector;
import androidx.exifinterface.media.ExifInterface;
import java.io.File;
import java.io.IOException;
import java.nio.file.Files;
import java.util.Base64;
import java.util.concurrent.Executor;
import java.util.concurrent.ExecutorService;
import kotlin.Result;
import kotlin.Unit;
import kotlin.jvm.functions.Function1;
import org.junit.Test;
import org.junit.runner.RunWith;
import org.mockito.ArgumentCaptor;
import org.mockito.MockedStatic;
import org.robolectric.RobolectricTestRunner;

@RunWith(RobolectricTestRunner.class)
public class ImageCaptureTest {
  @Test
  public void pigeon_defaultConstructor_createsImageCaptureWithCorrectConfiguration() {
    final PigeonApiImageCapture api = new TestProxyApiRegistrar().getPigeonApiImageCapture();

    final ResolutionSelector mockResolutionSelector = new ResolutionSelector.Builder().build();
    final long targetResolution = Surface.ROTATION_0;
    final ImageCapture imageCapture =
        api.pigeon_defaultConstructor(
            mockResolutionSelector, targetResolution, CameraXFlashMode.OFF, null, null);

    assertEquals(imageCapture.getResolutionSelector(), mockResolutionSelector);
    assertEquals(imageCapture.getTargetRotation(), Surface.ROTATION_0);
    assertEquals(imageCapture.getFlashMode(), ImageCapture.FLASH_MODE_OFF);
    assertEquals(imageCapture.getCaptureMode(), ImageCapture.CAPTURE_MODE_MINIMIZE_LATENCY);
  }

  @Test
  @androidx.annotation.OptIn(markerClass = androidx.camera.core.ExperimentalZeroShutterLag.class)
  public void pigeon_defaultConstructor_usesZeroShutterLagWhenRequested() {
    final PigeonApiImageCapture api = new TestProxyApiRegistrar().getPigeonApiImageCapture();

    final ImageCapture imageCapture =
        api.pigeon_defaultConstructor(null, (long) Surface.ROTATION_0, CameraXFlashMode.OFF, 90L, true);

    assertEquals(ImageCapture.CAPTURE_MODE_ZERO_SHUTTER_LAG, imageCapture.getCaptureMode());
  }

  @Test
  public void resolutionSelector_returnsExpectedResolutionSelector() {
    final PigeonApiImageCapture api = new TestProxyApiRegistrar().getPigeonApiImageCapture();

    final ImageCapture instance = mock(ImageCapture.class);
    final ResolutionSelector value = mock(ResolutionSelector.class);
    when(instance.getResolutionSelector()).thenReturn(value);

    assertEquals(value, api.resolutionSelector(instance));
  }

  @Test
  public void setFlashMode_setsFlashModeOfImageCaptureInstance() {
    final PigeonApiImageCapture api = new TestProxyApiRegistrar().getPigeonApiImageCapture();

    final ImageCapture instance = mock(ImageCapture.class);
    final CameraXFlashMode flashMode = io.flutter.plugins.camerax.CameraXFlashMode.AUTO;
    api.setFlashMode(instance, flashMode);

    verify(instance).setFlashMode(ImageCapture.FLASH_MODE_AUTO);
  }

  @Test
  public void
      takePicture_sendsRequestToTakePictureWithExpectedConfigurationWhenTemporaryFileCanBeCreated() {
    final ProxyApiRegistrar mockApiRegistrar = mock(ProxyApiRegistrar.class);
    final Context mockContext = mock(Context.class);
    final File mockOutputDir = mock(File.class);
    when(mockContext.getCacheDir()).thenReturn(mockOutputDir);
    when(mockApiRegistrar.getContext()).thenReturn(mockContext);

    final String filename = "myFile.jpg";
    final ImageCaptureProxyApi api =
        new ImageCaptureProxyApi(mockApiRegistrar) {
          @Override
          ImageCapture.OutputFileOptions createImageCaptureOutputFileOptions(@NonNull File file) {
            return super.createImageCaptureOutputFileOptions(file);
          }

          @NonNull
          @Override
          ImageCapture.OnImageSavedCallback createOnImageSavedCallback(
              @NonNull File file,
              @NonNull SystemServicesManager systemServicesManager,
              @NonNull Function1<? super Result<String>, Unit> callback) {
            final File mockFile = mock(File.class);
            when(mockFile.getAbsolutePath()).thenReturn(filename);
            final ImageCapture.OnImageSavedCallback imageSavedCallback =
                super.createOnImageSavedCallback(mockFile, systemServicesManager, callback);
            imageSavedCallback.onImageSaved(mock(ImageCapture.OutputFileResults.class));
            return imageSavedCallback;
          }
        };

    final ImageCapture instance = mock(ImageCapture.class);

    try (MockedStatic<File> mockedStaticFile = mockStatic(File.class)) {
      final File mockFile = mock(File.class);
      mockedStaticFile
          .when(
              () ->
                  File.createTempFile(
                      ImageCaptureProxyApi.TEMPORARY_FILE_NAME,
                      ImageCaptureProxyApi.JPG_FILE_TYPE,
                      mockOutputDir))
          .thenReturn(mockFile);

      final String[] result = {null};
      api.takePicture(
          instance,
          mock(SystemServicesManager.class),
          ResultCompat.asCompatCallback(
              reply -> {
                result[0] = reply.getOrNull();
                return null;
              }));

      verify(instance)
          .takePicture(
              any(ImageCapture.OutputFileOptions.class),
              any(Executor.class),
              any(ImageCapture.OnImageSavedCallback.class));
      assertEquals(result[0], filename);
    }
  }

  @Test
  public void takePicture_sendsErrorWhenTemporaryFileCannotBeCreated() {
    final ProxyApiRegistrar mockApiRegistrar = mock(ProxyApiRegistrar.class);
    final Context mockContext = mock(Context.class);
    final File mockOutputDir = mock(File.class);
    when(mockContext.getCacheDir()).thenReturn(mockOutputDir);
    when(mockApiRegistrar.getContext()).thenReturn(mockContext);

    final PigeonApiImageCapture api = new ImageCaptureProxyApi(mockApiRegistrar);

    final ImageCapture instance = mock(ImageCapture.class);

    try (MockedStatic<File> mockedStaticFile = mockStatic(File.class)) {
      final IOException fileCreationException = new IOException();
      mockedStaticFile
          .when(
              () ->
                  File.createTempFile(
                      ImageCaptureProxyApi.TEMPORARY_FILE_NAME,
                      ImageCaptureProxyApi.JPG_FILE_TYPE,
                      mockOutputDir))
          .thenThrow(fileCreationException);

      final Throwable[] result = {null};
      api.takePicture(
          instance,
          mock(SystemServicesManager.class),
          ResultCompat.asCompatCallback(
              reply -> {
                result[0] = reply.exceptionOrNull();
                return null;
              }));

      verifyNoInteractions(instance);
      assertEquals(result[0], fileCreationException);
    }
  }

  @Test
  public void takePicture_onImageSavedCallbackSendsErrorAndReportsException() {
    final ProxyApiRegistrar mockApiRegistrar = mock(ProxyApiRegistrar.class);
    final Context mockContext = mock(Context.class);
    final File mockOutputDir = mock(File.class);
    final SystemServicesManager mockSystemServicesManager = mock(SystemServicesManager.class);
    when(mockContext.getCacheDir()).thenReturn(mockOutputDir);
    when(mockApiRegistrar.getContext()).thenReturn(mockContext);

    final ImageCaptureException captureException = mock(ImageCaptureException.class);
    when(captureException.getImageCaptureError()).thenReturn(ImageCapture.ERROR_CAPTURE_FAILED);
    final ImageCaptureProxyApi api =
        new ImageCaptureProxyApi(mockApiRegistrar) {
          @Override
          ImageCapture.OutputFileOptions createImageCaptureOutputFileOptions(@NonNull File file) {
            return super.createImageCaptureOutputFileOptions(file);
          }

          @NonNull
          @Override
          ImageCapture.OnImageSavedCallback createOnImageSavedCallback(
              @NonNull File file,
              @NonNull SystemServicesManager systemServicesManager,
              @NonNull Function1<? super Result<String>, Unit> callback) {
            final ImageCapture.OnImageSavedCallback imageSavedCallback =
                super.createOnImageSavedCallback(mock(File.class), systemServicesManager, callback);
            imageSavedCallback.onError(captureException);
            return imageSavedCallback;
          }
        };

    final ImageCapture instance = mock(ImageCapture.class);

    try (MockedStatic<File> mockedStaticFile = mockStatic(File.class)) {
      final File mockFile = mock(File.class);
      mockedStaticFile
          .when(
              () ->
                  File.createTempFile(
                      ImageCaptureProxyApi.TEMPORARY_FILE_NAME,
                      ImageCaptureProxyApi.JPG_FILE_TYPE,
                      mockOutputDir))
          .thenReturn(mockFile);

      final Throwable[] result = {null};
      api.takePicture(
          instance,
          mockSystemServicesManager,
          ResultCompat.asCompatCallback(
              reply -> {
                result[0] = reply.exceptionOrNull();
                return null;
              }));

      verify(instance)
          .takePicture(
              any(ImageCapture.OutputFileOptions.class),
              any(Executor.class),
              any(ImageCapture.OnImageSavedCallback.class));
      verify(mockSystemServicesManager)
          .onCameraError("The camera framework failed to fulfill the image capture request.");
      assertEquals(result[0], captureException);
    }
  }

  @Test
  public void setTargetRotation_makesCallToSetTargetRotation() {
    final PigeonApiImageCapture api = new TestProxyApiRegistrar().getPigeonApiImageCapture();

    final ImageCapture instance = mock(ImageCapture.class);
    final long rotation = 0;
    api.setTargetRotation(instance, rotation);

    verify(instance).setTargetRotation((int) rotation);
  }

  // Hauseful patch: photo capture options.

  /** A 4x3 JPEG, so ExifInterface has a real file to read and rewrite. */
  private static final String TEST_JPEG_BASE64 =
          "/9j/4AAQSkZJRgABAQAASABIAAD/4QBMRXhpZgAATU0AKgAAAAgAAYdpAAQAAAABAAAAGgAAAAAAA6AB"
          + "AAMAAAABAAEAAKACAAQAAAABAAAABKADAAQAAAABAAAAAwAAAAD/7QA4UGhvdG9zaG9wIDMuMAA4QklN"
          + "BAQAAAAAAAA4QklNBCUAAAAAABDUHYzZjwCyBOmACZjs+EJ+/8AAEQgAAwAEAwEiAAIRAQMRAf/EAB8A"
          + "AAEFAQEBAQEBAAAAAAAAAAABAgMEBQYHCAkKC//EALUQAAIBAwMCBAMFBQQEAAABfQECAwAEEQUSITFB"
          + "BhNRYQcicRQygZGhCCNCscEVUtHwJDNicoIJChYXGBkaJSYnKCkqNDU2Nzg5OkNERUZHSElKU1RVVldY"
          + "WVpjZGVmZ2hpanN0dXZ3eHl6g4SFhoeIiYqSk5SVlpeYmZqio6Slpqeoqaqys7S1tre4ubrCw8TFxsfI"
          + "ycrS09TV1tfY2drh4uPk5ebn6Onq8fLz9PX29/j5+v/EAB8BAAMBAQEBAQEBAQEAAAAAAAABAgMEBQYH"
          + "CAkKC//EALURAAIBAgQEAwQHBQQEAAECdwABAgMRBAUhMQYSQVEHYXETIjKBCBRCkaGxwQkjM1LwFWJy"
          + "0QoWJDThJfEXGBkaJicoKSo1Njc4OTpDREVGR0hJSlNUVVZXWFlaY2RlZmdoaWpzdHV2d3h5eoKDhIWG"
          + "h4iJipKTlJWWl5iZmqKjpKWmp6ipqrKztLW2t7i5usLDxMXGx8jJytLT1NXW19jZ2uLj5OXm5+jp6vLz"
          + "9PX29/j5+v/bAEMABgYGBgYGCgYGCg4KCgoOEg4ODg4SFxISEhISFxwXFxcXFxccHBwcHBwcHCIiIiIi"
          + "IicnJycnLCwsLCwsLCwsLP/bAEMBBwcHCwoLEwoKEy4fGh8uLi4uLi4uLi4uLi4uLi4uLi4uLi4uLi4u"
          + "Li4uLi4uLi4uLi4uLi4uLi4uLi4uLi4uLv/dAAQAAf/aAAwDAQACEQMRAD8A8+ooorwD6g//2Q==";

  private static File createTestJpeg(int exifOrientation) throws IOException {
    final File file = File.createTempFile("image_capture_test", ".jpg");
    file.deleteOnExit();
    Files.write(file.toPath(), Base64.getDecoder().decode(TEST_JPEG_BASE64));
    final ExifInterface exif = new ExifInterface(file.getAbsolutePath());
    exif.setAttribute(ExifInterface.TAG_ORIENTATION, String.valueOf(exifOrientation));
    exif.saveAttributes();
    return file;
  }

  private static int readExifOrientation(File file) throws IOException {
    return new ExifInterface(file.getAbsolutePath())
        .getAttributeInt(ExifInterface.TAG_ORIENTATION, ExifInterface.ORIENTATION_UNDEFINED);
  }

  @Test
  public void pigeon_defaultConstructor_setsJpegQualityWhenGiven() {
    final PigeonApiImageCapture api = new TestProxyApiRegistrar().getPigeonApiImageCapture();

    final ImageCapture imageCapture = api.pigeon_defaultConstructor(null, null, null, 80L, null);

    assertEquals(80, imageCapture.getJpegQuality());
  }

  @Test
  public void orientationWithRotation_addsTheRotationToTheExifOrientation() {
    final int normal = ExifInterface.ORIENTATION_NORMAL;
    final int rotate90 = ExifInterface.ORIENTATION_ROTATE_90;
    final int rotate180 = ExifInterface.ORIENTATION_ROTATE_180;
    final int rotate270 = ExifInterface.ORIENTATION_ROTATE_270;

    assertEquals(normal, ImageCaptureProxyApi.orientationWithRotation(normal, 0));
    assertEquals(rotate90, ImageCaptureProxyApi.orientationWithRotation(normal, 90));
    assertEquals(rotate180, ImageCaptureProxyApi.orientationWithRotation(rotate90, 90));
    assertEquals(rotate270, ImageCaptureProxyApi.orientationWithRotation(rotate180, 90));
    assertEquals(normal, ImageCaptureProxyApi.orientationWithRotation(rotate270, 90));
    assertEquals(normal, ImageCaptureProxyApi.orientationWithRotation(rotate90, -90));
    assertEquals(rotate270, ImageCaptureProxyApi.orientationWithRotation(normal, -90));
    assertEquals(rotate90, ImageCaptureProxyApi.orientationWithRotation(rotate90, 360));
    assertEquals(rotate180, ImageCaptureProxyApi.orientationWithRotation(normal, -540));
    // Mirrored and unknown orientations count as no rotation.
    assertEquals(
        rotate90,
        ImageCaptureProxyApi.orientationWithRotation(ExifInterface.ORIENTATION_FLIP_HORIZONTAL, 90));
    assertEquals(
        rotate180,
        ImageCaptureProxyApi.orientationWithRotation(ExifInterface.ORIENTATION_UNDEFINED, 180));
  }

  @Test
  public void addRotationToExifOrientation_rewritesTheOrientationTag() throws IOException {
    final File file = createTestJpeg(ExifInterface.ORIENTATION_ROTATE_90);

    ImageCaptureProxyApi.addRotationToExifOrientation(file, 90);

    assertEquals(ExifInterface.ORIENTATION_ROTATE_180, readExifOrientation(file));
  }

  @Test
  public void addRotationToExifOrientation_leavesTheFileAloneWhenNothingChanges()
      throws IOException {
    final File file = createTestJpeg(ExifInterface.ORIENTATION_ROTATE_90);
    final byte[] before = Files.readAllBytes(file.toPath());

    ImageCaptureProxyApi.addRotationToExifOrientation(file, 0);
    ImageCaptureProxyApi.addRotationToExifOrientation(file, 360);

    assertArrayEquals(before, Files.readAllBytes(file.toPath()));
  }

  @Test
  public void addRotationToExifOrientation_doesNotThrowForAnUnreadableFile() {
    ImageCaptureProxyApi.addRotationToExifOrientation(new File("does/not/exist.jpg"), 90);
  }

  /** Calls takePictureWithMetadata with a temporary file the test controls. */
  private static ImageCapture.OnImageSavedCallback takePictureWithMetadata(
      ImageCaptureProxyApi api,
      ImageCapture instance,
      File captureFile,
      Double latitude,
      Double longitude,
      long rotationDegrees,
      Long captureId,
      SystemServicesManager systemServicesManager,
      Object[] result,
      ArgumentCaptor<ImageCapture.OutputFileOptions> optionsCaptor,
      ArgumentCaptor<Executor> executorCaptor,
      File outputDir) {
    final ArgumentCaptor<ImageCapture.OnImageSavedCallback> callbackCaptor =
        ArgumentCaptor.forClass(ImageCapture.OnImageSavedCallback.class);
    try (MockedStatic<File> mockedStaticFile = mockStatic(File.class)) {
      mockedStaticFile
          .when(
              () ->
                  File.createTempFile(
                      ImageCaptureProxyApi.TEMPORARY_FILE_NAME,
                      ImageCaptureProxyApi.JPG_FILE_TYPE,
                      outputDir))
          .thenReturn(captureFile);

      api.takePictureWithMetadata(
          instance,
          systemServicesManager,
          latitude,
          longitude,
          rotationDegrees,
          captureId,
          ResultCompat.asCompatCallback(
              reply -> {
                result[0] = reply.isSuccess() ? reply.getOrNull() : reply.exceptionOrNull();
                return null;
              }));
    }
    verify(instance)
        .takePicture(optionsCaptor.capture(), executorCaptor.capture(), callbackCaptor.capture());
    return callbackCaptor.getValue();
  }

  private static ProxyApiRegistrar registrarWithCacheDir(File outputDir) {
    final ProxyApiRegistrar mockApiRegistrar = mock(ProxyApiRegistrar.class);
    final Context mockContext = mock(Context.class);
    when(mockContext.getCacheDir()).thenReturn(outputDir);
    when(mockApiRegistrar.getContext()).thenReturn(mockContext);
    return mockApiRegistrar;
  }

  @Test
  public void takePictureWithMetadata_writesLocationAndRotationAndReusesExecutor()
      throws IOException {
    final File outputDir = mock(File.class);
    final ImageCaptureProxyApi api = new ImageCaptureProxyApi(registrarWithCacheDir(outputDir));
    final ImageCapture instance = mock(ImageCapture.class);
    final File captureFile = createTestJpeg(ExifInterface.ORIENTATION_ROTATE_90);
    final Object[] result = {null};
    final ArgumentCaptor<ImageCapture.OutputFileOptions> optionsCaptor =
        ArgumentCaptor.forClass(ImageCapture.OutputFileOptions.class);
    final ArgumentCaptor<Executor> firstExecutorCaptor = ArgumentCaptor.forClass(Executor.class);

    final ImageCapture.OnImageSavedCallback callback =
        takePictureWithMetadata(
            api,
            instance,
            captureFile,
            -23.5,
            -46.6,
            -90,
            null,
            mock(SystemServicesManager.class),
            result,
            optionsCaptor,
            firstExecutorCaptor,
            outputDir);

    final Location location = optionsCaptor.getValue().getMetadata().getLocation();
    assertEquals(-23.5, location.getLatitude(), 0);
    assertEquals(-46.6, location.getLongitude(), 0);
    final ExecutorService executor = (ExecutorService) firstExecutorCaptor.getValue();

    callback.onImageSaved(mock(ImageCapture.OutputFileResults.class));

    assertEquals(captureFile.getAbsolutePath(), result[0]);
    assertEquals(ExifInterface.ORIENTATION_NORMAL, readExifOrientation(captureFile));
    org.junit.Assert.assertFalse(executor.isShutdown());

    final ImageCapture secondInstance = mock(ImageCapture.class);
    final ArgumentCaptor<Executor> secondExecutorCaptor = ArgumentCaptor.forClass(Executor.class);
    takePictureWithMetadata(
        api,
        secondInstance,
        createTestJpeg(ExifInterface.ORIENTATION_NORMAL),
        null,
        null,
        0,
        null,
        mock(SystemServicesManager.class),
        new Object[] {null},
        ArgumentCaptor.forClass(ImageCapture.OutputFileOptions.class),
        secondExecutorCaptor,
        outputDir);
    org.junit.Assert.assertSame(executor, secondExecutorCaptor.getValue());
  }

  @Test
  public void takePictureWithMetadata_withoutLocationLeavesItOut() throws IOException {
    final File outputDir = mock(File.class);
    final ImageCaptureProxyApi api = new ImageCaptureProxyApi(registrarWithCacheDir(outputDir));
    final ArgumentCaptor<ImageCapture.OutputFileOptions> optionsCaptor =
        ArgumentCaptor.forClass(ImageCapture.OutputFileOptions.class);

    takePictureWithMetadata(
        api,
        mock(ImageCapture.class),
        createTestJpeg(ExifInterface.ORIENTATION_NORMAL),
        null,
        null,
        0,
        null,
        mock(SystemServicesManager.class),
        new Object[] {null},
        optionsCaptor,
        ArgumentCaptor.forClass(Executor.class),
        outputDir);

    assertNull(optionsCaptor.getValue().getMetadata().getLocation());
  }

  @Test
  public void takePictureWithMetadata_reportsErrorsAndKeepsSharedExecutorRunning()
      throws IOException {
    final File outputDir = mock(File.class);
    final ImageCaptureProxyApi api = new ImageCaptureProxyApi(registrarWithCacheDir(outputDir));
    final SystemServicesManager systemServicesManager = mock(SystemServicesManager.class);
    final Object[] result = {null};
    final ArgumentCaptor<Executor> executorCaptor = ArgumentCaptor.forClass(Executor.class);

    final ImageCapture.OnImageSavedCallback callback =
        takePictureWithMetadata(
            api,
            mock(ImageCapture.class),
            createTestJpeg(ExifInterface.ORIENTATION_NORMAL),
            null,
            null,
            90,
            null,
            systemServicesManager,
            result,
            ArgumentCaptor.forClass(ImageCapture.OutputFileOptions.class),
            executorCaptor,
            outputDir);
    final ImageCaptureException exception = mock(ImageCaptureException.class);
    when(exception.getImageCaptureError()).thenReturn(ImageCapture.ERROR_CAPTURE_FAILED);

    callback.onError(exception);

    assertEquals(exception, result[0]);
    verify(systemServicesManager).onCameraError(anyString());
    org.junit.Assert.assertFalse(((ExecutorService) executorCaptor.getValue()).isShutdown());
  }

  @Test
  public void takePictureWithMetadata_onCaptureStartedNotifiesMainThreadWhenCaptureIdPresent()
      throws IOException {
    final File outputDir = mock(File.class);
    final ProxyApiRegistrar registrar = registrarWithCacheDir(outputDir);
    org.mockito.Mockito.doAnswer(
            invocation -> {
              ((Runnable) invocation.getArgument(0)).run();
              return null;
            })
        .when(registrar)
        .runOnMainThread(any(ProxyApiRegistrar.FlutterMethodRunnable.class));
    final ImageCaptureProxyApi api = org.mockito.Mockito.spy(new ImageCaptureProxyApi(registrar));
    org.mockito.Mockito.doNothing().when(api).onCaptureStarted(any(), any(Long.class), any());

    final ImageCapture instance = mock(ImageCapture.class);
    final ImageCapture.OnImageSavedCallback callback =
        takePictureWithMetadata(
            api,
            instance,
            createTestJpeg(ExifInterface.ORIENTATION_NORMAL),
            null,
            null,
            0,
            42L,
            mock(SystemServicesManager.class),
            new Object[] {null},
            ArgumentCaptor.forClass(ImageCapture.OutputFileOptions.class),
            ArgumentCaptor.forClass(Executor.class),
            outputDir);

    callback.onCaptureStarted();

    verify(api).onCaptureStarted(org.mockito.Mockito.eq(instance), org.mockito.Mockito.eq(42L), any());
  }

  @Test
  public void takePictureWithMetadata_onCaptureStartedSkipsMainThreadWhenCaptureIdIsNull()
      throws IOException {
    final File outputDir = mock(File.class);
    final ProxyApiRegistrar registrar = registrarWithCacheDir(outputDir);
    final ImageCaptureProxyApi api = new ImageCaptureProxyApi(registrar);
    final ImageCapture.OnImageSavedCallback callback =
        takePictureWithMetadata(
            api,
            mock(ImageCapture.class),
            createTestJpeg(ExifInterface.ORIENTATION_NORMAL),
            null,
            null,
            0,
            null,
            mock(SystemServicesManager.class),
            new Object[] {null},
            ArgumentCaptor.forClass(ImageCapture.OutputFileOptions.class),
            ArgumentCaptor.forClass(Executor.class),
            outputDir);

    callback.onCaptureStarted();

    verify(registrar, never()).runOnMainThread(any(ProxyApiRegistrar.FlutterMethodRunnable.class));
  }

  @Test
  public void takePictureWithMetadata_sendsErrorWhenTemporaryFileCannotBeCreated() {
    final File outputDir = mock(File.class);
    final ImageCaptureProxyApi api = new ImageCaptureProxyApi(registrarWithCacheDir(outputDir));
    final ImageCapture instance = mock(ImageCapture.class);
    final IOException fileError = new IOException();

    final Object[] result = {null};
    try (MockedStatic<File> mockedStaticFile = mockStatic(File.class)) {
      mockedStaticFile
          .when(
              () ->
                  File.createTempFile(
                      ImageCaptureProxyApi.TEMPORARY_FILE_NAME,
                      ImageCaptureProxyApi.JPG_FILE_TYPE,
                      outputDir))
          .thenThrow(fileError);

      api.takePictureWithMetadata(
          instance,
          mock(SystemServicesManager.class),
          null,
          null,
          0,
          null,
          ResultCompat.asCompatCallback(
              reply -> {
                result[0] = reply.exceptionOrNull();
                return null;
              }));
    }

    assertEquals(fileError, result[0]);
    verify(instance, never())
        .takePicture(
            any(ImageCapture.OutputFileOptions.class),
            any(Executor.class),
            any(ImageCapture.OnImageSavedCallback.class));
  }
}
