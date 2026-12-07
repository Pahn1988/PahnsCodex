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
| Dungeon Guide, floor maps and player position | [Dungeons](PahnsCodex/Dungeons/) |

Keep `PahnMapsDB` in the migration code so older profiles still load. LibDataBroker also uses the key `PahnMaps` to preserve existing display placements.

## Change text or data

- **Interface text.** Use the English string as the key. Add it to [`localization_keys.json`](tools/localization_keys.json) and edit [the translation table](tools/localization_translations.tsv). [German and Russian overrides](tools/localization_de_ru.tsv) take precedence. Run `python tools/compile_locales.py` and commit the updated catalogs in [`Locales/`](PahnsCodex/Locales/).
- **Game data.** Find the source and import instructions in the [third-party credits](PahnsCodex/ThirdParty/README.md). Update the inputs and rerun the matching importer in [`tools/`](tools/) to regenerate the affected files in [`Data/`](PahnsCodex/Data/).

## Publish an update to CurseForge

GitHub Actions uses this repository’s build script to package the addon for [PahnsCodex on CurseForge](https://www.curseforge.com/wow/addons/pahnscodex). Before the first automated update, save a [CurseForge upload token](https://authors.curseforge.com/#/account/api-tokens) in **Settings → Secrets and variables → Actions** as a repository secret named `CF_API_TOKEN`.

1. Set the same addon version in [`PahnsCodex.toc`](PahnsCodex/PahnsCodex.toc) and `PC.version` in [`Core.lua`](PahnsCodex/Core/Core.lua). The TOC’s **Interface** number identifies the supported WoW Forever patch.
2. Test the changes in WoW, commit them and push with GitHub Desktop. To test a fresh install locally, run `python tools/build.py --install-only` and use the player ZIP in `../deliverables/`.
3. On GitHub, open **Releases → Draft a new release**. Tag the tested commit with `v` followed by the addon version, for example `v1.0.1`. Enter the player-facing patch notes and select **Publish release**.
4. Open **Actions → Publish to CurseForge**. For a published stable release, the workflow runs the tests, builds the player ZIP and submits it with those patch notes to CurseForge. On success it prints the CurseForge file ID. The file’s review status appears under **Files** in the CurseForge author dashboard.

Version 1.0.0 was released on CurseForge by hand. The workflow skips `v1.0.0` and prereleases. If the connection drops during submission, check **Files** for that version before retrying the job.

To build a separate source ZIP locally, run `python tools/build.py` from a clean checkout. It includes untracked files. Keep the license and third-party notices with both packages.
