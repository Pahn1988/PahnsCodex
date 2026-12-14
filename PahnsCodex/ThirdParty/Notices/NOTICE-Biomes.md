# WoW Forever biomes

The ten biome symbols in `Media/BiomeIcons.blp` were created for PahnsCodex with OpenAI image generation. The original sheet is in `artwork/biomes/BiomeIcons.png`. Each symbol occupies a 48 × 48 cell in a 256 × 128 DXT5 texture with five columns. The symbols are provided under the project license to the extent applicable.

`Data/Biomes.lua` lists named areas, map and instance IDs, equipment bonuses and client icon IDs for WoW Forever. The addon reads the current character's equipment and inventory locally. It makes no external requests.

The area assignments use Blizzard's Forever 1.60.1.71427 [SpellCastingRequirements](https://wago.tools/db2/SpellCastingRequirements?build=1.60.1.71427) and [AreaGroupMember](https://wago.tools/db2/AreaGroupMember?build=1.60.1.71427) tables. The groups are 9161 (forest), 9162 (marsh), 9163 (wasteland), 9097 (desert), 9164 (snow), 9165 (mountain), 9202 (haunted), 9324 (underground) and 9326 (stronghold). The volcanic bonus has no confirmed area mapping. The Barrow Deeps and its same-name subzone share one entry per biome. Dreambound Pinnacle and The Shadow Expanse have no confirmed biome.

Run `python tools/import_biome_areas.py <csv-directory> --check` to verify 115 areas with 251 biome assignments against [AreaTable](https://wago.tools/db2/AreaTable?build=1.60.1.71427) and AreaGroupMember. Omit `--check` to refresh these fields while keeping the map and instance aliases.

The earlier name check used UiMap, Map and the [AreaTable snapshot in AllTheThings](https://github.com/ATTWoWAddon/AllTheThings/tree/04c4527d3300b894cf1c71bce1e5c0d4c9b07c57/.contrib/.db/forever/.config/.wago). The equipment index uses Blizzard's 1.60.1.71346 Item, ItemSparse, ItemEffect, ItemXItemEffect, ItemSet, Spell, ItemAppearance and ItemModifiedAppearance data. Equipment icons use textures in the game client.

Some item names use [Efficient Games' Forever item hotfix data](https://github.com/JIVESCORP/eg-link-output-wowf/tree/43c4fad7a951768df74451aa78a1afc411db26d8/data/wowf) under [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/). Pahn selected valid item records and combined their names with client IDs and short, localized descriptions of the effects. See also [the data credits](NOTICE-Data.md).
