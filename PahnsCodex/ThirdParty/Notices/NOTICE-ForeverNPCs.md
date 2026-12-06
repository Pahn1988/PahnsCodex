# Forever NPC display and observed loot facts

`Data/ForeverNPCs.lua` supplements existing boss references with numeric display
and item IDs read from the exact NPC pages at
`https://www.wowhead.com/forever/npc={npcID}` on 29 November 2026.

Only identity labels, NPC/display/item IDs and source provenance are emitted.
No Wowhead HTML, site implementation, written guides, screenshots, textures,
models or third-party addon runtime code are redistributed. Portraits continue
to use resources already present in the installed game client.

`tools/forever_npc_manifest.json` pins each reviewed page's SHA-256 and expected
NPC names. `tools/import_forever_npc_data.py` reads those files as inert text,
never executes their scripts, and requires the exact requested NPC page ID and
its Forever data-environment-16 NPC record. A positive recorded creature model
ID is distinct from the NPC ID. Two name updates retain their exact numeric
identity and are explicitly recorded in the manifest; no fuzzy name matching
is used. Two grouped encounter names remain unmatched rather than being
assigned the portrait of a different named creature.

Loot requires the NPC's own Drops list, positive total observations, the
specificDrop flag and positive Normal-mode observations. Rows explicitly
marked Classic Era, other-difficulty-only rows and general world drops are
excluded. Merely appearing on a Forever page does not establish Forever loot:
some pages also show historical Classic-Era fallback tables. These are not
silently imported as current raid drops. No probabilities, complete loot-table
claim or local-client verification is made.

Reproduction from the exact reviewed HTML files, stored outside the package:

    python3 tools/import_forever_npc_data.py --source /path/to/reviewed-npc-pages
    python3 tools/import_forever_npc_data.py --source /path/to/reviewed-npc-pages --check

The generated catalog retains all input hashes, the retrieval date, source URL
pattern, reference flags and coverage counts. Existing ATT, LibQuestDB and
ClassicDB sources keep their own attribution and licenses. None of their UI
implementations or image files are added by this supplement.
