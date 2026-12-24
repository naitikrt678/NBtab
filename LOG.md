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