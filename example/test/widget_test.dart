import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:video_thumbnail_example/main.dart';

void main() {
  const channel = MethodChannel('plugins.kasunthilina.dev/get_video_thumbnail');
  final onePixelPng = base64Decode(
    'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNk+M9QDwADhgGAWjR9awAAAABJRU5ErkJggg==',
  );

  late List<Map<Object?, Object?>> requests;

  setUp(() {
    requests = [];
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
          requests.add(call.arguments as Map<Object?, Object?>);
          return onePixelPng;
        });
  });

  testWidgets('loads a strip of frames, one per second', (tester) async {
    await tester.pumpWidget(const MyApp());
    await tester.pumpAndSettle();

    final strip = requests.where((r) => r['maxw'] == 160);
    expect(strip.map((r) => r['timeMs']), [
      for (var second = 0; second <= 6; second++) second * 1000,
    ]);
    expect(find.text('Frame at 0.0 s'), findsOneWidget);
  });

  testWidgets('loads the frame at the time selected', (tester) async {
    await tester.pumpWidget(const MyApp());
    await tester.pumpAndSettle();
    requests.clear();

    await tester.tap(find.byType(Slider)); // The middle of 7 seconds.
    await tester.pumpAndSettle();

    expect(requests.single['timeMs'], 3500);
    expect(find.text('Frame at 3.5 s'), findsOneWidget);

    await tester.ensureVisible(find.text('2.0 s'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('2.0 s'));
    await tester.pumpAndSettle();

    expect(requests.last['timeMs'], 2000);
    expect(find.text('Frame at 2.0 s'), findsOneWidget);
  });

  testWidgets('creates a thumbnail with the options selected', (tester) async {
    await tester.pumpWidget(const MyApp());
    await tester.pumpAndSettle();
    await tester.tap(find.text('All options'));
    await tester.pumpAndSettle();
    requests.clear();

    await tester.tap(find.text('Create in memory'));
    await tester.pump();

    expect(tester.takeException(), isNull);
    expect(requests.single['maxw'], 512);
    expect(requests.single['timeMs'], 0);
  });

  testWidgets('shows the error of a video that cannot be read', (tester) async {
    await tester.pumpWidget(const MyApp());
    await tester.pumpAndSettle();
    await tester.tap(find.text('All options'));
    await tester.pumpAndSettle();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          channel,
          (_) async => throw PlatformException(code: 'no such video'),
        );

    await tester.enterText(find.byType(TextField), '/missing.mp4');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Create in memory'));
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.textContaining('no such video'), findsOneWidget);
  });
}
