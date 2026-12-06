# Boss, creature and loot references

`Data/DungeonGuide.lua` contains a partial set of numeric boss-to-creature and
boss-to-item reference facts adapted from **AllTheThings**, Copyright (c) 2026
AllTheThings WoW Addon, under the **MIT License**. Its exact license is retained
in `../Licenses/AllTheThings-LICENSE.txt`; SHA-256:
`955281b9174e0f66b08c8e83d31e0f38b2fcaa247ca3af92d1723d81a13cddfb`.

PahnsCodex supplies its own static parser, data layout, selection logic and UI.
No AllTheThings runtime, journal implementation, artwork, model files, lore,
encounter descriptions or ability instructions are included by this import.
Only numeric NPC/item/encounter references and identity labels are adapted.
Images and models remain resources of the installed Blizzard client.

NPC identities not established by that source are supplemented from
**LibQuestDB**, Copyright (c) 2026 Pimptasty, under MIT. The exact license is
retained in `../Licenses/LibQuestDB-LICENSE.txt`. The original quest importer already
documents its Classic world-template provenance. This supplement imports
**NPC identities only**, never drops or probabilities; its drop file is a
quest-item catalog and cannot establish a complete boss loot table.

## Exact source and reproduction

- Repository: <https://github.com/ATTWoWAddon/AllTheThings>
- Reviewed commit: `428f0e0551f468263abb7ec5a00f9fd71b3ff6f6`.
- Source directory:
  <https://github.com/ATTWoWAddon/AllTheThings/tree/428f0e0551f468263abb7ec5a00f9fd71b3ff6f6/.contrib/.db/forever/dungeons%20%26%20raids>
- All 38 source-file SHA-256 values are recorded in
  `PC.Data.JournalCatalog.files` and the original importer
  `tools/import_journal_data.py`.
- The reviewed files were independently matched to the exact source commit's
  Git blob IDs before these SHA-256 values were pinned.

Reproduce from an ATT checkout at that commit:

```sh
python3 tools/import_journal_data.py --source /path/to/AllTheThings --quest-db /path/to/QuestDB
python3 tools/import_journal_data.py --source /path/to/AllTheThings --quest-db /path/to/QuestDB --check
```

A flat mirror containing those exact 38 files and the exact `LICENSE` is also
accepted. Changed bytes or license text are rejected. The importer uses only
Python's standard library and executes no source Lua or ATT macros.

The NPC supplement uses the exact `QuestDB-v0.2.0` release at
<https://mediafilez.forgecdn.net/files/9768/606/QuestDB-QuestDB-v0.2.0.zip>,
archive SHA-256
`f61039d23b5cee0e25c5fda9cc104528c313e91106cb1d36d2e364ad11681622`.
Its two data files and license are individually pinned in
`PC.Data.JournalCatalog.npcIdentitySupplement.files` and the importer.
Only a unique exact English NPC name with a spawn in the same confirmed
game-instance ID qualifies; aliases, grouped encounters and ambiguous
same-name templates remain unknown. Existing ATT creature identity takes
priority. NPC-only records have an empty `itemIDs` list and the explicit
`lootUnavailable=true` flag.

## Identity and coverage limits

The import joins each route boss to the explicit source instance. A root's
`zoneTextAreaID` is resolved using the included area-to-game-instance facts.
If unavailable, the source instance name must exactly identify the same
PahnsCodex instance. Three pinned whole-instance roots have an explicit reviewed
context because PahnsCodex separates their wings: Blackrock Spire (game map 229),
Dire Maul (429), and the Temple of Atal'hakkar / Sunken Temple (109). Both the
exact source filename and root name must agree; a contradictory area identity
is never overridden. These game-instance relations are already present in
PahnsCodex's attributed dungeon data. ATT root numbers are not assumed to be game
map IDs.

Within that context, an equal numeric source ID is preferred only together with
the exact boss name. Otherwise a creature ID established by the pinned NPC
name and same-instance spawn, or by that exact NPC name plus the active ATT
root's explicit creature membership, can identify the boss. This handles source
titles such as `Oggleflint <Ragefire Chieftain>` without fuzzy name matching.
A single exact source-name match remains available. Conflicting or ambiguous
identities remain unknown. ATT's `e()` numbers use multiple namespaces;
`sourceBossID` remains metadata and is never a native journal query ID.

Only direct boss `i(itemID)` entries count. Quest/achievement rewards,
objective providers, nested container contents, commented-out source and other
nested function content are excluded. An explicitly enumerated `crs` encounter
group can supply shared encounter loot to a listed creature. The exact
`COMMON_BOSS_DROPS` group can add loot only to NPCs in its explicit creature
list; it is not applied to an entire instance. Group attribution is retained in
`sourceCreatureIDs`, `sharedEncounterLoot` and/or `sharedSourceKeys`.

The combined import covers **338 of 371 route-boss records across all 41
instances**. There are **275 records with loot references**, **335 with a unique
NPC ID**, and **1,234 distinct item IDs**. ATT supplies 277 records: 53 have
matching numeric source IDs plus exact instance/boss names, 219 use exact NPC
identity, four exact unique instance/boss names, and one is established solely
by an explicit common-boss creature list. LibQuestDB adds 61 NPC-only records.
The other 33 route-boss records remain unknown. Counts include repeated bosses
in different route variants; an instance reference does not imply full coverage.

The Beta 6 expansion adds 70 loot-bearing route rows and 395 distinct item IDs
without importing different game versions or reactivating disabled source.
For example, Oggleflint now receives the three active Forever references
272996/272998/272999, and Deadmines and Upper Blackrock Spire have loot
references for every route boss. Source files for Molten Core, Blackwing Lair,
Zul'Gurub, AQ and Naxxramas that are inside long Lua comments remain excluded.
The uncertain Onyxia item block also remains excluded. Disabled source alone
does not establish whether a raid is currently available on the server, and
older Classic loot is not promoted to confirmed Forever drops.

All records are partial, unfiltered **references**, not PahnsCodex observations
or guarantees about current Forever drops, chances, difficulty, class
eligibility or item availability. An absent record or item does not mean a
boss drops nothing. Native exact-target data takes priority where available.
Creature IDs must never be passed to APIs expecting display IDs.
