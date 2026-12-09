# Seasonal source availability

Winter Veil vendor identities (13420, 13429, 13432, 13433, 13435) are factual
references derived from CMaNGOS ClassicDB at commit
`04bc47631b680b99cdfeee88488dafb5e871c207`, licensed GPLv3. See the included
`../Licenses/ClassicDB-LICENSE.txt`. The pinned archive and SHA-256 are listed in
`tools/import_guide_art.py`.

Database relation: `game_event.entry = 2`, `holiday = 141`; join the positive
`game_event_creature.event = 2` spawn GUIDs to `creature.guid`, then intersect
their NPC IDs with the PahnsCodex recipe-source catalogue. Seersa Copperpinch
(13432) is additionally documented as a Winter Veil vendor by the current
Forever Wowhead NPC entry and Winter Veil guide:

- https://www.wowhead.com/forever/npc=13432/seersa-copperpinch
- https://www.wowhead.com/guide/world-events/holidays/feast-of-winter-veil

Only the public client calendar determines current availability; no historical
dates or alleged live NPC sightings are fabricated. Inactive or unreadable
calendar status suppresses map locations and navigation, while recipe source
rows remain visible with their seasonal explanation. No calendar filters,
selected month, protected functions or server event state are modified.

Calendar names are matched to `HolidayNames` row 14 from the Forever client
build 1.60.1.71346 in all supported languages. The calendar's actual interval
still determines availability; these names supply no event dates.
Source exports: <https://wago.tools/db2/HolidayNames?build=1.60.1.71346>
(enUS, deDE, frFR, esES, esMX, itIT, ptBR, ruRU, koKR, zhCN and zhTW).
