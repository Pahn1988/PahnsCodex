# Profession ranks and learning sources

Only literal numeric identities, rank/requirement facts, proper names and coordinates are retained. Upstream Lua and website scripts are not executed or distributed. No guide prose, images or crafting routes are copied.

## AllTheThings, MIT

Pinned current-Forever source: https://github.com/DFortun81/AllTheThings/tree/8cdb0290d2e3604b20ea9a686392b4167c319eae . Existing full license: `../Licenses/AllTheThings-LICENSE.txt`.

Reviewed inputs are the twelve `forever/professions` rank structures, exact `forever/profession db` teaching-item pairs, `forever/.config/exports/Skill Level Requirements.lua`, `ItemDB.lua`, Forever map constants, zone NPC records and the Uldaman NPC record. Every original input is verified against the pinned Git blob identity and recorded with its SHA-256 in `tools/profession_rank_facts.json`.

The 12 December review confirms that Melanie Sable (259287) teaches Expert Enchanting to Alliance characters in Riverglades.

Normal rank teachers require a direct NPC selector whose exact group actually contains the rank spell. A high-skill recipe group without that rank spell cannot teach the rank. Higher-rank teachers are not assumed to teach all lower ranks. Current numeric skill requirements and explicitly declared level requirements are retained. Book item IDs must match their exact native profession/teaching spell. Source facts are published references, not a PahnsCodex live capture or a promise of current server eligibility.

## Current Forever guide facts

The twelve primary guide URLs and original page hashes are recorded in the source snapshot. Retrieved 2026-12-05 from Wowhead's own authored Forever profession guides. Only the specific learning-method facts and numeric identities are used: Expert books 16072/16083/16084; Artisan reward quests 6610/6607/6624/6622; their vendor/quest NPC identities; the explicitly documented 225-skill quest gate; Annora's location and documented 225-skill training prerequisite. Breadcrumb quests 6625/6623 are not the Artisan reward.

The native ability export says 200 for the Artisan spell. That is not by itself proof of a particular trainer's or quest's prerequisite. Annora's documented trainer gate of 225 is retained separately from the native ability boundary. The three secondary Artisan quests require 225. The fishing book has an explicit native item level of 20; the cooking/first-aid books do not receive an invented level requirement.

Book and quest NPC coordinates use QuestDB v0.2.1 positions with [Blizzard’s Forever area mapping](NOTICE-Quests-Supplement.txt). Existing LibQuestDB MIT and CMaNGOS/GPL provenance notices remain intact. General teacher points come from explicit current-Forever map constants and coordinate literals. Annora has a known Uldaman identity but no reviewed NPC coordinate, so only the dungeon can be browsed.

The rank directory contains 48 ranks for twelve professions and 543 unique rank/NPC relationships at 302 known learning-source NPCs, including current new-zone trainers. It is not a completeness claim about every server NPC or additional character condition. No purchases, training, quest acceptance/completion, movement or communications are automated.

Run `python3 tools/import_profession_ranks.py --check` to validate the catalogue offline. Extracting the data from the original snapshots requires Beautiful Soup and `--client-tables <csv-directory>` for the area mapping.
