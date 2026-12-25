# Working on PahnsCodex

For a quick in-game test, copy [`PahnsCodex/`](PahnsCodex/) into the Forever client’s `Interface/AddOns` folder. WoW loads the Lua and XML files directly. The [TOC](PahnsCodex/PahnsCodex.toc) lists them in load order.

Run the commands below from the repository root.

## Run the tests

The tests use Lupa for Lua 5.1 and Pillow to check the artwork. They’ve been run on Linux with Python 3.12. Activate a Python environment outside the checkout so it stays out of the source ZIP.

```sh
python -m pip install lupa Pillow
python tools/check.py
```

The test runner checks the TOC, parses the XML, compiles the Lua files and runs the suites in [`tests/`](tests/). It simulates WoW’s API. Test UI changes in the client as well, especially clicks, dragging and transitions into and out of combat.

The suite includes the zone audit. Run `python tools/audit_zone_layers.py` separately only if you want to rewrite `tools/zone_layers_review.json`.

## Find the code

| Area | Start here |
| --- | --- |
| Window, settings and minimap button | [Core](PahnsCodex/Core/) |
| Map markers, filters and navigation | [Map](PahnsCodex/Map/) and [Navigation](PahnsCodex/Navigation/) |
| Quest objectives, recipes, training and cooldowns | [Quests](PahnsCodex/Quests/) and [Professions](PahnsCodex/Professions/) |
| Dungeon Guide, floor maps, rare sightings and player position | [Dungeons](PahnsCodex/Dungeons/) |

Use comments to explain implementation choices and test descriptions to state the expected behavior.

Keep `PahnMapsDB` in the migration code so older profiles still load. Use the current addon name for the LibDataBroker object.

## Change text or data

- **Interface text.** Use the English string as the key. Add it to [`localization_keys.json`](tools/localization_keys.json) and edit [the translation table](tools/localization_translations.tsv). Use the [German and Russian supplement](tools/localization_de_ru.tsv) for keys missing from the main table. Each key should appear in only one table. Run `python tools/compile_locales.py` and commit the updated catalogs in [`Locales/`](PahnsCodex/Locales/).
- **Game data.** Find the source and import instructions in the [third-party credits](PahnsCodex/ThirdParty/README.md). Update the inputs and rerun the matching importer in [`tools/`](tools/) to regenerate the affected files in [`Data/`](PahnsCodex/Data/).

### Forever client exports

Run `python tools/refresh_catalog.py --latest` to check the packaged catalog and compare it with the live EU build reported by [Blizzard’s wowf service](https://us.version.battle.net/v2/products/wowf/versions). The release workflow runs this check before packaging. It issues a warning if exports are unavailable or differ and continues with the reviewed catalog. It reports changed items, new teaching items and crafted outputs, including spells already present in an earlier build. A spell alone does not establish a drop or vendor.

To rebuild from the reviewed [catalog exports](tools/recipe_additions.json), run `python tools/refresh_catalog.py --write`. Supply a local CSV directory before the flag for an offline run. The tool verifies hashes, checks class training levels and mount quests, reuses the existing acquisition records, and rebuilds profession data, icons, categories, item filters and reward requirements. It needs no other addon checkout. Review changed source links before updating a build. The addon makes no web requests.

Keep CSVs outside the repository. World tables use the separate [map build](tools/forever_tables.py) 1.60.1.71619. For a full historical import, combine those map tables with the reviewed catalog exports. Use `<table>.csv` or `<table>-<locale>.csv` for translations.

| Import | Required tables |
| --- | --- |
| Navigation | TaxiNodes, TaxiPath |
| Quest items and objectives | ItemSparse, QuestPOIBlob, QuestPOIPoint, UiMapAssignment |
| Class training | SpellLevels, Mount, PlayerCondition |
| Unexplored areas | UiMapXMapArt, WorldMapOverlay, WorldMapOverlayTile |
| Fishing | AreaTable |
| Biome names and groups | AreaTable, AreaGroupMember |
| Area mapping | AreaTable, UiMap, UiMapAssignment |
| Professions | Area mapping plus SkillLine, SkillLineAbility, TradeSkillCategory, SpellName (enUS and deDE), SpellEffect, ItemEffect, ItemXItemEffect, ItemSparse |

Run these checks against the CSV directory. Omit `--check` to regenerate the respective fields. Fishing preserves the OneCast observations and biomes preserve the reviewed map and instance aliases.

```sh
python tools/import_navigation_anchors.py ../csv --check
python tools/import_fog_data.py ../csv --check
python tools/import_fishing_verified.py --client-tables ../csv --check
python tools/import_biome_areas.py ../csv --check
```

Run `python tools/import_quest_data.py --refresh-client --client-tables ../csv` to rebuild quest starters and objectives from the reviewed local reference and client exports.

The quest, profession and dungeon importers also take `--client-tables ../csv`. For zone sources and profession ranks only `--review` needs the exports. The normal offline tests use the checked-in snapshots. Use the versions in the [quest](PahnsCodex/ThirdParty/Notices/NOTICE-Quests-Supplement.txt) and [profession](PahnsCodex/ThirdParty/Notices/NOTICE-Data.md) notices when rebuilding the base catalogues.

```sh
python tools/import_quest_data.py --client-tables ../csv --archive ../QuestDB-QuestDB-v0.2.0.zip --dondata ../DonData
python tools/import_profession_data.py --client-tables ../csv --profession-db ../ProfessionDB --quest-db ../QuestDB --whats-training ../WhatsTraining
```

## Build packages

Run `python tools/build.py --install-only` to create the player ZIP in `../deliverables/`. Omit `--install-only` to also create a source ZIP. Build from a clean checkout: the source archive includes untracked files. Both packages retain the license and third-party notices.

## Release automation

The [release workflow](.github/workflows/curseforge.yml) runs when a stable GitHub release is published. Its `vX.Y.Z` tag must match the addon version in [`PahnsCodex.toc`](PahnsCodex/PahnsCodex.toc) and `PC.version` in [`Core.lua`](PahnsCodex/Core/Core.lua). The TOC’s **Interface** number identifies the supported WoW Forever patch.

Publishing requires these repository Actions secrets:

- `CF_API_TOKEN`: [CurseForge upload token](https://authors.curseforge.com/#/account/api-tokens).
- `WAGO_API_TOKEN`: [Wago developer API key](https://addons.wago.io/account/apikeys).

The workflow tests the addon, builds one player ZIP and uploads the same archive and GitHub release notes to [CurseForge](https://www.curseforge.com/wow/addons/pahnscodex) and [Wago](https://addons.wago.io/addons/pahnscodex). Platform uploads run as separate jobs.

The `workflow_dispatch` input `tag` accepts an existing published stable release tag to rerun the workflow. Check each platform for an accepted upload before retrying a submission whose outcome is uncertain.
