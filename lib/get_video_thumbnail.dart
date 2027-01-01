/// The Flutter plugin for creating thumbnail from video
///
/// To use, import `package:get_video_thumbnail/get_video_thumbnail.dart`.
///
/// See also:
///
///  * [get_video_thumbnail](https://pub.dev/packages/get_video_thumbnail)
///
library;

import 'dart:async';

import 'package:cross_file/cross_file.dart';
import 'package:flutter/services.dart';
import 'package:get_video_thumbnail/src/image_format.dart';
import 'package:get_video_thumbnail/src/video_thumbnail_platform.dart';

export 'package:cross_file/cross_file.dart' show XFile;
export 'package:get_video_thumbnail/src/image_format.dart' show ImageFormat;

class VideoThumbnail {
  /// Generates a thumbnail file under specified thumbnail folder or given full path and name which matches expected ext.
  /// The video can be a local video file, or an URL repreents iOS or Android native supported video format.
  /// If the thumbnailPath is omitted or null, the file is created next to a local video, or in the cache folder for other videos.
  /// In a given folder, and in the cache folder, each combination of video and timeMs gets a file name of its own.
  /// Specify the maximum height or width for the thumbnail or 0 for same resolution as the original video.
  /// The lower quality value creates lower quality of the thumbnail image, but it gets ignored for PNG format.
  /// The frame is the one around timeMs. Keep it within the length of the video: past the end, Android and the web return the last frame and iOS throws.
  /// Without timeMs, iOS and the web use the first frame and Android picks one by itself.
  static Future<List<XFile>> thumbnailFiles({
    required List<String> videos,
    Map<String, String>? headers,
    String? thumbnailPath,
    ImageFormat imageFormat = ImageFormat.PNG,
    int maxHeight = 0,
    int maxWidth = 0,
    int? timeMs,
    int quality = 10,
  }) async {
    if (videos.isEmpty) return [];

    return VideoThumbnailPlatform.instance.thumbnailFiles(
      videos: videos,
      headers: headers,
      thumbnailPath: thumbnailPath,
      imageFormat: imageFormat,
      maxHeight: maxHeight,
      maxWidth: maxWidth,
      timeMs: timeMs,
      quality: quality,
    );
  }

  /// Generates a thumbnail file under specified thumbnail folder or given full path and name which matches expected ext.
  /// The video can be a local video file, or an URL repreents iOS or Android native supported video format.
  /// If the thumbnailPath is omitted or null, the file is created next to a local video, or in the cache folder for other videos.
  /// In a given folder, and in the cache folder, each combination of video and timeMs gets a file name of its own.
  /// Specify the maximum height or width for the thumbnail or 0 for same resolution as the original video.
  /// The lower quality value creates lower quality of the thumbnail image, but it gets ignored for PNG format.
  /// The frame is the one around timeMs. Keep it within the length of the video: past the end, Android and the web return the last frame and iOS throws.
  /// Without timeMs, iOS and the web use the first frame and Android picks one by itself.
  static Future<XFile> thumbnailFile({
    required String video,
    Map<String, String>? headers,
    String? thumbnailPath,
    ImageFormat imageFormat = ImageFormat.PNG,
    int maxHeight = 0,
    int maxWidth = 0,
    int? timeMs,
    int quality = 10,
  }) async {
    assert(video.isNotEmpty);

    return VideoThumbnailPlatform.instance.thumbnailFile(
      video: video,
      headers: headers,
      thumbnailPath: thumbnailPath,
      imageFormat: imageFormat,
      maxHeight: maxHeight,
      maxWidth: maxWidth,
      timeMs: timeMs,
      quality: quality,
    );
  }

  /// Generates a thumbnail image data in memory as UInt8List, it can be easily used by Image.memory(...).
  /// The video can be a local video file, or an URL repreents iOS or Android native supported video format.
  /// Specify the maximum height or width for the thumbnail or 0 for same resolution as the original video.
  /// The lower quality value creates lower quality of the thumbnail image, but it gets ignored for PNG format.
  /// The frame is the one around timeMs. Keep it within the length of the video: past the end, Android and the web return the last frame and iOS throws.
  /// Without timeMs, iOS and the web use the first frame and Android picks one by itself.
  static Future<Uint8List> thumbnailData({
    required String video,
    Map<String, String>? headers,
    ImageFormat imageFormat = ImageFormat.PNG,
    int maxHeight = 0,
    int maxWidth = 0,
    int? timeMs,
    int quality = 10,
  }) async {
    assert(video.isNotEmpty);

    return VideoThumbnailPlatform.instance.thumbnailData(
      video: video,
      headers: headers,
      imageFormat: imageFormat,
      maxHeight: maxHeight,
      maxWidth: maxWidth,
      timeMs: timeMs,
      quality: quality,
    );
  }
}
