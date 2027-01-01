/// How close a thumbnail has to be to the requested `timeMs`.
enum FrameAccuracy {
  /// The frame at the requested time.
  exact,

  /// A keyframe near the requested time, which can be seconds away but is
  /// faster to read. Browsers don't offer this, so the web ignores it.
  fast,
}
