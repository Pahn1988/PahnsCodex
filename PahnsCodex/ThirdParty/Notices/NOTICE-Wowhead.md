# Reviewed Wowhead Forever gap supplement

`Data/Wowhead.lua` fills a bounded set of gaps in the existing quest and recipe
catalogs. The sources are exact public Wowhead Forever database pages reviewed
on 29 November 2026. It contains factual IDs, counts, entity names, locations,
spell-to-recipe-item and source relationships. No website implementation,
written quest descriptions, guides, comments, screenshots or model/image files
are distributed.

The original LibQuestDB references are retained offline in the source package;
the installed quest base contains metadata and confirmed positions only.
The ProfessionDB dataset is retained unchanged. The supplement copies only changed records and arrays before
filling empty starter/finisher/objective positions or adding independently
identified recipe sources. Shared readonly tables and in-game observations,
including verified native objective indices, are preserved. Existing current
character state continues to come from the client's quest log and skill APIs.

Exact page type, ID, Forever URL, existing record name and recipe profession
must agree. A provided crafting output must match the existing recipe. Source
list membership must be explicit; a quest starter is never assumed to be its
finisher or an objective. Item locations require an explicit item-source link.
Classic-Era fallback and explicitly removed source rows are excluded. Missing
relationships stay unknown. Faction filtering is derived only when the stated
Alliance/Horde reactions show one hostile side and one non-hostile side; this
does not establish the individual character's reputation or access. Database
sources are references, not a live claim
of merchant stock, learnability, current spawn or a complete loot table.

Quest mapper AreaIDs and client UiMapIDs are distinct. Reviewed simple map
bindings are kept explicitly. For Riverglades, NPC pages provide additional
positions with UiMapID 2548 that their quest mappers omit. Only exact stated
NPC/item relationships are joined to those independently addressed positions.
Unreviewed mapper frames are omitted rather than relabeled or transformed by
guessing. Item-object pages can supply explicit new-zone UiMapIDs directly.

Reproducible, fact-only input and its SHA-256 are retained in
`tools/wowhead_supplement_facts.json` and
`tools/wowhead_supplement_manifest.json`. The latter records each reviewed
page's exact URL and HTML hash. The parser reads input as inert text and JSON;
it never evaluates downloaded JavaScript or Lua. Source HTML stays outside
both distribution packages. Existing source licenses remain unchanged.

Rebuild from the included reviewed facts:

    python3 tools/import_wowhead_supplement.py
    python3 tools/import_wowhead_supplement.py --check

To verify extraction against the exact originally reviewed page bytes:

    python3 tools/import_wowhead_supplement.py --source /path/to/reviewed-pages --check

Live UI behavior and availability in the user's installed game client remain
separate tests; adding data does not establish that an unrelated display or
navigation bug is fixed.

In Beta 22, exact reviewed quest/entity/map relationships are accepted as
confirmed source facts independently of a PahnsCodex player capture. The importer
compares against the installed quest base so positions retained only in offline
references cannot suppress reviewed replacements. This admits 1,570 source
positions for 13 quests, without promoting the unrelated old reference catalog
or asserting that every objective has a known position.
