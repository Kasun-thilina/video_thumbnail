import 'dart:async';
import 'dart:js_interop';
import 'dart:math' as math;

import 'package:cross_file/cross_file.dart';
import 'package:flutter/services.dart';
import 'package:flutter_web_plugins/flutter_web_plugins.dart';
import 'package:get_video_thumbnail/src/frame_accuracy.dart';
import 'package:get_video_thumbnail/src/image_format.dart';
import 'package:get_video_thumbnail/src/video_info.dart';
import 'package:get_video_thumbnail/src/video_thumbnail_platform.dart';
import 'package:web/web.dart' as web;

// An error code value to error name Map.
// See: https://developer.mozilla.org/en-US/docs/Web/API/MediaError/code
const Map<int, String> _kErrorValueToErrorName = <int, String>{
  1: 'MEDIA_ERR_ABORTED',
  2: 'MEDIA_ERR_NETWORK',
  3: 'MEDIA_ERR_DECODE',
  4: 'MEDIA_ERR_SRC_NOT_SUPPORTED',
};

// An error code value to description Map.
// See: https://developer.mozilla.org/en-US/docs/Web/API/MediaError/code
const Map<int, String> _kErrorValueToErrorDescription = <int, String>{
  1: 'The user canceled the fetching of the video.',
  2: 'A network error occurred while fetching the video, despite having previously been available.',
  3: 'An error occurred while trying to decode the video, despite having previously been determined to be usable.',
  4: 'The video has been found to be unsuitable (missing or in a format not supported by your browser).',
};

// The default error message, when the error is an empty string
// See: https://developer.mozilla.org/en-US/docs/Web/API/MediaError/message
const String _kDefaultErrorMessage =
    'No further diagnostic information can be determined or provided.';

/// A web implementation of the VideoThumbnailPlatform of the VideoThumbnail plugin.
class VideoThumbnailWeb extends VideoThumbnailPlatform {
  /// Constructs a VideoThumbnailWeb
  VideoThumbnailWeb();

  static void registerWith(Registrar registrar) {
    VideoThumbnailPlatform.instance = VideoThumbnailWeb();
  }

  @override
  Future<List<XFile>> thumbnailFiles({
    required List<String> videos,
    required Map<String, String>? headers,
    required String? thumbnailPath,
    required ImageFormat imageFormat,
    required int maxHeight,
    required int maxWidth,
    int? timeMs,
    required int quality,
    required FrameAccuracy accuracy,
  }) async {
    final blobs = <web.Blob>[];

    for (final video in videos) {
      blobs.add(
        await _createThumbnail(
          videoSrc: video,
          headers: headers,
          imageFormat: imageFormat,
          maxHeight: maxHeight,
          maxWidth: maxWidth,
          timeMs: timeMs ?? 0,
          quality: quality,
        ),
      );
    }

    return blobs
        .map(
          (blob) => XFile(web.URL.createObjectURL(blob), mimeType: blob.type),
        )
        .toList();
  }

  @override
  Future<XFile> thumbnailFile({
    required String video,
    required Map<String, String>? headers,
    required String? thumbnailPath,
    required ImageFormat imageFormat,
    required int maxHeight,
    required int maxWidth,
    int? timeMs,
    required int quality,
    required FrameAccuracy accuracy,
  }) async {
    final blob = await _createThumbnail(
      videoSrc: video,
      headers: headers,
      imageFormat: imageFormat,
      maxHeight: maxHeight,
      maxWidth: maxWidth,
      timeMs: timeMs ?? 0,
      quality: quality,
    );

    return XFile(web.URL.createObjectURL(blob), mimeType: blob.type);
  }

  @override
  Future<Uint8List> thumbnailData({
    required String video,
    required Map<String, String>? headers,
    required ImageFormat imageFormat,
    required int maxHeight,
    required int maxWidth,
    int? timeMs,
    required int quality,
    required FrameAccuracy accuracy,
  }) async {
    final blob = await _createThumbnail(
      videoSrc: video,
      headers: headers,
      imageFormat: imageFormat,
      maxHeight: maxHeight,
      maxWidth: maxWidth,
      timeMs: timeMs ?? 0,
      quality: quality,
    );
    return _readBlob(blob);
  }

