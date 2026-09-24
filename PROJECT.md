# PROJECT.md — Nbtab

## 1. Executive Summary & Vision
Nbtab is a high-performance, open-source Flutter/Dart library inspired by alphaTab. It provides full parsing, layout computation, vector rendering, and low-latency audio playback for guitar tabs and sheet music, with a primary focus on Guitar Pro file formats (`.gp3`, `.gp4`, `.gp5`, `.gpx`, `.gp`).

The core engine is built strictly in pure Dart (zero Flutter dependencies) to ensure thread-safe execution, cross-platform portability, and easy unit testing. A dedicated Flutter presentation layer handles rendering and touch interactions.

---

## 2. Core Functional Requirements

### 2.1 File Format & Parsing Support
- **Legacy Guitar Pro (`.gp3`, `.gp4`, `.gp5`)**: Binary stream decoders handling Pascal strings, shift-encoded note bitfields, measure headers, track metadata, and multi-voice structures.
- **Modern Guitar Pro (`.gpx`, `.gp`)**: Compressed ZIP archive extractors parsing `score.gpif` XML schemas, track routing assets, and structural manifests.
- **Data Model Normalization**: Parse target formats into an immutable, unified internal score tree:
  `Score` -> `Track` -> `Staff` -> `Measure` -> `Voice` -> `Beat` -> `Note` -> `NoteAttribute`.

### 2.2 Layout & Geometry Engine
- **Pre-pass Computation**: Compute measure durations, horizontal spacing, logarithmic beat placement, and line wrapping before painting.
- **Responsive Layout Modes**:
  - Page View (fixed width, multi-system vertical wrapping).
  - Horizontal View (single-system horizontal scrolling).
- **Notation Systems**:
  - Guitar Tablature (4, 6, 7, and 8-string configurations, custom tunings).
  - Standard Notation Staves (treble, bass, alto clefs).
  - Combined Mode (Standard Notation stacked on top of Tablature).

### 2.3 Render Pass (`package:flutter`)
- **Canvas Painting**: Implement rendering via `CustomPainter` using vectorized musical symbols (SMuFL compliant or SVG paths).
- **Viewport Optimization**: Spatial indexing to skip rendering elements outside the current screen viewport.
- **Guitar Techniques & Articulations**:
  - Bends (soft, ties, release, pre-bend, whammy).
  - Slides (shift, legato, slide-in, slide-out).
  - Harmonics (natural, artificial, tapped, pinch).
  - Vibrato, palm mutes, dead notes, hammer-ons, pull-offs, grace notes, tuplets.

### 2.4 Playback & Audio Synthesis Engine
- **MIDI Event Engine**: Generate real-time MIDI event streams synchronized with score beat timestamps.
- **Pure Dart SoundFont Engine (Default)**: Lightweight SF2 SoundFont parser and raw PCM sample mixer running in a dedicated Dart `Isolate`, keeping memory footprint low.
- **Abstract Audio Interface (`NbTabAudioOutput`)**: Allow developers to inject their own audio backend. This ensures flexibility for users who want to trigger native OS MIDI synths (via Platform Channels) or use heavy C-based DSP engines (via FFI) for ultra-low latency and high fidelity.
- **Real-Time Cursor Sync**: Expose low-latency callback hooks to drive current measure/beat UI highlighting during active playback.

---

## 3. Non-Functional Requirements & Performance Targets
- **Parsing Latency**: Less than 150ms for a standard 100-measure score on mobile hardware.
- **UI Framerate**: Consistent 60/120 FPS scrolling and cursor animation.
- **Memory Efficiency**: Low allocation overhead during paint passes; zero object creation inside `CustomPainter.paint()`.
- **Thread Isolation**: All file parsing, XML extraction, layout geometry generation, and audio buffer processing must execute off the UI thread via Dart `Isolate` tasks.

---

## 4. Deliverables Checklist
- [ ] `nbtab` Dart/Flutter open-source package structure.
- [ ] Pure Dart parser for `.gp3`, `.gp4`, `.gp5`, `.gpx`, and `.gp`.
- [ ] Pure Dart layout geometry engine.
- [ ] Flutter rendering widgets (`NbTabViewer`, `NbTabController`).
- [ ] MIDI event pipeline and abstract audio output interface.
- [ ] Pure Dart basic SF2 audio mixer.
- [ ] Comprehensive unit, parser fixture, and Golden image test suite.