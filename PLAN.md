# PLAN.md — Nbtab Development Phases

This document outlines the step-by-step roadmap for building the `Nbtab` library. The AI assistant will use this document as the single source of truth for detailed implementation requirements. Master prompts fed to the AI will simply trigger these phases, so all granular details, architectural rules, and expected deliverables are defined here.

## Phase 1: Foundation & Core Data Models (Pure Dart)
**Objective:** Establish the project structure and create the immutable, pure-Dart data models that will hold the parsed musical information.
*   **Initialization:** Set up the Flutter package structure. Define `pubspec.yaml` with minimal dependencies (only `archive` and `xml` for parsing). Initialize `LOG.md` and `RULES.md`.
*   **Directory Structure:** Create the `lib/src/model/`, `lib/src/parser/`, `lib/src/layout/`, `lib/src/rendering/`, and `lib/src/synth/` directories. Set up `lib/nbtab.dart` for public exports.
*   **Data Models:** Create a hierarchical, strongly-typed, immutable score tree:
    *   `Score`: Contains metadata (title, artist, tempo) and a list of `Track`s.
    *   `Track`: Contains track info (instrument, volume, panning, color) and `Staff` lists.
    *   `Staff`: Represents standard notation or tablature (string tunings, clefs).
    *   `Measure`: Time signature, key signature, markers (repeat open/close, alternate endings).
    *   `Voice`: Supports multi-voice arrangements per measure.
    *   `Beat`: Holds a collection of `Note`s, beat duration (e.g., quarter, eighth), and lyrics.
    *   `Note`: Fret number, string index, pitch, ties.
    *   `NoteAttribute`: Techniques (slides, bends, hammer-ons, harmonics, palm mutes, ghost notes).
*   **Reference:** Look at `alphatab/src/model` for how the data hierarchy is structured.

## Phase 2: Binary & XML Parsers (Pure Dart)
**Objective:** Write the decoders to read Guitar Pro files and map them into the Phase 1 data models. All heavy lifting must support `Isolate.run()`.
*   **Legacy GP Parsers (.gp3, .gp4, .gp5):**
    *   Implement a `ByteStreamReader` (using `ByteData` and `Uint8List`) to read integers, floats, Pascal strings, and boolean flags.
    *   Handle the bitfield logic heavily used in GP4/GP5 to decode notes and beats.
*   **Modern GP Parsers (.gpx, .gp):**
    *   Implement ZIP extraction using the `archive` package.
    *   Implement file size limits during extraction to prevent zip bombs.
    *   Parse the `score.gpif` XML file using the `xml` package to construct the models.
*   **Defensive Programming:** Wrap parsing logic in try-catch blocks. If a specific measure's byte length is anomalous, log it but attempt to recover the rest of the track.
*   **Testing:** Write unit tests to load sample files and verify the output `Score` object (e.g., checking if the correct title and track count are parsed).

## Phase 3: Layout & Geometry Engine (Pure Dart)
**Objective:** Calculate the exact 2D coordinates and bounding boxes for every musical element before any UI rendering occurs.
*   **Pre-pass Calculations:** Translate `Score` models into a `RenderTree`.
*   **Spacing Algorithm:** Implement non-linear (logarithmic) horizontal spacing for beats based on their duration so that shorter notes don't overlap.
*   **Measure & System Wrapping:**
    *   Calculate minimum widths for measures.
    *   Implement a system wrapping algorithm: Given a maximum canvas width, wrap measures onto the next "line" (system).
    *   Support two modes: `PageView` (wrapped lines) and `HorizontalScroll` (infinite single line).
*   **Absolute Positioning:** Every element (staff line, clef, fret number, stem, beam, bend arrow) must receive an absolute `x`, `y`, `width`, and `height` property.
*   **Reference:** Consult `alphatab/src/rendering/layout` to understand how symbols are spaced and how beams/stems are calculated.

## Phase 4: Flutter Presentation Layer
**Objective:** Create the Flutter widgets and `CustomPainter` to draw the `RenderTree` calculated in Phase 3.
*   **Public Controllers:** Create `NbTabController` to manage state (current zoom level, active tracks, layout mode).
*   **The Widget:** Create `NbTabViewer`, a widget that takes an `NbTabController` and handles gesture inputs (pan, zoom).
*   **CustomPainter:** 
    *   Consume the `RenderTree` and use Flutter's `Canvas` API to draw the elements.
    *   **Optimization:** Implement Spatial Indexing. Check the current viewport bounds (`Rect`) and ONLY execute `canvas.draw...` commands for elements intersecting the viewport.
    *   Pre-cache standard musical symbols (clefs, rests, standard notation flags) as immutable `Path` objects during initialization to prevent rebuilding them 60 times a second.

## Phase 5: Audio Engine & Playback Synchronization
**Objective:** Translate the score into a MIDI timeline, trigger audio, and synchronize the UI cursor.
*   **Audio Interface:** Define the `NbTabAudioOutput` abstract class (as defined in PROJECT.md).
*   **Timeline Generation:** Create a pure Dart engine that iterates through the `Score` and calculates exact millisecond timestamps for every `Beat` based on current tempo, time signatures, and tempo automations.
*   **Pure Dart Synth (Default):** Implement a basic `Isolate`-driven SF2 (SoundFont) parser and raw PCM audio mixer to act as the default fallback when native MIDI isn't used.
*   **Cursor Sync:** Implement a high-performance ticker or `ValueNotifier` in the `NbTabController` that updates the currently playing measure/beat index. The `CustomPainter` should highlight the current beat in real-time.