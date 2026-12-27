# ISSUES.md — Nbtab Core Library Audit

Comprehensive audit of `lib/` (33 files across `model/`, `parser/`, `layout/`, `rendering/`, and `synth/`) checked against `PROJECT.md`, `CORE.md`, `PLAN.md`, `RULES.md`, and `alphaTab-develop` references.

> **Pure Dart boundary check:** Confirmed **0** `package:flutter` imports inside `lib/src/model/`, `lib/src/parser/`, `lib/src/layout/`, and `lib/src/synth/`.

---

## Status of the 4 Reported Issues (Core Library vs. Example App)

| Issue | Core Library (`lib/`) | Example App (`example/`) |
| :--- | :--- | :--- |
| **No sound** | **Partial.** Added pure-Dart `NbTabPcmSynth`, `NbTabSeekableAudioOutput`, and `seekTick()` forwarding. Still missing: SF2 SoundFont parser/mixer, synth `Isolate` worker, real-time/streaming audio, instrument/bend/technique rendering, and a reusable platform audio backend. | Android `MediaPlayer` `MethodChannel` added in `example/` only. |
| **Tap-to-seek** | **Implemented with bugs.** Added `NbTabTimeline.tickAtMasterBar()` and `NbTabViewer.onTapUp`. Still has repeat-section `barTicks` bug and un-swung beat offset mismatch (see Rendering/Viewer #H4). | Uses core `NbTabViewer`. |
| **Tab-only mode** | **Already existed (`StaveDisplayMode.tabOnly`) with bugs.** Percussion staves render as bogus 6-string guitar tab, and `staff.showTablature`/`showStandardNotation` are ignored (see Layout #H3). | `SegmentedButton` added in `example/`. |
| **GP file import** | **Already existed (`GpParser.parse(bytes)`).** Missing `Isolate.run()` async helper (`parseAsync`) and file-loading abstraction. | Android `ACTION_OPEN_DOCUMENT` picker + desktop path dialog added in `example/` only. |

---

## Summary Counts

| Subsystem | Critical | High | Medium | Low |
| :--- | :---: | :---: | :---: | :---: |
| Cross-Cutting / Architecture | 2 | 2 | 1 | 1 |
| Model (`lib/src/model/`) | — | 1 | 2 | 1 |
| Parser (`lib/src/parser/`) | 2 | 9 | 8 | 5 |
| Layout (`lib/src/layout/`) | 2 | 6 | 9 | 3 |
| Rendering / Controller / Viewer (`lib/src/rendering/`) | 3 | 9 | 4 | 4 |
| Synth / Timeline / Clock (`lib/src/synth/`) | 3 | 6 | 3 | 2 |

---

## 1. Cross-Cutting & Architecture

- **[Critical] Inverted `note.string` & tuning order across modules**
  - `lib/src/model/note.dart:74`, `lib/src/model/track.dart:11`, `lib/src/parser/gp3_to_5_parser.dart:683`, `lib/src/parser/gpif_parser.dart:365-368, 741`, `lib/src/layout/score_layout_engine.dart:479, 529-531`, `lib/src/synth/timeline.dart:482-488`
  - `note.dart:74` documents `1 is highest string`, `track.dart:11` stores high-to-low tunings (`[64,59,55,50,45,40]`), and `timeline.dart:483` indexes `tuning[note.string - 1]`. Meanwhile `gp3_to_5_parser.dart:683` and `score_layout_engine.dart:479, 529-531` treat `note.string == 1` as the **lowest** string, and `gpif_parser.dart:365-368` does **not** reverse `<Pitches>` (leaving GPIF tunings low-to-high while GP3–5 tunings are high-to-low). Every GP3–5 string plays upside-down, and GP3–5 vs. GPIF disagree on tuning order.
  - **Fix:** Standardize one canonical convention repo-wide (`1` = highest string with high-to-low `tuning`, or `1` = lowest with matching indexing everywhere), reverse GPIF `<Pitches>`, and add multi-string parser/layout/synth tests.
- **[Critical] No `Isolate.run()` offloading anywhere in `lib/` (`RULES.md` §4, `PROJECT.md` §3)**
  - `lib/src/parser/parser.dart`, `lib/src/layout/score_layout_engine.dart`, `lib/src/rendering/nb_tab_controller.dart:37-44, 154-160`, `lib/src/synth/pcm_synth.dart`
  - Parsing, zip/GPX extraction, layout computation, timeline generation, and PCM synthesis are all synchronous on the caller's thread. `NbTabController._onPlaybackPosition()` accesses `layout`, so a 16ms playback tick after `_invalidate()` runs a full synchronous layout inside the timer callback.
  - **Fix:** Add `parseAsync()`, `computeAsync()`, `fromScoreAsync()`, and an isolate-backed synth worker; keep the previous layout visible until async recomputation completes (with staleness/version checks).
- **[High] Missing SF2 SoundFont engine & reusable audio backend (`PROJECT.md` §2.4 & §4)**
  - `lib/src/synth/` contains only `NbTabTimeline`, abstract `NbTabAudioOutput`/`NbTabSeekableAudioOutput`, `NbTabPlaybackClock`, and offline mono renderer `NbTabPcmSynth`. No SF2 parser/sample mixer, streaming synth isolate, or reusable platform audio backend exists in the library.
- **[High] Swapping `NbTabAudioOutput` leaks old output & skips `load()`**
  - `lib/src/rendering/nb_tab_controller.dart:108-129`, `lib/src/synth/playback_clock.dart:15, 33, 69-72`
  - `play(output: newOutput)` replaces `_clock!.output` without stopping the old output. Because `NbTabPlaybackClock._loaded` is a single `bool`, `newOutput.load(timeline)` is skipped and `newOutput.play()` runs on an unloaded backend.
  - **Fix:** Track `_loadedOutput` (identity check), stop the previous output on swap, and reload the new output.
- **[Medium] Internal types leaked in public exports (`RULES.md` §2)**
  - `lib/src/layout/layout.dart:1` re-exports `bar_layouting_info.dart` (exposing mutable `BarLayoutingInfo.springs` and `Spring`), and `lib/src/parser/parser.dart:10-15` re-exports all internal parser helpers.
  - **Fix:** Keep public barrels (`lib/nbtab.dart`, `lib/nbtab_flutter.dart`) minimal.
- **[Low] Model mutability vs. spec**
  - `PROJECT.md` §2.1 / `PLAN.md` Phase 1 call for an immutable score tree, but all model classes in `lib/src/model/` are mutable (and `NbLayoutConfig.activeTrackIndices` is not wrapped in `List.unmodifiable`).

---

## 2. Model (`lib/src/model/`)

- **[High] String index documentation mismatch** — `lib/src/model/note.dart:74` (tracked under Cross-Cutting #1).
- **[Medium] `Voice.isEmpty` ignores rest beats** — `lib/src/model/voice.dart:16`
  - Checks `beats.every((b) => b.isEmpty)`, so a voice containing only rest beats (`notes.isEmpty` with `isEmpty == false`) reports `isEmpty == false`.
- **[Medium] `Voice.addGraceBeat()` silently promotes orphan grace beat to regular beat** — `lib/src/model/voice.dart:24-31`
  - When `beats.isEmpty`, appends the grace beat via `addBeat(beat)` instead of preserving grace state.
- **[Low] Magic sentinel `-1` for fingerings** — `lib/src/model/note.dart:44-45`
  - `leftHandFinger`/`rightHandFinger` use `-1` instead of nullable `int?`.

---

## 3. Parser (`lib/src/parser/`)

### `gp7_parser.dart` & `gpx_file_system.dart` & `byte_stream_reader.dart`
- **[High] Zip bomb check can run too late / trust spoofed header sizes** — `lib/src/parser/gp7_parser.dart:17-32`
  - Calls `ZipDecoder().decodeBytes(bytes, verify: false)` and checks `file.size` from archive metadata (can be negative or spoofed) rather than capping actual decoded byte counts of `file.content`.
- **[High] `GpxFileSystem._readFileSystemEntries()` negative sector crash & unbounded chain** — `lib/src/parser/gpx_file_system.dart:138-165`
  - Negative `sector` passes `if (sector != 0)` and reaches `data.sublist(dataOffset)` with a negative index (`RangeError`).
  - Sector chain loop never stops when `fileBuffer.length >= fileSize` and does not detect cyclic sectors, allowing OOM / infinite loops.
  - No aggregate byte limit across multiple extracted files.
- **[Medium] `GpxFileSystem._decompress()` missing `offset <= 0` guard** — `lib/src/parser/gpx_file_system.dart:109-116`
  - If `offset <= 0`, `sourcePosition = pos - offset >= pos` reads uninitialized zero bytes. `BitReader.readBytes()` also silently zero-pads past EOF.
- **[Medium] Dead UTF-8 fallback in `ByteStreamReader._decodeString()`** — `lib/src/parser/byte_stream_reader.dart:143-149`
  - `latin1.decode()` never throws on any byte sequence (`0x00..0xFF`), making the `catch (_) { return utf8.decode(...); }` branch dead code and corrupting UTF-8 strings.
- **[Low] `ByteStreamReader.ensureRemaining()` accepts negative counts** — `lib/src/parser/byte_stream_reader.dart:21-27`
  - Negative `count` passes `position + count <= length` and allows `skip()` to rewind.

### `gp3_to_5_parser.dart`
- **[Critical] Duplicate `Measure` appended on `readBar()` exception + silent swallow** — `lib/src/parser/gp3_to_5_parser.dart:328-333, 360`
  - `track.mainStaff.addMeasure(bar)` runs before reading voices/beats/notes. If any read throws, the `catch` calls `_createFallbackBar()` and appends a **second** measure for the same `masterBar`, shifting all subsequent measure indices for that track. Also swallows the error without logging (`RULES.md` §3).
  - **Fix:** Attach `bar` only after reading succeeds (or remove the partial `bar` in `catch`), and log a warning.
- **[High] Pre-GP5 (GP3/GP4) alternate endings bitmask decoded wrongly** — `lib/src/parser/gp3_to_5_parser.dart:195-198`
  - Pre-GP5 stores a repeat threshold (`repeatMask`), not a bitmask. Direct assignment `mb.alternateEndings = mask` corrupts repeat endings (see `alphaTab` `Gp3To5Importer.ts:506-533`).
- **[High] `note.trillValue` stores fret instead of MIDI pitch** — `lib/src/parser/gp3_to_5_parser.dart:760`
  - GP4/GP5 stores the trill fret byte, whereas `gpif_parser.dart:696` stores a MIDI pitch. Must add open string tuning + capo.
- **[High] Tempo changes missing from `MasterBar.tempoAutomations`** — `lib/src/parser/gp3_to_5_parser.dart:60, 653-659`
  - Initial `score.tempo` is never pushed onto `masterBars[0].tempoAutomations`, and mix-table tempo changes only go onto `beat.automations`.
- **[High] Silent stream desync on `noticeLines >= 500`** — `lib/src/parser/gp3_to_5_parser.dart:128-136`
  - Skips reading notice lines without throwing, leaving `reader.position` inside notice text for the rest of the file.
- **[High] Silent stream desync on bend/whammy `count >= 100` (or `< 0`)** — `lib/src/parser/gp3_to_5_parser.dart:602-610, 779-787`
  - Silently skips reading bend points without throwing; cap of `100` is also below alphaTab's `240`.
- **[Medium] Broken tuplet normalization** — `lib/src/parser/gp3_to_5_parser.dart:440-444, 939-958`
  - For values `2, 4, 8` and unknown/corrupt values, `_mapTupletDenominator()` returns `1` while leaving `tupletNumerator` unchanged (creating `2:1`, `4:1`, `8:1`, or `99999:1` tuplets).
- **[Medium] Wrong brush/strum duration formula** — `lib/src/parser/gp3_to_5_parser.dart:578-584`
  - Uses linear `stroke * 30` instead of GP's table (`1→30, 2→30, 3→60, 4→120, 5→240, 6→480, default→0`).
- **[Medium] GP5 artificial harmonic hardcoded to `12.0`** — `lib/src/parser/gp3_to_5_parser.dart:863-869`
  - Reads and discards `harmonicTone`, `harmonicKey`, and `harmonicOctaveOffset`.
- **[Medium] Negative `beatCount` silently treated as empty voice** — `lib/src/parser/gp3_to_5_parser.dart:374-382`
- **[Medium] Unparsed GP4/GP5 fields** — `lib/src/parser/gp3_to_5_parser.dart:72-78, 139-145, 475-480, 618-646`
  - Discards lyrics, GP5 repetition directions (Coda/Segno/Fine/DC/DS), mix-table FX (`chorus`/`reverb`/`phaser`/`tremolo`/`tempoDuration`/`wahType`), and GP5 `flags2` beaming/ottava flags.
- **[Low] Percussion clef & double barline not set in `readBar()`** — `lib/src/parser/gp3_to_5_parser.dart:353-359`
- **[Low] GP5 slide flags overwrite instead of prioritizing (`else if` per group)** — `lib/src/parser/gp3_to_5_parser.dart:824-829`

### `gpif_parser.dart`
- **[Critical] `<Pitches>` tuning order not reversed** — `lib/src/parser/gpif_parser.dart:365-368` (see Cross-Cutting #1).
- **[High] Key signature not carried forward across bars** — `lib/src/parser/gpif_parser.dart:477-482, 926-927`
  - GPIF only emits `<Key>` on changes; subsequent bars reset to C Major (`0, 0`).
- **[High] `_barsOfMasterBar` desyncs if any `<MasterBar>` omits `<Bars>`** — `lib/src/parser/gpif_parser.dart:483-485, 489`
  - `_masterBars.add()` always runs while `_barsOfMasterBar.add()` only runs inside `case 'Bars':`.
- **[High] Wrong `barId == '-1'` handling for multi-staff tracks** — `lib/src/parser/gpif_parser.dart:921-986`
  - Increments `staffIdx` instead of advancing `trackIdx` and resetting `staffIdx = 0`, misaligning subsequent tracks/staves on grand-staff instruments.
- **[High] GP6 `.gpx` whammy bar properties completely unparsed** — `lib/src/parser/gpif_parser.dart:647-672`
  - Only GP7/8 `<Whammy .../>` attributes are parsed; GP6 `<Property name="WhammyBar...">` nodes are ignored.
- **[High] Missing `<Enable>` check on boolean properties** — `lib/src/parser/gpif_parser.dart:660-665, 750-758`
  - `Slapped`, `Popped`, `Muted`, `PalmMuted`, and `HopoOrigin` are set even without an `<Enable/>` child.
- **[High] GP7/8 drum kits never detected as percussion** — `lib/src/parser/gpif_parser.dart:273-278`
  - Only checks legacy `table="Percussion"` instead of `<InstrumentSet><Type>drumKit</Type></InstrumentSet>`.
- **[Medium] Voice `'-1'` placeholders dropped, shifting voice indices** — `lib/src/parser/gpif_parser.dart:934-979`
- **[Medium] Unsafe automation defaults inject bogus 120 BPM at bar 0** — `lib/src/parser/gpif_parser.dart:175-198`
- **[Medium] Unvalidated `stringCount` in `_parseDiagramCollection()`** — `lib/src/parser/gpif_parser.dart:382-385`
  - Negative/huge values crash with `ArgumentError` or OOM.
- **[Medium] No per-track/per-measure `try-catch` salvage or logging** — `lib/src/parser/gpif_parser.dart:60-64, 880-997` (`RULES.md` §3).
- **[Medium] Unparsed GPIF elements** — `lib/src/parser/gpif_parser.dart:159-161, 237-267, 381-395, 411-487, 551-619`
  - `<Anacrusis>` (no-op), track `<Lyrics>`, `<Sounds>` (program/bank), `<RSE><ChannelStrip><Parameters>` (volume/balance), grand-staff setup, `<Transpose>`/`<PartSounding>`, `<Directions>`, `<Fermatas>`, `<FreeTime>`, `<SimileMark>`, `<Hairpin>`, `<Arpeggio>`, `<Ottavia>`, `<Legato>`, `<Wah>`, `<Golpe>`, `<DeadSlapped>`, `<Slashed>`, chord `<Fingering>`/`barreFrets`, and `Sound`/`SyncPoint`/`SustainPedal` automations.
- **[Low] `VibratoWTremBar` and `Vibrato` default `'None'`/unknown to `slight`** — `lib/src/parser/gpif_parser.dart:666-669, 706-709`
- **[Low] `<Section>` drops `<Text>` when `<Letter>` is non-empty** — `lib/src/parser/gpif_parser.dart:428-432`
- **[Low] Unbounded bit shift in `<AlternateEndings>`** — `lib/src/parser/gpif_parser.dart:446-448` (`1 << (num - 1)` needs `num <= 32`)
- **[Low] `AugmentationDot` fallback is `1` instead of `0`** — `lib/src/parser/gpif_parser.dart:866`

---

## 4. Layout Engine (`lib/src/layout/`)

- **[Critical] Beamed stems and `BeamGroup` endpoints double-offset horizontally** — `lib/src/layout/score_layout_engine.dart:1202-1205, 1267-1276, 1302-1311, 1605-1606, 1666, 1710, 1714, 1721-1724`
  - `_computeStaffBeamsAndOverflows()` bakes `preOverhead + onTimePositions[tick]` into `_StemPlan.relX` and `preOverhead` into `_BeamPlan.startRelX`/`endRelX`. `_buildVoiceLayouts()` then adds `absX` and `beatAreaStartX` again, detaching stems from noteheads and beams.
  - **Fix:** Store only half-notehead offset in `_StemPlan.relX` and omit `preOverhead` from `_BeamPlan.startRelX`/`endRelX`.
- **[Critical] Null-check crash when `Track.score == null`** — `lib/src/layout/score_layout_engine.dart:988`
  - `staffSpecs.first.track.score!.masterBars.length - 1` crashes if a track was appended directly to `score.tracks` instead of via `score.addTrack()`.
- **[High] Cross-module `note.string` convention mismatch** — `lib/src/layout/score_layout_engine.dart:479, 529-531` (see Cross-Cutting #1).
- **[High] `minStretchForce` double-counts spring 0's `preSpringWidth`** — `lib/src/layout/bar_layouting_info.dart:174-176`
  - Adds extra empty space to the right of beat 0 whenever beat 0 has accidentals, slide-ins, or grace beats.
- **[High] Percussion staves broken in `tabOnly` and standard modes** — `lib/src/layout/score_layout_engine.dart:194-203, 214-216, 525`
  - `StaveDisplayMode.tabOnly` renders percussion as bogus 6-string guitar tab; `staff.showStandardNotation` and `staff.showTablature` are ignored; `_noteMidiPitch()` returns `60 + note.fret` for percussion (e.g., kick 36 → MIDI 96 / C7).
- **[High] Consecutive triplets merge into a single 6-note `BeamGroup`** — `lib/src/layout/score_layout_engine.dart:1155-1164`
  - Line 1162 skips beat-bucket breaking whenever `tupletNumerator != 1`, merging back-to-back triplets under one `"3"` label.
- **[High] `activeAccidentals` shared across voices out of chronological order & uses `beat.index`** — `lib/src/layout/score_layout_engine.dart:260, 415, 590-592`
  - A later accidental in voice 0 alters earlier beats in voice 1; using `beat.index` instead of loop index suppresses accidentals if callers build `Voice(beats: [...])` directly.
- **[High] `cursorAtTick()` throws `StateError` on empty-stave measures** — `lib/src/layout/layout_result.dart:522-528`
  - Missing `if (measure.staves.isEmpty) return null;` guard before `firstWhere(..., orElse: () => measure.staves.first)`.
- **[Medium] Overflowing systems ignore `minStretchForce`, overlapping glyphs** — `lib/src/layout/score_layout_engine.dart:864-868`
- **[Medium] Dead `systemMinDuration` reconciliation & duplicate `if/else if`** — `lib/src/layout/bar_layouting_info.dart:32, 45, 93-97`, `lib/src/layout/score_layout_engine.dart:784-790, 826-831`
- **[Medium] `slideIn` dropped when a note also has `slideOut`** — `lib/src/layout/score_layout_engine.dart:1846-1861`
- **[Medium] Width/overflow/overlap bugs for dots, bends, slides, and articulations** — `lib/src/layout/score_layout_engine.dart:424-432, 485-496, 1080, 1325-1332, 1836-1875`
  - `postWidth` uses `math.max` instead of additive spacing; `bendRect` and `slideRect` both start at `rectLogical.right + 1.0`; tab `notePost` ignores `beat.dots`; standard-staff bends/articulations lack reserved `topOverflow`; multiple articulations stack at one Y position.
- **[Medium] `repeatEnd` leaves 3px right gap; `measure.barLineRight` ignored** — `lib/src/layout/score_layout_engine.dart:1513-1532`
- **[Medium] `alternateEnding`, `sectionMarker`, and `tempo` collide at the same `topY`** — `lib/src/layout/score_layout_engine.dart:1549-1577`
- **[Medium] Grace beats lack stems/flags/beams & vertical overflow scans** — `lib/src/layout/score_layout_engine.dart:1098-1115, 1618-1650`
- **[Medium] Unbeamed/single-beat tuplets get no `tupletBounds`; `flagBounds` hardcoded to `7.0 × 12.0`** — `lib/src/layout/score_layout_engine.dart:1125-1148, 1175-1192, 1284, 1671-1676`
- **[Medium] `hitTest()`, `cursorAtTick()`, `cursorAt()`, and `visibleMeasures()` bugs** — `lib/src/layout/layout_result.dart:394-416, 442-466, 522-541, 554-569, 596-610, 651-660`
  - Grace beat `hitBounds` lacks `hitBeat == null` guard; fallback steps 2–3 don't check `x >= measureLayout.beatAreaStartX` (clicking clef/key/time snaps to beat 0); `voiceIndex` used as list index instead of matching `v.voice.index` (no `< 0` guard, no `staffIndex` parameter); last-beat cursor interpolates over `durationTicks` instead of remaining bar ticks; `cursorAtTick()` uses linear scan and ignores grace beats; `visibleMeasures()` is `O(M)` in horizontal mode instead of binary search.
- **[Low] `CursorPosition.rect` hardcodes unscaled `2.0` px width** — `lib/src/layout/layout_result.dart:298`
- **[Low] `O(N²)` sorted spring insertion** — `lib/src/layout/bar_layouting_info.dart:100-105`
- **[Low] `NbLayoutConfig` lacks immutability wrap on `activeTrackIndices` and positive-bound assertions** — `lib/src/layout/layout_config.dart:66, 80-95, 116-118`
- **Missing layout features vs. `PROJECT.md` / `CORE.md`:** SMuFL metrics & glyph descriptors; layout geometry for ties, H/P slurs, trills, let-ring, whammy, tremolo picking, brush/strum/pick strokes, fades, tap/slap/pop, fingerings, chords, beat text, lyrics, dynamics, beat vibrato, bend trajectory points, tab rhythm stems/beams/flags, grand-staff brace, track labels, and bar numbers.

---

## 5. Rendering, Controller & Viewer (`lib/src/rendering/`)

- **[Critical] Per-frame `_RenderResources` reallocation & `TextPainter` leak (`RULES.md` §4)** — `lib/src/rendering/score_painter.dart:232-269, 396-406`, `lib/src/rendering/nb_tab_viewer.dart:164-169`
  - Every `ScorePainter(...)` instantiation creates 10 `Paint`s, walks the entire `ScoreLayout`, and lays out every unique `TextPainter` without disposing old ones. Because `NbTabViewer.build()` creates a new `ScorePainter` on every scroll pixel and 16ms playback tick, it thrashes every frame and leaks native text resources.
- **[Critical] Synchronous layout & timeline computation on UI thread** — `lib/src/rendering/nb_tab_controller.dart:37-44, 154-160` (see Cross-Cutting #2).
- **[Critical] Swapping `NbTabAudioOutput` leaks old output & skips `load()`** — `lib/src/rendering/nb_tab_controller.dart:108-129` (see Cross-Cutting #4).
- **[High] `shouldRepaint` false positives from reference equality on `CursorPosition`** — `lib/src/rendering/score_painter.dart:440-444`, `lib/src/layout/layout_result.dart:281-299`
- **[High] Fragile `_texts[...]!` force-unwraps** — `lib/src/rendering/score_painter.dart:271, 343-344, 571-576` (e.g., crashes if tab clef header has `label == null`).
- **[High] Key signature cancellation draws sharps instead of naturals & ignores clef positions** — `lib/src/rendering/score_painter.dart:612-637`
- **[High] Broken beam & tuplet bracket rendering** — `lib/src/rendering/score_painter.dart:693-713`
  - Draws all beams full-length (no secondary/partial beams), uses perpendicular-capped `drawLine` instead of filled parallelograms, and draws no tuplet bracket.
- **[High] Single flag only & inverted flag direction heuristic** — `lib/src/rendering/score_painter.dart:722-735, 747-757`
  - Draws only 1 flag for 16th–128th notes; `stem.top < beatLayout.bounds.center.y` paints an UP flag on a DOWN stem for high chords.
- **[High] Rest glyphs, augmentation dots, tab rests & grace beats** — `lib/src/rendering/score_painter.dart:715-720, 740-744, 759-789`
  - All rests shorter than half draw as `quarterRest`; `beat.dots` are never painted; rests render on tab staves; grace beats skip stems/flags/rests/scaling.
- **[High] Stale `_cursor` after config changes & ignored `activeTrackIndices` in timeline/cursor** — `lib/src/rendering/nb_tab_controller.dart:43-44, 65-95, 103-106, 154-160, 170-173`
  - `_invalidate()` doesn't recompute/clear `_cursor`; `activeTrackIndices` isn't passed to `NbTabTimeline.fromScore()` or compared by value; `_onPlaybackPosition()` always passes `trackIndex = 0`.
- **[High] Tap-to-seek `barTicks` wrong across repeats & ignores swing** — `lib/src/rendering/nb_tab_viewer.dart:65-96`
  - Computes `barTicks` via `timeline.tickAtMasterBar(hit.masterBar.index + 1) - barStart`, which breaks across repeated sections and alternate endings. Should use `hit.measureLayout.totalTicks` (or the bar's own tick length) and handle swing consistently.
- **[High] Scroll/zoom thrashing, unanchored pinch zoom & stale scroll offsets** — `lib/src/rendering/nb_tab_viewer.dart:53-59, 98-104, 140-148, 162-170`
  - Full `setState()` on every scroll pixel and playback tick; unthrottled synchronous zoom layout; pinch zoom doesn't anchor focal point; shrinking layout leaves stale scroll offset past `maxScrollExtent` (blank frame); `NeverScrollableScrollPhysics()` with no mouse-wheel, fling, scrollbar, or auto-scroll to cursor.
- **[Medium] Tab fret numbers lack opaque background mask; standard ghost note draws `'x'` over notehead** — `lib/src/rendering/score_painter.dart:801-805, 831-837`
- **[Medium] Mutually exclusive articulation `if/else if` chain & missing techniques** — `lib/src/rendering/score_painter.dart:846-918`
  - Only first articulation paints; omits `tenuto`, `isLetRing`, `trill`, fingerings, `chord`, `text`, `lyrics`, `dynamics`, `fade`, `brushType`, `pickStroke`, `tap`/`slap`/`pop`, `tremoloPicking`, `whammyBarPoints`, `beat.vibrato`, and thick final barline; ties/H/P/bends/slides use static non-directional paths.
- **[Medium] Double `notifyListeners()` & transient cursor flash on `stop()` / `seekTick()`; `refreshTimeline()` loses position; `dispose()` leaves refs** — `lib/src/rendering/nb_tab_controller.dart:136-152, 175-180`
- **[Medium] First frame lays out at hardcoded `800.0` before `addPostFrameCallback`** — `lib/src/rendering/nb_tab_viewer.dart:132-138`
- **[Low] `visibleSystems()` called twice in `ScorePainter.paint()`** — `lib/src/rendering/score_painter.dart:422-427`
- **[Low] Fixed 2px cursor width ignores `scale`** — `lib/src/rendering/score_painter.dart:428-435`
- **[Low] Section marker underline uses estimated width instead of `tp.width`** — `lib/src/rendering/score_painter.dart:476-485`
- **[Low] Alternate ending closes right edge and doesn't clip overflow** — `lib/src/rendering/score_painter.dart:491-522`

---

## 6. Synth, Timeline, Clock & Audio Output (`lib/src/synth/`)

- **[Critical] `NbTabPcmSynth` discards all `program`, `bank`, `bend`, and `dynamics` events** — `lib/src/synth/pcm_synth.dart:62-63`
  - `if (ev.note == null) continue;` ignores every non-note event; all instruments share one static plucked sine timbre.
- **[Critical] Missing pitch-bend reset & broken tied/polyphonic bends** — `lib/src/synth/timeline.dart:277-294`
  - Never emits `bend = 0` at note end (permanently detunes channel); tied continuations skip `bendPoints`; assumes ±2 semitone range without RPN 0,0; discrete jumps with no interpolation; simultaneous chord bends collide on one channel (`secondaryChannel` unused).
- **[Critical] Repeat unrolling bugs & no infinite-loop guard** — `lib/src/synth/timeline.dart:562, 581-615, 643-646`
  - Multiple closings with alternate endings skip the 2nd ending and loop incorrectly; `repeatCount == 1` closings misalign `closingIndex`/`iterations`; no iteration/length guard against corrupt repeat markers (`RULES.md` §3).
- **[High] Multi-voice measures dropped** — `lib/src/synth/timeline.dart:221-224`
  - Only emits the first non-empty voice per measure, silencing voices 2+.
- **[High] `tickAtMasterBar()` always returns the first repeat occurrence** — `lib/src/synth/timeline.dart:418-429`
- **[High] `_notePitch()` ignores `staff.isPercussion` and tuning order mismatch** — `lib/src/synth/timeline.dart:482-488`
- **[High] Clock/audio drift & synchronous/unseekable `NbTabAudioOutput` contract** — `lib/src/synth/playback_clock.dart:11-15, 111-114, 120-143`, `lib/src/synth/audio_output.dart:7-28`
  - No audio-clock `positionMs` feedback, async readiness/error reporting, or volume/mute/rate controls; `Stopwatch` + `Timer.periodic(16ms)` guarantees drift from audio hardware; `seekTick()` silently moves cursor even when output isn't `NbTabSeekableAudioOutput`.
- **[High] Unison voice key collision across strings** — `lib/src/synth/pcm_synth.dart:59, 66, 70-107`, `lib/src/synth/timeline.dart:301-320`
  - Keys voices only by `(ch << 8) | note`, ignoring `stringIndex`.
- **[High] Ignored playback techniques, mix controls & automations** — `lib/src/synth/timeline.dart:177-187, 204, 231-239, 241-295`
  - Ignored: track `volume`/`balance` (CC7/CC10), non-tempo automations, `ratioPosition`, `graceBeats`, `isDead`, `isPalmMute`, `isLetRing`, `isStaccato`, `isGhost`, `accentuated`, `harmonicType`/`harmonicValue`, `vibrato`, `slideIn`/`slideOut`, `isHammerPullOrigin`, `trill`, `tremoloPicking`, `whammyBarPoints`, `fade`, `brushType`/`brushDuration`, and `note.durationPercent`.
- **[Medium] `openTies` doesn't verify pitch or voice** — `lib/src/synth/timeline.dart:254-263`
- **[Medium] Triplet-feel check inspects only `raw[i]`, not `raw[i + 1]`** — `lib/src/synth/timeline.dart:529-541`
- **[Medium] `pcm_synth.dart` envelope click on short notes, coarse drum synth, full-song mono allocation & unguarded `sampleRate`** — `lib/src/synth/pcm_synth.dart:35-38, 45-55, 124-156, 188-213`
- **[Low] `NbTabPlaybackClock` uses integer `elapsedMilliseconds`, starts `_stopwatch` unnecessarily, fires `onPosition` on redundant `stop()`, and calls `onComplete()` even if `onPosition` paused/stopped** — `lib/src/synth/playback_clock.dart:53, 61-68, 90-101, 134-142`
- **[Low] Linear `O(N)` scans over sorted `barStartTicks` & `tempoMap`** — `lib/src/synth/timeline.dart:396-402, 421-428, 439-461`
