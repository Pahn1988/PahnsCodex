# PahnsCodex

WoW Forever 1.60.1 · Beta 46 · by Pahn

**Download** — Open **Releases → PahnsCodex 0.1.0-beta.46 → Assets** and choose `PahnsCodex_0.1.0-beta.46.zip`. GitHub’s automatic source archives are for development.

Questing in a crowded zone? Pick a quest in PahnsCodex and select **Navigate**. Its objective stands out on the map while the other quest markers stay visible. Close the map and follow the arrow and distance toward the destination. A diamond marks the target in the game world when WoW can show it.

**Every feature is optional.** You can keep fishing skill ranges on the map while hiding quest markers, or use the direction arrow without the floating diamond. Use **Settings → General** to turn whole features on or off, or open the **Map filter** in the lower-left corner of the world map to choose what appears. Your settings and saved destinations stay in place when you turn a feature off.

## What you can do

- **World map and minimap.** Filter quest objectives, available quests and profession markers. On the world map, check coordinates, zone level ranges and fishing skill references. You can also reveal unexplored areas with darker shading.
- **Professions and training.** Open your profession book, then choose **Recipes → Missing** to hide recipes the game has confirmed you know. Select a recipe and **Choose source** to compare locations. **Show on map** lets you preview a location before you navigate. Look up profession ranks, trainers and class spells.
- **Account-wide profession cooldowns** — Open **Recipes → Profession cooldowns** to see what’s ready and how much time is left on each character. This includes Mooncloth, alchemy transmutes and the Salt Shaker. Open the relevant profession window on each character to record or refresh recipe timers.
- **Dungeons and raids.** Choose an instance and a boss in the Dungeon Guide to see its portrait and recorded loot. Select **Map** to see boss locations, then **Back** to return to the same boss.

The interface follows your client language, with English as a fallback. No other addon is required. If you use a LibDataBroker display, you can show quests or profession cooldowns there.

## Install or update

1. Exit WoW. For an update, move your old PahnsCodex folder outside Interface/AddOns as a backup. Keep the WTF folder with your settings.
2. Extract the addon ZIP into the Forever client's Interface/AddOns folder. The file should be at `Interface/AddOns/PahnsCodex/PahnsCodex.toc`.
3. Start WoW. Click the gold **P** on the minimap or type `/pcodex` or `/pahnscodex`. Right-click the **P** for settings. Hold **Alt** and drag with the left mouse button to move it.

Upgrading from PahnMaps? Follow the migration instructions in the bundled README before your first login.

## Beta notes

Beta 45 was tested on WoW Forever 1.60.1 (build 71309, interface 16001). Beta 46 changes how you move the minimap button.

- PahnsCodex hides its own world map markers during combat. They return afterward.
- Quest offers, recipe sources, boss locations and loot can be incomplete. Vendor stock can change. Open each character’s profession book to refresh learned recipes and observed cooldowns.
- In an instance, WoW may provide only a room or floor instead of a precise player location. Position estimation is experimental, off by default and unverified in live play.

For a bug report, include the zone or instance, what you clicked and what happened. Review the output of `/pcodex debug` for personal details before sharing it.

## Credits and license

PahnsCodex is distributed under the GNU General Public License, version 3 only (GPL-3.0-only). The addon includes the license and individual credits in ThirdParty.

Data sources include LibQuestDB, LibProfessionDB, CMaNGOS classic-db, AllTheThings, DonData, What's Training?, MapUtils, ForeverDungeonRoutes, ForeverPlusPlus, ForeverFishingUtilities, OneCast and Wowhead.

Some backgrounds and the direction arrow were generated with AI for PahnsCodex. World of Warcraft and its in-game artwork belong to Blizzard Entertainment. This is an independent project.

- [Player guide and PahnMaps migration](PahnsCodex/README.md)
- [License](PahnsCodex/LICENSE) and [third-party notices](PahnsCodex/ThirdParty/Notices)
- [Development notes](DEVELOPMENT.md)

The license’s ThirdParty paths are relative to `PahnsCodex/`. Build tools, tests and original artwork are in `tools/`, `tests/` and `artwork/`.
