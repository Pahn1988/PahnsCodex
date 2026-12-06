# PahnsCodex window backgrounds

The three optional backgrounds in `Media/Windows` are original fantasy
environment images generated with OpenAI image_gen for PahnsCodex and approved
by the project owner on 29 November 2026. They are not official Blizzard art,
copied addon assets, game maps or screenshots of specific instances.

Quests uses a woodland adventurer camp, Recipes a craftsman's workshop,
and Settings a cartographer's room. The entire Dungeon and Raid Guide uses
native client parchment again. The former entrance image was retired in
Beta 12; its original and prompt remain in the saved Beta 11 source archive.

Full-resolution originals and generation prompts are retained in
`artwork/window-backgrounds` in the source distribution. Only the three opaque
1024x1024 BLP2/DXT1 textures with complete mip chains are installed. Encoding
is an offline build step, not an operation performed by the addon.
`tools/window_background_manifest.json` records source and runtime hashes;
`tools/window_background_assets.py --build` encodes changed sources and its
default mode validates them. ImageMagick and Pillow are not shipped with the
addon or required by players.

Each window reuses one on-demand texture, clears its binding when closed or
disabled, and does not poll or preload art at login. Original PNGs are not
decoded in game. Clearing an addon binding makes no claim about the engine's
texture cache, GPU residency or reported Lua memory use.

These generated assets are supplied under the project's license to the extent
applicable. No exclusive copyright claim is made for AI-generated material.
Native Blizzard references and third-party data retain their separate notices.
