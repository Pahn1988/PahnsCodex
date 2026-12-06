# Guide-Abgleich — Beta 20, 30. November 2026

Alle 34 Dungeons und sieben Raids des unterstützten Katalogs sind enthalten. Die Zeilenanzahl bezieht sich auf unterschiedliche Bossnamen/Etagen nach Zusammenführen der Routenvarianten; sie ist keine Zahl nativer Encounter-IDs. Die Laufzeit fasst mehrfach vorkommende Encounter beziehungsweise eindeutige NPCs zusätzlich zusammen.

„Statisches Porträt“ bedeutet eine exakte aktuelle Forever-NPC-/Modellbeobachtung. „Beobachtete Beute“ bedeutet mindestens einen positiv beobachteten spezifischen Normalmodus-Drop; dies behauptet keine vollständige Lootliste. Exakt passende native Journaldaten können weitere Porträts oder Items ergänzen. Unbestätigte Tabellen werden nicht als Ersatz angeboten.

| Instanz | Kategorie | Geprüfte Zeilen | Statisches Porträt | Mit beobachteter Beute |
| --- | --- | ---: | ---: | ---: |
| Ragefire Chasm | Dungeon | 4 | 0 | 0 |
| The Hall of Thanes | Dungeon | 4 | 4 | 4 |
| Ruins of Lordaeron | Dungeon | 7 | 7 | 7 |
| Deadmines | Dungeon | 8 | 8 | 8 |
| Wailing Caverns | Dungeon | 8 | 8 | 8 |
| Shadowfang Keep | Dungeon | 8 | 8 | 8 |
| Excavation Site: Wetlands | Dungeon | 4 | 4 | 4 |
| Blackfathom Deeps | Dungeon | 8 | 6 | 6 |
| Stormwind Stockade | Dungeon | 5 | 5 | 5 |
| City of Dalaran | Dungeon | 8 | 8 | 8 |
| Razorfen Kraul | Dungeon | 6 | 6 | 6 |
| Gnomeregan | Dungeon | 5 | 5 | 5 |
| Scarlet Monastery: Graveyard | Dungeon | 2 | 2 | 2 |
| Scarlet Monastery: Library | Dungeon | 2 | 2 | 2 |
| The Drowned City | Dungeon | 6 | 6 | 5 |
| Scarlet Monastery: Armory | Dungeon | 1 | 1 | 1 |
| Razorfen Downs | Dungeon | 6 | 6 | 6 |
| Scarlet Monastery: Cathedral | Dungeon | 3 | 3 | 3 |
| Krol'dok Stronghold | Dungeon | 8 | 8 | 8 |
| Uldaman | Dungeon | 8 | 8 | 8 |
| Zul'Farrak | Dungeon | 9 | 9 | 9 |
| Alcaz Prison | Dungeon | 6 | 6 | 5 |
| Maraudon | Dungeon | 8 | 0 | 0 |
| Sunken Temple | Dungeon | 8 | 7 | 6 |
| Blackrock Depths | Dungeon | 21 | 21 | 19 |
| Dire Maul: East | Dungeon | 6 | 1 | 0 |
| Lower Blackrock Spire | Dungeon | 10 | 8 | 7 |
| Upper Blackrock Spire | Dungeon | 7 | 5 | 5 |
| Blackmaw Hold | Dungeon | 7 | 7 | 7 |
| Dire Maul: West | Dungeon | 7 | 1 | 1 |
| Dire Maul: North | Dungeon | 8 | 1 | 0 |
| Scholomance | Dungeon | 14 | 1 | 1 |
| Stratholme | Dungeon | 19 | 2 | 2 |
| The Shaper's Terrace | Dungeon | 11 | 11 | 11 |
| Molten Core | Raid | 10 | 8 | 0 |
| Onyxia's Lair | Raid | 1 | 1 | 0 |
| Blackwing Lair | Raid | 8 | 7 | 0 |
| Zul'Gurub | Raid | 10 | 8 | 0 |
| Ruins of Ahn'Qiraj | Raid | 6 | 5 | 0 |
| Ahn'Qiraj Temple | Raid | 9 | 8 | 0 |
| Naxxramas | Raid | 15 | 14 | 0 |
| **Gesamt** | **41 Instanzen** | **311** | **236** | **177** |

Die zugrunde liegenden NPC-Fakten, einzelnen Abgleichergebnisse, Quellen-URLs und Seiten-/Datei-Hashes sind in `tools/guide_supplement_facts.json` erhalten. `tools/guide_supplement_manifest.json` sichert den geprüften Snapshot; `python3 tools/import_guide_supplement.py --check` prüft die reproduzierbare Ausgabe.

The Butcher / The Baron: Ruins of Lordaeron, Begegnung 3355, NPC 250660, Modell 144188. Die Ergänzung verwendet dessen spezifisch beobachtete Forever-Drops; Classic-Era-Tabellen und nur kommentierte/inaktive ATT-Lootbestände sind ausgeschlossen. Weitere überprüfte Aliaszuordnungen sind Infurnus / Magmatus und Mana Elemental / Arcanic Enigma. Gruppenkämpfe verwenden ein tatsächlich zugeordnetes Mitglied als repräsentatives Porträt, ohne die Gruppe zur einzelnen NPC-Identität umzudeuten.

Alle aktuell gelisteten Bosse werden zusätzlich im integrierten lokalen Test geöffnet; ihre gerenderte Beute enthält keine doppelten Item-IDs oder unbestätigten Referenzeinträge. Die Prüfung ist kein Sichttest im Spiel. Fehlende statische Porträts und Beutelisten bleiben ausdrücklich offen.
