# Forever zone source facts

Only numeric identities, coordinates, proper names and structural prerequisite facts are retained. Upstream addon code is neither executed by the importer nor distributed as runtime code.

- LibQuestDB / QuestDB, © 2026 Pimptasty, MIT. Official QuestDB-v0.2.3: https://mediafilez.forgecdn.net/files/10147/170/QuestDB-QuestDB-v0.2.3.zip ; archive SHA-256 `3d4cd6375cdac0820ac0eaad239814a141756ca9413a46db949fc0494e07510d`. Existing complete MIT license remains in `../Licenses/LibQuestDB-LICENSE.txt`. Its classic world-template facts originate from CMaNGOS classic-db, GPL-3.0; existing combined distribution license remains GPL-3.0-only.
- AllTheThings, © its contributors, MIT. Reviewed exact Forever zone tables and class/race/map constants at https://github.com/DFortun81/AllTheThings/tree/8cdb0290d2e3604b20ea9a686392b4167c319eae . Existing complete license remains in `../Licenses/AllTheThings-LICENSE.txt`.
- Reviewed/retrieved 2026-12-12. Per-input SHA-256 values, source paths and identities are in `tools/zone_source_facts.json`; the manifest pins the facts hash. Every downloaded ATT file was also matched to its Git blob SHA at the pinned revision.

Quest giver relationships require an explicit current Forever relationship. Borrowed Classic giver references alone are not promoted. Current ATT class/race/faction/prerequisite fields are read as literal facts, including race IDs 95/96; unresolved restrictions suppress static availability. Live public quest offers may independently establish an offer. Harvested QuestDB structure supplies native quest levels, not invented giver identities or unknown minimum levels. Captured objective progress keeps its exact native index and approximate location.

Vendor relationships require an explicit numeric item in a Forever vendor block and an exact match to the native Forever recipe teaching-item identity. Drop tables, quest rewards, dynamic selectors and inactive item rows are not treated as vendor stock. Historical unconfirmed cost assumptions are not promoted. Published vendor data does not establish current stock or this character's recipe knowledge.

NPC coordinates prefer QuestDB’s recorded zone positions. The [Forever area tables](NOTICE-Quests-Supplement.txt) map each area to its zone. Missing positions may use a literal coordinate tied to an exact current Forever zone-map constant; unknown maps are omitted. Zephras is an outdoor zone on its own world MapID, not an instance merely because its MapID differs from 0/1. No Era coordinate-frame substitution or averaged navigation destination is used. There is one source sample per NPC/map, rather than spawn clouds.

`python3 tools/import_zone_sources.py --check` reproduces the release from reviewed facts without network access. `--review <snapshot-directory> --client-tables <csv-directory>` additionally verifies the pinned local original snapshots and performs literal extraction. Shared runtime arrays are copied before patching. The Zonenprüfung is a local public-API fixture, not a new PahnsCodex live capture or proof of complete game-world coverage.

## 12 December 2026

The current Forever tables provide the Hyjal quest prerequisites and the two Invoker patterns sold by Borya and Elynna. For roaming quest givers the importer keeps a single known location per map. A previously confirmed coordinate is retained while it remains in the source.

