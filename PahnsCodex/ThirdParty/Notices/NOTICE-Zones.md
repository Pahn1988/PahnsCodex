# Zone level references

`Data/Zones.lua` contains 44 numeric zone-level reference records adapted from
**MapUtils**, Copyright (c) 2026 D4KiR, under **GPL-3.0-only**. The exact retained
license is in `../Licenses/MapUtils-LICENSE.txt`. PahnsCodex supplies its own data layout,
strict static parser and display formatting; no MapUtils runtime is imported.

The native client’s valid level range takes priority. These fallback ranges are
source references, not a PahnsCodex live capture or a promise about every quest
in a zone. Separate ranges remain separate; gaps are not filled or averaged.
Cities and maps absent from this catalog do not receive invented ranges.
Fishing thresholds are a separate collection and are not imported here.

## Where the fallback ranges come from

MapUtils originally [matched Wowhead Classic](https://github.com/d4kir92/MapUtils/commit/48d29c9965879140def8a60064276239235f3ee8).
The author later [grouped quest levels up to 60](https://github.com/d4kir92/MapUtils/commit/9055082416c1ba3acd195c6535bed5876a4e43e9)
and [added level 60 for the Blackrock Mountain raids](https://github.com/d4kir92/MapUtils/commit/f073b4262fbc7f1924ca219d3a77ae0f3720388c).
The latter changes do not identify a quest database.

All 44 fallback records match [MapUtils v1.10.45](https://github.com/d4kir92/MapUtils/blob/v1.10.45/zonelevels.lua)
as checked on 13 December 2026. Ten maps have multiple ranges. In Blizzard’s
Forever 1.60.1.71346 UiMap export all 44 have ContentTuningID zero. Grouping
the positive levels of visible catalogue quests by mapped start, capping at
60 and keeping gaps reproduces only five records exactly. Searing Gorge
needs both 45–52 and 60. The published fallback retains both.

## Pinned source

- Repository: <https://github.com/d4kir92/MapUtils>
- Release: `v1.8.2`; its annotated tag resolves to commit
  `de260e55a6a80ce1d78345a44355ee4317d13526`.
- File: <https://github.com/d4kir92/MapUtils/blob/de260e55a6a80ce1d78345a44355ee4317d13526/zonelevels.lua>
- Complete file SHA-256:
  `e94905bfe55c6fc6264a9c65eb653dcffa30adf0b4621004ad22ef259d6dbc31`.
- Source license SHA-256:
  `16af9170320bb7490aa79397b543537e3015a620491a95c339bb4ebd70cbefb4`.

The importer reads only literal numeric `zoneLevels` assignments before the
`local zoneFishing = {}` boundary. It applies the 14 Forever assignments to
40 base records, yielding 44 distinct maps. It executes no upstream Lua and
rejects changed source bytes before parsing. When given a Git checkout, it
reads the pinned commit objects rather than the current working tree.

Reproduce with `python tools/import_zone_levels.py --source /path/to/MapUtils`;
the checkout must contain the pinned commit. A directory containing the exact
source `zonelevels.lua` and `LICENSE` is also accepted after hash verification.
Add `--check` to verify the generated file without changing it.

Retain this notice, the GPL license and the readable corresponding source in
distributions that include this GPL-derived reference collection. Existing
compatible MIT attributions remain applicable to their respective material.

## Native difficulty presentation

PahnsCodex caches the numeric ranges and colours each endpoint with the public
`GetQuestDifficultyColor(level)` helper after validating public player level
and RGB values. This follows the native Forever area-label API; no difficulty
threshold table or native UI implementation is copied. Native source inspected:
https://github.com/Gethe/wow-ui-source/blob/d9c22e32cb240afb82bb2ecefbb78ef935333f59/Interface/AddOns/Blizzard_FrameXMLUtil/Mainline/DifficultyUtil.lua
Source attribution remains in this notice and dataset metadata, rather than an
always-visible suffix in the map heading.
