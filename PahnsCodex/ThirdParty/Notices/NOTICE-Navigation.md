# Navigation reference points

`Data/NavigationAnchors.lua` uses [Blizzard TaxiNodes for Forever 1.60.1.71346](https://wago.tools/db2/TaxiNodes/csv?build=1.60.1.71346).
The three position fields give north, west and height, rounded to two decimal
places. The low two flag bits select Alliance (20), Horde (18) or both (6).
The addon omits the faction field for neutral points.

The 44 node IDs preserve the selection adapted by Pahn in 2026 from
**MapUtils**, Copyright (c) 2026 D4KiR, **GPL-3.0-only**. The original license
is in [MapUtils-LICENSE.txt](../Licenses/MapUtils-LICENSE.txt). Navigation
includes nodes 84, 85 and 87 even though they are absent from the flight
service list. All 44 records match the original coordinates and faction.
MapUtils later [expanded the list using TaxiNodes and AreaPOI](https://github.com/d4kir92/MapUtils/commit/4a1e67b3ba2465e78403ddfacad2170c686742dc)
from build 1.60.1.71309. The extra candidates are outside this selection.

## Original node selection

- Official repository: <https://github.com/d4kir92/MapUtils>
- Reviewed release: `v1.8.2`.
- Annotated release tag points to commit
  `de260e55a6a80ce1d78345a44355ee4317d13526`.
- Data file:
  <https://github.com/d4kir92/MapUtils/blob/de260e55a6a80ce1d78345a44355ee4317d13526/shared/InstanceMap/instance_pos_data.lua>
- Data SHA-256:
  `1ed1f7634d8c4936cfc3efadc990fc614a2de2982d74c91c286f3fa947e6d53f`.
- Source license SHA-256:
  `16af9170320bb7490aa79397b543537e3015a620491a95c339bb4ebd70cbefb4`.
- Faction interpretation is confirmed by `PlayerFactionBit()` and
  `BuildAnchorOrder()` in the same release's `instance_pos.lua`, SHA-256
  `407b5f9ec3e50394f4efb29e3da941b282f04586fd70cddd2f09876498088222`.

PahnsCodex checks marker placement at runtime. Public taxi and area points
from the current client are held only during a position measurement.
No MapUtils locator, scanner, solver, tracking code or artwork is included.

## Reproduce

Save the linked export as `TaxiNodes.csv`. Run
`python tools/import_navigation_anchors.py <csv-directory> --check` to verify
the export hash and compare the selected records with the packaged table.
Omit `--check` to regenerate the file. No MapUtils checkout is needed.

## Screen-edge projection

The edge-placement calculation in `Dungeons/MarkerPosition.lua` is adapted from
`ForeverDungeonRoutes/Projection.lua`, Copyright (c) 2026 Checkov23,
GPL-3.0-or-later:

- Repository: <https://github.com/Checkov23/ForeverDungeonRoutes>
- Revision: `10e1ba4c2b507617440a3b0a7f52ecd519f7766a`.
- Source SHA-256: `e28f912bcd81b5f3772f148f993593a497fa525d300bb011c64482a46571d5c8`.
- Full GPL version 3 text: `../Licenses/MapUtils-LICENSE.txt` and `../../LICENSE`.

Pahn adapted this calculation to normalized screen coordinates and the existing
bounded position fit in 2026. The original PahnsCodex perspective fit retains its
MIT attribution; the combined file is distributed under GPL-3.0-only. The addon
reads the current viewport, UI scale, marker size, field of view and camera zoom.
The fit accepts at most seven samples and performs at most sixteen iterations.
Clamped samples need recorded heights; height-free public map references remain
available to the original perspective fit. An underdetermined measurement does
not produce a position. No upstream locator, window, map image or ground mesh is
included by this adaptation.

## Native arrow presentation

The packaged arrow uses the original transparent PahnsCodex texture detailed
in [NOTICE-NavigationArt.md](NOTICE-NavigationArt.md). If unavailable, a
single client texture or navigation atlas serves as a fallback. The diamond
uses the navigation atlas in the installed client.
