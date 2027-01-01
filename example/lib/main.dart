import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:get_video_thumbnail/get_video_thumbnail.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path_provider/path_provider.dart';

const sampleVideo =
    'https://flutter.github.io/assets-for-api-docs/assets/videos/butterfly.mp4';

/// Returns the frame of [video] at [timeMs] as a JPEG, ready for [Image.memory].
///
/// Without a `timeMs`, iOS and the web use the first frame and Android picks a
/// frame by itself. Keep it within the length of the video: past the end, iOS
/// throws.
Future<Uint8List> frameAt(String video, int timeMs) {
  return VideoThumbnail.thumbnailData(
    video: video,
    imageFormat: ImageFormat.JPEG,
    maxWidth: 512, // The height follows from the aspect ratio.
    quality: 75,
    timeMs: timeMs,
  );
}

/// Returns a small frame of [video] for each of [timesMs].
///
/// This opens the video once, so for a URL it is much faster than calling
/// [frameAt] for each time.
Future<List<Uint8List>> framesAt(String video, List<int> timesMs) {
  return VideoThumbnail.thumbnailsAt(
    video: video,
    timesMs: timesMs,
    imageFormat: ImageFormat.JPEG,
    maxWidth: 160,
    quality: 75,
  );
}

void main() => runApp(const MyApp());

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Video thumbnail example',
      theme: ThemeData(colorSchemeSeed: Colors.indigo),
      home: const DemoHome(),
    );
  }
}

class DemoHome extends StatefulWidget {
  const DemoHome({super.key});

  @override
  State<DemoHome> createState() => _DemoHomeState();
}

class _DemoHomeState extends State<DemoHome> {
  final _picker = ImagePicker();
  final _controller = TextEditingController(text: sampleVideo);
  String _video = sampleVideo;
  VideoInfo? _info;

