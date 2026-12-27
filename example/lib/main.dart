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

class _LoggingAudioOutput implements NbTabAudioOutput {
  @override
  void load(NbTabTimeline timeline) => debugPrint(
        'NbTabAudioOutput.load: ${timeline.events.length} events, '
        '${timeline.durationMs.toStringAsFixed(0)} ms',
      );

  @override
  void play() => debugPrint('NbTabAudioOutput.play');

  @override
  void pause() => debugPrint('NbTabAudioOutput.pause');

  @override
  void stop() => debugPrint('NbTabAudioOutput.stop');

  @override
  void dispose() => debugPrint('NbTabAudioOutput.dispose');
}

class ExamplePage extends StatefulWidget {
  const ExamplePage({super.key});

  @override
  State<ExamplePage> createState() => _ExamplePageState();
}

class _ExamplePageState extends State<ExamplePage> {
  final NbTabAudioOutput _output = _LoggingAudioOutput();
  NbTabController? _controller;
  Object? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final data = await rootBundle.load('assets/nightwish.gp5');
      final bytes = data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes);
      final score = GpParser.parse(bytes);
      if (!mounted) return;
      setState(() => _controller = NbTabController(score: score));
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  @override
  void dispose() {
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
        body: Center(child: Text('Failed to load score: $_error')),
      );
    }
    if (controller == null) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    return Scaffold(
      appBar: AppBar(title: Text(controller.score?.title ?? 'Nbtab example')),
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
