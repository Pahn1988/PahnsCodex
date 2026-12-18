"""Verify every instance is audited and guide additions have positive evidence."""
from pathlib import Path
import hashlib
import json
import sys
import unittest

ROOT=Path(__file__).resolve().parents[1]
sys.path.insert(0,str(ROOT/'tools'))
import import_guide_supplement as guide
from import_journal_data import own_table


class ConfirmedGuide(unittest.TestCase):
    def setUp(self):
        self.facts=json.loads((ROOT/'tools/guide_supplement_facts.json').read_text())
        self.file_hashes=dict(self.facts['attFiles'])
        self.file_hashes.update({key:row['sha256']for key,row in self.facts.get('additionalLootFiles',{}).items()})

    def test_every_dungeon_and_raid_has_an_explicit_audit_result(self):
        source=own_table(ROOT/'PahnsCodex/Data/Dungeons.lua','PC.DungeonData')
        expected={d['id']for d in source['dungeons'].values()}
        self.assertEqual(len(expected),43)
        self.assertEqual({r['dungeon']for r in self.facts['audit']} | set(self.facts['instances']),expected)
        for row in self.facts['audit']:
            self.assertIsInstance(row['confirmedPortrait'],bool)
            self.assertGreaterEqual(row['confirmedLootItems'],0)

    def test_the_butcher_alias_has_current_portrait_and_positive_forever_drops(self):
        row=self.facts['bosses']['ruinsoflordaeron']['ruinsoflordaeron:1:2']
        self.assertEqual(row['creatureID'],250660)
        self.assertEqual(row['sourceEncounterID'],3355)
        self.assertEqual(self.facts['npcs']['250660']['displayID'],144188)
        self.assertTrue({271204,271205,271206}.issubset(row['itemIDs']))
        self.assertFalse(row['reference'])

    def test_no_item_is_guessed_from_a_classic_or_disabled_source(self):
        for rows in self.facts['bosses'].values():
            for row in rows.values():
                observed={item for npc in row['memberCreatureIDs']if str(npc)in self.facts['npcs']
                          for item in self.facts['npcs'][str(npc)]['itemIDs']}
                for key in row.get('sourceEvidenceKeys',[]):
                    source=self.facts['activeSources'][key]
                    self.assertTrue(source['activeForever'])
                    self.assertEqual(source['fileSHA256'],self.file_hashes[source['file']])
                    observed.update(source['itemIDs'])
                self.assertTrue(set(row['itemIDs'])<=observed)
                self.assertEqual(row['itemIDs'],sorted(set(row['itemIDs'])))
                if row.get('portraitCreatureID')is not None:self.assertIn(row['portraitCreatureID'],row['memberCreatureIDs'])
        self.assertEqual(self.facts['npcs']['12118']['itemIDs'],[])

    def test_every_audited_route_boss_has_a_current_portrait_and_extras_have_no_guessed_position(self):
        self.assertTrue(all(r['confirmedPortrait']for r in self.facts['audit']))
        self.assertEqual(len(self.facts['audit']),344)
        for dungeon,rows in self.facts['extraBosses'].items():
            seen=set()
            for row in rows:
                self.assertNotIn(row['creatureID'],seen)
                seen.add(row['creatureID'])
                self.assertNotIn('x',row)
                self.assertNotIn('floorID',row)
                self.assertTrue(self.facts['bosses'][dungeon][row['id']]['confirmed'])
        blackmaw={r['creatureID']for r in self.facts['extraBosses']['blackmawhold']}
        self.assertTrue({247412,250034,269151}<=blackmaw)

    def test_drowned_city_main_creature_and_missing_rare_use_current_model_and_drop_evidence(self):
        group=self.facts['bosses']['drownedcity']['drownedcity:1:7']
        self.assertEqual(group['portraitCreatureID'],260202)
        self.assertEqual(group['memberCreatureIDs'],[260202,260213,268478])
        self.assertTrue({274606,274607,274614}<=set(group['itemIDs']))
        rare=self.facts['bosses']['drownedcity']['guide:npc:264172']
        self.assertEqual(rare['memberCreatureIDs'],[264172])
        self.assertEqual(rare['itemIDs'],[271718,286658,286662])
        for npc,display in [(260202,142245),(264172,144022)]:
            row=self.facts['npcs'][str(npc)]
            self.assertEqual(row['displayID'],display)
            self.assertEqual(row['itemIDs'],[],'Model evidence alone is not drop evidence')
            source=self.facts['modelSources'][row['modelSourceKey']]
            self.assertEqual(source['version'],'v3.2.0-fix7')
            self.assertEqual(len(source['dataSHA256']),64)

    def test_release_is_reproducible_without_fetching_or_executing_foreign_code(self):
        self.assertEqual(guide.build(),(ROOT/'PahnsCodex/Data/GuideSupplement.lua').read_text())
        manifest=json.loads((ROOT/'tools/guide_supplement_manifest.json').read_text())
        self.assertEqual(manifest['factsSHA256'],hashlib.sha256((ROOT/'tools/guide_supplement_facts.json').read_bytes()).hexdigest())

    def test_explicitly_unconfirmed_drops_are_withheld_without_positive_npc_observation(self):
        cases=[('blackrockdepths',2,11768),('blackrockdepths',14,11743),
               ('lowerblackrock',4,13175),('lowerblackrock',15,13148),
               ('upperblackrock',5,12588),
               ('scholomance',2,14543),('scholomance',14,13950)]
        for dungeon,index,item in cases:
            row=self.facts['bosses'][dungeon][f'{dungeon}:1:{index}']
            self.assertNotIn(item,row['itemIDs'])
            sources=[self.facts['activeSources'][key] for key in row['sourceEvidenceKeys']]
            self.assertTrue(any(item in source.get('unconfirmedItemIDs',[]) for source in sources))
        for rows in self.facts['bosses'].values():
            for row in rows.values():
                observed={item for npc in row['memberCreatureIDs'] for item in self.facts['npcs'].get(str(npc),{}).get('itemIDs',[])}
                candidates=set()
                for key in row.get('sourceEvidenceKeys',[]):
                    source=self.facts['activeSources'][key]
                    candidates.update(set(source['itemIDs'])-set(source.get('unconfirmedItemIDs',[])))
                self.assertTrue(set(row['itemIDs'])<=observed|candidates)

    def test_ring_of_law_includes_theldrens_exact_existing_source(self):
        row=self.facts['bosses']['blackrockdepths']['blackrockdepths:1:7']
        self.assertIn(16059,row['memberCreatureIDs'])
        self.assertIn('ATT:blackrock depths.lua:n:16059',row['sourceEvidenceKeys'])
        self.assertTrue({22305,22317,22318,22330}<=set(row['itemIDs']))

    def test_current_onyxia_and_skinning_updates_keep_their_source_conditions(self):
        onyxia=self.facts['bosses']['onyxia']['onyxia:1:1']['itemIDs']
        self.assertNotIn(18705,onyxia)
        self.assertTrue({279031,279032,279033}<=set(onyxia))
        self.assertFalse({16900,16908,16914,16921,16929,16939,16947,16955,16963}&set(onyxia))
        beast=self.facts['bosses']['upperblackrock']['upperblackrock:1:6']
        self.assertIn(12731,beast['itemIDs'])
        self.assertEqual(beast['itemRequirements']['12731'],{'professionID':393,'requiredSkill':315,'method':'skinning'})

    def test_new_raids_use_current_instance_and_specific_loot_facts_without_map_positions(self):
        for key,game_map,count in [('barrowdeeps',3052,9),('hyjalsummit',2981,13)]:
            instance=self.facts['instances'][key]
            self.assertEqual(instance['instanceID'],game_map)
            self.assertTrue(instance['raid'])
            self.assertEqual(instance['floorIDs'],[])
            self.assertEqual(instance['entrances'],[])
            self.assertEqual(len(self.facts['bosses'][key]),count)
            for row in self.facts['bosses'][key].values():
                self.assertFalse(row['completeLootCatalog'])
                self.assertTrue(row['itemIDs'])
                for evidence in row['sourceEvidenceKeys']:
                    self.assertEqual(self.facts['activeSources'][evidence]['instanceID'],game_map)

    def test_individual_dragons_and_illucia_have_their_own_identity_and_loot(self):
        cases=[('sunkentemple',3,5721),('sunkentemple',4,5720),
               ('sunkentemple',5,5719),('sunkentemple',6,5722),('scholomance',13,10502)]
        for dungeon,index,npc in cases:
            row=self.facts['bosses'][dungeon][f'{dungeon}:1:{index}']
            self.assertEqual(row['memberCreatureIDs'],[npc])
            self.assertEqual(row['creatureID'],npc)
            self.assertEqual(row['portraitCreatureID'],npc)
            self.assertEqual(row['name'].casefold(),self.facts['npcs'][str(npc)]['name'].casefold())
        for index,npc in [(3,5721),(4,5720),(5,5719),(6,5722)]:
            row=self.facts['bosses']['sunkentemple'][f'sunkentemple:1:{index}']
            self.assertEqual(row['itemIDs'],self.facts['npcs'][str(npc)]['itemIDs'])
        for rows in self.facts['bosses'].values():
            for row in rows.values():
                keys=row['sourceEvidenceKeys']
                self.assertEqual(len(keys),len(set(k.replace(':n:COMMON_BOSS_DROPS',':shared:COMMON_BOSS_DROPS') for k in keys)))

    def test_current_wowhead_drops_resolve_conflicting_raid_assignments(self):
        barrow=self.facts['bosses']['barrowdeeps'];hyjal=self.facts['bosses']['hyjalsummit']
        self.assertTrue({278663,279494}<=set(barrow['guide:n:259907']['itemIDs']))
        self.assertIn(278927,barrow['guide:n:259866']['itemIDs'])
        self.assertTrue({278259,278269,278539}<=set(hyjal['guide:e:3339']['itemIDs']))
        self.assertIn(250081,hyjal['guide:e:3339']['memberCreatureIDs'])
        self.assertFalse({278259,278269}&set(hyjal['guide:e:3347']['itemIDs']))
        self.assertIn(278474,hyjal['guide:e:3346']['itemIDs'])
        self.assertNotIn(278474,hyjal['guide:e:3348']['itemIDs'])
        for dungeon,boss,item in [('hyjalsummit','guide:e:3340',278547),('hyjalsummit','guide:e:3344',278216)]:
            self.assertIn(item,self.facts['bosses'][dungeon][boss]['itemIDs'])
        self.assertEqual([k for k,r in hyjal.items() if 278441 in r['itemIDs']],['guide:e:3348'])
        self.assertTrue({266151,278444,278448,278476}<=set(hyjal['guide:e:3348']['itemIDs']))
        self.assertTrue({278486,280209,280211,280212,280603}<=set(hyjal['guide:e:3349']['itemIDs']))
        for key,count in [('barrowdeeps',95),('hyjalsummit',229)]:
            self.assertEqual(len({i for r in self.facts['bosses'][key].values()for i in r['itemIDs']}),count)
            self.assertFalse(any({266152,276786}&set(r['itemIDs']) for r in self.facts['bosses'][key].values()))
        self.assertEqual([k for k,r in hyjal.items() if 279487 in r['itemIDs']],['guide:e:3341'])
        self.assertFalse(any(275985 in r['itemIDs'] for r in barrow.values()))
        self.assertIn(278959,barrow['guide:n:259904']['itemIDs'])
        self.assertTrue({278667,278928,278929,278930,278932,279495}<=set(barrow['guide:n:259866']['itemIDs']))
        council=hyjal['guide:e:3347']
        self.assertTrue({250083,250085}<=set(council['memberCreatureIDs']))
        self.assertIn(250080,hyjal['guide:e:3339']['memberCreatureIDs'])
        self.assertNotIn(250080,council['memberCreatureIDs'])
        for item,npc in [(278407,250085),(279488,250083)]:
            self.assertIn(item,council['itemIDs'])
            source=self.facts['activeSources'][f'WowheadForever:hyjalsummit:item:{item}']
            self.assertEqual(source['memberCreatureIDs'],[npc])
        self.assertTrue({280207,278481,279482,291869,278427}<=set(hyjal['guide:e:3349']['itemIDs']))

    def test_barrow_encounters_and_shapers_terrace_hotfix(self):
        rows=self.facts['bosses']['barrowdeeps']
        for encounter,npc,display,count in [(3485,259905,105317,13),(3487,259911,142070,10),
                                             (3490,259912,142071,9),(3488,259913,144614,8)]:
            row=rows[f'guide:e:{encounter}']
            self.assertEqual(row['portraitCreatureID'],npc)
            self.assertEqual(self.facts['npcs'][str(npc)]['displayID'],display)
            self.assertEqual(len(row['itemIDs']),count)
        self.assertEqual(rows['guide:e:3485']['memberCreatureIDs'],[259905,259906])
        self.assertTrue({278966,278968}<=set(rows['guide:e:3485']['itemIDs']))
        self.assertTrue({278665,278971,279499}<=set(rows['guide:e:3487']['itemIDs']))
        self.assertIn(269027,rows['guide:e:3490']['itemIDs'])
        self.assertIn(278985,rows['guide:e:3488']['itemIDs'])
        self.assertTrue({279034,279035,279036}<=set(rows['guide:e:3485']['itemIDs']))
        self.assertTrue({279037,279038,279039}<=set(rows['guide:e:3490']['itemIDs']))
        terrace=self.facts['bosses']['shapersterrace']
        self.assertEqual(len(terrace),11)
        real={'Cinder','Bolt','Snowtalon','Vitrix'}
        for item,expected in [(226404,real),(274964,real|{'King Op'})]:
            self.assertEqual({row['name'] for row in terrace.values() if item in row['itemIDs']},expected)

    def test_mor_grayhoof_has_specific_gear_and_formula(self):
        row=self.facts['bosses']['lowerblackrock']['guide:npc:16080']
        self.assertEqual(row['memberCreatureIDs'],[16080])
        self.assertEqual(self.facts['npcs']['16080']['displayID'],15997)
        self.assertEqual(row['itemIDs'],[22306,22319,22322,22325,22398,249519])


if __name__=='__main__':unittest.main()
