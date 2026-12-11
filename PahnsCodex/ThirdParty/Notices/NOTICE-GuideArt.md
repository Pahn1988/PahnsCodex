# Guide artwork references

`Data/GuideArt.lua` contains references to original resources in the installed
World of Warcraft client. This native guide supplement redistributes no
Blizzard artwork image files, creature models, foreign UI implementation or
addon runtime code. PahnsCodex's separate generated class backgrounds are covered
by `NOTICE-ClassArt.md`.

## Native instance artwork

The 32 classic dungeon/raid cards reference 26 original Blizzard LFG assets.
The filename and original-image dimensions were checked against the public
Blizzard UI texture mirror at:

- <https://github.com/Gethe/wow-ui-textures>
- Commit `d23deaf8f44a7d280dc974a5c9d5321c013db59b`, directory `LFGFRAME`.
- Each inspected image's exact Git blob ID, SHA-256 and dimensions are recorded
  in `tools/guide_art_manifest.json` and `PC.Data.GuideArt.source`.

The original PNG representations were used only to verify the native asset
references and dimensions. They are not included in either PahnsCodex package.
Paths use the installed client's `Interface\LFGFrame\` resources. Cropping
preserves the artwork aspect ratio instead of stretching square portraits.
Upper/lower Blackrock Spire, Dire Maul wings and Scarlet Monastery wings use
that actual original instance's shared LFG image, not an invented wing image.

Beta 15 adds independently verified loading-screen resources for all nine new
Forever instances (see below). Their exact first-floor references remain a
fallback if the installed client cannot resolve its scene. No unrelated arena,
other dungeon scenery or custom replacement picture is assigned.

## Creature display references

Beta 12 additionally asks the installed native dungeonfinder for its own
instance artwork when a verified static scenic card is absent. Discovery is
read-only, limited to 512 choices, cached during the explicit catalogue view,
and requires the same instance name. Conflicting same-name pictures are not
guessed. `GetLFGDungeonInfo` supplies its actual eleventh return (the original
background asset); no resource filenames are synthesized. Available entries
come from `C_LFGInfo.GetAllEntriesForCategory(LE_LFG_CATEGORY_LFD)` or the legacy
`GetLFDChoiceOrder`. These public API contracts were checked in Gethe's
`wow-ui-source`, `forever` commit `d9c22e32cb240afb82bb2ecefbb78ef935333f59`.
No native selection, queue, filters or windows are changed to discover art.
Static native loading-screen references now cover all nine new instances;
original-map thumbnails remain a fallback if the installed resource is missing.

Exact current Forever NPC-page model facts in `Data/ForeverNPCs.lua` now
supplement and take priority over historical display references for the same
established NPC identity. Native encounter display facts retain priority.
Their separate source guards, observed-drop limits and provenance are in
`NOTICE-ForeverNPCs.md`; no new image or model bytes are distributed.

The classic portrait supplement adapts numeric creature-display facts from
**CMaNGOS ClassicDB**, under GNU GPL version 3. Its complete license is retained
in `../Licenses/ClassicDB-LICENSE.txt` (SHA-256
`8b1ba204bb69a0ade2bfcf65ef294a920f6bb361b317dba43c7ef29d96332b9b`).

- Repository: <https://github.com/cmangos/classic-db>
- Commit: `04bc47631b680b99cdfeee88488dafb5e871c207`.
- File: `Full_DB/ClassicDB_1_12_1_z2815.sql.gz`.
- SHA-256: `4f92db520868ab4e566726f68b5b2e380ae781209beaf22237b4f7f04600d0c0`.
- Table: `creature_template`; identity columns `Entry` and `Name`; appearance
  columns `ModelId1`, `ModelId2`, `ModelId3`, `ModelId4`.

