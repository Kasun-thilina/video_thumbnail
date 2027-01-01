## 0.10.1
* Documentation updated.

## 0.10.0
**Breaking changes**
* Requires Flutter 3.44 / Dart 3.12 or later.
* Thumbnails saved to a folder or the cache now have unique names, e.g. `clip_1a2b3c4d.png` instead of `clip.png`. Use the path of the returned `XFile`.
* Android: `thumbnailFiles` now processes URLs instead of skipping them, and fails if one can't be read.
* `ImageFormat` is now exported from the main library. Use `hide ImageFormat` if it conflicts with another package.

**Added**
* `getVideoInfo` to read the duration, size and rotation of a video.
* `thumbnailsAt` to create thumbnails at several times in one call.
* `FrameAccuracy.fast` to use a nearby keyframe when speed matters more than the exact time (Android and iOS).

**Fixed**
* iOS: `thumbnailFile` and `thumbnailFiles` always failing, paths with spaces, and memory errors with WebP.
* Android: `content://` videos, URLs without a `thumbnailPath`, and local videos without a `timeMs` on Android 10+.
* Web: HTTP errors are now reported when using `headers`.

**Changed**
* Android: migrated to built-in Kotlin ([#3](https://github.com/Kasun-thilina/video_thumbnail/issues/3)) and limited to 4 parallel requests.

## 0.9.1
* Fix web compile failure on newer Dart by replacing the `setRequestHeader` JS interop tear-off with an explicit closure

## 0.9.0
* migrated web implementation from `dart:html` to `package:web` and updated SDK constraints

## 0.8.0
* Added Swift Package Manager (SPM) support for iOS, alongside the existing CocoaPods support
* Modernized the Android build to align with Flutter 3.44 standards: declarative Gradle plugins block, AGP 8.11.1, Gradle 8.14, Kotlin 2.2.20, and compileSdk 36
* Migrated the example and plugin Android manifests to namespace-based configuration (removed the deprecated `package` attribute)

## 0.7.0
* Android Project migrated to kotlin following latest flutter standards
* will use MediaMetadataRetriever.OPTION_CLOSEST_SYNC to generate thumbnail only if the bitmap/ file generation is failed or is null

## 0.6.5
* MediaMetadataRetriever.OPTION_CLOSEST updated with MediaMetadataRetriever.OPTION_CLOSEST_SYNC to avoid null pointers in thumbnail generation


## 0.6.4
* Thanks for Andrew-Bekhiet
  - refactor code.

## 0.6.3
* Thanks for Andrew-Bekhiet
  - refactor code
  - Includes fixes for memory leak issues in the base plugin which caused "MissingPluginException(No implementation found for method data on channel plugins.justsoft.xyz/video_thumbnail)" issue.

* initial release for this flutter plugin.
