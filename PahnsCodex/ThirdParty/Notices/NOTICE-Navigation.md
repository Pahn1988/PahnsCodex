# Navigation reference points

`Data/NavigationAnchors.lua` contains a reformatted collection of 44 normal
flight-node coordinates from **MapUtils**, Copyright (c) 2026 D4KiR.
The collection is distributed under **GPL-3.0-only**. The exact source license,
including the complete GPL version 3 text, is in `../Licenses/MapUtils-LICENSE.txt`.
PahnsCodex's data layout and reproducible import were prepared by Pahn in 2026.

## Pinned source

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

The copied facts are flight-node ID, world north/west coordinates, height and
faction. Source flags are MapUtils-specific: `1` means Alliance, `2` Horde and
`3` neutral. PahnsCodex stores the faction as `Alliance`/`Horde`; neutral rows omit
it. There are 20 Alliance, 18 Horde and six neutral rows. They are not current
player positions, player information or saved gameplay observations.

No MapUtils locator/scanner, solver, tracking logic, instance anchor ordering,
map geometry, quest database, UI code or artwork is included by this import.
The parser accepts only the reviewed flat numeric `IP.nodes` table and executes
no upstream Lua. Runtime position and tracking behavior is implemented separately.
The reference points alone do not establish which nodes the current client can
track. During optional estimation Codex checks public marker placement and can
add public taxi and area points from the running client. These points are held
in memory only while the user-authorized session is active.
Neither technical availability nor the upstream addon's publication constitutes
an individual Blizzard policy approval.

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
The fit accepts at most seven samples and performs at most twelve iterations.
Clamped samples need recorded heights; height-free public map references remain
available to the original perspective fit. An underdetermined measurement does
not produce a position. No upstream locator, window, map image or ground mesh is
included by this adaptation.

## Distribution and README guidance

A PahnsCodex distribution including this GPL-derived table must retain its GPL
license and attribution and provide corresponding readable source. The combined
distribution is to use GPL version 3, while existing MIT notices for the original
code and other compatible data remain included. Do not describe every bundled
dataset as MIT-only. This licensing choice is separate from Blizzard's addon rules.

The project README should identify the MapUtils release and commit above, link
this notice and `../Licenses/MapUtils-LICENSE.txt`, mention the GPL-3.0 distribution terms,
and retain the existing third-party MIT notices. No source-file contents need to
be hidden or minified, and no external addon dependency is introduced.

## Reproduce

Use the two files from the pinned commit:

```sh
python3 tools/import_navigation_anchors.py \
  --source /path/to/MapUtils/shared/InstanceMap/instance_pos_data.lua \
  --license-source /path/to/MapUtils/LICENSE
python3 tools/import_navigation_anchors.py \
  --source /path/to/MapUtils --check
```

The importer verifies both pinned hashes and refuses unreviewed changes.

## Native arrow presentation

The packaged arrow uses the original transparent PahnsCodex texture detailed
in [NOTICE-NavigationArt.md](NOTICE-NavigationArt.md). If unavailable, a
single client texture or navigation atlas serves as a fallback. The diamond
uses the navigation atlas in the installed client.
