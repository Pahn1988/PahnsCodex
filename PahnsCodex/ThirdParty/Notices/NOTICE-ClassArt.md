# PahnsCodex class backgrounds

The nine optional class backgrounds in `Media/Classes` were generated with
OpenAI image_gen for PahnsCodex, from the project owner's approved visual brief.
They are original generated fantasy environment illustrations, not official
Blizzard artwork, screenshots, extracts from other addons or downloaded web art.
The green druid scene, natural hunter camp, shaman and warlock retain their
previously approved images. Beta 11 replaces the priest, paladin, warrior and
rogue scenes and uses the final cleaned, detail-restored mage library accepted
by the owner on 29 November 2026. The original overview is a historical motif
reference; the five selections in `selected-beta11.json` supersede its panels.
The preceding images remain in the stored Beta 10 source archive.

The production backgrounds contain no captions, borders or UI controls. Their
full-resolution PNG sources, initial overview and generation/edit prompts
are retained in `artwork/class-backgrounds` in the complete source archive.
They are not installed or decoded by the addon. The runtime uses only the
matching 1024x1024 opaque BLP2/DXT1 file, with a complete mip chain, and one
shared main-window texture object for the active character's class. The same
object displays neutral window art on the other pages. No image is preloaded
at login.

`tools/class_background_manifest.json` records the source and runtime hashes.
`tools/class_background_assets.py --build` reproduces the offline encoding;
running it without arguments validates the packaged assets. ImageMagick is
an offline build dependency; neither ImageMagick nor Pillow is distributed or
required in the game.

These generated assets are supplied with the PahnsCodex distribution under its
project license to the extent applicable. No exclusive copyright claim is
made for AI-generated material. Existing Blizzard client-resource references
and third-party data retain their separate notices.
