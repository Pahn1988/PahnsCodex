# Reviewed current Forever guide facts

The supplement contains exact current NPC identities and native display IDs, positive specific Normal-mode drop observations, and unambiguous active Forever AllTheThings boss/item relationships. Personal learned state, current stock and actual map coordinates remain separate evidence questions. A model pair alone never establishes loot or a location.

Numeric source facts, localized-name checks, per-file hashes, explicit encounter members, source keys and original source manifests are recorded in `tools/guide_supplement_facts.json`. `tools/guide_supplement_manifest.json` protects this reviewed snapshot. No source HTML, website code, guide paragraphs, model files or pictures are distributed.

## Active loot evidence

All 40 current instance files were rechecked on 2026-12-11 at ATT revision b096ead001007447ea7ed005a765a0e10674da2d. The retained MIT license is `../Licenses/AllTheThings-LICENSE.txt`. Only an exact same-instance encounter/NPC relationship contributes items. The importer validates source identity, file hash, member subset and positive item union. Shared common drops require their explicit common source. Group-specific item evidence does not establish that each separate member drops every item. Explicit unconfirmed/isBounty relationships are withheld unless independently positively observed for that NPC. Disabled/commented source and Classic Era fallback are not current raid proof.

## Additional current model facts

Two numeric NPC/display pairs for Deathless Marrow (260202 / 142245) and Umbra (264172 / 144022) come from the explicit Forever TheDrownedCity section of AtlasLootClassic (Forever & Era Fix), HoliestWoW, v3.2.0-fix7, published 2026-12-02:

https://www.curseforge.com/wow/addons/atlaslootclassic-forever-era-fix/files/9968394

Published archive SHA-256: 055412072796604c846e40e13a77b9684162a007e548c66b30ace0b1baaa16ef.
Numeric data file SHA-256: b1713deda2b50a5c67e8eb29b509c7d9c7036343baad11d256b1f9d9ee008225.
No AtlasLoot implementation, translated descriptions, wholesale tables or artwork is included. Only independently checked numeric game identifiers are transcribed. No Classic display fallback pairs are imported. The release identifies GPLv2 for its code, which is not copied. The corresponding loot comes independently from the active specific/common ATT sources above; localized NPC names/zone identities were cross-checked against the current Forever NPC tooltip records.

## Encounter identity

Group portraits represent a real member, without conflating the group with a single NPC. The Deathless Guardians encounter retains its original name, guards and arena point; its existing note already identifies Deathless Marrow, now linked as the primary creature for portrait and loot. Additional confirmed rare NPCs can appear in the existing Guide catalog without guessed floor or map points. Individual Sunken Temple dragons and Lady Illucia now use their own identities and drops. Duplicate common-source aliases are canonicalized.

The Butcher / The Baron (3355), Infurnus / Magmatus (3495), and Mana Elemental / Arcanic Enigma (3301) retain reviewed same-instance aliases. Theldren's four supported specific items are linked to the Ring of Law encounter. Item 7453 remains linked to Eric the Swift / Lost Dwarves.

The current audit covers 343 raw name/floor/extra associations across all 41 supported instances, with a confirmed portrait for each and positive current-source loot for 281. This is not a complete current loot catalog. The additional raid catalog now contains specific current-source loot for five Barrow Deeps bosses and thirteen Hyjal Summit encounters. These rows have no invented map floors, entrances or boss positions. Empty observations never prove that a boss drops nothing.

Regenerate with `python3 tools/import_guide_supplement.py`, or use `--check`.

The 9 December review withdraws Mature Black Dragon Sinew (18705) from Onyxia’s current source table. Pristine Hide of the Beast (12731) now has an active skinning relationship in the current source, requiring Skinning 315. This requirement is retained and displayed separately from ordinary boss drops.


## Raid launch source update

The 10 December source supplies 23 direct Onyxia item relationships, including three corrupted helm tokens. The old Tier 2 helmets remain commented out upstream and are not promoted to current drops. Barrow Deeps contributes 48 distinct item relationships across five NPCs; Hyjal Summit contributes 172 across thirteen encounters. These are source catalogs, not claims that every drop or boss is documented.

The two raid identities (game maps 3052 and 2981) and their English/German names were checked against Blizzard's `Map` DB2 exports for Forever build 1.60.1.71346. Source URL and export hashes are recorded in the existing guide facts file. ATT's instance-root identifier is not assumed to be a game-map identifier. Guide-only instances do not register an unsupported dungeon map or automatic map replacement.

Client source: <https://wago.tools/db2/Map?build=1.60.1.71346>
Current ATT source: <https://github.com/ATTWoWAddon/AllTheThings/tree/b096ead001007447ea7ed005a765a0e10674da2d/.contrib/.db/forever/dungeons%20%26%20raids>

Three of those Barrow Deeps relationships are selected numeric facts from AtlasLoot Classic Forever 1.6.6, published 2026-12-11: item 278936 for Khalith the Dreadspinner, and 278914/278920 for Amethrax. Its explicit Forever Normal raid sections were matched to the same-instance NPC identities above. The archive and member-file hashes are recorded in the existing guide facts. No AtlasLoot code, full table layout, guide text or artwork is redistributed; its GPLv2 implementation is not incorporated.
Source release: <https://www.curseforge.com/wow/addons/atlasloot-forever/files/10207465>


## Direct Wowhead Forever comparison, 11 December 2026

Nine current Forever item tooltips independently identify six newly added drops
and settle three conflicting boss assignments. Amethrax supplies 278663/279494,
Well of Sorrow 278927, Vaelorian 278539, Sylvestris Dusksong 278547, and Ancient of
Decay 278216. Item 278474 belongs to Kathris, not Nythus. Items 278259/278269 belong
to Vaelorian in the Time-Lost Battalion, not the Council of Thorns. The current
[Hyjal loot guide](https://www.wowhead.com/forever/guide/raids/hyjal-summit/rewards-loot-item-levels)
also places the latter two items with the Battalion. The guide's encounter
membership supplies the same-instance numeric NPC binding; a tooltip name alone
is not used for a cross-instance guess.

Only item IDs, NPC identities, source URLs and response hashes are retained in
the existing facts file. Tooltip HTML, drop percentages and item stat tables are
not distributed. Five additional Atlas-only candidates (278959, 278928, 278929,
278930, 278932) lack current Wowhead drop evidence and remain withheld. Existing
positive observations are not erased merely because another source is incomplete.


The 11 December portrait update adds eighteen exact Forever NPC/display-ID pairs
read from the current Wowhead NPC pages' embedded environment-16 records. Each
canonical numeric/name record has its own recorded hash and URL; these are not
whole-page hashes. No models or pictures are redistributed. The Time-Lost
Battalion uses its visible member Vaelorian rather than the encounter controller.
