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