The [Felwood quest data](https://github.com/ATTWoWAddon/AllTheThings/commit/ac206ddca7151fffb313ee1480ffae7b3a942fa6) and matching Forever NPC records place the two Aeonas objectives in Felwood and Prince Halanox in Azshara. The two parts of Secret of the Barrow Deeps share Thera Duskwhisper in Winterspring. Field of Honor, week 6, requires an active offer from the game. Quest and NPC identifiers, coordinates and response hashes are recorded in the source snapshot.

## Shen'dralas follow-up quests

The generator adds numeric prerequisite relationships checked on 6 December 2026 against the [Shen'dralas quest sequence](https://www.ratchetreserve.com/quests/shendralas-agamaggans-blood), the [zone guide](https://playermanual.com/games/world-of-warcraft/forever/zones/shendralas/) and the entries for [Not on Squealing Terms](https://wowfwiki.com/wiki/Not_on_Squealing_Terms) and [Phantasmal Problems](https://wowfwiki.com/wiki/Phantasmal_Problems).

Quest 93606 follows 93604. The documented Vindael path to 93546 uses 93450. It no longer requires completing both quests named Phantasmal Problems. The pickup conditions of the separate recovery quest 93451 remain unknown. No guide text or images are bundled.

The current snapshot also identifies eleven teaching items in Knot Thimblejack’s Cache (game object 179501), unlocked by quest 5525 in Dire Maul North. Object IDs retain their own namespace. A known instance and quest unlock supply source information, not an invented floor coordinate.


## Direct Wowhead Forever checks, 11 December 2026

The existing facts snapshot records a separate check of all 222 recipe-vendor
NPCs against Wowhead's public Forever tooltip responses. NPC identity, AreaID and
native map percentages are retained independently of the older QuestDB spawn
conversion. Six positions are corrected; Zerril Softbreeze's NPC ID 251905 keeps
its identity and receives its current name. A single actual recorded sample is
selected for each corrected vendor, without averaging spawn coordinates. The
same Meilosh coordinates correct the existing quest reference arrays. Character
reputation, learning conditions and current vendor stock are not inferred from
these positions.

Seventeen Hyjal quests receive 82 bounded gathering samples. The exact quest,
item and objective-index relationship comes from the current ATT record; the
coordinates are actual same-zone Wowhead object samples near those published
locations. Quest names and requirement labels were cross-checked against the
Forever quest and item tooltips. These are attributed reference facts, not new
PahnsCodex player observations. Existing captured objective indices and populated
objective locations take priority. There are no new map scans, movement updates
or network calls in the addon.

[Blizzard's hotfix notes](https://worldofwarcraft.blizzard.com/en-gb/news/24315281),
also available in [Wowhead's official-post mirror](https://www.wowhead.com/forever/blue-tracker/news/eu/wow-forever-hotfixes-december-10-2026-world-of-warcraft-blizzard-news-24315281),
confirm the restored Stormshroud Pants and Gyrofreeze Ice Reflector vendor
sources and Mooncloth Boots from quest 6032, Sacred Cloth. The boots' recorded
crafting rank is not replaced with the separate recovery-dialog condition.
Current item statistics, reagent costs and actual stock remain client data.

Response URLs, retrieval date, factual identities and SHA-256 values are in the
existing zone-source facts. No Wowhead page code, tooltip HTML, commentary,
guide text or images are distributed.

## Forever quest tooltips and objectives

Map tooltips use the client’s quest title and tag. [Serpentbloom](https://www.wowhead.com/forever/quest=962) also has a verified Dungeon tag for clients that omit it before acceptance.

[Testing the Wells](https://www.wowhead.com/forever/quest=92742) uses [QuestPOIBlob](https://wago.tools/db2/QuestPOIBlob?build=1.60.1.71619) records 575407 and 575408, their [QuestPOIPoint](https://wago.tools/db2/QuestPOIPoint?build=1.60.1.71619) positions and the [Westfall map rectangle](https://wago.tools/db2/UiMapAssignment?build=1.60.1.71619). The first objective is the [Jansen Stead sample](https://www.wowhead.com/forever/item=254546) and the second is the [Molsen Farm sample](https://www.wowhead.com/forever/item=254547).

## Forever quest turn-ins and weekly tasks

The hand-in references use Blizzard's Forever build 1.60.1.71346. The single-point records with objective index -1 and flags 0 in [QuestPOIBlob](https://wago.tools/db2/QuestPOIBlob?build=1.60.1.71346) are joined to [QuestPOIPoint](https://wago.tools/db2/QuestPOIPoint?build=1.60.1.71346) and projected with [UiMapAssignment](https://wago.tools/db2/UiMapAssignment?build=1.60.1.71346). This covers quest lines 5963, 6026 and 6293. Quest 92750 uses the Stormwind rectangle for Jasper Fel. These positions are references for accepted quests only.

[QuestLineXQuest](https://wago.tools/db2/QuestLineXQuest?build=1.60.1.71346) identifies the ten steps in the [PvP Season Journey](https://worldofwarcraft.blizzard.com/en-us/news/24303316). Each step unlocks weekly and has its own completion record. The [Forever data in AllTheThings](https://github.com/ATTWoWAddon/AllTheThings/tree/04c4527d3300b894cf1c71bce1e5c0d4c9b07c57/.contrib/.db/forever) identifies Master Angler and the four In Demand quests as weekly. The [MIT license](../Licenses/AllTheThings-LICENSE.txt) is included.

Pix Xizzix in Booty Bay is the hand-in NPC for [Blackrock Legal Records](https://www.wowhead.com/forever/quest=96075), [Ancient Elven Curiosities](https://www.wowhead.com/forever/quest=96076), [Plague Records](https://www.wowhead.com/forever/quest=96087) and [Titan Relics](https://www.wowhead.com/forever/quest=96088). The game must report an active offer before these weekly tasks appear as available.

### Quest turn-in locations

Additional hand-in references in Data/QuestTurnIns.lua were checked on 13 December 2026 against the [Icy Veins WoW Forever database](https://db.icy-veins.com/wow-forever/quests/). Each creature record is keyed by its numeric NPC ID. Its quest IDs come from the corresponding Ends Quests list, with one recorded position per finisher. Examples include [Jediga](https://db.icy-veins.com/wow-forever/npcs/8587) and [Elder Bramblesnap](https://db.icy-veins.com/wow-forever/npcs/235906). Existing Forever positions help select a representative sample for moving NPCs. Where a quest page specifies the end separately, its End marker identifies the destination. Object destinations include the [Legashi Cauldron](https://db.icy-veins.com/wow-forever/quests/86804) and [Saria's Knapsack](https://db.icy-veins.com/wow-forever/quests/89053). The references contain numeric facts only. They are used for accepted quests once the game reports completion and never establish quest availability.

For [In Dreams](https://guidearena.net/forever/quests/5944/), [Blizzard's 16 December hotfix](https://worldofwarcraft.blizzard.com/en-us/news/24315281) allows an alternative turn-in at [Tirion Fordring](https://www.wowhead.com/forever/npc=1855) in the Eastern Plaguelands. The event ends at [Lord Tirion Fordring](https://www.wowhead.com/forever/npc=12126) in the Western Plaguelands. These positions are fallbacks for completed quests. A live quest marker takes priority.
