# NBtab

A high-performance pure Dart and Flutter library for parsing, laying out, vector-rendering, and playing Guitar Pro files (`.gp3`, `.gp4`, `.gp5`, `.gpx`, `.gp`), inspired by [alphaTab](https://github.com/CoderLine/alphaTab).

---

## Architecture

NBtab splits its core logic from the presentation layer so the parser, layout engine, and audio timeline run in pure Dart with zero `package:flutter` dependencies.

| Package Barrel | Scope | Flutter Dependency |
| :--- | :--- | :--- |
| `package:nbtab/nbtab.dart` | Models, GP3–GP8 parsers, 2D layout engine, audio timeline, playback clock | None (pure Dart) |
| `package:nbtab/nbtab_flutter.dart` | `NbTabViewer`, `NbTabController`, `ScorePainter`, `NbScoreTheme` | Yes (`package:flutter`) |


```

lib/
├── nbtab.dart            # Pure Dart public API
├── nbtab_flutter.dart    # Flutter rendering & controller API
└── src/
├── model/            # Score, MasterBar, Track, Staff, Measure, Voice, Beat, Note
├── parser/           # Gp3To5Parser, GpxParser, Gp7Parser, GpifParser, GpxFileSystem
├── layout/           # NbLayoutConfig, BarLayoutingInfo, ScoreLayoutEngine, ScoreLayout
├── synth/            # NbTabTimeline, NbTabAudioOutput, NbTabPlaybackClock
└── rendering/        # ScorePainter, NbTabViewer, NbTabController, NbScoreTheme

```

---

## Features

### 1. Guitar Pro File Parsing (Pure Dart)
- **Unified facade:** `GpParser.parse(bytes)` auto-detects formats via binary headers (`FICHIER GUITAR PRO v`, `BCFZ`/`BCFS`, `PK`).
- **Legacy binary formats:** `.gp3`, `.gp4`, and `.gp5` via `ByteStreamReader` and `Gp3To5Parser`, with per-bar recovery for corrupted inputs.
- **Modern container formats:**
  - `.gpx` (GP6): In-memory `BCFZ`/`BCFS` decompression with `GpxFileSystem`.
  - `.gp` (GP7/GP8): In-memory ZIP extraction via `package:archive` and XML parsing of `score.gpif` via `package:xml`.
- **Safety:** Enforces a 100 MB uncompressed extraction limit against zip bombs and memory exhaustion.

### 2. Data Model (Pure Dart)
- Full musical hierarchy: `Score`, `MasterBar`, `Track`, `Staff`, `Tuning`, `PlaybackInformation`, `Measure` (`Bar`), `Voice`, `Beat`, `Note`, `NoteAttribute`, `Chord`, `BendPoint`, `Automation`, and `TremoloPickingEffect`.
- Supports bends, slides, harmonics (including feedback), vibrato, dead/ghost notes, palm mutes, let ring, ties, trills, grace notes, tuplets, dynamics, and triplet feels.

### 3. Layout & Geometry Engine (Pure Dart)
- Immutable 2D primitives (`NbPoint`, `NbSize`, `NbRect`) and layout tree (`ScoreLayout`, `SystemLayout`, `MeasureLayout`, `StaffLayout`, `VoiceLayout`, `BeatLayout`, `NoteLayout`, `BeamGroup`).
- **Layout modes:** `LayoutMode.page` (vertical system wrapping) and `LayoutMode.horizontal` (single-row progression).
- **Display modes:** `StaveDisplayMode.tabOnly`, `StaveDisplayMode.scoreOnly`, `StaveDisplayMode.scoreAndTab`.
- **Spacing solver:** Logarithmic/power-law spring spacing (`BarLayoutingInfo`) with cross-track and cross-voice beat alignment at shared tick positions.
- **Notation & Tab geometry:** 4-, 6-, 7-, and 8-string tablature; treble (`g2`), bass (`f4`), alto (`c3`), and tenor (`c4`) clefs; key-signature-aware accidental staggering; ledger lines; stems; beams; tuplets; and measure headers.
- **Spatial indexing:** O(log N) binary-search hit-testing (`hitTest`, `systemAtY`, `measureAtX`, `visibleSystems`, `visibleMeasures`) and O(1) measure-indexed cursor interpolation (`cursorAtTick`, `cursorAt`).

### 4. Flutter Rendering & Controller
- `ScorePainter` (`CustomPainter`) pre-builds `Paint`, `Path`, and `TextPainter` caches once and culls off-screen systems/measures inside `paint()`.
- `NbTabViewer` widget, `NbTabController` (`play()`, `pause()`, `stop()`, cursor updates), and `NbScoreTheme`.
- Optional playback cursor line synced via `ScoreLayout.cursorAtTick()`.

### 5. Audio Timeline & Playback Clock (Pure Dart)
- `NbTabTimeline.fromScore()` converts a `Score` into deterministic tick/time-ordered MIDI events (`tempo`, `program`, `bend`, `dynamics`, `noteOff`, `noteOn`).
- Handles repeats, alternate endings, ties, tuplets, dots, triplet feels, tempo changes, and track mute/solo filtering.
- Abstract `NbTabAudioOutput` interface (bring-your-own synth/SF2 backend) and `NbTabPlaybackClock` for play/pause/stop/seek scheduling.

---

## Usage

### Parse & Compute Layout (Pure Dart)

```dart
import 'dart:io';
import 'package:nbtab/nbtab.dart';

void main() {
  final bytes = File('song.gp').readAsBytesSync();
  final score = GpParser.parse(bytes);

  final layout = ScoreLayoutEngine.compute(
    score,
    config: const NbLayoutConfig(
      mode: LayoutMode.page,
      staveMode: StaveDisplayMode.scoreAndTab,
      viewportWidth: 960,
      scale: 1.0,
    ),
  );

  final timeline = NbTabTimeline.fromScore(score);
  print('${score.title} — ${layout.systems.length} systems,${timeline.events.length} events');
}

```

### Render & Control in Flutter

```dart
import 'package:flutter/material.dart';
import 'package:nbtab/nbtab_flutter.dart';

class TabScreen extends StatelessWidget {
  final NbTabController controller;
  const TabScreen({super.key, required this.controller});

  @override
  Widget build(BuildContext context) {
    return NbTabViewer(
      controller: controller,
      theme: const NbScoreTheme(),
    );
  }
}

```

---

## Testing & Verification

```bash
flutter analyze
flutter test

```

Current test coverage includes **57/57 passing tests** and **0 analyzer issues**:

* `test/parser_test.dart`: Synthetic GP3 bytes, `ByteStreamReader`, format detection, error handling, batch fixture validation across GP3–GP8, and pure Dart isolation check.
* `test/layout_test.dart`: Page vs. horizontal wrapping, 4/6/7/8-string tab layouts, clef Y-mapping, accidental staggering, beams, tuplets, hit-testing, and cursor interpolation.
* `test/flutter_rendering_test.dart`: Widget/painter tests and golden verification (`test/goldens/nb_tab_viewer.png`).
* `test/synth_test.dart`: Tempo changes, repeat unrolling, alternate endings, ties, tuplets/triplet feel, mute/solo filtering, bend/dynamics events, clock behavior, and pure Dart isolation check.

---

## Current Status

* [x] **Phase 1:** Pure Dart data models & GP3–GP5 binary parser
* [x] **Phase 2:** Modern GP6 (`.gpx`) & GP7/GP8 (`.gp`) archive/XML decoders
* [x] **Phase 3:** Pure Dart 2D layout & geometry engine
* [x] **Phase 4:** Flutter rendering layer (`ScorePainter`, `NbTabViewer`, `NbTabController`, `NbScoreTheme`)
* [x] **Phase 5:** Pure Dart audio timeline, `NbTabAudioOutput` interface, `NbTabPlaybackClock`, and cursor wiring
* [ ] **Upcoming:** Built-in SF2 SoundFont audio backend, expanded theme/stroke-width customization, and example Flutter app

---

## Constraints

* `lib/src/model/`, `lib/src/parser/`, `lib/src/layout/`, and `lib/src/synth/` must contain **zero `package:flutter` imports**.
* Minimal dependencies (`archive`, `xml`).

```

