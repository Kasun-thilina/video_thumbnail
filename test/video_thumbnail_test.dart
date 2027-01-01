import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get_video_thumbnail/get_video_thumbnail.dart';
import 'package:get_video_thumbnail/src/video_thumbnail_method_channel.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const channel = MethodChannelVideoThumbnail.methodChannel;
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  const codec = StandardMethodCodec();

  late List<MethodCall> log;

  /// Stands in for the native side: acknowledges the outgoing call with `true`,
  /// then pushes the result back over the same channel keyed by `callId`, the
  /// way the Android implementation does.
  void mockNativeReply(String resultMethod, Object? result) {
    messenger.setMockMethodCallHandler(channel, (MethodCall call) async {
      log.add(call);
      final callId = (call.arguments as Map)['callId'] as int;

      scheduleMicrotask(() {
        messenger.handlePlatformMessage(
          channel.name,
          codec.encodeMethodCall(
            MethodCall(resultMethod, {'callId': callId, 'result': result}),
          ),
          (_) {},
        );
      });

      return true;
    });
  }

  setUp(() => log = <MethodCall>[]);

  tearDown(() => messenger.setMockMethodCallHandler(channel, null));

  test(
    'thumbnailFile forwards its arguments and resolves the native callback',
    () async {
      mockNativeReply('result#file', '/tmp/thumb.jpg');

      final file = await VideoThumbnail.thumbnailFile(
        video: 'video',
        thumbnailPath: 'path',
        imageFormat: ImageFormat.JPEG,
        maxWidth: 123,
        maxHeight: 456,
        quality: 45,
      );

      expect(file.path, '/tmp/thumb.jpg');

      final call = log.single;
      expect(call.method, 'file');

      final args = call.arguments as Map;
      expect(args['video'], 'video');
      expect(args['path'], 'path');
      expect(args['format'], ImageFormat.JPEG.index);
      expect(args['maxw'], 123);
      expect(args['maxh'], 456);
      expect(args['quality'], 45);
    },
  );

  test('thumbnailData returns the bytes sent back by the platform', () async {
    mockNativeReply('result#data', Uint8List.fromList(<int>[1, 2, 3, 4]));

    final bytes = await VideoThumbnail.thumbnailData(
      video: 'video',
      imageFormat: ImageFormat.PNG,
      quality: 10,
    );

    expect(bytes, <int>[1, 2, 3, 4]);
    expect(log.single.method, 'data');
    expect((log.single.arguments as Map)['format'], ImageFormat.PNG.index);
  });

  test('an error from the platform surfaces as a failed future', () async {
    mockNativeReply('result#error', 'boom');

    expect(
      VideoThumbnail.thumbnailData(video: 'video'),
      throwsA(isA<Exception>()),
    );
  });

  test('thumbnailsAt returns a frame per time, in order', () async {
    mockNativeReply('result#frames', [
      Uint8List.fromList(<int>[1]),
      Uint8List.fromList(<int>[2]),
    ]);

    final frames = await VideoThumbnail.thumbnailsAt(
      video: 'video',
      timesMs: [0, 500],
      accuracy: FrameAccuracy.fast,
    );

    expect(frames, [
      [1],
      [2],
    ]);
    final args = log.single.arguments as Map;
    expect(log.single.method, 'frames');
    expect(args['timesMs'], [0, 500]);
    expect(args['fast'], isTrue);
  });

  test('thumbnailsAt without times does not open the video', () async {
    mockNativeReply('result#frames', <Object>[]);

    expect(await VideoThumbnail.thumbnailsAt(video: 'v', timesMs: []), isEmpty);
    expect(log, isEmpty);
  });

  test('getVideoInfo returns the properties of the video', () async {
    mockNativeReply('result#info', {
      'durationMs': 7540,
      'width': 720,
      'height': 1280,
      'rotation': 90,
    });

    final info = await VideoThumbnail.getVideoInfo(video: 'video');

    expect(info.duration, const Duration(milliseconds: 7540));
    expect((info.width, info.height), (720, 1280));
    expect(info.rotation, 90);
  });

  test('thumbnails are exact unless asked otherwise', () async {
    mockNativeReply('result#data', Uint8List(1));

    await VideoThumbnail.thumbnailData(video: 'video');
    await VideoThumbnail.thumbnailData(
      video: 'video',
      accuracy: FrameAccuracy.fast,
    );

    expect(log.map((call) => (call.arguments as Map)['fast']), [false, true]);
  });

  group('on iOS, where the platform answers the call directly,', () {
    void mockDirectReply(Object? Function(MethodCall call) reply) {
      messenger.setMockMethodCallHandler(channel, (MethodCall call) async {
        log.add(call);
        return reply(call);
      });
    }

    setUp(() => debugDefaultTargetPlatformOverride = TargetPlatform.iOS);

    tearDown(() => debugDefaultTargetPlatformOverride = null);

    test('thumbnailFile returns the file at the path sent back', () async {
      mockDirectReply((_) => '/tmp/my folder/thumb.png');

      final file = await VideoThumbnail.thumbnailFile(video: '/tmp/video.mp4');

      expect(file.path, '/tmp/my folder/thumb.png');
    });

    test('thumbnailFiles returns one file per video, in order', () async {
      mockDirectReply((call) => '${(call.arguments as Map)['video']}.png');

      final files = await VideoThumbnail.thumbnailFiles(
        videos: ['/tmp/a.mp4', '/tmp/b.mp4'],
      );

      expect(files.map((f) => f.path), ['/tmp/a.mp4.png', '/tmp/b.mp4.png']);
      expect(log.map((call) => call.method), ['file', 'file']);
    });

    test('thumbnailData returns the bytes sent back', () async {
      mockDirectReply((_) => Uint8List.fromList(<int>[1, 2, 3, 4]));

      final bytes = await VideoThumbnail.thumbnailData(video: '/tmp/video.mp4');

      expect(bytes, <int>[1, 2, 3, 4]);
    });

    test('thumbnailsAt and getVideoInfo return the direct reply', () async {
      mockDirectReply(
        (call) => call.method == 'frames'
            ? [
                Uint8List.fromList(<int>[7]),
              ]
            : {'durationMs': 1000, 'width': 2, 'height': 1, 'rotation': 0},
      );

      expect(await VideoThumbnail.thumbnailsAt(video: 'v', timesMs: [0]), [
        [7],
      ]);
      final info = await VideoThumbnail.getVideoInfo(video: 'v');
      expect(info.duration, const Duration(seconds: 1));
    });

    test('a platform error surfaces as a PlatformException', () async {
      mockDirectReply((_) => throw PlatformException(code: 'Error -11800'));

      await expectLater(
        VideoThumbnail.thumbnailFile(video: '/tmp/video.mp4'),
        throwsA(isA<PlatformException>()),
      );
    });
  });
}