  @override
  Future<List<Uint8List>> thumbnailsAt({
    required String video,
    required List<int> timesMs,
    required Map<String, String>? headers,
    required ImageFormat imageFormat,
    required int maxHeight,
    required int maxWidth,
    required int quality,
    required FrameAccuracy accuracy,
  }) {
    return _withVideo(video, headers, (element) async {
      final frames = <Uint8List>[];
      for (final timeMs in timesMs) {
        final blob = await _captureFrame(
          element,
          imageFormat: imageFormat,
          maxHeight: maxHeight,
          maxWidth: maxWidth,
          timeMs: timeMs,
          quality: quality,
        );
        frames.add(await _readBlob(blob));
      }
      return frames;
    });
  }

  @override
  Future<VideoInfo> getVideoInfo({
    required String video,
    required Map<String, String>? headers,
  }) {
    return _withVideo(video, headers, (element) async {
      if (element.videoWidth == 0) {
        throw PlatformException(
          code: 'NO_VIDEO_TRACK',
          message: 'No video track found.',
        );
      }
      final seconds = element.duration;
      return VideoInfo(
        duration: seconds.isFinite
            ? Duration(milliseconds: (seconds * 1000).round())
            : Duration.zero,
        width: element.videoWidth,
        height: element.videoHeight,
      );
    });
  }

  Future<Uint8List> _readBlob(web.Blob blob) async {
    final buffer = await blob.arrayBuffer().toDart;
    return buffer.toDart.asUint8List();
  }

  Future<web.Blob> _createThumbnail({
    required String videoSrc,
    required Map<String, String>? headers,
    required ImageFormat imageFormat,
    required int maxHeight,
    required int maxWidth,
    required int quality,
    int timeMs = 0,
  }) {
    return _withVideo(
      videoSrc,
      headers,
      (element) => _captureFrame(
        element,
        imageFormat: imageFormat,
        maxHeight: maxHeight,
        maxWidth: maxWidth,
        timeMs: timeMs,
        quality: quality,
      ),
    );
  }

  /// Calls [action] with [videoSrc] once its size and duration are known, and
  /// releases the video afterwards.
  Future<T> _withVideo<T>(
    String videoSrc,
    Map<String, String>? headers,
    Future<T> Function(web.HTMLVideoElement video) action,
  ) async {
    final video = web.document.createElement('video') as web.HTMLVideoElement;
    String? objectUrl;

    try {
      if (headers != null && headers.isNotEmpty) {
        final blob = await _fetchVideoByHeaders(
          videoSrc: videoSrc,
          headers: headers,
        );
        objectUrl = web.URL.createObjectURL(blob);
      } else {
        video.crossOrigin = 'Anonymous';
      }

      await _waitFor(
        video,
        'loadedmetadata',
        () => video.src = objectUrl ?? videoSrc,
      );
      return await action(video);
    } finally {
      video
        ..removeAttribute('src')
        ..load();
      if (objectUrl != null) web.URL.revokeObjectURL(objectUrl);
    }
  }

  /// Calls [start], and waits for [video] to send the event called [type].
  Future<void> _waitFor(
    web.HTMLVideoElement video,
    String type,
    void Function() start,
  ) async {
    final completer = Completer<void>();

    final onEvent = (web.Event _) {
      if (!completer.isCompleted) completer.complete();
    }.toJS;

    final onError = (web.Event _) {
      if (completer.isCompleted) return;
      // The Event itself doesn't contain info about the actual error.
      // We need to look at the HTMLMediaElement.error.
      // See: https://developer.mozilla.org/en-US/docs/Web/API/HTMLMediaElement/error
      final error = video.error!;
      completer.completeError(
        PlatformException(
          code: _kErrorValueToErrorName[error.code]!,
          message: error.message != '' ? error.message : _kDefaultErrorMessage,
          details: _kErrorValueToErrorDescription[error.code],
        ),
      );
    }.toJS;

    video
      ..addEventListener(type, onEvent)
      ..addEventListener('error', onError);
    try {
      start();
      await completer.future;
    } finally {
      video
        ..removeEventListener(type, onEvent)
        ..removeEventListener('error', onError);
    }
  }

