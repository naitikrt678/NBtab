# CORE.md — Core Logic & AlphaTab Translation Guide

This document explains the internal mechanisms of how `Nbtab` should parse files and render scores. It serves as a direct mapping guide between the provided `alphatab` reference source code (TypeScript/C#) and the target `Nbtab` Dart implementation. 

When working on a specific feature, the AI agent MUST consult the corresponding directories in the `alphatab` source and translate the logic using the principles below.

## 1. File Parsing (The `importer` system)

**AlphaTab Reference:** Look in `src/importer/` (e.g., `GuitarPro3Importer.ts`, `GuitarPro6Importer.ts`, `GpxFileSystem.ts`).

### Legacy Formats (GP3, GP4, GP5)
* **How it works:** These are binary files. They rely heavily on sequential byte reading and bit-flags. For example, a "Beat" starts with a single byte flag. If bit 0 is set, it means there is a rest; if bit 1 is set, it means a note duration follows, etc. 
* **Strings:** They use "Pascal Strings" (the first byte or int dictates the length of the string, followed by the string characters).
* **Dart Implementation:** 
  * Create a custom `ByteBufferReader` class wrapping `ByteData`.
  * Implement methods like `readByte()`, `readInt()`, `readString(length)`, and `readPascalString()`.
  * Translate AlphaTab's bitwise AND operations (`&`) directly to Dart to check flags.

### Modern Formats (GPX, GP7)
* **How it works:** These are essentially ZIP archives. Inside the zip, the actual sheet music data is stored in an XML file (usually `score.gpif` or `Content/score.gpif`).
* **Dart Implementation:**
  * Use the `archive` package to extract the byte stream.
  * Use the `xml` package to parse the XML DOM.
  * Look at AlphaTab's `GpifReader` or `GuitarPro6Importer` to see how they map XML nodes (`<Score>`, `<MasterBar>`, `<Bar>`, `<Beat>`, `<Note>`) to the data models.

## 2. The Data Model (The `model` system)

**AlphaTab Reference:** Look in `src/model/`.

* **How it works:** The parser's only job is to populate this hierarchy: `Score -> Track -> Staff -> Measure -> Voice -> Beat -> Note`.
* **Dart Implementation:** 
  * Convert AlphaTab's mutable classes into Dart classes. 
  * Use sound null safety strictly. If a note *might* not have a bend attribute, `Bend? bend` must be nullable.
  * Prefer `List<T>` for child elements (e.g., a `Beat` has `List<Note> notes`).

## 3. The Layout Engine (The `rendering/layout` system)

**AlphaTab Reference:** Look in `src/rendering/layout/` (e.g., `ScoreLayout.ts`, `MeasureLayout.ts`) and `src/rendering/glyphs/`.
*This is the most complex part of the library.*

* **How it works:** AlphaTab separates *calculating where things go* from *actually drawing them*. The Layout Engine reads the `Score` model and generates a tree of "Glyphs" (visual elements).
* **The Process:**
  1. **Sizes & Spacing:** It calculates how wide a measure needs to be based on the durations of the notes inside it. Short notes (16ths) get less space than whole notes, but spacing is *logarithmic*, not strictly linear.
  2. **System Wrapping:** It checks the maximum screen width. If a measure exceeds the width, it wraps it to a new "System" (a new row).
  3. **X/Y Coordinates:** Every single item (a fret number, a staff line, a time signature) gets assigned an absolute `x`, `y`, `width`, and `height`.
* **Dart Implementation:**
  * Replicate this two-step architecture. DO NOT calculate spacing inside Flutter's `CustomPainter`.
  * Build a Dart `LayoutEngine` that outputs a `RenderTree` containing pure geometric data (`Rect`, `Offset`).

## 4. The Render Pass (The `platform` or `canvas` system)

**AlphaTab Reference:** Look in `src/platform/javascript/CanvasRenderer.ts` or `src/platform/svg/SvgRenderer.ts`.

* **How it works:** The renderer simply loops over the layout tree and executes basic 2D drawing commands (draw line, draw text, draw path).
* **Dart Implementation:**
  * This is where `package:flutter` is finally used.
  * Create a `ScorePainter extends CustomPainter`.
  * In the `paint(Canvas canvas, Size size)` method, iterate through the pre-calculated `RenderTree`.
  * Map AlphaTab's path strings (used for musical symbols like treble clefs or rests) into Flutter `Path` objects. **Crucial:** Parse these paths *once* during initialization, not during the `paint` loop.
  * Translate `fillText` to Flutter's `TextPainter` for rendering fret numbers.

## 5. Audio / MIDI (The `synth` system)

**AlphaTab Reference:** Look in `src/synth/` and `src/midi/`.

* **How it works:** AlphaTab iterates over the `Score` and calculates exact timestamps for when every note should be played, generating standard MIDI events (NoteOn, NoteOff).
* **Dart Implementation:** Replicate the timeline generator. Map the score beats to a list of timestamped events. These events will either be sent to our Dart SoundFont player or pushed to native OS MIDI channels.