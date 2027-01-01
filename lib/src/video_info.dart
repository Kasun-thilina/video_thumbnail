/// The properties of a video.
class VideoInfo {
  const VideoInfo({
    required this.duration,
    required this.width,
    required this.height,
    this.rotation,
  });

  /// The length of the video, or [Duration.zero] if it is unknown, as with a
  /// live stream.
  final Duration duration;

  /// The width in pixels as displayed, with [rotation] applied.
  final int width;

  /// The height in pixels as displayed, with [rotation] applied.
  final int height;

  /// The clockwise rotation in degrees stored in the video: 0, 90, 180 or 270.
  ///
  /// Always null on the web, where browsers don't expose it.
  final int? rotation;

  @override
  String toString() =>
      'VideoInfo(duration: $duration, width: $width, height: $height, '
      'rotation: $rotation)';
}
