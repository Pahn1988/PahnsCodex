# Data sources and credits

PahnsCodex runs without any other addon. The game supplies live information such as the character’s quest progress, learned spells and current trainer offers. The addon also includes tables built offline so it can show other zones, unlearned recipes and dungeon maps.

The source review on 13 December 2026 used **WoW Forever 1.60.1.71346**. [Wago Tools](https://wago.tools/db2/AreaTable?build=1.60.1.71346) provides exports of Blizzard’s client tables. The notices below identify older snapshots, player observations and published guides where the client tables leave gaps.

## Maps and travel

| Data | Source and coverage |
| --- | --- |
| [Area and map IDs](../Data/Quests.lua) | Blizzard’s AreaTable, UiMap and UiMapAssignment supply all 1,404 area records. Subzones inherit a zone map through their parent when available. [Area mapping](Notices/NOTICE-Quests-Supplement.txt) |
| [Unexplored areas](../Data/Fog.lua) | UiMapXMapArt, WorldMapOverlay and WorldMapOverlayTile supply 572 rectangles and 972 tile references across 45 maps. [Earlier ForeverPlusPlus data and MIT notice](Notices/NOTICE-Fog.txt) |
| [Minimap tiles](../Data/MinimapTiles.lua) | The MAID records in Blizzard’s world definition files supply 736 tile IDs for Eastern Kingdoms and 988 for Kalimdor. The client supplies the textures. |
| [Navigation points](../Data/NavigationAnchors.lua) | TaxiNodes supplies coordinates, height and faction for all 44 selected nodes. The selection comes from MapUtils v1.8.2, © 2026 D4KiR. [Selection and source history](Notices/NOTICE-Navigation.md) |
| [Flight points and inns](../Data/TravelServices.lua) | Blizzard’s taxi routes and map rectangles cover all 67 flight points. The 59 inn markers use QuestDB, CMaNGOS, nom4d Database and Forever guides for innkeeper locations and faction access. [Travel sources](Notices/NOTICE-TravelServices.md) |
| [Zone levels](../Data/Zones.lua) | The client’s level range takes priority. All 44 fallback records from [MapUtils v1.8.2](https://github.com/d4kir92/MapUtils/blob/de260e55a6a80ce1d78345a44355ee4317d13526/zonelevels.lua) still match v1.10.45. They include gaps between quest levels and a raid exception. [Wowhead Classic, quest levels and the Searing Gorge change](Notices/NOTICE-Zones.md) |
| [Fishing areas](../Data/Fishing.lua) and [skill ranges](../Data/FishingVerified.lua) | AreaTable supplies names and parents for 53 zones and five exceptions. [Wowhead Forever and Warcraft Tavern](Notices/NOTICE-Fishing-Verified.md) cover all 60 ranges including Zephras Isle and Riverglades. [Four OneCast observations and the earlier ForeverFishingUtilities credit](Notices/NOTICE-Fishing.txt) are kept separately. |
| [Biomes and equipment](../Data/Biomes.lua) | Blizzard’s area groups cover 219 memberships across 99 named areas. Volcanic has no confirmed area list. Client items and spells supply equipment effects. Efficient Games supplies missing item names. [Biome sources](Notices/NOTICE-Biomes.md) |

## Quests

| Data | Source and coverage |
| --- | --- |
| [Quest catalogue](../Data/Quests.lua) | LibQuestDB v0.2.0 supplies 4,245 Classic records based on CMaNGOS and 1,840 Forever records. The client’s QuestV2 table alone cannot supply their requirements, givers and objectives. [DonData and AllTheThings](Notices/NOTICE-Quests-Supplement.txt) provide additional starter references. For 150 quests these are the only mapped starts in the combined catalogue. |
| [Zone data](../Data/ZoneSources.lua) | LibQuestDB v0.2.3, AllTheThings, player observations and guides cover giver relationships, prerequisites, objective locations and vendor offers. [Zone sources and corrections](Notices/NOTICE-ZoneSources.md) |
| [Quest turn-ins](../Data/QuestTurnIns.lua) | QuestPOIBlob and QuestPOIPoint locate 12 hand-ins. Icy Veins supplies additional destinations. The 1,076 quest references apply to accepted quests. [Hand-ins and weekly tasks](Notices/NOTICE-ZoneSources.md#forever-quest-turn-ins-and-weekly-tasks) |
| [Quest and recipe corrections](../Data/Wowhead.lua) | [Wowhead Forever](Notices/NOTICE-Wowhead.md) supplies missing positions for 13 quests and source details for seven recipes. |

## Professions and training

| Data | Source and coverage |
| --- | --- |
| [Recipes](../Data/Professions.lua) | Blizzard’s spell and item tables supply English and German names for 1,979 base recipes, 1,824 crafted products and 1,500 teaching items with skill requirements. LibProfessionDB retains acquisition methods, trainer requirements, specializations, costs and the choice between equivalent scrolls. [Client tables and historical references](Notices/NOTICE-Data.md) |
| [Recipe categories](../Data/RecipeCategories.lua) and [icons](../Data/RecipeIcons.lua) | [SkillLineAbility and TradeSkillCategory](Notices/NOTICE-Data.md#forever-recipe-selection) identify the profession trees. [Item appearances and spell icons](Notices/NOTICE-Data.md#forever-recipe-icons) reference client textures. |
| [Recipe sources](../Data/RecipeSources.lua) | [AllTheThings and Efficient Games’ EG Link observations](Notices/NOTICE-Data.md#forever-recipe-sources) connect recipes to teachers, vendors, drops, containers and quests. A teaching item ID alone cannot identify its seller. The combined catalogue has 1,981 recipes. [Faction and trading rules](Notices/NOTICE-Data.md#faction-specific-recipe-sources) use ItemSparse. |
| [Profession ranks](../Data/ProfessionRanks.lua) | [AllTheThings, QuestDB and Wowhead](Notices/NOTICE-ProfessionRanks.md) link 48 ranks to 302 NPCs, including book vendors and quest teachers. |
| [Class training](../Data/Professions.lua) | [What’s Training? and LibQuestDB](Notices/NOTICE-Data.md) supply 1,449 class spell and quest entries across nine classes, base prices, prerequisites and trainer locations. |
| [Seasonal vendors](Notices/NOTICE-Availability.md) | CMaNGOS and Wowhead identify five Winter Veil vendors. The game calendar determines when their map markers can appear. |

## Dungeons and artwork

| Data | Source and coverage |
| --- | --- |
| [Dungeon maps and entrances](../Data/Dungeons.lua) | [ForeverDungeonRoutes](Notices/NOTICE-Dungeons.txt) supplies floor layouts, room bounds and tile placement. LibQuestDB, AllTheThings, DonData and Wowhead supplement entrances. The 43 instances have 90 floors and 44 access points. Lordaeron has one doorway on two maps. |
| [Position marker](../Dungeons/MarkerPosition.lua) | The [screen-edge calculation](Notices/NOTICE-Navigation.md#screen-edge-projection) adapts code from ForeverDungeonRoutes. Its attribution is separate from the flight-node coordinates. |
| [Dungeon Guide](../Data/GuideSupplement.lua) | [AllTheThings, Wowhead, AtlasLoot, GuildOS and Warcraft Tavern](Notices/NOTICE-GuideSupplement.md) identify encounters, NPCs, portraits and drops. Client item and model IDs alone cannot establish which boss drops an item or uses a model. |
| [Guide artwork](../Data/GuideArt.lua) | [Client artwork and CMaNGOS creature display references](Notices/NOTICE-GuideArt.md) supply the instance cards, loading screens and portrait references. |
| [Direction arrow and diamond](../Data/NavigationArt.lua) | The [custom arrow](Notices/NOTICE-NavigationArt.md) ships with PahnsCodex. The diamond uses the game’s navigation atlas. |

The source package also keeps [AllTheThings boss and loot references](Notices/NOTICE-Journal.md) and [Wowhead NPC records](Notices/NOTICE-ForeverNPCs.md) for offline comparisons. The game does not load these two reference files.

## Licenses

PahnsCodex is distributed under [GPL-3.0-only](../LICENSE). Keep the [source notices](Notices/), [license texts](Licenses/) and [original PahnMaps MIT notice](Licenses/PahnsCodex-original-MIT.txt) with the addon. The [artwork credits](Licenses/PahnsCodex-Artwork.md) cover the minimap button, [class backgrounds](Notices/NOTICE-ClassArt.md), [window backgrounds](Notices/NOTICE-WindowArt.md), biome symbols and direction arrow.

[AllTheThings](Licenses/AllTheThings-LICENSE.txt) · [CMaNGOS ClassicDB](Licenses/ClassicDB-LICENSE.txt) · [DonData](Licenses/DonData-LICENSE.txt) · [Efficient Games (CC BY 4.0)](https://creativecommons.org/licenses/by/4.0/) · [LibProfessionDB](Licenses/LibProfessionDB-LICENSE.txt) · [LibQuestDB](Licenses/LibQuestDB-LICENSE.txt) · [MapUtils, © 2026 D4KiR](Licenses/MapUtils-LICENSE.txt) · [What’s Training?](Licenses/WhatsTraining-LICENSE.txt)