  Future<web.Blob> _captureFrame(
    web.HTMLVideoElement video, {
    required ImageFormat imageFormat,
    required int maxHeight,
    required int maxWidth,
    required int timeMs,
    required int quality,
  }) async {
    await _waitFor(
      video,
      'seeked',
      () => video.currentTime = math.max(timeMs / 1000, 0),
    );

    final canvas =
        web.document.createElement('canvas') as web.HTMLCanvasElement;
    final ctx = canvas.getContext('2d')! as web.CanvasRenderingContext2D;

    if (maxWidth == 0 && maxHeight == 0) {
      canvas
        ..width = video.videoWidth
        ..height = video.videoHeight;
      ctx.drawImage(video, 0, 0);
    } else {
      final aspectRatio = video.videoWidth / video.videoHeight;
      if (maxWidth == 0) {
        maxWidth = (maxHeight * aspectRatio).round();
      } else if (maxHeight == 0) {
        maxHeight = (maxWidth / aspectRatio).round();
      }

      final inputAspectRatio = maxWidth / maxHeight;
      if (aspectRatio > inputAspectRatio) {
        maxHeight = (maxWidth / aspectRatio).round();
      } else {
        maxWidth = (maxHeight * aspectRatio).round();
      }

      canvas
        ..width = maxWidth
        ..height = maxHeight;
      ctx.drawImage(video, 0, 0, maxWidth, maxHeight);
    }

    final completer = Completer<web.Blob>();
    try {
      canvas.toBlob(
        (web.Blob? blob) {
          if (blob == null) {
            completer.completeError(
              PlatformException(
                code: 'CANVAS_EXPORT_ERROR',
                message: 'Canvas could not be exported to a blob.',
              ),
            );
          } else {
            completer.complete(blob);
          }
        }.toJS,
        _imageFormatToCanvasFormat(imageFormat),
        (quality / 100).toJS,
      );
    } catch (e, s) {
      completer.completeError(
        PlatformException(
          code: 'CANVAS_EXPORT_ERROR',
          details: e,
          stacktrace: s.toString(),
        ),
        s,
      );
    }
    return completer.future;
  }

  /// Fetching video by [headers].
  ///
  /// To avoid reading the video's bytes into memory, set the
  /// [web.XMLHttpRequest.responseType] to 'blob'. This allows the blob to be
  /// stored in the browser's disk or memory cache.
  Future<web.Blob> _fetchVideoByHeaders({
    required String videoSrc,
    required Map<String, String> headers,
  }) async {
    final completer = Completer<web.Blob>();

    final xhr = web.XMLHttpRequest()
      ..open('GET', videoSrc, true)
      ..responseType = 'blob';
    headers.forEach((name, value) {
      xhr.setRequestHeader(name, value);
    });

    xhr.addEventListener(
      'load',
      (web.Event event) {
        if (completer.isCompleted) return;
        // An error page is a successful request too, but not a video.
        if (xhr.status >= 200 && xhr.status < 300) {
          completer.complete(xhr.response as web.Blob);
        } else {
          completer.completeError(
            PlatformException(
              code: 'VIDEO_FETCH_ERROR',
              message: 'Status: ${xhr.status} ${xhr.statusText}'.trim(),
            ),
          );
        }
      }.toJS,
    );

    xhr.addEventListener(
      'error',
      (web.Event event) {
        if (!completer.isCompleted) {
          completer.completeError(
            PlatformException(
              code: 'VIDEO_FETCH_ERROR',
              message: 'Status: ${xhr.statusText}',
            ),
          );
        }
      }.toJS,
    );

    xhr.send();

    return completer.future;
  }

  String _imageFormatToCanvasFormat(ImageFormat imageFormat) {
    switch (imageFormat) {
      case ImageFormat.JPEG:
        return 'image/jpeg';
      case ImageFormat.PNG:
        return 'image/png';
      case ImageFormat.WEBP:
        return 'image/webp';
    }
  }
}