  @override
  void initState() {
    super.initState();
    _loadInfo();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _applyVideo() {
    FocusManager.instance.primaryFocus?.unfocus();
    final video = _controller.text.trim();
    if (video.isEmpty || video == _video) return;
    setState(() {
      _video = video;
      _info = null;
    });
    _loadInfo();
  }

  Future<void> _loadInfo() async {
    final video = _video;
    try {
      final info = await VideoThumbnail.getVideoInfo(video: video);
      if (mounted && video == _video) setState(() => _info = info);
    } on Exception catch (e) {
      // The examples show why the video can't be read.
      debugPrint('No video info: $e');
    }
  }

  Future<void> _pickVideo(ImageSource source) async {
    final video = await _picker.pickVideo(source: source);
    if (video == null || !mounted) return; // Cancelled: keep the current video.
    _controller.text = video.path;
    _applyVideo();
  }

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 2,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Video thumbnail example'),
          actions: [
            if (_picker.supportsImageSource(ImageSource.camera))
              IconButton(
                onPressed: () => _pickVideo(ImageSource.camera),
                tooltip: 'Record a video',
                icon: const Icon(Icons.videocam),
              ),
            IconButton(
              onPressed: () => _pickVideo(ImageSource.gallery),
              tooltip: 'Pick a video',
              icon: const Icon(Icons.video_library),
            ),
          ],
          bottom: const TabBar(
            tabs: [
              Tab(text: 'Pick a time'),
              Tab(text: 'All options'),
            ],
          ),
        ),
        body: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
              child: TextField(
                controller: _controller,
                decoration: const InputDecoration(
                  border: OutlineInputBorder(),
                  isDense: true,
                  labelText: 'Video path or URL',
                ),
                keyboardType: TextInputType.url,
                textInputAction: TextInputAction.done,
                onEditingComplete: _applyVideo,
                onTapOutside: (_) => _applyVideo(),
              ),
            ),
            if (_info case final info?)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(
                  '${_seconds(info.duration.inMilliseconds)}, '
                  '${info.width} x ${info.height} px',
                ),
              ),
            Expanded(
              child: TabBarView(
                children: [
                  // The key starts the example over when the video changes.
                  TimeExample(
                    key: ValueKey(_video),
                    video: _video,
                    duration: _info?.duration,
                  ),
                  OptionsExample(video: _video, duration: _info?.duration),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Shows the frame at the time selected with a slider, and a strip of frames.
class TimeExample extends StatefulWidget {
  const TimeExample({super.key, required this.video, this.duration});

  final String video;

  /// Null until it is known.
  final Duration? duration;

  @override
  State<TimeExample> createState() => _TimeExampleState();
}

class _TimeExampleState extends State<TimeExample>
    with AutomaticKeepAliveClientMixin {
  static const _stripLength = 8;

  List<int> _stripTimesMs = const [];
  List<Uint8List> _strip = const [];
  late Future<Thumbnail> _thumbnail;
  int _timeMs = 0;

  @override
  bool get wantKeepAlive => true;

  @override
  void initState() {
    super.initState();
    _thumbnail = _load()..ignore();
    _loadStrip();
  }

  @override
  void didUpdateWidget(TimeExample oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.duration != oldWidget.duration) _loadStrip();
  }

  Future<void> _loadStrip() async {
    final durationMs = widget.duration?.inMilliseconds ?? 0;
    if (durationMs == 0) return;
    final timesMs = [
      for (var i = 0; i < _stripLength; i++) durationMs * i ~/ _stripLength,
    ];
    try {
      final strip = await framesAt(widget.video, timesMs);
      if (!mounted) return;
      setState(() {
        _stripTimesMs = timesMs;
        _strip = strip;
      });
    } on Exception catch (e) {
      debugPrint('No strip: $e');
    }
  }

  // Callers ignore() errors: the preview shows them, once it is on screen.
  Future<Thumbnail> _load() async {
    final timeMs = _timeMs;
    return (
      bytes: await frameAt(widget.video, timeMs),
      caption: 'Frame at ${_seconds(timeMs)}',
    );
  }

  void _select(int timeMs) {
    setState(() {
      _timeMs = timeMs;
      _thumbnail = _load()..ignore();
    });
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        ThumbnailPreview(thumbnail: _thumbnail),
        LabeledSlider(
          label: 'Time: ${_seconds(_timeMs)}',
          value: _timeMs,
          max: _lastTimeMs(widget.duration),
          step: 100,
          onChanged: (v) => setState(() => _timeMs = v),
          // Loads one frame per drag instead of one per slider step.
          onChangeEnd: _select,
        ),
        const SizedBox(height: 8),
        SizedBox(
          height: 90,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            itemCount: _strip.length,
            separatorBuilder: (_, _) => const SizedBox(width: 8),
            itemBuilder: (_, i) => InkWell(
              onTap: () => _select(_stripTimesMs[i]),
              child: Column(
                children: [
                  Expanded(child: Image.memory(_strip[i])),
                  Text(_seconds(_stripTimesMs[i])),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// Creates a thumbnail in memory or as a file, with every option of the plugin.
class OptionsExample extends StatefulWidget {
  const OptionsExample({super.key, required this.video, this.duration});

  final String video;

  /// Null until it is known.
  final Duration? duration;

  @override
  State<OptionsExample> createState() => _OptionsExampleState();
}

class _OptionsExampleState extends State<OptionsExample>
    with AutomaticKeepAliveClientMixin {
  Future<Thumbnail>? _thumbnail;
  ImageFormat _format = ImageFormat.JPEG;
  int _maxWidth = 512;
  int _maxHeight = 0;
  int _timeMs = 0;
  int _quality = 75;
  bool _fast = false;
  bool _attachHeaders = false;

  @override
  bool get wantKeepAlive => true;

  @override
  void didUpdateWidget(OptionsExample oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.video != oldWidget.video) _timeMs = 0;
  }

  Map<String, String>? get _headers => _attachHeaders
      ? const {'USERHEADER1': 'value 1', 'USERHEADER2': 'value 2'}
      : null;

  Future<Thumbnail> _createData() async {
    final bytes = await VideoThumbnail.thumbnailData(
      video: widget.video,
      headers: _headers,
      imageFormat: _format,
      maxWidth: _maxWidth,
      maxHeight: _maxHeight,
      timeMs: _timeMs,
      quality: _quality,
      accuracy: _fast ? FrameAccuracy.fast : FrameAccuracy.exact,
    );
    return (bytes: bytes, caption: 'In memory, ${await _describe(bytes)}');
  }

  Future<Thumbnail> _createFile() async {
    final file = await VideoThumbnail.thumbnailFile(
      video: widget.video,
      headers: _headers,
      // The web has no file system: the file is a blob URL there.
      thumbnailPath: kIsWeb ? null : (await getTemporaryDirectory()).path,
      imageFormat: _format,
      maxWidth: _maxWidth,
      maxHeight: _maxHeight,
      timeMs: _timeMs,
      quality: _quality,
      accuracy: _fast ? FrameAccuracy.fast : FrameAccuracy.exact,
    );
    final bytes = await file.readAsBytes();
    return (
      bytes: bytes,
      caption: 'File, ${await _describe(bytes)}\n${file.path}',
    );
  }

  void _show(Future<Thumbnail> thumbnail) {
    setState(() {
      _thumbnail = thumbnail..ignore();
    });
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        ThumbnailPreview(thumbnail: _thumbnail),
        const SizedBox(height: 8),
        Row(
          spacing: 8,
          children: [
            Expanded(
              child: FilledButton(
                onPressed: () => _show(_createData()),
                child: const Text('Create in memory'),
              ),
            ),
            Expanded(
              child: FilledButton.tonal(
                onPressed: () => _show(_createFile()),
                child: const Text('Create a file'),
              ),
            ),
          ],
        ),
        const SizedBox(height: 16),
        SegmentedButton<ImageFormat>(
          segments: [
            for (final format in ImageFormat.values)
              ButtonSegment(value: format, label: Text(format.name)),
          ],
          selected: {_format},
          onSelectionChanged: (v) => setState(() => _format = v.single),
        ),
        const SizedBox(height: 8),
        LabeledSlider(
          label: 'Time: ${_seconds(_timeMs)}',
          value: _timeMs,
          max: _lastTimeMs(widget.duration),
          step: 100,
          onChanged: (v) => setState(() => _timeMs = v),
        ),
        LabeledSlider(
          label: 'Max width: ${_pixels(_maxWidth)}',
          value: _maxWidth,
          max: 1024,
          step: 16,
          onChanged: (v) => setState(() => _maxWidth = v),
        ),
        LabeledSlider(
          label: 'Max height: ${_pixels(_maxHeight)}',
          value: _maxHeight,
          max: 1024,
          step: 16,
          onChanged: (v) => setState(() => _maxHeight = v),
        ),
        LabeledSlider(
          label: _format == ImageFormat.PNG
              ? 'Quality: not used for PNG'
              : 'Quality: $_quality',
          value: _quality,
          max: 100,
          step: 1,
          onChanged: _format == ImageFormat.PNG
              ? null
              : (v) => setState(() => _quality = v),
        ),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('Fast: use a nearby keyframe'),
          value: _fast,
          onChanged: kIsWeb ? null : (v) => setState(() => _fast = v),
        ),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('Send HTTP headers with the request'),
          value: _attachHeaders,
          onChanged: (v) => setState(() => _attachHeaders = v),
        ),
      ],
    );
  }
}

typedef Thumbnail = ({Uint8List bytes, String caption});

/// Shows a [thumbnail] with its caption, and its progress or error.
class ThumbnailPreview extends StatelessWidget {
  const ThumbnailPreview({super.key, required this.thumbnail});

  final Future<Thumbnail>? thumbnail;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return FutureBuilder(
      future: thumbnail,
      builder: (context, snapshot) {
        final loading = snapshot.connectionState == ConnectionState.waiting;
        final data = snapshot.data;
        return Column(
          children: [
            ConstrainedBox(
              // Keeps the controls visible in wide windows.
              constraints: BoxConstraints(
                maxHeight: MediaQuery.sizeOf(context).height * 0.4,
              ),
              child: AspectRatio(
                aspectRatio: 16 / 9,
                child: ColoredBox(
                  color: colors.surfaceContainerHighest,
                  child: switch (snapshot) {
                    // The previous thumbnail stays visible while loading.
                    _ when data != null => Image.memory(
                      data.bytes,
                      gaplessPlayback: true,
                    ),
                    AsyncSnapshot(hasError: true) => SingleChildScrollView(
                      padding: const EdgeInsets.all(8),
                      child: Text(
                        '${snapshot.error}',
                        style: TextStyle(color: colors.error),
                      ),
                    ),
                    _ => const SizedBox(),
                  },
                ),
              ),
            ),
            SizedBox(
              height: 4,
              child: loading ? const LinearProgressIndicator() : null,
            ),
            Padding(
              padding: const EdgeInsets.all(8),
              child: Text(
                loading ? 'Loading...' : data?.caption ?? '',
                textAlign: TextAlign.center,
              ),
            ),
          ],
        );
      },
    );
  }
}

class LabeledSlider extends StatelessWidget {
  const LabeledSlider({
    super.key,
    required this.label,
    required this.value,
    required this.max,
    required this.step,
    required this.onChanged,
    this.onChangeEnd,
  });

  final String label;
  final int value;
  final int max;
  final int step;
  final ValueChanged<int>? onChanged;
  final ValueChanged<int>? onChangeEnd;

  @override
  Widget build(BuildContext context) {
    final onChanged = max < step ? null : this.onChanged;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label),
        Slider(
          value: value.toDouble(),
          max: math.max(max, step).toDouble(),
          divisions: math.max(max ~/ step, 1),
          onChanged: onChanged == null ? null : (v) => onChanged(v.round()),
          onChangeEnd: (v) => onChangeEnd?.call(v.round()),
        ),
      ],
    );
  }
}

/// The last slider step within a video, or 0 if its [duration] is unknown.
int _lastTimeMs(Duration? duration) =>
    (duration?.inMilliseconds ?? 0) ~/ 100 * 100;

String _seconds(int timeMs) => '${(timeMs / 1000).toStringAsFixed(1)} s';

String _pixels(int size) => size == 0 ? 'not limited' : '$size px';

Future<String> _describe(Uint8List bytes) async {
  final image = await decodeImageFromList(bytes);
  final size = '${image.width} x ${image.height} px';
  image.dispose();
  return '$size, ${(bytes.length / 1024).toStringAsFixed(1)} KB';
}
