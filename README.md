# get_video_thumbnail

This plugin is based on [get_thumbnail_video](https://pub.dev/packages/get_thumbnail_video)
- Includes fixes for memory leak issues in the base plugin which caused "MissingPluginException(No implementation found for method data on channel plugins.justsoft.xyz/video_thumbnail)" issue.

- This plugin generates thumbnail from video file or URL.  It returns image in memory or writes into a file.  It offers rich options to control the image format, resolution and quality.  Supports iOS / Android / web.

[![pub ver](https://img.shields.io/pub/v/get_video_thumbnail.svg)](https://pub.dev/packages/get_video_thumbnail)
[![license](https://img.shields.io/github/license/Kasun-thilina/video_thumbnail.svg)](https://github.com/Kasun-thilina/video_thumbnail/blob/master/LICENSE)

![video-file](https://github.com/Kasun-thilina/video_thumbnail/blob/master/video_file.png?raw=true) ![video-url](https://github.com/Kasun-thilina/video_thumbnail/blob/master/video_url.png?raw=true)

## Platform support

|Platform|Supported|Notes|
|--|--|--|
|Android|✅|`MediaMetadataRetriever` based|
|iOS|✅|CocoaPods and Swift Package Manager|
|Web (JS / `dart2js`)|✅|`flutter build web`|
|Web (WebAssembly / `dart2wasm`)|✅|`flutter build web --wasm`, since 0.9.0|

The web implementation is built on `package:web` and `dart:js_interop`, so it compiles
under both the JavaScript and the WebAssembly web targets. Versions before 0.9.0 used
`dart:html` and could not be compiled with `--wasm`.

## Methods
|function|creates|returns|
|--|--|--|
|`thumbnailData`|a thumbnail of `video` in memory|`Future<Uint8List>`|
|`thumbnailFile`|a thumbnail file of `video`|`Future<XFile>`|
|`thumbnailFiles`|a thumbnail file for each of `videos`, with the same options|`Future<List<XFile>>`|

|parameter|type|description|
|--|--|--|
|`video`|`String`|path or URL of the video. `thumbnailFiles` takes `List<String> videos` instead|
|`headers`|`Map<String, String>?`|HTTP headers to request the video with|
|`thumbnailPath`|`String?`|files only, ignored on the web. A folder, or the full path of the file with an extension that matches `imageFormat`. Use a folder with `thumbnailFiles`. By default the file is saved next to a local video, or in the cache folder for a URL|
|`imageFormat`|`ImageFormat`|`JPEG`, `PNG` (default) or `WEBP`|
|`maxHeight`, `maxWidth`|`int`|size limits in pixels. `0` (default) keeps the size of the video, or follows from the other limit and the aspect ratio|
|`timeMs`|`int?`|position of the frame in milliseconds, see below|
|`quality`|`int`|0-100, `10` by default. Not used for PNG|

Files saved to a folder are named after the video, plus an id for the video and `timeMs`, for example `clip_1a2b3c4d.png`. Use the path of the returned `XFile` instead of building it yourself.

### Choosing the frame
```dart
final bytes = await VideoThumbnail.thumbnailData(
  video: videoPath,
  timeMs: 5000, // the frame at 5 seconds
);
```

|`timeMs`|Android|iOS|Web|
|--|--|--|--|
|not set|a frame chosen by the system|first frame|first frame|
|past the end of the video|last frame|throws an error|last frame|

Warning:
> With both `maxHeight` and `maxWidth`, the thumbnail fits within them and keeps its aspect ratio. Only Android versions before 8.1 stretch it to exactly that size.
>
> To generate the thumbnail from a network resource, the `video` must be properly URL encoded.

## Usage

**Installing**
add [get_video_thumbnail](https://pub.dev/packages/get_video_thumbnail) as a dependency in your pubspec.yaml file.
```yaml
dependencies:
  get_video_thumbnail: ^0.9.1
```
**import**
```dart
import 'package:get_video_thumbnail/get_video_thumbnail.dart';

```
**Generate a thumbnail in memory from video file**
```dart
final uint8list = await VideoThumbnail.thumbnailData(
  video: videofile.path,
  imageFormat: ImageFormat.JPEG,
  maxWidth: 128, // specify the width of the thumbnail, let the height auto-scaled to keep the source aspect ratio
  quality: 25,
);
```

**Generate a thumbnail file from video URL**
```dart
XFile thumbnailFile = await VideoThumbnail.thumbnailFile(
  video: "https://flutter.github.io/assets-for-api-docs/assets/videos/butterfly.mp4",
  thumbnailPath: (await getTemporaryDirectory()).path,
  imageFormat: ImageFormat.WEBP,
  maxHeight: 64, // specify the height of the thumbnail, let the width auto-scaled to keep the source aspect ratio
  quality: 75,
);

final image = kIsWeb ? Image.network(thumbnailFile.path) : Image.file(File(thumbnailFile.path));
```

**Generate a thumbnail file from video Assets declared in pubspec.yaml**
```dart
final byteData = await rootBundle.load("assets/my_video.mp4");
Directory tempDir = await getTemporaryDirectory();

File tempVideo = File("${tempDir.path}/assets/my_video.mp4")
  ..createSync(recursive: true)
  ..writeAsBytesSync(byteData.buffer.asUint8List(byteData.offsetInBytes, byteData.lengthInBytes));

final fileName = await VideoThumbnail.thumbnailFile(
  video: tempVideo.path,
  thumbnailPath: (await getTemporaryDirectory()).path,
  imageFormat: ImageFormat.PNG,  
  quality: 100,
);
```

## Limitations on the Web platform

Flutter Thumbnail on the Web platform has some limitations that might surprise developers more familiar with mobile/desktop targets.

In no particular order:

### CORS headers
This plugin requires the server hosting the video to include appropriate CORS headers in the response. Specifically, the server must include the `Access-Control-Allow-Origin` and `Access-Control-Allow-Methods` headers in the response to the request.
For more information, please refer to the [Mozilla Developer Network documentation](https://developer.mozilla.org/en-US/docs/Web/HTTP/CORS).

### HTTP range headers
This plugin requires the server hosting the video to support HTTP range headers. If the server does not support range requests, the plugin may generate a thumbnail from the first frame of the video instead of the desired frame.
For more information, please refer to the [Mozilla Developer Network documentation](https://developer.mozilla.org/en-US/docs/Web/HTTP/Range_requests).

## Notes
Fork or pull requests are always welcome. Currently it seems have a little performance issue while generating WebP thumbnail by using libwebp under iOS.
