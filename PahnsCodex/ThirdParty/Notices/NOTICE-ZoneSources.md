# Forever zone source facts

Only numeric identities, coordinates, proper names and structural prerequisite facts are retained. Upstream addon code is neither executed by the importer nor distributed as runtime code.

- LibQuestDB / QuestDB, © 2026 Pimptasty, MIT. Official QuestDB-v0.2.3: https://mediafilez.forgecdn.net/files/10147/170/QuestDB-QuestDB-v0.2.3.zip ; archive SHA-256 `3d4cd6375cdac0820ac0eaad239814a141756ca9413a46db949fc0494e07510d`. Existing complete MIT license remains in `../Licenses/LibQuestDB-LICENSE.txt`. Its classic world-template facts originate from CMaNGOS classic-db, GPL-3.0; existing combined distribution license remains GPL-3.0-only.
- AllTheThings, © its contributors, MIT. Reviewed exact Forever zone tables and class/race/map constants at https://github.com/DFortun81/AllTheThings/tree/9addf7127c986e446e483145724ad8b095d518c4 . Existing complete license remains in `../Licenses/AllTheThings-LICENSE.txt`.
- Reviewed/retrieved 2026-12-09. Per-input SHA-256 values, source paths and identities are in `tools/zone_source_facts.json`; the manifest pins the facts hash. Every downloaded ATT file was also matched to its Git blob SHA at the pinned revision.

Quest giver relationships require an explicit current Forever relationship. Borrowed Classic giver references alone are not promoted. Current ATT class/race/faction/prerequisite fields are read as literal facts, including race IDs 95/96; unresolved restrictions suppress static availability. Live public quest offers may independently establish an offer. Harvested QuestDB structure supplies native quest levels, not invented giver identities or unknown minimum levels. Captured objective progress keeps its exact native index and approximate location.

Vendor relationships require an explicit numeric item in a Forever vendor block and an exact match to the native Forever recipe teaching-item identity. Drop tables, quest rewards, dynamic selectors and inactive item rows are not treated as vendor stock. Historical unconfirmed cost assumptions are not promoted. Published vendor data does not establish current stock or this character's recipe knowledge.

NPC coordinates prefer QuestDB's conversion using the current Forever client map rectangles. Missing positions may use a literal coordinate tied to an exact current Forever zone-map constant; unknown maps are omitted. Zephras is an outdoor zone on its own world MapID, not an instance merely because its MapID differs from 0/1. No Era coordinate-frame substitution or averaged navigation destination is used. There is one source sample per NPC/map, rather than spawn clouds.

`python3 tools/import_zone_sources.py --check` reproduces the release from reviewed facts without network access. `--review` additionally verifies the pinned local original snapshots and performs literal extraction. Shared runtime arrays are copied before patching. The Zonenprüfung is a local public-API fixture, not a new PahnsCodex live capture or proof of complete game-world coverage.

## Shen'dralas follow-up quests in Beta 40

The generator adds numeric prerequisite relationships checked on 6 December 2026 against the [Shen'dralas quest sequence](https://www.ratchetreserve.com/quests/shendralas-agamaggans-blood), the [zone guide](https://playermanual.com/games/world-of-warcraft/forever/zones/shendralas/) and the entries for [Not on Squealing Terms](https://wowfwiki.com/wiki/Not_on_Squealing_Terms) and [Phantasmal Problems](https://wowfwiki.com/wiki/Phantasmal_Problems).

Quest 93606 follows 93604. The documented Vindael path to 93546 uses 93450. It no longer requires completing both quests named Phantasmal Problems. The pickup conditions of the separate recovery quest 93451 remain unknown. No guide text or images are bundled.

The current snapshot also identifies eleven teaching items in Knot Thimblejack’s Cache (game object 179501), unlocked by quest 5525 in Dire Maul North. Object IDs retain their own namespace. A known instance and quest unlock supply source information, not an invented floor coordinate.
