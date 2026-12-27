import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:nbtab/nbtab_flutter.dart';

void main() => runApp(const NbtabExampleApp());

class NbtabExampleApp extends StatelessWidget {
  const NbtabExampleApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Nbtab example',
      theme: ThemeData(useMaterial3: true),
      home: const ExamplePage(),
    );
  }
}

/// Renders [NbTabTimeline] to a WAV buffer via pure-Dart [NbTabPcmSynth] and
/// plays it over the Android `nbtab_example/audio` platform channel.
class _PlatformPcmAudioOutput implements NbTabSeekableAudioOutput {
  static const _channel = MethodChannel('nbtab_example/audio');
  static const _synth = NbTabPcmSynth();

  Future<void>? _loadFuture;
  bool _wantPlay = false;
  int _pendingSeekMs = 0;

  @override
  void load(NbTabTimeline timeline) {
    _wantPlay = false;
    _pendingSeekMs = 0;
    _loadFuture = _renderAndLoad(timeline);
  }

  Future<void> _renderAndLoad(NbTabTimeline timeline) async {
    try {
      final wav = await compute(_renderWav, timeline);
      await _channel.invokeMethod<void>('load', {'wav': wav});
      if (_pendingSeekMs > 0) {
        await _channel.invokeMethod<void>('seek', {'positionMs': _pendingSeekMs});
      }
      if (_wantPlay) {
        await _channel.invokeMethod<void>('play');
      }
    } on MissingPluginException {
      debugPrint('Audio channel not available on this platform.');
    } catch (e) {
      debugPrint('Audio load failed: $e');
    }
  }

  static Uint8List _renderWav(NbTabTimeline timeline) =>
      _synth.renderWav(timeline);

  @override
  void play() {
    _wantPlay = true;
    final pending = _loadFuture;
    if (pending != null) {
      pending.then((_) {
        if (_wantPlay) _invoke('play');
      });
    } else {
      _invoke('play');
    }
  }

  @override
  void pause() {
    _wantPlay = false;
    _invoke('pause');
  }

  @override
  void stop() {
    _wantPlay = false;
    _pendingSeekMs = 0;
    _invoke('stop');
  }

  @override
  void seek(double timeMs) {
    _pendingSeekMs = timeMs.round().clamp(0, 1 << 30);
    _invoke('seek', {'positionMs': _pendingSeekMs});
  }

  @override
  void dispose() {
    _wantPlay = false;
    _invoke('dispose');
  }

  Future<void> _invoke(String method, [Map<String, Object?>? args]) async {
    try {
      await _channel.invokeMethod<void>(method, args);
    } on MissingPluginException {
      // No native audio backend on this platform.
    } catch (e) {
      debugPrint('Audio $method failed: $e');
    }
  }
}

class ExamplePage extends StatefulWidget {
  const ExamplePage({super.key});

  @override
  State<ExamplePage> createState() => _ExamplePageState();
}

class _ExamplePageState extends State<ExamplePage> {
  static const _pickerChannel = MethodChannel('nbtab_example/file_picker');

  final _PlatformPcmAudioOutput _output = _PlatformPcmAudioOutput();
  NbTabController? _controller;
  String? _fileName;
  Object? _error;

  @override
  void initState() {
    super.initState();
    _loadAsset();
  }

