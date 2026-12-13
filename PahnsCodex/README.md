# PahnsCodex player guide

Click the gold **P** on the minimap to open or close PahnsCodex. Right-click it for settings. Hold **Alt** and drag with the left mouse button to move it.

If you’ve hidden the button, type `/pcodex` or `/pahnscodex`. To bring it back, enable **Show minimap button** in the marker settings. The button also appears when all features are off. A small window shows the command on first use and after each update. You’ll also see it in chat once per addon version across all your characters.

## Choose what’s on your map

- Turn individual features on or off in **General**. To disable PahnsCodex entirely, open WoW’s **AddOns** menu. Your settings and saved destinations stay in place.
- **Map filter** at the bottom left of the world map controls individual markers, level and fishing ranges, and unexplored areas. **Browse map** temporarily hides the extra markers and keeps your filters.
- **Inns** and **Flight points** are on by default for your faction, including shared stops. Toggle either in the map filter. Click a marker on a zone, city or continent map to navigate to its location.
- Resize the map in **World map** and its icons in **Markers**. Use **Symbol sizes** to adjust each type of icon separately. Under **Backgrounds**, you can dim or hide the artwork in the addon window.

If a marker covers several destinations, click it to choose one. During combat, PahnsCodex hides its own world map markers and restores them afterward.

### Look around on the minimap

In **Settings**, open **World map** and enable **Pan zone map on minimap (Ctrl + drag)**. This option starts off. Outside instances and out of combat, hold **Ctrl** and drag with the left mouse button. The preview uses the north-up zone map. A gold dot marks where you were when you started dragging. Live minimap icons stay on the normal minimap.

Release **Ctrl**, finish your third drag or start moving to return to the live minimap. **Alt** and drag still moves the gold **P** button.

## Check biome bonuses

Open **Biomes** and select a biome to see its areas and the matching gear your current character owns. The list includes equipped items, bags and personal bank contents available to the client. A green bonus means the item is equipped. A grey bonus means you own it but need to equip it. For the Rotmender set, you need four different pieces.

Hover over a zone on the continent map to see which of your equipped items get a bonus there. The icons under the minimap show your current area. Hover over them to see biome names and bonus details. The icons disappear during combat.

In **Biomes**, switch terrain icons and item bonuses on or off separately for each map. You can also toggle the minimap tooltip, adjust icon size and change the distance below the minimap. **Reset** restores just the icon size and distance.

## Follow a quest

Select a quest under **Quests**, then choose **Show on map** to preview it or **Navigate** to follow it. The highlighted marker is your current target. In the navigation settings, you can choose the direction arrow with distance, the in-world diamond or both. The diamond needs a position from WoW to appear.

Missing a quest marker? Turn off **Browse map** and check **Quest objectives** or **Available quests** in the map filter. Choose **Active quests** to include quests you aren’t tracking. Some offers and objective locations are unknown to the addon.

On a square minimap, quest area shading is hidden by default. To bring it back, turn off **Hide quest areas on square minimaps** in the quest settings, then type `/reload`.

## Find a recipe or trainer

1. Open your profession window so PahnsCodex can check which recipes you know.
2. Open **Recipes** and choose **Missing**. Hover over a recipe to see how to learn it. A tooltip can name a drop, dungeon or quest even when the exact location is unknown.
3. Click **Choose source** to browse the full list when several sources are known. Where coordinates are available, **Show on map** previews the location. **Navigate** makes it your destination.

**All professions** groups the list by profession. Select one of your professions to browse its categories in skill order. Click a heading to collapse or expand it. Search also finds recipes in collapsed sections. Switch between **Missing** and **All** without losing the selected profession.

**Source** shows how to learn the recipe at a glance. A **+** means more than one type of source is available. A dash in that column means there is no confirmed source for your faction with the current filters. A dash under **Skill** means the requirement is unknown.

The list includes recipes with a confirmed way to learn them in WoW Forever. Some sources are specific to one faction. A vendor visit can add a location for a listed recipe when the vendor sells the exact teaching item.

Choose **Profession ranks** in the **Recipes** tab to find the trainer for your next rank. You’ll find **Missing spells** in the **Trainers** tab. Some spells are quest rewards.

