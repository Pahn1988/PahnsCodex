# PahnsCodex development

The installation root is `PahnsCodex`. Keep the TOC, namespace, file paths and displayed names consistent. The LibDataBroker placement key and account migration recognize the earlier name. Historical source records and licenses retain their original identities.

- Keep code and keys in English. Update `tools/localization_keys.json` and the translation tables, then run `python tools/compile_locales.py`. Runtime loads only the active catalog.
- Preserve the original accepted marker and launcher artwork, the native entrance layer and the map providers. Keep imported facts separate from UI and native tracking.
- Resolve class quest destinations on explicit UI actions. The final Druid hand-ins use confirmed NPC locations from other steps of the same chain.
- Keep optional position sampling independent of other addons. `DungeonLocator.lua` owns temporary navigation targets. `MarkerPosition.lua` accepts only normalized observations and has no game API calls. `DungeonPosition.lua` requires evidence for the current floor. Each drawing path shares the boss artwork transform.
- Account cooldowns must only change on positive own-profession evidence. Never guess a profession expiry from unrelated cooldowns.

Run `python tools/check.py` with Lua 5.1 support from Lupa and the Python dependencies of the source tools. Run `python tools/audit_zone_layers.py` and `python tools/build.py`. The latter writes separate source and install ZIPs to the adjacent deliverables folder. Keep the corresponding source and notices with any redistribution.
