# Navigation reference points

`Data/NavigationAnchors.lua` uses Blizzard’s [TaxiNodes](https://wago.tools/db2/TaxiNodes/csv?build=1.60.1.71619) and [TaxiPath](https://wago.tools/db2/TaxiPath/csv?build=1.60.1.71619) from Forever 1.60.1.71619. The importer takes route endpoints on world maps 0 and 1 with a player faction flag. The low two bits select Alliance (32), Horde (31) or both (8). North, west and height are rounded to two decimal places. One-way endpoints count for positioning. They do not add flight services.

All 44 earlier points are included. The importer selects all 71 points from these two client tables without a third-party ID list.

## Original node selection

The earlier 44-node selection was adapted by Pahn in 2026 from **MapUtils**, Copyright (c) 2026 D4KiR, **GPL-3.0-only**. The [original license](../Licenses/MapUtils-LICENSE.txt) is retained.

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

Save the linked exports as `TaxiNodes.csv` and `TaxiPath.csv`. Run
`python tools/import_navigation_anchors.py <csv-directory> --check` to verify
the export hashes and compare the selected records with the packaged table.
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
