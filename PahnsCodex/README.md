# PahnsCodex · 0.1.0-beta.46

Map tools, quest navigation, professions and a Dungeon Guide for WoW Forever 1.60.1, interface 16001. This baseline targets build 71309.

## Updating PahnsCodex

Exit WoW. Move the old `PahnsCodex` folder outside `Interface/AddOns` as a backup, then extract the ZIP directly into `Interface/AddOns`. Leave `WTF` in place and restart WoW. This removes obsolete files from the installation and preserves your character data, button position and infotext assignment.

## Upgrade from PahnMaps

1. Exit WoW. Move the old `PahnMaps` addon folder out of `Interface/AddOns`. Keep the account data and an untouched backup.
2. In `WTF/Account/<account>/SavedVariables`, copy `PahnMaps.lua` to `PahnsCodex.lua` before the first launch. Leave the original and any existing Codex profile alone. Skip this step for a fresh install.
3. Extract the installation ZIP into `Interface/AddOns`. The resulting file is `Interface/AddOns/PahnsCodex/PahnsCodex.toc`. Restart WoW and use `/pcodex` or `/pahnscodex`.

The first login accepts the table in the copied account file. WoW subsequently saves `PahnsCodexDB`. If WoW skips the old assignment, exit, back up the new file and change just the name `PahnMapsDB` to `PahnsCodexDB` in a fresh copy of the original. Existing Codex profiles always take precedence. Never run both addon versions together.

The optional LibDataBroker entry displays PahnsCodex and keeps the placement key `PahnMaps` used by LUI and other displays. A display that lists keys may show the old name. No reassignment, library installation or change to LUI is needed. Select Quests or Profession cooldowns under Settings → Infotext.

## World map and minimap

- WoW handles zooming and panning on the world map. The Dungeon Guide has its own zoom controls.
- Clicking a quest selects it locally. Only the current navigation target gets the highlighted quest circle. Its dots are dark on yellow. Ordinary objectives have yellow dots on a dark circle. If Blizzard already shows the quest, Codex leaves that marker alone.
- Quest objectives keep their full size in crowded areas. Quest offers retain the smaller exclamation mark. Trainer and vendor icons have the same visible size, 14 UI units at the default scale on both maps. Their tooltip identifies the service.
- World map markers can move up to four screen pixels to avoid overlap. Click a shared marker to choose among its quests and services. Navigation always uses the underlying destinations. Quest counts reflect distinct quests. A precise item or NPC location takes precedence over a nearby anonymous estimate for the same objective.
- Codex draws its world map markers on its own buttons. They hide during combat and return automatically afterward. Blizzard manages its own quest markers throughout.
- Yellow quest offers take account of completed prerequisites, active requirements, alternatives and exclusions. A quest ready to turn in still blocks a follow-up that requires completion. If only the level and giver of a new Forever quest are known, PahnsCodex waits for the client to report a start. This can omit some available quests. Accepted quests stay in the quest log.
- The navigation diamond stays active behind the world map. For quest targets, it appears only when the client supplies a valid position that is clear of the screen edge. If WoW reports zero distance to an unfinished tracked quest, both indicators pause until the player moves away. The compass and diamond artwork are unchanged.
- **Settings → Quests → Hide quest areas on square minimaps** is on by default. It hides the outline and the entire shaded quest area on supported square minimaps. The world map and its quest areas stay unchanged. Turn the option off and use `/reload` to restore the normal shading. Also reload after switching the minimap shape.
- Automatic trainer and rank-book pins take account of the character's learned ranks. A rank book is suggested only after its skill and level requirements are met. Trainers can still appear for another useful offer. Use the profession rank directory to browse future ranks.

- **Map filter → My professions** lists this character's learned professions. Uncheck one to hide its automatic trainer and recipe-vendor markers on both maps. Source types still controls all vendors or trainers at once.
- **Filter trainers by skill** and **Filter vendors by skill** are independent and off by default. They hide offers with a known skill or level requirement above yours. A seller with another matching offer remains visible. The recipe list, manual map previews and fishing levels for zones are unaffected.
- On a dungeon or raid map opened from the Guide, **Back** returns to the selected boss. If you entered through the map's dungeon list, it returns to that list. **World map** is always a separate action.