An existing journal identity requires an exact NPC ID and normalized exact
English boss name. Independent appearance references in `routeBosses` can also
fill a missing journal identity without creating loot records: a globally unique
exact name with an explicit `creature.id` / `creature.map` instance relation
qualifies. Original Classic instances may use a globally unique exact template
name when a scripted boss has no static spawn row. This weaker historical
appearance relation is separately marked `exact-unique-classic-template-name`
and never establishes a live Forever identity. The original-instance allowlist
is the already reviewed native Classic-card bindings in the artwork manifest;
new Forever instances cannot acquire a similarly named Classic creature through
that fallback. Conflicting known NPC IDs and ambiguous names remain rejected.

If one exact NPC template records several positive appearances, its first
recorded `ModelId1` can illustrate that NPC; every alternate ID is retained in
`displayIDs` and `appearanceVariant` is true. This is an actual historical
appearance, not a canonical/current appearance claim. No unrelated placeholder
picture is assigned. Different same-ID names and aggregate encounter names
remain omitted. Creature IDs are never passed to display-ID APIs.

Current coverage is 260 unique NPCs and 294 route-boss appearances, including all
four Ragefire Chasm bosses. Fourteen previously unillustrated route rows now
have appearance references, including Crimson Hammersmith, Baron Aquanis,
Ironaya, Atal'alarion, Majordomo Executus, Ragnaros, Nefarian, Gahz'ranka, High
Priestess Arlokk, General Rajaxx, Ouro and Sapphiron; two bosses occur in two
route variants. This is a historical Classic appearance reference, not a live
capture or a guarantee that every Forever NPC uses that appearance. Unknown
custom Forever NPCs remain unknown. This supplement imports neither loot nor
probabilities or spawn coordinates from ClassicDB.

## Reproduction

`tools/import_guide_art.py --classic-db /path/to/pinned/classic-db --check`
checks the exact compressed SQL and license, parses SQL as inert text, and
reproduces the checked-in Lua. It executes neither SQL nor upstream Lua.
The input journal identities and dungeon/floor references are the existing
PahnsCodex generated files. If those identities change, regenerate this output
from the same reviewed sources before checking it.

## Original Forever loading screens (Beta 15)

All nine exact instance/FileDataID bindings are recorded in
`tools/native_loading_art_manifest.json`. This includes The Hall of Thanes
(3065, 7963781, native Old Ironforge), The Drowned City (2970, 7963741),
Krol'dok Stronghold (3039, 7963780), Alcaz Prison (2994, 7963734),
Blackmaw Hold (2974, 7963784), The Shaper's Terrace (3001, 7963783),
City of Dalaran (2959, 7963775), Excavation Site: Wetlands (2998, 7963777),
and Ruins of Lordaeron (2999, 7963782).

Native paths were checked against wowdev/wow-listfile release 202611291806.
The exact instance-to-art association was cross-checked against the extracted
client dataset at `https://forever.rexas.tools/api/dungeons?b=wowf`, build
1.60.1.71139; only `id`, `name`, `art` fields are used. Its full-response hash
and the listfile hash are in the manifest. The native BLP2 headers confirm
2992 × 1684 pixels for each source. An internal-only image inspection confirmed
the common letterbox bounds. PahnsCodex uses identical 174 × 96 rectangles,
crops the letterboxes and center-fills while preserving the source aspect.

Only numeric identifiers, bounds and factual provenance are shipped. No original
image bytes, third-party TGA files, DungeonJournal UI code or bundled addon
artwork are copied into either distribution. The real installed client must
still confirm resource resolution and visual rendering.


## New raid loading screens, 11 December 2026

The existing native-art table now also binds The Barrow Deeps (game map 3052) to
Blizzard FileDataID 7963774 and Hyjal Summit (game map 2981) to FileDataID 7963778.
Their exact filenames were checked in Wago's client listfile; both original BLP
headers report 2992 × 1684. Native map metadata names loading-screen records 646
and 649 respectively. The file paths independently identify the matching raids.
The existing crop and aspect-preserving card rendering are reused. The two
images stay in the installed game client; no extra image bytes are bundled.
Source URLs and header hashes are recorded in the existing
`tools/native_loading_art_manifest.json`.
