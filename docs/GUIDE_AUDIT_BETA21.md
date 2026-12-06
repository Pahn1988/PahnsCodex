# Guide-Abgleich — Beta 21, 30. November 2026

Alle 34 Dungeons und sieben Raids des unterstützten Katalogs sind geprüft. Die Zahlen beziehen sich auf geprüfte Namens-/Etagenzuordnungen einschließlich zusätzlicher seltener NPCs. Mehrere Routen und Etagen können denselben NPC enthalten; die Laufzeit führt diese entsprechend ihrer Identität zusammen. Die frühere gemeinsame Zeile für die zwei Spirestone-Rares bleibt als geprüfte Herkunft erhalten, wird aber durch zwei einzelne Guideeinträge ersetzt.

Alle 342 geprüften Zuordnungen haben ein genaues Modell aus einer aktuellen Forever-NPC-Seite. Der Bestand umfasst 366 NPC-Modelle einschließlich wirklicher Mitglieder von Gruppenkämpfen. Beute stammt aus aktiven, genau zugeordneten Forever-ATT-Tabellen oder positiven spezifischen Normalmodus-Beobachtungen. Ein eigener PahnMaps-Spielerbesuch ist dafür nicht erforderlich. Inaktive Tabellen, Classic-Era-Rückfallbeute und reine Prozent-Overrides belegen keinen aktuellen Drop.

| Instanz | Typ | Geprüfte Zuordnungen | Mit Porträt | Mit belegter Beute |
| --- | --- | ---: | ---: | ---: |
| Ragefire Chasm | Dungeon | 4 | 4 | 4 |
| The Hall of Thanes | Dungeon | 4 | 4 | 4 |
| Ruins of Lordaeron | Dungeon | 7 | 7 | 7 |
| Deadmines | Dungeon | 8 | 8 | 8 |
| Wailing Caverns | Dungeon | 9 | 9 | 9 |
| Shadowfang Keep | Dungeon | 9 | 9 | 9 |
| Excavation Site: Wetlands | Dungeon | 4 | 4 | 4 |
| Blackfathom Deeps | Dungeon | 8 | 8 | 8 |
| Stormwind Stockade | Dungeon | 6 | 6 | 6 |
| City of Dalaran | Dungeon | 8 | 8 | 8 |
| Razorfen Kraul | Dungeon | 9 | 9 | 9 |
| Gnomeregan | Dungeon | 6 | 6 | 6 |
| Scarlet Monastery: Graveyard | Dungeon | 5 | 5 | 5 |
| Scarlet Monastery: Library | Dungeon | 2 | 2 | 2 |
| The Drowned City | Dungeon | 8 | 8 | 7 |
| Scarlet Monastery: Armory | Dungeon | 1 | 1 | 1 |
| Razorfen Downs | Dungeon | 6 | 6 | 6 |
| Scarlet Monastery: Cathedral | Dungeon | 3 | 3 | 3 |
| Krol'dok Stronghold | Dungeon | 9 | 9 | 9 |
| Uldaman | Dungeon | 8 | 8 | 8 |
| Zul'Farrak | Dungeon | 12 | 12 | 12 |
| Alcaz Prison | Dungeon | 6 | 6 | 5 |
| Maraudon | Dungeon | 9 | 9 | 9 |
| Sunken Temple | Dungeon | 8 | 8 | 8 |
| Blackrock Depths | Dungeon | 22 | 22 | 22 |
| Dire Maul: East | Dungeon | 6 | 6 | 5 |
| Lower Blackrock Spire | Dungeon | 17 | 17 | 16 |
| Upper Blackrock Spire | Dungeon | 8 | 8 | 8 |
| Blackmaw Hold | Dungeon | 12 | 12 | 12 |
| Dire Maul: West | Dungeon | 7 | 7 | 7 |
| Dire Maul: North | Dungeon | 8 | 8 | 7 |
| Scholomance | Dungeon | 14 | 14 | 14 |
| Stratholme | Dungeon | 19 | 19 | 19 |
| The Shaper's Terrace | Dungeon | 11 | 11 | 11 |
| Molten Core | Raid | 10 | 10 | 0 |
| Onyxia's Lair | Raid | 1 | 1 | 1 |
| Blackwing Lair | Raid | 8 | 8 | 0 |
| Zul'Gurub | Raid | 10 | 10 | 0 |
| Ruins of Ahn'Qiraj | Raid | 6 | 6 | 0 |
| Ahn'Qiraj Temple | Raid | 9 | 9 | 0 |
| Naxxramas | Raid | 15 | 15 | 0 |
| **Gesamt** | **41 Instanzen** | **342** | **342** | **279** |

Die verbleibenden Beutelücken betreffen überwiegend Raids. Der erneute primäre Abgleich eines Bosses aus jedem der sieben Raids liefert jeweils null aktuelle Dropbeobachtungen; vorhandene Classic-Era-Rückfalltabellen werden dadurch nicht zu aktuellen Forever-Drops. Das bedeutet unbekannte Beute, nicht „keine Beute“. Einzelquellen und Hashes stehen in `tools/raid_loot_review.json`.

Der Guide enthält nun die vorher übersprungenen seltenen Routenbosse sowie zusätzliche belegte Seltene ohne erfundene Kartenposition: Mopes, Tunnelweb Matriarch, Sabella No-Eyes und Kroog. Spirestone Lord Magus und Spirestone Battle Lord erscheinen getrennt, je einmal mit ihrer eigenen Beute. The Butcher / The Baron und die überprüften weiteren Namenszuordnungen bleiben erhalten.

Die NPC-/Gebietsseiten-Hashes, aktiven Quellschlüssel, genaue Instanzzuordnung und positiven Item-IDs stehen in `tools/guide_supplement_facts.json`. `tools/import_guide_supplement.py --check` reproduziert die Ausgabe ohne fremden Laufzeitcode. Der integrierte Test öffnet jede aktuell gelistete Begegnung, prüft das Porträt und verhindert doppelte Item-IDs. Karten-Bossfilter dürfen diese Liste nicht ausblenden; reine Guideeinträge sind keine Navigationsziele.

Dies ist ein Quellen- und lokaler API-Abgleich. Darstellung und tatsächliche Ressourcenbelegung brauchen weiterhin den Clienttest.
