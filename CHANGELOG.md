## 0.10.0
**New features**
* `getVideoInfo` returns the duration, size and rotation of a video as a `VideoInfo`. The size is as displayed, after rotation. The duration is `Duration.zero` if unknown, and the rotation is null on the web
* `thumbnailsAt` creates a thumbnail for each of several times of one video, in order. It opens the video once: 2 to 5 times faster than separate calls for a URL in our tests, about the same for a local file
* `accuracy: FrameAccuracy.fast` uses a nearby keyframe instead of the exact frame, in all thumbnail methods. It was about 3 times faster for a local video on an Android phone. The default is still `FrameAccuracy.exact`, and the web ignores this option

**Behavior changes**
* Requires Flutter 3.44 / Dart 3.12 or later
* Thumbnails saved to a folder, or from a URL without a `thumbnailPath`, get a unique name per video and `timeMs`, e.g. `clip_1a2b3c4d.png` instead of `clip.png`, so they no longer overwrite each other. Use the path of the returned `XFile`. Full file paths and files saved next to the video keep their names
* Android: `thumbnailFiles` no longer skips URLs and `file://` paths. A URL that can't be read now fails the call
* `get_video_thumbnail.dart` now exports `ImageFormat`. If a file also uses the `ImageFormat` of another package, such as `camera`, add `hide ImageFormat` to one of the imports

**Android**
* Migrated to Flutter's built-in Kotlin, which removes the Kotlin Gradle Plugin (KGP) warning ([#3](https://github.com/Kasun-thilina/video_thumbnail/issues/3)). Apps on AGP 8 keep working
* Fixed `content://` videos, and URLs without a `thumbnailPath`
* Fixed local videos failing on Android 10+ without `timeMs`, unless both `maxWidth` and `maxHeight` were set
* Fixed the file names of videos without an extension
* Runs at most 4 requests at once to limit memory use, and frees full-size frames right after scaling them
* Requests still waiting when the Flutter engine is detached are dropped

**iOS**
* Fixed `thumbnailFile` and `thumbnailFiles` always failing with a `TypeError`
* Fixed the returned path when it contains spaces or other special characters
* A video that can't be read now throws a `PlatformException` with the reason
* Fixed memory errors when creating WebP thumbnails

**Web**
* HTTP errors such as 404 are now reported when a video is requested with `headers`
* The video element is released as soon as the thumbnails are created, which also ends its download

**API, docs and example**
* `ImageFormat` is exported from `get_video_thumbnail.dart`, importing `index.dart` is no longer needed
* Added `getVideoInfo`, `thumbnailsAt` and `accuracy` to the usage guide, and tables of all methods and parameters
* Documented how `timeMs` behaves on each platform, and corrected the return types and size limits in the README
* Rebuilt the example app, with a new example that picks a frame by time and shows a timeline, and updated it for iOS 27, AGP 9 and Swift Package Manager
* Added tests for the example app, the new methods and the direct replies of iOS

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
