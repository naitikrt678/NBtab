# RULES.md — Nbtab Development Guidelines

This document outlines the strict rules, architectural boundaries, and workflow procedures for developing the `Nbtab` library. The AI assistant must abide by these rules at all times.

## 1. AI Workflow & Logging (Mandatory)

*   **The `LOG.md` Rule:** The file `LOG.md` will exist in the root directory. After *every single run or completion of a task*, you MUST append a detailed entry of what was changed, added, or removed (whether minor or major). 
    *   Format: `## [YYYY-MM-DD] - Task Summary` followed by a bulleted list of changes.
*   **Incremental Progress:** Do not attempt to write the entire library in one go. Follow the phases outlined in `PLAN.md` strictly.
*   **Test-Driven Development:** Before or immediately after implementing a core logic component (especially parsers), write a corresponding Dart test.

## 2. Architectural Boundaries

*   **Strict Separation of Concerns:** 
    *   Everything inside `lib/src/model/`, `lib/src/parser/`, `lib/src/layout/`, and `lib/src/synth/` MUST be 100% pure Dart. 
    *   **NEVER** import `package:flutter/...` in these pure Dart files.
*   **Export Discipline:** Only export public-facing APIs (e.g., `NbTabViewer`, `NbTabController`, core model interfaces) in `lib/nbtab.dart`. Keep all internal logic encapsulated within `lib/src/`.

## 3. Security & Real-World Stability

*   **Defensive Parsing (Anti-Crash):** Guitar Pro files from the internet are notoriously corrupt or non-standard. 
    *   Always use try-catch blocks during file parsing.
    *   Use bounds checking when reading byte arrays. 
    *   If a single track or measure is corrupt, log a warning but attempt to salvage and render the rest of the file rather than throwing a fatal unhandled exception.
*   **Zip Bomb Prevention:** Modern `.gpx` and `.gp` files are zipped containers. When inflating archives using the `archive` package, enforce a reasonable byte size limit to prevent memory exhaustion (OOM) attacks from malicious files.

## 4. Performance & Memory Management

*   **Zero UI Thread Blocking:** Any operation that takes longer than 16ms (parsing a file, extracting a zip, computing full score layout, generating audio buffers) MUST be offloaded to a background isolate using `Isolate.run()`.
*   **Render Loop Efficiency:** 
    *   Do not instantiate objects (like `Paint()`, `Path()`, or standard classes) inside `CustomPainter.paint()`. Pre-allocate these during the layout phase.
    *   Only draw elements that fall within the current viewport bounds (Spatial Indexing/Clipping).

## 5. Reference Material

*   When implementing Guitar Pro format parsing or layout logic, consult the provided `alphatab` source code directory. Translate the concepts from TypeScript/C# into idiomatic, modern Dart 3.x (utilizing sound null safety, records, and pattern matching where applicable).