# PahnsCodex class backgrounds

The nine class backgrounds in `Media/Classes` were generated with OpenAI image generation for PahnsCodex. The source PNGs are in `artwork/class-backgrounds`. WoW loads the selected class texture as a 1024 × 1024 BLP2/DXT1 file.

`tools/class_background_manifest.json` records the source and texture hashes.
Run `python3 tools/class_background_assets.py` to verify them or add `--build` to encode the textures with ImageMagick.

These generated assets are supplied with the PahnsCodex distribution under its
project license to the extent applicable. No exclusive copyright claim is
made for AI-generated material. Existing Blizzard client-resource references
and third-party data retain their separate notices.
