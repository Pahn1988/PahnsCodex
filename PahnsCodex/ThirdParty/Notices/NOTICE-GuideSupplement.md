# Dungeon Guide sources

The guide matches encounters to NPCs in the same instance. A portrait uses one member of a group. Loot shared by the encounter stays with the group unless the source identifies an individual boss. The guide leaves unknown locations blank.

The source files, URLs, hashes and encounter assignments are listed in `tools/guide_supplement_facts.json`. Run `python3 tools/import_guide_supplement.py --check` to verify the generated data against the snapshot and its manifest.

The item filter uses the [Forever tier token groups](https://www.wowhead.com/forever/news/tier-token-groupings-in-wow-forever-384171) to match class and slot even when a token has no equipment stats. This mapping adds no boss drops.

## AllTheThings

The [Forever dungeon and raid data](https://github.com/ATTWoWAddon/AllTheThings/tree/8cdb0290d2e3604b20ea9a686392b4167c319eae/.contrib/.db/forever/dungeons%20%26%20raids) covers 40 files at revision `8cdb0290d2e3604b20ea9a686392b4167c319eae` (12 December 2026). See the [MIT license](../Licenses/AllTheThings-LICENSE.txt).

The importer checks each file hash, encounter members and item IDs. It skips commented entries and Classic Era fallbacks. Unconfirmed and `isBounty` items require a second source. Loot lists reflect documented Normal drops and may be incomplete.

- Onyxia has 23 direct drops, including three corrupted helm tokens. Mature Black Dragon Sinew (18705) and the old Tier 2 helmets are excluded.
- Pristine Hide of the Beast (12731) requires Skinning 315. The guide lists it separately from boss drops.
- The Ring of Law includes four items from Theldren. Eric the Swift in the Lost Dwarves encounter drops item 7453.

## Raid data

[Blizzard Map DB2, build 1.60.1.71346](https://wago.tools/db2/Map?build=1.60.1.71346) supplies the game map IDs 3052 and 2981 and their English and German names. The [map references](NOTICE-Dungeons.txt) cover The Barrow Deeps and the outdoor section of Hyjal Summit.

[Blizzard DungeonEncounter](https://wago.tools/db2/DungeonEncounter?build=1.60.1.71427) supplies encounter IDs and localized names. The guide lists 95 items across nine encounters in [The Barrow Deeps](https://wowfdb.com/zones/barrow-deeps/loot/) and 229 across thirteen in [Hyjal Summit](https://wowfdb.com/zones/hyjal-summit/loot/). The 18 December review checked named drops against Wowhead Forever and the [Barrow Deeps loot table](https://wowtbc.gg/warcraftforever/loot-tables/raids/barrow-deeps/).

[Del'lynar's Effects](https://www.wowhead.com/forever/object=665113), [Cache of the Warden](https://www.wowhead.com/forever/object=651023) and [Dreambound Cache](https://www.wowhead.com/forever/object=673725) supply loot for Del'lynar, Sonya and Nythus respectively. The Dreambound Cache contains [Dreamless Sky Epaulets](https://www.wowhead.com/forever/item=278441). The [Gray Druid Moose Mount](https://warcraft.wiki.gg/wiki/Gray_Druid_Moose_Mount) drops from the Wild King. Only the initial [staff](https://www.wowhead.com/forever/guide/raids/taldramir-the-whispering-wood-legendary-walkthrough) and [glaive](https://www.icy-veins.com/wow-forever/news/this-warglaive-drop-in-wow-forever-hides-a-secret-quest/) count as boss loot.

[Blizzard’s 15 December hotfix](https://worldofwarcraft.blizzard.com/en-us/news/24315281) adds Tarnished Undermine Real (226404) to Cinder, Bolt, Snowtalon and Vitrix in The Shaper’s Terrace. Wowhead Forever records Mote of Unstable Magic (274964) for these four and King Op.

Wowhead Forever identifies Amethrax (278663, 279494), Well of Sorrow (278927), Vaelorian (278539), Sylvestris Dusksong (278547), Ancient of Decay (278216) and Kathris (278474). The [Hyjal loot guide](https://www.wowhead.com/forever/guide/raids/hyjal-summit/rewards-loot-item-levels) and item tooltips place 278259 and 278269 with Vaelorian in the Time-Lost Battalion. The [Council of Thorns](https://guildos.me/forever/raids/hyjal-summit/council-of-thorns?lang=en) and [Time-Lost Battalion](https://www.warcrafttavern.com/forever/guides/time-lost-battalion/) rosters place Basaltus with Vaelorian.

[The Hyjal update](https://github.com/ATTWoWAddon/AllTheThings/commit/39fe00a18a0b35aedc00a011e3ee999c2c41c3e1) assigns Shoulders of the First Priestess (279487) to Priestess of the Eclipse. Unsullied Owl Statuette (275985) is a Frost Elemental quest drop in The Barrow Deeps and is excluded from boss loot.

## NPCs and portraits

Wowhead Forever NPC records supply names and twenty-three NPC/display ID pairs for raid portraits. Each hash covers the fields used from the environment-16 record. The Time-Lost Battalion portrait shows Vaelorian. Deathless Marrow represents the Deathless Guardians at their arena.

The guide also matches The Butcher / The Baron (3355), Infurnus / Magmatus (3495) and Mana Elemental / Arcanic Enigma (3301) within their respective instances. [Mor Grayhoof](https://www.wowhead.com/forever/npc=16080) has six known drops in Lower Blackrock Spire, including item 249519.

## AtlasLoot

Only numeric identifiers from the following GPLv2 releases are used. No AtlasLoot code, full tables, descriptions or artwork are included.

- HoliestWoW, [AtlasLootClassic (Forever & Era Fix) v3.2.0-fix7](https://www.curseforge.com/wow/addons/atlaslootclassic-forever-era-fix/files/9968394), 2 December 2026. The Drowned City records supply NPC/display pairs for Deathless Marrow (260202 / 142245) and Umbra (264172 / 144022). AllTheThings supplies their loot.
- [AtlasLoot Classic Forever 1.6.6](https://www.curseforge.com/wow/addons/atlasloot-forever/files/10207465), 11 December 2026. The Barrow Deeps records supply item 278936 for Khalith the Dreadspinner and items 278914 and 278920 for Amethrax.
- [AtlasLoot Classic Forever 1.6.7](https://www.curseforge.com/wow/addons/atlasloot-forever/files/10233268) supplies Mor Grayhoof's NPC/display pair (16080 / 15997).

SHA-256 for v3.2.0-fix7

- Archive `055412072796604c846e40e13a77b9684162a007e548c66b30ace0b1baaa16ef`
- Data file `b1713deda2b50a5c67e8eb29b509c7d9c7036343baad11d256b1f9d9ee008225`