To narrow down the map markers, choose **My professions** in the map filter. You can hide a profession or filter trainers and vendors separately by skill. A vendor’s stock and a trainer’s offers can change.

## Check profession cooldowns across characters

Select **Profession cooldowns** in the **Recipes** tab to see who’s ready and how much time is left. For Mooncloth and alchemy transmutes, open the relevant profession window on each character to record or refresh their timers. The Salt Shaker appears for characters who have the item and at least 250 Leatherworking skill.

Check **Show profession cooldown window** to keep your timers on screen when you close the guide. Drag the heading to move the window. Your position is saved.

To show cooldowns or quests on a LibDataBroker display, choose the content in the **Infotext** settings. Displays list this source as **PahnsCodex**. If your display previously used **PahnMaps**, select **PahnsCodex** in that display.

## Explore a dungeon or raid

Open **Dungeons**, choose an instance and select a boss to see its loot. If the boss has a known location, **Map** opens the corresponding floor. **Back** returns to the boss or to the list you opened the map from. Some bosses have no recorded drops or map location yet.

Press **M** inside a supported instance to open the dungeon map. If WoW cannot identify the wing, pick one from the list. A red cross marks a defeated boss. You can still click its portrait to see the loot.

### Rare bosses

A green ring highlights a rare boss in sight. In the dungeon settings, you can turn off the pulse or enable **Show rare boss window**. The window also lists rares without a known map position. Outside combat, left-drag anywhere on the window to move it. Its position is saved.

- **In sight** means the game currently shows the rare through a nameplate, a boss frame, your target, focus, mouseover or a visible party target.
- **Seen earlier** means you saw it alive during this visit and have since lost sight of it.
- **Dead** means a death or a completed encounter was recorded.
- **Not available** means this rare has not been detected during your visit. It may still be out of sight.

### Player position

In the **Dungeon position** settings, leave **Show own dungeon position where available** enabled. When WoW reports a known room but no player marker is available, a gold highlight shows the area you are in. It works without a quest and leaves your navigation alone. Some rooms have no name or share one across floors. Hyjal Summit only has an outdoor map.

Enable **Use navigation for my position** to estimate your location from visible navigation markers. This option is off by default. It only runs while the dungeon map is open and may briefly move the yellow minimap arrow. Quest guidance resumes after measurement or when you close the map. Waypoints and new targets take priority. Tracking pauses in combat.

If no marker appears, turn the camera to give the game a different view of the landmarks. Choose **My position** in the map filter to retry. A dim dot shows the last estimate for up to 2.5 seconds. Type `/pcodex position` with the map open to check the status.

## Commands

| Command | Action |
| --- | --- |
| `/pcodex` | Open or close PahnsCodex. |
| `/pcodex map` | Open the world map outside combat. |
| `/pcodex clear` | Stop PahnsCodex navigation. |
| `/pcodex position` | Check how your dungeon position was determined. |
| `/pcodex debug` | Show diagnostic details. Check them for personal information before sharing. |

## Install or update

Close WoW. For an update, move the old `PahnsCodex` folder out of `Interface/AddOns` as a backup. Leave `WTF` in place to keep your settings. Extract the player ZIP into `Interface/AddOns` and check that the file is at `Interface/AddOns/PahnsCodex/PahnsCodex.toc`.

## Upgrade from PahnMaps

Follow these steps before the first login with PahnsCodex. If you already have a PahnsCodex profile, keep it. It takes precedence over the older profile.

1. With WoW closed, move the `PahnMaps` addon folder out of `Interface/AddOns`. Keep a backup of your account settings.
2. Open `WTF/Account/<account>/SavedVariables`. If `PahnsCodex.lua` doesn’t exist, make a copy of `PahnMaps.lua` and name the copy `PahnsCodex.lua`. Keep the original.
3. Install PahnsCodex and start WoW with only the new addon enabled.

If your settings didn’t carry over, close WoW and back up the new file. In a fresh copy of the original, change the variable name `PahnMapsDB` to `PahnsCodexDB` and save the copy as `PahnsCodex.lua`.

[License (GPL-3.0-only)](LICENSE) · [Third-party credits](ThirdParty/README.md)