  Future<void> _loadAsset() async {
    try {
      final data = await rootBundle.load('assets/nightwish.gp5');
      final bytes = data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes);
      final score = GpParser.parse(bytes);
      if (!mounted) return;
      setState(() {
        _fileName = 'nightwish.gp5';
        _controller = NbTabController(score: score);
      });
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  Future<void> _importGpFile() async {
    try {
      final result =
          await _pickerChannel.invokeMapMethod<String, dynamic>('pickGpFile');
      if (result == null) return;
      final name = result['name'] as String? ?? 'imported.gp';
      final bytes = result['bytes'] as Uint8List?;
      if (bytes == null || bytes.isEmpty) return;
      _loadScoreBytes(name, bytes);
    } on MissingPluginException {
      if (!mounted) return;
      await _showPathImportDialog();
    } catch (e) {
      _showSnack('Failed to import file: $e');
    }
  }

  Future<void> _showPathImportDialog() async {
    final textController = TextEditingController();
    final path = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Import Guitar Pro file'),
        content: TextField(
          controller: textController,
          decoration: const InputDecoration(
            labelText: 'File path (.gp, .gp3, .gp4, .gp5, .gpx)',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, textController.text.trim()),
            child: const Text('Open'),
          ),
        ],
      ),
    );
    textController.dispose();
    if (path == null || path.isEmpty) return;
    try {
      final file = File(path);
      final bytes = await file.readAsBytes();
      _loadScoreBytes(file.uri.pathSegments.last, bytes);
    } catch (e) {
      _showSnack('Failed to read file: $e');
    }
  }

  void _loadScoreBytes(String name, Uint8List bytes) {
    try {
      final score = GpParser.parse(bytes);
      final controller = _controller;
      if (controller != null) {
        controller.stop();
        controller.score = score;
        setState(() {
          _fileName = name;
          _error = null;
        });
      } else {
        setState(() {
          _fileName = name;
          _error = null;
          _controller = NbTabController(score: score);
        });
      }
      _showSnack('Loaded $name');
    } catch (e) {
      _showSnack('Failed to parse $name: $e');
    }
  }

  void _showSnack(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  void dispose() {
    _output.dispose();
    _controller?.dispose();
    super.dispose();
  }

  void _toggleTrack(Track track, {bool? mute, bool? solo}) {
    final controller = _controller;
    if (controller == null) return;
    if (mute != null) track.playbackInfo.isMute = mute;
    if (solo != null) track.playbackInfo.isSolo = solo;
    controller.refreshTimeline();
  }

  @override
  Widget build(BuildContext context) {
    final controller = _controller;
    if (_error != null) {
      return Scaffold(
        appBar: AppBar(
          title: const Text('Nbtab example'),
          actions: [
            IconButton(
              tooltip: 'Import GP file',
              icon: const Icon(Icons.file_open),
              onPressed: _importGpFile,
            ),
          ],
        ),
        body: Center(child: Text('Failed to load score: $_error')),
      );
    }
    if (controller == null) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    final title = controller.score?.title.isNotEmpty == true
        ? controller.score!.title
        : (_fileName ?? 'Nbtab example');
    return Scaffold(
      appBar: AppBar(
        title: Text(title),
        actions: [
          IconButton(
            tooltip: 'Import GP file',
            icon: const Icon(Icons.file_open),
            onPressed: _importGpFile,
          ),
        ],
      ),
      body: ListenableBuilder(
        listenable: controller,
        builder: (context, _) {
          final timeline = controller.timeline;
          final maxTick = timeline.totalTicks <= 0 ? 1 : timeline.totalTicks;
          final tick = controller.playbackTick.clamp(0, maxTick);
          final tracks = controller.score?.tracks ?? const <Track>[];
          return Column(
            children: [
              Wrap(
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 8,
                runSpacing: 4,
                children: [
                  IconButton(
                    tooltip: 'Play',
                    icon: const Icon(Icons.play_arrow),
                    onPressed: () => controller.play(output: _output),
                  ),
                  IconButton(
                    tooltip: 'Pause',
                    icon: const Icon(Icons.pause),
                    onPressed: controller.pause,
                  ),
                  IconButton(
                    tooltip: 'Stop',
                    icon: const Icon(Icons.stop),
                    onPressed: controller.stop,
                  ),
                  SizedBox(
                    width: 180,
                    child: Slider(
                      value: tick.toDouble(),
                      max: maxTick.toDouble(),
                      onChanged: (value) => controller.seekTick(value.round()),
                    ),
                  ),
                  SegmentedButton<StaveDisplayMode>(
                    segments: const [
                      ButtonSegment(
                        value: StaveDisplayMode.tabOnly,
                        label: Text('Tab'),
                      ),
                      ButtonSegment(
                        value: StaveDisplayMode.scoreOnly,
                        label: Text('Sheet'),
                      ),
                      ButtonSegment(
                        value: StaveDisplayMode.scoreAndTab,
                        label: Text('Both'),
                      ),
                    ],
                    selected: {controller.staveDisplayMode},
                    onSelectionChanged: (selection) {
                      if (selection.isNotEmpty) {
                        controller.staveDisplayMode = selection.first;
                      }
                    },
                  ),
                ],
              ),
              Wrap(
                spacing: 12,
                children: [
                  for (final track in tracks)
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          track.name.isEmpty
                              ? 'Track ${track.index + 1}'
                              : track.name,
                        ),
                        const SizedBox(width: 4),
                        FilterChip(
                          label: const Text('M'),
                          selected: track.playbackInfo.isMute,
                          onSelected: (value) =>
                              _toggleTrack(track, mute: value),
                        ),
                        FilterChip(
                          label: const Text('S'),
                          selected: track.playbackInfo.isSolo,
                          onSelected: (value) =>
                              _toggleTrack(track, solo: value),
                        ),
                      ],
                    ),
                ],
              ),
              Expanded(child: NbTabViewer(controller: controller)),
            ],
          );
        },
      ),
    );
  }
}
