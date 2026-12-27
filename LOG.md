# LOG.md — Nbtab Development Log

## [2026-09-24] - Phase 1: Foundation & Core Data Models (Pure Dart)

### Initialized Project Infrastructure
* Created `pubspec.yaml` configured for pure Dart execution (zero `package:flutter` dependencies) with minimal parser dependencies (`archive`, `xml`) and dev dependencies (`test`, `lints`).
* Resolved package dependencies via `dart pub get`.
* Established workspace directory tree:
  * `lib/src/model/` — Core musical data models.
  * `lib/src/parser/` — Binary and container decoders.
  * `lib/src/layout/` — 2D score geometry engine (Phase 3 placeholder).
  * `lib/src/rendering/` — Presentation/canvas painters (Phase 4 placeholder).
  * `lib/src/synth/` — Audio timeline and synth interfaces (Phase 5 placeholder).
  * `test/` — Unit test suite.
* Created `lib/nbtab.dart` defining public exports.

### Implemented Pure Dart Data Models (`lib/src/model/`)
* [enums.dart](file:///c:/Users/NTK-WIN/Desktop/projects/NBtab/lib/src/model/enums.dart): Defined musical enums (`DurationValue`, `DynamicValue`, `Clef`, `AccentuationType`, `HarmonicType`, `SlideInType`, `SlideOutType`, `VibratoType`, `BrushType`, `PickStroke`, `FadeType`, `GraceType`, `TripletFeel`, `AutomationType`, `BarLineStyle`).
* [note.dart](file:///c:/Users/NTK-WIN/Desktop/projects/NBtab/lib/src/model/note.dart): Created `Note` and `NoteAttribute` models supporting pitch, fret, string, ghost notes, dead notes, ties, bends, harmonics, slides, vibrato, and fingerings.
* [beat.dart](file:///c:/Users/NTK-WIN/Desktop/projects/NBtab/lib/src/model/beat.dart): Created `Beat`, `BendPoint`, `Chord`, `Automation`, and `TremoloPickingEffect` models.
* [voice.dart](file:///c:/Users/NTK-WIN/Desktop/projects/NBtab/lib/src/model/voice.dart): Created `Voice` model managing polyphonic beat sequences within measures.
* [measure.dart](file:///c:/Users/NTK-WIN/Desktop/projects/NBtab/lib/src/model/measure.dart): Created `Measure` model and `Bar` compatibility alias with master bar property delegation.
* [track.dart](file:///c:/Users/NTK-WIN/Desktop/projects/NBtab/lib/src/model/track.dart): Created `Track`, `Staff`, `Tuning`, and `PlaybackInformation` models.
* [score.dart](file:///c:/Users/NTK-WIN/Desktop/projects/NBtab/lib/src/model/score.dart): Created root `Score` model and `MasterBar` container for song metadata, global tempo, repeats, and tracks.
* [model.dart](file:///c:/Users/NTK-WIN/Desktop/projects/NBtab/lib/src/model/model.dart): Barrel export for all model entities.

### Implemented Legacy Binary Decoders (`lib/src/parser/`)
* [byte_stream_reader.dart](file:///c:/Users/NTK-WIN/Desktop/projects/NBtab/lib/src/parser/byte_stream_reader.dart): Pure Dart high-performance binary buffer reader wrapping `ByteData` and `Uint8List`, providing bounds checks, endian conversions, Pascal strings, bitfield extraction, and RGB/ARGB decoding.
* [gp3_to_5_parser.dart](file:///c:/Users/NTK-WIN/Desktop/projects/NBtab/lib/src/parser/gp3_to_5_parser.dart): Unified binary decoder supporting Guitar Pro 3, 4, and 5 (`.gp3`, `.gp4`, `.gp5`) formats translating file streams into the unified score hierarchy:
  * Format detection and version parsing (`v3.00` - `v5.10`).
  * Song information, author/copyright metadata, and notice lines.
  * Triplet feel, lyrics, page setups, and tempo automations.
  * 4-port 16-channel MIDI channel configuration.
  * Master bars (time signatures, repeat starts/counts, alternate endings, markers, double bars).
  * Instrument tracks (tunings, capos, MIDI programs, clef auto-selection, RSE banks).
  * Multi-voice measures with empty-voice skipping optimizations.
  * Beats and notes decoding bitfields, chords, dynamics, tuplets, beat effects (tremolo bar, brushes, slap/pop, pick strokes), and note effects (bends, grace notes, tremolo picking, slides, harmonics, trills).
  * Defensive error handling with individual bar recovery to prevent crashes on corrupted inputs.
* [parser.dart](file:///c:/Users/NTK-WIN/Desktop/projects/NBtab/lib/src/parser/parser.dart): Public parser facade exposing `GpParser.parse()`.

### Verification & Testing
* Created [test/parser_test.dart](file:///c:/Users/NTK-WIN/Desktop/projects/NBtab/test/parser_test.dart):
  * Unit tests validating `ByteStreamReader` numeric, boolean, float, and string extraction.
  * Synthetic byte array tests constructing in-memory GP3 streams from scratch.
  * Defensive parser tests verifying format exception handling on invalid headers.
  * Real-world fixture tests verifying parsing of `.gp3`, `.gp4`, and `.gp5` files from test suite (`bends.gp3`, `bends.gp4`, `bends.gp5`, `full-song.gp5`).
  * Batch validation across all sample `.gp3`, `.gp4`, and `.gp5` fixture files in the repository.
  * Architectural constraint test enforcing 0 `package:flutter` dependencies across `lib/`.
* Validation results: `dart analyze` reports zero issues; `dart test` reports 12/12 passing tests.

## [2026-10-06] - Phase 2: Modern Format Decoders (.gpx, .gp / GP6, GP7, GP8)

### Implemented Modern Format Parsers (`lib/src/parser/`)
* [gpx_file_system.dart](file:///c:/Users/NTK-WIN/Desktop/projects/NBtab/lib/src/parser/gpx_file_system.dart): Completely overhauled BCFZ/BCFS filesystem container extractor:
  * High-performance, O(N) in-memory decompressor using preallocated byte buffers instead of quadratic allocations.
  * Correct handling of BCFS 4-byte header stripping for both compressed (`BCFZ`) and uncompressed (`BCFS`) archives.
  * Fixed sector traversal bug by isolating data pointer sector offsets from outer directory iteration offsets.
  * Enforced 100 MB max uncompressed limit to safeguard against zip bombs and memory exhaustion attacks.
* [gpif_parser.dart](file:///c:/Users/NTK-WIN/Desktop/projects/NBtab/lib/src/parser/gpif_parser.dart): Pure Dart XML schema traversal engine for modern Guitar Pro `score.gpif` schemas using `package:xml`:
  * Parses `<Score>` metadata (title, subtitle, artist, album, words, music, copyright, tabber, instructions, notices).
  * Parses `<MasterTrack>` track mappings and global tempo automations.
  * Parses `<Tracks>` specifications (name, color, playback state, MIDI channels/programs, percussions, tunings, capos, diagram/chord collections).
  * Parses `<MasterBars>` (time signatures, free time, double bars, sections/markers, repeat starts, repeat counts, alternate endings bitmasks, triplet feel variants, key signatures).
  * Parses `<Bars>` (clefs, voices).
  * Parses `<Voices>` and `<Beats>` (rhythm references, dynamics, fades, tremolo picking, chord references, text, lyrics, grace notes, whammy points, brushes, pick strokes, slap/pop, vibrato).
  * Parses `<Notes>` (1-indexed guitar strings, fret numbers, ghost notes, dead notes, palm mutes, let ring, harmonics, bends, slides, ties, trills, fingerings).
  * Parses `<Rhythms>` (note values including quadrupleWhole and doubleWhole, augmentation dots, primary tuplets).
  * Assembles complete score hierarchy with proper cloning of shared beats/notes across polyphonic voices and measures.
* [gpx_parser.dart](file:///c:/Users/NTK-WIN/Desktop/projects/NBtab/lib/src/parser/gpx_parser.dart): Decoder for Guitar Pro 6 (`.gpx`) format:
  * Unpacks in-memory BCFZ/BCFS filesystem via `GpxFileSystem.extract()`.
  * Extracts embedded `score.gpif` XML and decodes it via `GpifParser.parse()`.
* [gp7_parser.dart](file:///c:/Users/NTK-WIN/Desktop/projects/NBtab/lib/src/parser/gp7_parser.dart): Decoder for Guitar Pro 7 & 8 (`.gp`) formats:
  * Unpacks ZIP container archives in-memory using `archive` package's `ZipDecoder`.
  * Enforces strict 100 MB extraction limits for zip bomb protection.
  * Extracts embedded `score.gpif` (or `Content/score.gpif`) and decodes it via `GpifParser.parse()`.
* [parser.dart](file:///c:/Users/NTK-WIN/Desktop/projects/NBtab/lib/src/parser/parser.dart): Updated unified parser facade:
  * Added `GpFormat` enum (`gp3To5`, `gpx`, `gp7To8`).
  * Implemented header detection via `GpParser.detectFormat()`:
    * `PK\x03\x04`, `PK\x05\x06`, `PK\x07\x08` -> routes to `Gp7Parser.parse()`.
    * `BCFZ`, `BCFS` -> routes to `GpxParser.parse()`.
    * `FICHIER GUITAR PRO v` -> routes to `Gp3To5Parser.parse()`.
  * Exports all decoders and data readers.

### Enhanced Pure Dart Data Models (`lib/src/model/`)
* [enums.dart](file:///c:/Users/NTK-WIN/Desktop/projects/NBtab/lib/src/model/enums.dart): Added `DurationValue.doubleWhole`, `DurationValue.quadrupleWhole`, `HarmonicType.feedback`, `AccentuationType.tenuto`, `FadeType.fadeOut`, `FadeType.volumeSwell`, and extended `TripletFeel` enum values.
* [beat.dart](file:///c:/Users/NTK-WIN/Desktop/projects/NBtab/lib/src/model/beat.dart): Added deep `clone()` methods to `Beat`, `BendPoint`, `Automation`, and `TremoloPickingEffect`.
* [note.dart](file:///c:/Users/NTK-WIN/Desktop/projects/NBtab/lib/src/model/note.dart): Added deep `clone()` methods to `Note` and `NoteAttribute`.

### Verification & Testing
* Expanded [test/parser_test.dart](file:///c:/Users/NTK-WIN/Desktop/projects/NBtab/test/parser_test.dart):
  * Added `Gp6Parser (.gpx) Real-World Fixtures` testing `bends.gpx`, `accentuations.gpx`, `chords.gpx`, and batch validation across all 35 `.gpx` test files in `guitarpro6/`.
  * Added `Gp7Parser (.gp) Real-World Fixtures` testing `bends.gp`, `serenade.gp`, and batch validation across all 52 `.gp` test files in `guitarpro7/`.
  * Added `Gp8Parser (.gp) Real-World Fixtures` testing `bank-change.gp`, `beat-tempo-change.gp`, and batch validation across all 45 `.gp` test files in `guitarpro8/`.
  * Added `Format Detection & Defensive Parsing` testing automatic detection of ZIP, BCFZ, and legacy headers, plus invalid/corrupt archive rejections.
  * Verified architectural constraints: 0 `package:flutter` dependencies across `lib/`.
* Validation results: `dart analyze` reports zero issues; `dart test` reports 27/27 passing tests (100% of all GP3, GP4, GP5, GP6, GP7, and GP8 test suites pass).

## [2026-12-08] - Phase 3: Layout & Geometry Engine (Pure Dart)

### Implemented Pure Dart Geometry, Config & Spacing (`lib/src/layout/`)
* [geometry.dart](file:///c:/Users/NTK-WIN/Desktop/projects/NBtab/lib/src/layout/geometry.dart): Added immutable 2D primitives (`NbPoint`, `NbSize`, `NbRect`) with containment, overlap, translation, and scaling operations.
* [layout_config.dart](file:///c:/Users/NTK-WIN/Desktop/projects/NBtab/lib/src/layout/layout_config.dart): Added `LayoutMode` (`page`, `horizontal`), `StaveDisplayMode` (`tabOnly`, `scoreOnly`, `scoreAndTab`), `NbPadding`, and `NbLayoutConfig` supporting viewport width wrapping, zoom/scale factor, active track filtering, bars-per-row, stretch force, and spacing ratio.
* [bar_layouting_info.dart](file:///c:/Users/NTK-WIN/Desktop/projects/NBtab/lib/src/layout/bar_layouting_info.dart): Implemented `Spring` and `BarLayoutingInfo` pre-pass horizontal solver using alphaTab's power-law/logarithmic spring formula (`phi = (duration / minDuration)^log2(spacingRatio)`), minimum stretch force collision guards, grace-beat pre-spring reservation, and system-wide `minDuration` reconciliation.

### Implemented Immutable Layout Tree, Spatial Indexing & Engine (`lib/src/layout/`)
* [layout_result.dart](file:///c:/Users/NTK-WIN/Desktop/projects/NBtab/lib/src/layout/layout_result.dart): Added immutable layout hierarchy (`ScoreLayout`, `SystemLayout`, `MeasureLayout`, `StaffLayout`, `VoiceLayout`, `BeatLayout`, `NoteLayout`, `BeamGroup`, `HeaderElement`, `LayoutHitResult`, `CursorPosition`) with O(log N) binary-search spatial hit-testing (`hitTest`, `systemAtY`, `measureAtX`, `visibleSystems`, `visibleMeasures`) and O(1) measure-indexed playback cursor interpolation (`cursorAtTick`, `cursorAt`).
* [score_layout_engine.dart](file:///c:/Users/NTK-WIN/Desktop/projects/NBtab/lib/src/layout/score_layout_engine.dart): Implemented `ScoreLayoutEngine.compute()` translating `Score` models into scaled 2D geometry:
  * Page wrapping vs. horizontal single-row layout with fixed-overhead bar justification.
  * Cross-track/cross-voice beat X alignment at shared tick positions.
  * Guitar tablature geometry (4, 6, 7, and 8-string layouts, fret bounds, bend/slide/articulation offsets).
  * Standard notation geometry (5-line staves, `g2`/`f4`/`c3`/`c4` clef Y-mapping, key-signature-aware accidental resolution with chord collision staggering, ledger lines, stem direction/length calculation, and `BeamGroup` slope/tuplet placement).
  * Measure headers and markers (clefs, key signatures, time signatures, repeats, barlines, tempos, section markers, alternate endings).
* [layout.dart](file:///c:/Users/NTK-WIN/Desktop/projects/NBtab/lib/src/layout/layout.dart) & [lib/nbtab.dart](file:///c:/Users/NTK-WIN/Desktop/projects/NBtab/lib/nbtab.dart): Exported all public layout classes and configurations.

### Verification & Testing
* Created [test/layout_test.dart](file:///c:/Users/NTK-WIN/Desktop/projects/NBtab/test/layout_test.dart): Verified zero `package:flutter` imports in `lib/src/layout/`, geometry primitives, page vs. horizontal wrapping across viewport widths and zoom scales, stave display modes, 4/6/7/8-string tab layouts and articulations, treble/bass/alto clef Y-mapping, accidental collision staggering, beam grouping, dense subdivisions with tuplets and grace notes, multi-track Y-stacking and beat alignment, spatial hit-testing, and playback cursor interpolation.
* Validation results: `dart analyze lib test` reports 0 issues; `dart test` reports 38/38 passing tests (11 new layout tests + 27 existing parser tests).

## [2026-12-24] - Repository Cleanup & Full Commit
* Removed all `.gitignore` files across the `NBtab` working directory (root `.gitignore` and 6 nested `.gitignore` files under `alphaTab-develop/`).
* Staged and committed the entire `NBtab` working directory (including Phase 3 layout engine, tests, and `alphaTab-develop/`).


test notes
## [2026-12-27] - Phase 4: Flutter Presentation Layer

### Baseline Check & Repo Fixes
* Resolved missing package dependencies with `flutter pub get --offline` (online `dart pub get` timed out during download). Baseline after resolve: `dart analyze lib test` 0 issues, 38/38 tests passing.
* Updated the architecture constraint test in `test/parser_test.dart` to enforce zero `package:flutter` imports in the pure Dart core (`lib/src/model/`, `lib/src/parser/`, `lib/src/layout/`, `lib/src/synth/`, `lib/nbtab.dart`) now that `lib/src/rendering/` is the Flutter layer.
* Converted `pubspec.yaml` to a Flutter package (added `flutter` SDK dependency and `flutter_test` dev dependency; pure Dart core directories remain Flutter-free).

### Implemented Flutter Rendering Layer (`lib/src/rendering/`)
* [score_painter.dart](lib/src/rendering/score_painter.dart): Added `NbScoreTheme` and `ScorePainter extends CustomPainter` consuming immutable `ScoreLayout`:
  * Pre-builds all `Paint`, immutable normalized `Path` musical symbols (noteheads, flags, clefs, rests, accidentals, tie, slur, slide, bend, vibrato, harmonic, accent), and `TextPainter` glyphs once in the constructor; `paint()` creates no `Paint`/`Path`/`TextPainter`.
  * Viewport culling through `ScoreLayout.visibleSystems()` and `ScoreLayout.visibleMeasures()` plus per-element bounds checks.
  * Draws standard notation (5-line staves, hollow/filled noteheads, ledger lines, accidentals, rests, stems, flags, beams, tuplets), tablature (4/6/7/8 strings, fret numbers, ghost `(n)`, dead `X`), headers/barlines/repeats/clefs/key signatures/time signatures, tempo/section/alternate-ending markers, system accolade, and guitar techniques (bends, slides, harmonics, vibrato, palm mutes, staccato/accent, ties, hammer/pull slurs, grace notes).
* [nb_tab_controller.dart](lib/src/rendering/nb_tab_controller.dart): Added `NbTabController extends ChangeNotifier` managing score, cached `ScoreLayout`, zoom (`0.25`–`4.0`), `LayoutMode`, `StaveDisplayMode`, active track filtering, viewport width, and theme.
* [nb_tab_viewer.dart](lib/src/rendering/nb_tab_viewer.dart): Added `NbTabViewer` widget with `LayoutBuilder` viewport width sync, pinch zoom and single-finger pan gestures, two-axis scrolling with viewport rect passed to `ScorePainter`.
* [rendering.dart](lib/src/rendering/rendering.dart) & [nbtab_flutter.dart](lib/nbtab_flutter.dart): Added rendering barrel and Flutter public barrel exporting `nbtab.dart` + rendering APIs while keeping `lib/nbtab.dart` pure Dart.

### Verification & Testing
* Added [test/flutter_rendering_test.dart](test/flutter_rendering_test.dart): architecture boundary check, controller state tests, painter glyph caching & full-feature paint smoke tests across 4/6/7/8 strings and all stave modes, viewport culling test, `shouldRepaint` test, widget render/viewport sync test, pinch-zoom and drag-pan gesture tests, and a golden test (`test/goldens/nb_tab_viewer.png`).
* Validation results: `flutter analyze` reports 0 issues; `flutter test` reports 47/47 passing tests (38 existing parser/layout tests + 9 new rendering tests).

## [2026-12-27] - Phase 5: Audio Engine & Playback Synchronization

### Implemented Pure Dart MIDI Timeline (`lib/src/synth/`)
* [timeline.dart](lib/src/synth/timeline.dart): Added `NbTabTimeline.fromScore()` generating deterministic tick/time-ordered `NbMidiEvent`s (`tempo`, `program`, `bend`, `dynamics`, `noteOff`, `noteOn`):
  * Expands repeats and alternate endings using repeat-group/iteration logic matching alphaTab's playback controller.
  * Applies time signatures, tempo automations (master bar ratio-position and beat-level), performance dynamics, MIDI programs/channels, pitch bend points, ties (merged note-on/note-off spans), tuplets, dots, and triplet feels (triplet/dotted/Scottish 8th and 16th pairs).
  * Filters muted tracks and honors solo tracks; builds a tempo map with tick/millisecond conversion and bar/beat cursor positions (`positionAtTick`, `timeMsAtTick`, `tickAtTimeMs`).
* [audio_output.dart](lib/src/synth/audio_output.dart): Added abstract `NbTabAudioOutput` backend interface (`load`, `play`, `pause`, `stop`, `dispose`).
* [playback_clock.dart](lib/src/synth/playback_clock.dart): Added pure Dart `NbTabPlaybackClock` mapping elapsed time to timeline positions, with play/pause/stop/seek, periodic updates, injectable clock, and optional audio output transport hooks.
* [synth.dart](lib/src/synth/synth.dart) & [lib/nbtab.dart](lib/nbtab.dart): Exported the synth API from the pure Dart barrel.

### Playback Cursor Integration (`lib/src/rendering/`)
* [nb_tab_controller.dart](lib/src/rendering/nb_tab_controller.dart): Added lazy `timeline`, `cursor`, `isPlaying`, `playbackTick`, and `play()`/`pause()`/`stop()` transport controls. Position callbacks resolve the cursor via `ScoreLayout.cursorAtTick()` and notify listeners; score changes reset playback.
* [score_painter.dart](lib/src/rendering/score_painter.dart) & [nb_tab_viewer.dart](lib/src/rendering/nb_tab_viewer.dart): Added optional `cursor` rendering using the theme accent color and passed `NbTabController.cursor` into the painter.

### Verification & Testing
* Added [test/synth_test.dart](test/synth_test.dart): architecture check for zero `package:flutter` imports in `lib/src/synth/`, tempo-change millisecond mapping, repeat unrolling, alternate-ending iteration selection, tie merging, tuplet durations and triplet-feel timing, mute/solo track filtering, dynamics/program/bend/velocity events, and playback clock position/output/transport behavior.
* Added a controller playback test in [test/flutter_rendering_test.dart](test/flutter_rendering_test.dart) verifying the clock drives `NbTabController.cursor` via `ScoreLayout.cursorAtTick`.
* Validation results: `flutter analyze` reports 0 issues; `flutter test` reports 57/57 passing tests.

## [2026-12-27] - Playback Cursor Golden & Example App

### Playback Cursor Coverage
* Updated [test/flutter_rendering_test.dart](test/flutter_rendering_test.dart):
  * Extended `shouldRepaint` test to verify cursor changes trigger repaint.
  * Added `ScorePainter` active cursor paint smoke test.
  * Added widget golden test `golden: playback cursor line` seeking via `NbTabController.seekTick()` and generating [test/goldens/nb_cursor.png](test/goldens/nb_cursor.png).
* Added `NbTabController.seekTick()` and `refreshTimeline()` (refactored shared clock creation) in [lib/src/rendering/nb_tab_controller.dart](lib/src/rendering/nb_tab_controller.dart).

### Minimal Example App (`example/`)
* Added [example/pubspec.yaml](example/pubspec.yaml) depending on `nbtab` via path with bundled asset [example/assets/nightwish.gp5](example/assets/nightwish.gp5) (copied from `alphaTab-develop/packages/alphatab/test-data/guitarpro5/nightwish.gp5`).
* Added [example/lib/main.dart](example/lib/main.dart): loads the bundled fixture with `GpParser.parse()`, displays it in `NbTabViewer`, provides play/pause/stop/seek controls, logging `NbTabAudioOutput`, and per-track mute/solo `FilterChip` toggles that call `refreshTimeline()`.

### Verification & Testing
* Ran `flutter pub get --offline` in `example/`.
* `flutter analyze` (root): 0 issues; `flutter analyze` (`example/`): 0 issues.
* `flutter test`: 59/59 passing tests (including the new cursor golden).

## [2026-12-27] - Android arm64 Build Check

* Generated the Android platform scaffold for [example/](example/) using `flutter create --platforms=android --project-name nbtab_example .`.
* Removed the auto-generated `example/test/widget_test.dart` (referenced a non-existent `MyApp`) and `example/analysis_options.yaml` (included missing `flutter_lints`), so `example/` analyzes cleanly.
* Built the arm64 release APK: `cd example && flutter build apk --release --target-platform android-arm64`.
  * Output: `example/build/app/outputs/flutter-apk/app-release.apk` (15.8 MB).
  * Verified ABI contents: only `lib/arm64-v8a/libapp.so` and `lib/arm64-v8a/libflutter.so`; both are ELF 64-bit ARM aarch64 shared objects.
* Verification: `flutter analyze` in `example/` reports 0 issues; arm64 release APK build succeeded.

## [2026-12-27] - Audio Playback, Tap-to-Seek, Tab-Only Mode & GP File Import

### Pure Dart Synth & Timeline (`lib/src/synth/`)
* [timeline.dart](lib/src/synth/timeline.dart): Added `NbTabTimeline.tickAtMasterBar(int masterBarIndex, [double tickOffsetInBar = 0])` to map layout hit-test results back to unrolled absolute playback ticks.
* [audio_output.dart](lib/src/synth/audio_output.dart): Added `NbTabSeekableAudioOutput` (implementing `NbTabAudioOutput`) with `seek(double timeMs)` so existing `NbTabAudioOutput` implementations remain backward-compatible.
* [playback_clock.dart](lib/src/synth/playback_clock.dart): Updated `NbTabPlaybackClock.seekTick()` to forward seek timestamps to `NbTabSeekableAudioOutput` backends.
* [pcm_synth.dart](lib/src/synth/pcm_synth.dart) & [synth.dart](lib/src/synth/synth.dart): Added pure Dart `NbTabPcmSynth` (zero Flutter imports) that renders `NbTabTimeline` events to 16-bit mono PCM (`renderPcm`) and RIFF/WAVE bytes (`renderWav` / `encodeWav`) using damped-harmonic synthesis for pitched notes and percussive noise/kick bursts for MIDI channel 9 drums.

### Tap-to-Seek (`lib/src/rendering/`)
* [nb_tab_viewer.dart](lib/src/rendering/nb_tab_viewer.dart): Added `onTapUp` handler on `GestureDetector` that converts tap coordinates using the current horizontal/vertical scroll offsets, calls `ScoreLayout.hitTest()`, resolves the beat/measure tick via `NbTabTimeline.tickAtMasterBar()`, and invokes `NbTabController.seekTick()`.

### Example App (`example/`)
* [MainActivity.kt](example/android/app/src/main/kotlin/com/example/nbtab_example/MainActivity.kt):
  * Added `nbtab_example/audio` `MethodChannel` backed by Android `MediaPlayer` on a temp WAV file in `cacheDir` (`load`, `play`, `pause`, `stop`, `seek`, `dispose`).
  * Added `nbtab_example/file_picker` `MethodChannel` launching `Intent.ACTION_OPEN_DOCUMENT` to import Guitar Pro files and returning `{name, bytes}`.
* [main.dart](example/lib/main.dart):
  * Replaced `_LoggingAudioOutput` with `_PlatformPcmAudioOutput` (implements `NbTabSeekableAudioOutput`), rendering the timeline via `NbTabPcmSynth.renderWav()` in a background isolate (`compute`) and playing it through `nbtab_example/audio`.
  * Added a `SegmentedButton<StaveDisplayMode>` (`Tab` / `Sheet` / `Both`) wired to `NbTabController.staveDisplayMode`.
  * Added an **Import GP file** `IconButton` in the `AppBar` invoking `nbtab_example/file_picker`, with a local file-path dialog fallback on platforms without the Android channel.

### Notes
* `flutter analyze` and `flutter test` could not be executed in the current sandbox because `/home/naitikbehera/Development/flutter/bin` is not accessible inside the sandbox.

## [2026-12-27] - Fix Tap-to-Seek Compile Error
* [nb_tab_viewer.dart](lib/src/rendering/nb_tab_viewer.dart): Replaced non-existent `hit.beatLayout!.beat.absoluteDisplayStart` with `hit.beatLayout!.startTick` in `_onTapUp()` to match `BeatLayout` (and `ScoreLayout.cursorAtTick()`).
