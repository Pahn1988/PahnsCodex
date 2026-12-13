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

## Build packages

Run `python tools/build.py --install-only` to create the player ZIP in `../deliverables/`. Omit `--install-only` to also create a source ZIP. Build from a clean checkout: the source archive includes untracked files. Both packages retain the license and third-party notices.

## Release automation

The [release workflow](.github/workflows/curseforge.yml) runs when a stable GitHub release is published. Its `vX.Y.Z` tag must match the addon version in [`PahnsCodex.toc`](PahnsCodex/PahnsCodex.toc) and `PC.version` in [`Core.lua`](PahnsCodex/Core/Core.lua). The TOC’s **Interface** number identifies the supported WoW Forever patch.

Publishing requires these repository Actions secrets:

- `CF_API_TOKEN`: [CurseForge upload token](https://authors.curseforge.com/#/account/api-tokens).
- `WAGO_API_TOKEN`: [Wago developer API key](https://addons.wago.io/account/apikeys).

The workflow tests the addon, builds one player ZIP and uploads the same archive and GitHub release notes to [CurseForge](https://www.curseforge.com/wow/addons/pahnscodex) and [Wago](https://addons.wago.io/addons/pahnscodex). Platform uploads run as separate jobs.

The `workflow_dispatch` input `tag` accepts an existing published stable release tag to rerun the workflow. Check each platform for an accepted upload before retrying a submission whose outcome is uncertain.
