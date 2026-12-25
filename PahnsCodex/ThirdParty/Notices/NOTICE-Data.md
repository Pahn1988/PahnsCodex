# Items, recipes and training

PahnsCodex reads item properties and localized recipe names from the WoW Forever client when available. The packaged catalog uses Blizzard’s DB2 tables from [Wago Tools](https://wago.tools/db2/) and retains reviewed community records for trainers, vendors, quest rewards and drops. PahnsCodex requires no other addons.

## Item filters

`tools/import_item_filters.py` groups boss drops, crafted products and faction rewards by type, slot, class proficiency and positive stats in `Data/ItemFilters.lua`.
It uses Forever 1.60.1.71619 [Item](https://wago.tools/db2/Item?build=1.60.1.71619), [ItemSparse](https://wago.tools/db2/ItemSparse?build=1.60.1.71619) and [SkillRaceClassInfo](https://wago.tools/db2/SkillRaceClassInfo?build=1.60.1.71619).
[TalentTab](https://wago.tools/db2/TalentTab?build=1.60.1.71346) supplies the tree names and order.
The Dungeon Guide reuses type and slot data from `C_Item.GetItemInfo`. Filters use `C_Item.GetItemInfoInstant` when needed. Talent suggestions use available `C_Item.GetItemStats` values and fall back to the compiled tags.
The Item table covers all 4,803 catalog IDs. ItemSparse has rows for 2,995 of them. The filter can read missing stats in game. [Boss loot](NOTICE-GuideSupplement.md) and [faction rewards](#faction-rewards) have separate sources.

## Faction rewards

The faction tab uses the Forever [Faction](https://wago.tools/db2/Faction?build=1.60.1.71346) table and the player's in-game standing.
The item IDs, standings and level brackets in `tools/faction_rewards.json` were checked against [Warsong Gulch](https://foreverbattlegrounds.com/battlegrounds/warsong-gulch/#reputation-rewards), [Arathi Basin](https://foreverbattlegrounds.com/battlegrounds/arathi-basin/#reputation-rewards), [Alterac Valley](https://foreverbattlegrounds.com/battlegrounds/alterac-valley/#reputation-rewards) and [Darkspear Islands](https://foreverbattlegrounds.com/battlegrounds/darkspear-islands/#reputation-rewards).
[WoW Forever DB](https://wowfdb.com/pvp/rewards/) lists quartermasters and [Premier sets](https://wowfdb.com/pvp/rewards/honor-gear/). [Forever Battlegrounds](https://foreverbattlegrounds.com/gearing/ranks/) and [WoW Forever Talent](https://wowforevertalent.com/pvp/vendors/) document rank costs and vendor positions.
The importer checks available level and standing requirements against ItemSparse and uses its base prices before discounts. Missing prices stay unknown. Reviewed 14 December 2026.

Reputation recipes use the profession catalog and the teaching item's MinFactionID and MinReputation in ItemSparse. The Kirin Tor and Earthen Ring follow the [Forever faction assignments](https://wowfwiki.com/wiki/Factions). A reputation requirement alone does not establish a vendor.

## Forever recipe icons

`Data/RecipeIcons.lua` records client texture IDs for the recipe list. Products use their item icon or the icon of their default appearance. Recipes without a product use their spell or teaching item icon. To regenerate the table, run `python tools/import_recipe_icons.py <csv-directory>` with the four 1.60.1.71619 exports. [Item](https://wago.tools/db2/Item?build=1.60.1.71619) · [ItemModifiedAppearance](https://wago.tools/db2/ItemModifiedAppearance?build=1.60.1.71619) · [ItemAppearance](https://wago.tools/db2/ItemAppearance?build=1.60.1.71619) · [SpellMisc](https://wago.tools/db2/SpellMisc?build=1.60.1.71619)

## Forever recipe names, products and teaching items

The Recipes tab uses `C_Spell.GetSpellName` when available. The catalog check compares all 1,988 recipes with Blizzard’s Forever 1.60.1.71619 tables. It verifies English and German names, 1,511 teaching item links and 1,833 crafting results. The following counts cover the base import before supplements.
[SpellName](https://wago.tools/db2/SpellName?build=1.60.1.71619) supplies enUS and deDE names for all 1,979 retained spells.
[SpellEffect](https://wago.tools/db2/SpellEffect?build=1.60.1.71619) identifies 1,824 crafted products by create-item effect.
[ItemXItemEffect](https://wago.tools/db2/ItemXItemEffect?build=1.60.1.71619) and [ItemEffect](https://wago.tools/db2/ItemEffect?build=1.60.1.71619)
identify the scrolls and books that teach spells. A rank book can trigger a second spell that teaches the ability.
[ItemSparse](https://wago.tools/db2/ItemSparse?build=1.60.1.71619) supplies all 1,500 base teaching-item requirements.
[SkillLine](https://wago.tools/db2/SkillLine?build=1.60.1.71619) links the Forever First Aid skill to its parent.

ItemSparse covers 1,509 of the 1,511 teaching items in the merged catalog. The [Draught of Water Walking recipe](#current-client-recipe-additions) uses the documented Alchemy requirement for item 288206. The catalog leaves the skill rank for the 9-60 Battery Pack schematic (274049) unknown.

Where several items teach the same spell, the base importer preserves the LibProfessionDB selection.
Item 2554 stays outside the base. The [Wowhead supplement](NOTICE-Wowhead.md) supplies plans 7994. ItemSparse gives their learning requirement of Blacksmithing 205.
The importer checks item requirements independently of trainer offers, vendor stock and character knowledge.
A disagreement with a recorded rank requires review. The four documented Enchanting corrections below keep their earlier values for comparison.

## LibProfessionDB 1.10.1

- Author: Pimptasty. MIT, copyright 2026.
- Official release: <https://www.curseforge.com/wow/addons/libprofessiondb/files/9653856>
- Archive: `ProfessionDB-ProfessionDB-v1.10.1.zip`, SHA-256
  `fa3add2bf667b1499cdac7f9c0abe323571620536ec72ee26c6dec26d3ae98d6`.
- Download: <https://mediafilez.forgecdn.net/files/9653/856/ProfessionDB-ProfessionDB-v1.10.1.zip>
- The import uses Forever `_core` recipe identities, specialization and trainer
  requirements, acquisition methods, source IDs and names, vendor costs and
  factions, and borrowed-field markers. It no longer reads the recipe name
  files or `RecipeItems.lua`. Routine catalog updates reuse these source records without loading the upstream addon.
- The snapshot contains 2,516 distinct craft spell IDs. Of the 2,226 matching
  the Forever profession trees and rank books, 1,979 have a confirmed learning
  method. Nine additional client recipes bring the total to 1,988.
- The original recipe snapshot used the Forever client, build `1.60.1.70938`, exported by
  the upstream author through wago.tools.
- Upstream has 134 captured Forever trainer skill requirements. Other required
  skill values can come from teaching items/client facts or a Vanilla donor;
  donor values retain `borrowed.requiredSkill="Vanilla"` and are labeled.
- There are 318 captured vendor/recipe pairs covering 316 recipes at nine
  Alliance vendors. Costs are historical captured prices, not current stock or
  a promise that the player satisfies purchase requirements. Horde trade-hub
  vendors were not captured in this release.
- Historical acquisition sets for 1,170 shared recipes are explicitly borrowed
  from Vanilla. Their upstream headers cite factual extraction from the
  TrinityCore Cataclysm and AzerothCore Wrath world databases. PahnsCodex uses the
  independently generated MIT release tables, retains this provenance and the
  Vanilla donor markers, and includes no original emulator SQL or source code.
  These trainer/vendor/drop/quest/container references are not verified Forever
  availability. Lists can contain at most 12 examples of one source kind;
  preserved totals describe the upstream reference's full count.
- Container source IDs are openable **item** IDs, such as lockboxes. They are
  never joined to creature/gameobject coordinates. Native cached item names are
  used when available; absent locations remain absent.
- The upstream historical never-implemented list is not used to hide Forever
  recipes. A Vanilla exclusion alone does not prove a Forever recipe unavailable.

## Historical AllTheThings 5.4.19 recipe requirement references

- Project: <https://github.com/ATTWoWAddon/AllTheThings>.
- Release: <https://github.com/ATTWoWAddon/AllTheThings/releases/tag/5.4.19>,
  published 2026-11-25, commit `0c78f3f66eb873acfe827e05a23f17b5f17eb5f2`.
- MIT, copyright 2026 AllTheThings WoW Addon. Exact upstream text is in
  `../Licenses/AllTheThings-LICENSE.txt` (SHA-256
  `955281b9174e0f66b08c8e83d31e0f38b2fcaa247ca3af92d1723d81a13cddfb`).
- The original comparison used the Forever teaching item and spell pairs in
  `.contrib/.db/forever/profession db/enchanting.lua` (SHA-256
  `e404fcb9ebfd038d9ba52a8643d1e66a2eb728bcd7bc711148fd952ce286688a`)
  and `.contrib/.db/forever/.config/exports/Skill Level Requirements.lua`
  (SHA-256 `df72b8a7eb4d5b4ab00f560eb8a40e0be8194694c90670c519182a4e06d77cbb`).
  No upstream addon or parser code is executed or redistributed.
- The release's Forever client-data snapshot is `1.60.1.71091`. Four
  Enchanting recipes received corrections for craft spells
  `1219579`, `1219580`, `1219587`, `1220624`, taught by items `274393`, `274394`,
  `274399`, `274401` respectively. Exact spell, item and profession identities
  must match before any row changes.
- These item-learning requirement references say skill **300**. The previous
  LibProfessionDB snapshot says **320**. That previous value and its build
  remain in each row's `requiredSkillProvenance`. Blizzard’s ItemSparse export
  independently confirms **300** for all four and supplies the displayed
  value. The importer no longer requires this ATT release. Actual learnability
  still depends on the character and the server.
- The bounded comparison found no other requirement gap among the 1,436
  exact teaching-item/spell pairs checked. ATT's own release-note correction
  counts are not counts of new PahnsCodex records. Trainer-only requirements,
  uncataloged recipes and other client fields are not imported by this supplement.
- All recipe source confirmations, borrowed source flags, vendor captures and
  character knowledge retain their existing meaning. The requirement join
  uses the original spell identities from build `1.60.1.70938`.

## LibQuestDB 0.2.0 positions and roles

- Author: Pimptasty. MIT, copyright 2026.
- Official project: <https://www.curseforge.com/wow/addons/questdb>
- Archive: `QuestDB-QuestDB-v0.2.0.zip`, SHA-256
  `f61039d23b5cee0e25c5fda9cc104528c313e91106cb1d36d2e364ad11681622`.
- Download: <https://mediafilez.forgecdn.net/files/9768/606/QuestDB-QuestDB-v0.2.0.zip>
- The profession import uses NPC and object names, spawns, faction and trainer
  roles and harvested NPC positions. [Blizzard’s area and map tables](NOTICE-Quests-Supplement.txt)
  supply the area hierarchy and zone map IDs. Quest records supply reward and start points.
- Historical NPC roles/spawns are independently generated factual records from
  CMaNGOS `classic-db` (upstream GPL-3.0 source acknowledged by the MIT release),
  mapped through the actual Forever client's area/map rectangles. They remain
  labeled Classic references, not exact verified Forever locations or offers.
  No original SQL, Questie code or Questie data is redistributed.
- The base source dictionary contains 850 entities and 250 class-trainer role
  references. A class role does not establish that this NPC teaches every spell.
- Thirty Forever-native NPC records in the upstream harvested layer come from
  the author's TOGTools player-target captures, including the trade hub. Their
  positions are the **player's nearby position**, explicitly approximate. An
  absent instance position or invalid sentinel is never converted into a pin.
- One actually recorded representative spawn per source and map is retained;
  multiple map variants are preserved. It is not a complete patrol/spawn cloud.

## Forever training data

[SpellLevels](https://wago.tools/db2/SpellLevels?build=1.60.1.71619) confirms 1,386 of the 1,401 base training levels. Class-specific trainer requirements remain for Parry, Pick Lock and the hunter pet abilities Great Stamina, Natural Armor and Shadow Resistance. The seven Dual Wield, Mail and Plate Mail entries lack SpellLevels rows. Prices and trainer availability are separate from spell levels.

[Mount](https://wago.tools/db2/Mount?build=1.60.1.71619) and [PlayerCondition](https://wago.tools/db2/PlayerCondition?build=1.60.1.71619) link the two additional Forsaken Paladin spells to quests 94971 and 97185 at levels 40 and 60. The game reports whether the player already knows a spell or can relearn it.

## What's Training? class spell references

- Project: <https://github.com/fusionpit/WhatsTraining>
- Primary release listing: <https://www.curseforge.com/wow/addons/whats-training>
- Commit: `59763c2105428ccf99926919824c23d850bfbaa4`.
- MIT license, copyright 2019; exact notice in `../Licenses/WhatsTraining-LICENSE.txt`.
- Imported only declarative `Classes/Camelot` tables for the nine classes and
  `QuestSpells.lua`: 1,449 class spell/quest entries with levels, reference
  copper costs, prerequisite spell/talent IDs, race/faction conditions,
  explicit rank-override groups and race-specific class quest IDs.
- These are curated references for Forever, not a verified exhaustive live
  server catalog. The upstream README still notes gathering class/race/faction
  specific spells as work in progress. No ARR TrainerSpells data is included.
- The client supplies localized spell/rank names, current positive or negative
  class-spell knowledge, and current level requirements where exposed.
  Explicit later-known override ranks cover earlier replaced ranks.
- Base costs are labeled references before reputation discounts. Generic class
  trainer roles provide possible destinations, never confirmation that each
  spell is offered at each NPC. Learnable-now status is confirmed only from
  the player's currently open native trainer window. Class quest spells point
  to their recorded quest starts instead of generic trainers.

## Runtime evidence rules

Recipe knowledge is compared only with exact native `GetRecipeInfo` responses
for the player's own open profession window, or positive spell/item-tooltip
knowledge evidence. An absent row, an active filter, a nil response, another
player's linked window or a secret value does not mean a recipe is missing.
No profession/trainer filter is changed. Unlearned snapshots are session-local
and invalidated when learning/skill state changes. Dropping a profession clears
its learned evidence.

Local merchant/trainer observations supplement the catalog. They state what was
observed on a visit and use the nearby player's public outdoor map position.
Historical observations never imply current stock. NPC "learnable" badges use
confirmed evidence; generic historical class roles do not establish offers.
No purchase, training, movement, combat action or chat transmission is automated.

## Recipe visibility and training costs

A valid Forever recipe record remains visible before this character's learned state is known. The normal view hides only positive learned evidence. Source availability, profession requirements and personal knowledge are independent facts.

Class training rows can show the documented base copper cost from the pinned Forever What's Training tables, explicitly before reputation discount. An exact native live trainer spell/rank price replaces that base while the matching trainer is open. An unknown price, another rank or a secret value is never substituted as a current price. Mere spell existence establishes no specific trainer offer.

## Faction-specific recipe sources

The teaching items for 46 recipes with a direct source on only one faction were checked against [ItemSparse](https://wago.tools/db2/ItemSparse?build=1.60.1.71346) from the Forever client. Of these, 35 are unbound with unrestricted race masks and 11 bind on pickup. The neutral auction house hint applies only to the 35 reviewed item IDs on the opposite faction. It indicates a possible player listing. The addon neither queries auctions nor assumes availability. Quest and vendor positions remain faction-specific.

## Forever recipe selection

The profession importer uses the [SkillLineAbility](https://wago.tools/db2/SkillLineAbility?build=1.60.1.71619) and [TradeSkillCategory](https://wago.tools/db2/TradeSkillCategory?build=1.60.1.71619) exports for build 1.60.1.71619. Pass the directory containing the client exports with `--client-tables`. The export hashes are in `tools/forever_tables.py` and `tools/recipe_additions.json`. Each recipe must belong to its own profession under one of the twelve regular roots (2424–2435). Three uncategorized rank books remain linked to the rank guide. The two Dragonling item uses and the uncategorized obsidian smelt have no matching recipe category. The actual Dragonling crafts use spells 3969 and 19830.

Two other spells sit under regular categories but lack a current Forever counterpart. The [Shredder Autosalvage Unit](https://www.wowhead.com/forever/spell=424641/shredder-autosalvage-unit) has only a seasonal record and [Dense Runecloth Bandage](https://www.wowhead.com/forever/spell=470349/dense-runecloth-bandage) is flagged out of game. Both are excluded. The importer applies the Forever source supplements before selecting recipes. It retains a recipe with a confirmed source for either faction, a verified drop or fishing area, automatic learning, or a confirmed craft that produces its teaching item. A client category, a teaching item or a historical source alone is insufficient. This excludes 247 records from the current snapshot without classifying them as permanently unavailable.

Run `python tools/import_recipe_categories.py <csv-directory>` to regenerate the category labels and faction restrictions for this catalog. Use the same build’s `SkillLineAbility.csv`, `TradeSkillCategory.csv` and `TradeSkillCategory-<locale>.csv` for deDE, esES, frFR, itIT, koKR, ptBR, ruRU, zhCN and zhTW. The three rank books use the localized profession rank heading.

The two Faction Banner recipes have distinct race masks in SkillLineAbility. Spell 1229504 creates item 279972 for the Horde. Spell 1263425 creates item 279973 for the Alliance. The faction assignments also match the Forever crafted items in All The Things at revision `04c4527d3300b894cf1c71bce1e5c0d4c9b07c57`.

## Current-client recipe additions

[Meilosh sells Pattern: Warbear Harness](https://www.wowhead.com/forever/guide/reputation/timbermaw-hold-quests-quartermaster-rewards) at Friendly with Timbermaw Hold. Item 20253 teaches spell 19068 through ItemEffect 222938 and produces item 15064. The other scroll, 15742, has no reputation requirement and is excluded from that offer.

[Recipe: Draught of Water Walking](https://www.wowhead.com/forever/item=288206/recipe-draught-of-water-walking) requires Alchemy 180. Item 288206 teaches spell 11447 through ItemEffect 238912. The create-item effect produces 8827. The fishing source records nine named areas matched against the client’s UiMap table. No coordinates are inferred.

`tools/recipe_additions.json` records Centaur Hoofwarmers (spell 1294289), taught by item 274491 and creating item 274490. Skill-line membership, English/German names, the create-item effect, the teaching-item skill requirement (Leatherworking 165) and product icon 132539 were checked against build 1.60.1.71346. The current catalog checks the item and spell against build 1.60.1.71619. The Gorhak and Molkar vendor records come from the MIT-licensed [AllTheThings Forever data](https://github.com/ATTWoWAddon/AllTheThings/tree/9addf7127c986e446e483145724ad8b095d518c4/.contrib/.db/forever).

For the six [Taldramir quest chains](https://www.wowhead.com/forever/guide/raids/taldramir-the-whispering-wood-legendary-walkthrough), spells 1277779–1277784 use teaching items 266132–266137. ItemSparse links the letters 268605–268610 to starting quests 95356–95361. The recipe list shows the letter and leaves the map position open.

## Forever recipe sources

[Blizzard's 17 December hotfix](https://worldofwarcraft.blizzard.com/en-us/news/24315281) requires [Friendly Advice](https://www.wowhead.com/forever/quest=96344) to buy Pattern: Pants of Conviction (273988) from Aisarra Nightmeadow (264797). The prerequisite applies only to this vendor offer.

The additional relations in `Data/RecipeSources.lua` were reviewed on 13 December 2026.

Data from [Efficient Games](https://efficient.games), licensed under [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/).

The [EG Link Forever data](https://github.com/JIVESCORP/eg-link-output-wowf/tree/43c4fad7a951768df74451aa78a1afc411db26d8/data/wowf) was filtered, combined across 1.60.1 builds through 71346, and converted into shared recipe references. Trainer services match recipe spells. Vendor offers, item rewards and loot observations match teaching items. Quest rewards also include direct and triggered learning spells. Loot observed only in a shared pool was excluded from individual creature matches. Creature names and sampled positions supplement existing map data. Recorded positions are approximate. Game content belongs to Blizzard Entertainment.

The [AllTheThings Forever data](https://github.com/ATTWoWAddon/AllTheThings/tree/04c4527d3300b894cf1c71bce1e5c0d4c9b07c57/.contrib/.db/forever) supplies facts about trainer groups, professions, vendors, events, quests, objects, containers and drops. See the [MIT license](../Licenses/AllTheThings-LICENSE.txt). Inactive raid lists, commented stock and speculative event rewards were excluded. Sources for a whole region or instance have no artificial waypoint.

The source review used [Blizzard client build 1.60.1.71346](https://wago.tools/db2/SkillLineAbility?build=1.60.1.71346) to check spell and skill line pairs. SkillLineAbility and TradeSkillCategory identify automatic learning and regular profession membership. ItemXItemEffect, ItemEffect and SpellEffect distinguish teaching items from crafted products. SpellName supplies English and German recipe names. A teaching item alone does not establish a location. The same applies to historical references without independent Forever evidence.