## Dungeon position

Public coordinates for the current instance take priority. WoW can also draw the player on a compatible, aligned floor. When only the room or floor is known, its name appears on the map. There is no marker at an assumed room centre or at the outdoor entrance.

### Optional estimate

1. Turn on **Estimate position from visible markers (test)** under Settings → Dungeon position. The default is off. Leave your own position display enabled.
2. Inside the instance, open the dungeon map and choose **My position** in the map filter. Navigation must be free and combat must be over. Checking the setting alone does not start sampling.
3. Close the map to stop. After an interruption, choose **My position** again to start a new session. Use `/pcodex position` on the open map for the method, number of usable markers, current pool size and status.

The estimate temporarily tracks flight nodes and map landmarks. Their navigation markers may briefly appear. The 44 bundled flight nodes are filtered by faction. Additional points come from public map data returned by the client during this session. No other addon or external program is required. The number of usable points varies with the character, location and camera angle. The locator reads only public, unclamped marker positions. It needs at least four usable references with known heights or up to seven when heights are missing.

- A fresh position shows an arrow when facing or travel direction is known. Otherwise it shows a dot.
- A short gap leaves a dim dot labelled **Last estimated position** for up to 2.5 seconds from the measurement. It has no heading. A different room, floor or instance invalidates it. After a longer gap only confirmed area or floor information remains.
- Combat, a competing navigation choice, restricted data or a blocked action stops sampling. Combat defers cleanup of Codex's own pin until it is safe. Codex does not clear an existing quest or user waypoint to start a session. A blocked-action warning attributed to Codex disables the estimate for the rest of the session.
- The former dungeon distance solver is gone. Outdoor quest and waypoint distances still work when the game supplies them.

The optional estimate has been exercised with simulated camera, map and combat events. Real accuracy, performance and compatibility with other addons may vary. The client can restrict these APIs at any time. No specific approval by Blizzard is claimed for this technique.

## Class spells

Cure Poison appears as a quest reward. **Choose source** offers the relevant step for the character's quest chain. **Show on map** previews a single source without setting a waypoint. An active quest with a known objective takes precedence. Learning Abolish Poison alone leaves Cure Poison's spellbook status unchanged.

## Account-wide profession cooldowns

Open **Recipes → Profession cooldowns** to see what’s ready and how much time is left on each character. This includes Mooncloth, alchemy transmutes and the Salt Shaker. Open the relevant profession window on each character to record or refresh recipe timers.

Only observed cooldowns of learned recipes in the character's own profession book update the saved timer. If an older version recorded an incorrect expiry, reopen that profession once. Unrelated spell actions do not replace the saved timestamps. Individual recipes still require usable data from the client.

## Language, artwork and source

The active client language is used, with English fallback. The launcher uses the standard WoW minimap border and hover highlight with a light gold P and blue flames. Left-click to toggle PahnsCodex or right-click for settings. Hold Alt and drag with the left mouse button to reposition it.

The combined distribution uses GPL version 3 only. The addon contains its editable Lua and XML files. The original licenses and source notices are under `ThirdParty`.
The [flight node data](ThirdParty/Notices/NOTICE-Navigation.md) come from MapUtils v1.8.2 at commit de260e55a6a80ce1d78345a44355ee4317d13526. The [original license](ThirdParty/Licenses/MapUtils-LICENSE.txt) is included.

## Compatibility review

The 6 December 2026 review used the [build 71309 API changes](https://wowhelm.com/forever/addon-api/changes), the [build record](https://zephras.com/builds/1.60.1.71309/) and [Blizzard's UI Add-On Development Policy](https://us.forums.blizzard.com/en/wow/t/ui-add-on-development-policy/24534). The addon is intended for free distribution with visible source. It contains no advertising, donation prompts, party broadcasts or gameplay automation.
