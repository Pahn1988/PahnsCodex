# PahnsCodex player guide

Click the gold **P** on the minimap to open or close PahnsCodex. Right-click it for settings. Hold **Alt** and drag with the left mouse button to move it.

If you’ve hidden the button, type `/pcodex` or `/pahnscodex`. To bring it back, go to **Settings → Markers → Show minimap button**. The button also appears when all features are off. A small window shows the command on first use and after each update. You’ll also see it in chat once per addon version across all your characters.

## Choose what’s on your map

- **Settings → General** turns individual features on or off. To disable PahnsCodex entirely, use WoW’s **Esc → AddOns** menu. Your settings and saved destinations stay in place.
- **Map filter** at the bottom left of the world map controls individual markers, level and fishing ranges, and unexplored areas. **Browse map** temporarily hides the extra markers and keeps your filters.
- **Inns** and **Flight points** are on by default for your faction, including shared stops. Toggle either in the map filter. Click a marker on a zone, city or continent map to navigate to its location.
- **Settings → World map** and **Markers** let you resize the map and its icons. Under **Backgrounds**, you can dim or hide the artwork in the addon window.

If a marker covers several destinations, click it to choose one. During combat, PahnsCodex hides its own world map markers and restores them afterward.

## Follow a quest

Select a quest under **Quests**, then choose **Show on map** to preview it or **Navigate** to follow it. The highlighted marker is your current target. Under **Settings → Navigation**, you can use the direction arrow with distance, the in-world diamond or both. The diamond needs a position from WoW to appear.

Missing a quest marker? Turn off **Browse map** and check **Quest objectives** or **Available quests** in the map filter. Choose **Active quests** to include quests you aren’t tracking. Some offers and objective locations are unknown to the addon.

On a square minimap, quest area shading is hidden by default. To bring it back, turn off **Settings → Quests → Hide quest areas on square minimaps**, then type `/reload`.

## Find a recipe or trainer

1. Open your profession window so PahnsCodex can check which recipes you know.
2. In **Recipes → Missing**, pick a recipe and click **Choose source**.
3. Select a source. **Show on map** previews the location. **Navigate** makes it your destination.

To learn the next rank of a profession, open **Recipes → Profession ranks**. For class spells, open **Trainers → Missing spells**. Some spells are quest rewards.

To narrow down the map markers, open **Map filter → My professions**. You can hide a profession or filter trainers and vendors separately by skill. A vendor’s stock and a trainer’s offers can change.

## Check profession cooldowns across characters

Open **Recipes → Profession cooldowns** to see who’s ready and how much time is left. For Mooncloth and alchemy transmutes, open the relevant profession window on each character to record or refresh their timers. The Salt Shaker appears for characters who have the item and at least 250 Leatherworking skill.

In **Recipes → Profession cooldowns**, check **Show profession cooldown window** to keep your timers on screen when you close the guide. Drag the heading to move the window. Your position is saved.

To show cooldowns or quests on a LibDataBroker display, choose the content under **Settings → Infotext**. Displays list this source as **PahnsCodex**. If your display previously used **PahnMaps**, select **PahnsCodex** in that display.

## Explore a dungeon or raid

Open **Dungeons**, choose an instance and select a boss to see its loot. Click **Map** for boss locations and **Back** to return to the same boss. If you opened the map from the dungeon list, **Back** returns to that list. Loot and boss locations can be incomplete.

WoW sometimes reports only the room or floor you’re on. In that case, PahnsCodex shows its name.

### Experimental player position

Position estimates are off by default and haven’t been verified in live play. To try them, enable **Estimate position from visible markers (test)** under **Settings → Dungeon position**. In the instance, stop navigation, leave combat and choose **My position** in the dungeon map filter.

PahnsCodex briefly tracks landmarks to estimate your position. A dim dot shows the last estimate for up to 2.5 seconds. Closing the map, entering combat or starting other navigation stops the estimate. Choose **My position** again to resume.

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
