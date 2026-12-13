**PahnsCodex 1.0.6**

\- Browse recipes by profession and expand or collapse categories. The list shows the skill requirement and source type.  
\- Added optional minimap panning outdoors. Hold Ctrl and drag to look around at your current zoom level. Release Ctrl, start moving or finish the third drag to return.  
\- Added a Biomes tab for gear you own. The world map and minimap show where your equipped items get a bonus. You can adjust icon size, spacing and position separately for each map.  
\- Filter normal, repeatable, daily and weekly quests separately on the map and in the quest list. Blue markers show recurring quests. A purple W marks weeklies.  

**Fixes:**

\- Added missing quest turn-in locations and fixed distant hand-ins merging on crowded maps. A shared location can show both a question mark and an exclamation mark.  
\- Recipes earned from quests now use a scroll icon. You can hide them under Source types with Quests as sources.  
\- The recipe list now shows only your faction’s version of Faction Banner.  
\- Reduced repeated recipe checks, map lookups and loot updates.  
\- Shared matching translations across professions and regions and reduced language checks.  
\- Removed Season of Discovery recipes and duplicate item effects from the Forever recipe list.  
\- Added Draught of Water Walking and the zones where you can fish up the recipe.  
\- Added missing recipe trainers, vendors, quests and drops for both factions.  
\- Recipe tooltips now show world drops, dungeon sources and recipes learned with a profession, even without map coordinates.  
\- Choose source now lists all known sources when a recipe has several. Map actions are available for locations with coordinates.  
\- Fixed missing Horde vendors and filtered quest rewards by faction.  
\- Removed 247 recipes without a confirmed way to learn them in WoW Forever.  

**PahnsCodex 1.0.5**

**Fixes:**

\- Defeated bosses stay on the map with a grey portrait and a red cross. You can still click them to check their loot.  
\- A green ring highlights rare bosses in sight. You can turn off the pulse or enable a small, movable window in the dungeon settings.  
\- The rare boss window and map tooltips show In sight, Seen earlier, Dead or Not available. Not available means you haven't spotted that rare on this visit.  
\- Fixed overlapping buttons that blocked clicks on some boss portraits.  
\- High Inquisitor Whitemane and Scarlet Commander Mograine now have separate loot lists in Scarlet Monastery. You can select either boss on the map.  
\- The shared marker for Spirestone Lord Magus and Spirestone Battle Lord in Lower Blackrock Spire now opens the guide with separate loot lists for both rares.  
\- Opening the map from the Dungeon Guide takes you to the selected boss's floor. Going back scrolls to the same boss.  
\- Improved wing and floor detection, including the area around the central pool in The Drowned City.  
\- Made the player marker easier to see. If WoW only identifies your room, the map highlights it in gold where possible.  
\- Optional position tracking can briefly pause quest guidance while the dungeon map is open. It leaves waypoints alone and resumes when you clear them.  
\- Added maps for The Barrow Deeps and the outdoor area of Hyjal Summit.  
\- Added 17 drops in Hyjal Summit, including Shoulders of the First Priestess, and seven in The Barrow Deeps. Moved Basaltus to the Time-Lost Battalion.  
\- Added Mor Grayhoof and his six known drops to the Lower Blackrock Spire guide.  
\- Updated the prerequisites for 13 Mount Hyjal quests. The map now handles quest givers with multiple locations, including Tordrin Sternblade in Elwynn Forest.  
\- Added objective markers for In Search of Aeonas in Felwood and Prince Halanox in Azshara.  
\- Added quest locations for Secret of the Barrow Deeps in Winterspring and Field of Honor (week 6) in Tanaris.  
\- Borya and Elynna now appear as vendors for Invoker's Cord and Invoker's Mantle. Melanie Sable is now listed as an Alliance enchanting trainer.  
\- Reduced memory use by removing two unused data tables from the addon.

**PahnsCodex 1.0.4**

**Fixes:**

