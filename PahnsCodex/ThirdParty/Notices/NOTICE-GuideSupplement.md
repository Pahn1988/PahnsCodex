# Reviewed current Forever guide facts

The supplement contains exact current NPC identities and native display IDs, positive specific Normal-mode drop observations, and unambiguous active Forever AllTheThings boss/item relationships. Personal learned state, current stock and actual map coordinates remain separate evidence questions. A model pair alone never establishes loot or a location.

Numeric source facts, localized-name checks, per-file hashes, explicit encounter members, source keys and original source manifests are recorded in `tools/guide_supplement_facts.json`. `tools/guide_supplement_manifest.json` protects this reviewed snapshot. No source HTML, website code, guide paragraphs, model files or pictures are distributed.

## Active loot evidence

All 40 current instance files were rechecked on 2026-12-09 at ATT revision 9addf7127c986e446e483145724ad8b095d518c4. The retained MIT license is `../Licenses/AllTheThings-LICENSE.txt`. Only an exact same-instance encounter/NPC relationship contributes items. The importer validates source identity, file hash, member subset and positive item union. Shared common drops require their explicit common source. Group-specific item evidence does not establish that each separate member drops every item. Explicit unconfirmed/isBounty relationships are withheld unless independently positively observed for that NPC. Disabled/commented source and Classic Era fallback are not current raid proof.

## Additional current model facts

Two numeric NPC/display pairs for Deathless Marrow (260202 / 142245) and Umbra (264172 / 144022) come from the explicit Forever TheDrownedCity section of AtlasLootClassic (Forever & Era Fix), HoliestWoW, v3.2.0-fix7, published 2026-12-02:

https://www.curseforge.com/wow/addons/atlaslootclassic-forever-era-fix/files/9968394

Published archive SHA-256: 055412072796604c846e40e13a77b9684162a007e548c66b30ace0b1baaa16ef.
Numeric data file SHA-256: b1713deda2b50a5c67e8eb29b509c7d9c7036343baad11d256b1f9d9ee008225.
No AtlasLoot implementation, translated descriptions, wholesale tables or artwork is included. Only independently checked numeric game identifiers are transcribed. No Classic display fallback pairs are imported. The release identifies GPLv2 for its code, which is not copied. The corresponding loot comes independently from the active specific/common ATT sources above; localized NPC names/zone identities were cross-checked against the current Forever NPC tooltip records.

## Encounter identity

Group portraits represent a real member, without conflating the group with a single NPC. The Deathless Guardians encounter retains its original name, guards and arena point; its existing note already identifies Deathless Marrow, now linked as the primary creature for portrait and loot. Additional confirmed rare NPCs can appear in the existing Guide catalog without guessed floor or map points. Individual Sunken Temple dragons and Lady Illucia now use their own identities and drops. Duplicate common-source aliases are canonicalized.

The Butcher / The Baron (3355), Infurnus / Magmatus (3495), and Mana Elemental / Arcanic Enigma (3301) retain reviewed same-instance aliases. Theldren's four supported specific items are linked to the Ring of Law encounter. Item 7453 remains linked to Eric the Swift / Lost Dwarves.

The current audit covers 343 raw name/floor/extra associations across all 41 supported instances, with a confirmed portrait for each and positive current-source loot for 281. This is not a complete current loot catalog. The reviewed Barrow Deeps and Hyjal Summit files still have no boss loot tables, and neither raid is present in the base map/boss catalog. Empty observations never prove that a boss drops nothing.

Regenerate with `python3 tools/import_guide_supplement.py`, or use `--check`.

The 9 December review withdraws Mature Black Dragon Sinew (18705) from Onyxia’s current source table. Pristine Hide of the Beast (12731) now has an active skinning relationship in the current source, requiring Skinning 315. This requirement is retained and displayed separately from ordinary boss drops. Barrow Deeps and Hyjal Summit still lack supported boss-drop assignments in the reviewed source files.
