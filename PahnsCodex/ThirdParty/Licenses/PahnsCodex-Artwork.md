# PahnsCodex artwork and icons

Please ask Pahn before reusing the custom artwork or icons in another project. This is a courtesy request and does not restrict any rights granted by the applicable licenses.

## Custom artwork

The [class backgrounds](../Notices/NOTICE-ClassArt.md), [window backgrounds](../Notices/NOTICE-WindowArt.md), [biome symbols](../Notices/NOTICE-Biomes.md), [direction arrow](../Notices/NOTICE-NavigationArt.md) and minimap button were created for PahnsCodex with the help of AI. PahnsCodex distributes these assets under [GPL-3.0-only](../../LICENSE) to the extent that copyright applies.

The minimap button uses `Media/MinimapButton.blp`, built from `artwork/launcher/MinimapButton.png` in the source repository.

## In-game artwork

World of Warcraft and its in-game artwork belong to Blizzard Entertainment. PahnsCodex loads [Dungeon Guide artwork](../Notices/NOTICE-GuideArt.md), item icons, spell icons and minimap terrain from the installed game client. The project license does not cover these graphics.

The outdoor tile index in `Data/MinimapTiles.lua` contains numeric references to the Eastern Kingdoms and Kalimdor minimap textures. It uses the last field of each 32-byte MAID entry in the [Eastern Kingdoms](https://wago.tools/api/casc/775971?build=1.60.1.71346) and [Kalimdor](https://wago.tools/api/casc/782779?build=1.60.1.71346) WDT files listed in the [Forever Map table](https://wago.tools/db2/Map?build=1.60.1.71346). No terrain images are bundled.