\- Quest turn-in question marks now match the size and style of available quest exclamation marks. Fixed navigation to turn-ins that use reference locations.  
\- You can now resize each type of map symbol separately, from 50% to 200%.  
\- Fixed circular quest shading returning on square minimaps after quest or zoom updates when Hide quest areas is enabled.  
\- Updated recipe vendors and corrected their map positions and Zerril Softbreeze's name. Added Centaur Hoofwarmers, the quest source for Mooncloth Boots and the sources for eleven patterns from Knot Thimblejack's Cache in Dire Maul North.  
\- Added gathering locations for 17 Hyjal quests and updated quest prerequisites. Corrected Meilosh's quest locations.  
\- Recipe tooltips now show recorded sources, including sources without map coordinates. Seasonal sources remain listed while their event is inactive.  
\- Winter Veil vendors are recognised in every supported client language. Calendar checks no longer stay unavailable for a minute after combat.  
\- Fixed stretched dungeon map tiles and adjusted their edges when scaled. The embedded map now has zoom buttons and uses known room names to select the floor when player display is off. Dungeon choices now use the client language. Removed the status strip at the bottom of the dungeon map.  
\- Dungeon position estimates now use suitable screen-edge navigation markers. Fixed marker timing and recovery after camera turns. When enabled, estimation starts when the dungeon map opens and resumes after combat without clicking My position. Existing navigation targets took priority.  
\- Added the currently documented loot for five Barrow Deeps bosses and thirteen Hyjal Summit encounters to the Dungeon Guide. Both raids received their original loading screens and boss portraits. Updated Onyxia's loot, including the three corrupted helm tokens. Removed Mature Black Dragon Sinew and the old Tier 2 helmets from its current list. Moved three Hyjal drops to the correct bosses.  
\- Added Pristine Hide of the Beast to The Beast, with its Skinning 315 requirement in the tooltip.

**PahnsCodex 1.0.3**

**Fixes:**

\- You can now show available quests and turn-ins on continent and world maps. Turn either option on in the quest settings. Exclamation marks show available quests and question marks show turn-ins. Your quest filters still apply.  
\- Added questgiver and turn-in locations for these options. Available quests still require known, satisfied prerequisites.  
\- Quest turn-in markers now use small question marks without an objective circle.  
\- Pressing M inside a supported dungeon now opens its dungeon map. If the current wing cannot be detected, a matching wing selection opens instead. The selected wing is remembered for the current visit.  
\- Fixed the misleading wrong-dungeon message when the dungeon is known but its current floor cannot be confirmed.

**PahnsCodex 1.0.2**

**Fixes:**

\- Added a small, movable window for profession cooldowns across your characters. You can turn it on in the Recipes tab.  
\- The minimap button stays visible when all five features are turned off.  
\- A small window shows /pcodex on first use and after each update. The command also appears in chat once per addon version across all your characters.  
\- Removed the “Enable PahnsCodex” checkbox. You can still turn individual features off or disable the whole addon in WoW's AddOns menu.  
\- Fixed purchased class spell ranks appearing as available in the Trainers tab. It now checks both specializations and remembers the ranks you have learned.  
\- Renamed the infotext source from PahnMaps to PahnsCodex. The main window and the infotext tooltip now show the installed addon version.

**PahnsCodex 1.0.1**

**Fixes:**

\- Added separate world map filters for inns and flight points. Both are enabled by default and show locations your faction can use, including shared stops.  
\- Dungeon entrance tooltips now show the recommended level range.  
\- Restored the names of 27 recipes that showed only the profession and required skill.  
\- Fixed recipe icons across all professions. Recipes that craft an item now show that item’s icon.  
\- Fixed an issue where learned recipes could still appear under Missing. Both Missing and All now show how many recipes match the selected view and search.

**PahnsCodex 1.0.0**

First public release for **WoW Forever 1.60.1**.

**Fixes:**

\- Fixed a bug that could overwrite saved profession cooldowns when switching between profession windows.  
\- Fixed the navigation diamond appearing on top of the world map. It now stays behind the map while you browse.  
\- Prevented accidental movement of the minimap button. To move it, hold **Alt** and drag with the left mouse button.
