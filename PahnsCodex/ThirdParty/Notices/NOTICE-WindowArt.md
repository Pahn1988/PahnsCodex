# PahnsCodex window backgrounds

The backgrounds in `Media/Windows` were generated with OpenAI image generation for PahnsCodex. The Quests tab uses a woodland camp, Recipes a workshop, Biomes a naturalist’s riverside journal and Settings a cartographer's room. The Dungeon Guide uses Blizzard's client artwork.

The original PNGs are in `artwork/window-backgrounds`. WoW loads the selected 1024 × 1024 BLP2/DXT1 texture when the window opens. `tools/window_background_manifest.json` records the hashes. Run `python3 tools/window_background_assets.py` to verify the textures or add `--build` to encode them.

These generated assets are supplied under the project's license to the extent
applicable. No exclusive copyright claim is made for AI-generated material.
Native Blizzard references and third-party data retain their separate notices.
