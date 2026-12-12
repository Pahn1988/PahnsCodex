"""Native art associations, exact creature identity and inert import regressions."""
import importlib.util
from pathlib import Path
import sys
import unittest

ROOT=Path(__file__).resolve().parents[1]
SPEC=importlib.util.spec_from_file_location('guide_art_importer',ROOT/'tools/import_guide_art.py')
IMPORTER=importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(IMPORTER)


def sql(body):
    columns=('Entry','Name','SubName','MinLevel','MaxLevel','ModelId1','ModelId2','ModelId3','ModelId4')
    return ('CREATE TABLE `creature_template` (\n'+''.join('`'+name+'` text,\n' for name in columns)+
        ') ENGINE=MyISAM;\nINSERT INTO `creature_template` VALUES '+body+';')


class NativeGuideArtTests(unittest.TestCase):
    def test_sql_is_inert_and_preserves_quoted_names(self):
        records,columns,indexes=IMPORTER.creature_displays(sql("(1,'O\\'Brien','',1,2,30,0,0,0),(2,'A''B','',1,2,31,31,0,0)"))
        self.assertEqual(records[1]['name'],"O'Brien")
        self.assertEqual(records[2]['name'],"A'B")
        self.assertEqual(records[2]['displayIDs'],[31])
        self.assertEqual(indexes['ModelId1'],5)
        with self.assertRaises(ValueError):
            IMPORTER.creature_displays(sql("(1,'A','',1,2,30,0,0,0),(1,'B','',1,2,31,0,0,0)"))

    def test_exact_npc_and_name_required_for_display(self):
        creatures={1:{'name':'Exact Boss','displayID':301,'displayIDs':[301]},
            2:{'name':'Different NPC','displayID':302,'displayIDs':[302]},
            3:{'name':'Changing Boss','displayID':303,'displayIDs':[303,304]}}
        journal={'d':{'a':{'creatureID':1,'name':' exact  BOSS '},
            'b':{'creatureID':2,'name':'Aggregate encounter'},
            'c':{'creatureID':3,'name':'Changing Boss'},
            'd':{'creatureID':99,'name':'Missing Boss'}}}
        output,stats=IMPORTER.build_bosses(journal,creatures)
        self.assertEqual(set(output),{1,3})
        self.assertEqual(output[1]['displayID'],301)
        self.assertEqual(output[3]['displayID'],303)
        self.assertEqual(output[3]['displayIDs'],[303,304])
        self.assertTrue(output[3]['appearanceVariant'])
        self.assertEqual(stats['nameRejectedNPCs'],[2])
        self.assertEqual(stats['multipleDisplayNPCs'],[3])
        self.assertEqual(stats['missingNPCs'],[99])

    def test_explicit_spawn_relations_do_not_promote_world_spawns(self):
        source=('CREATE TABLE `creature` (\n`guid` int,\n`id` int,\n`map` int\n) ENGINE=MyISAM;'
            'INSERT INTO `creature` VALUES (10,1,509),(11,1,1),(12,2,0),(13,3,533);')
        self.assertEqual(IMPORTER.creature_spawns(source),{1:{509},3:{533}})
        with self.assertRaises(ValueError):IMPORTER.creature_spawns('')
        with self.assertRaises(ValueError):IMPORTER.creature_spawns(source.replace('(13,3,533)','(13,3)'))

    def test_route_portraits_need_exact_unique_same_instance_identity(self):
        creatures={1:{'name':'Boss A','displayID':301,'displayIDs':[301]},
            2:{'name':'Boss B','displayID':302,'displayIDs':[302]},
            3:{'name':'Ambiguous','displayID':303,'displayIDs':[303]},
            4:{'name':'Ambiguous','displayID':304,'displayIDs':[304]}}
        stops={1:{'id':'good','name':'Boss A','kind':'boss'},
            2:{'id':'wrong-map','name':'Boss B','kind':'rare'},
            3:{'id':'ambiguous','name':'Ambiguous','kind':'optional'},
            4:{'id':'new-identity','name':'Boss A','kind':'boss'},
            5:{'id':'different-name','name':'Boss A and friends','kind':'boss'},
            6:{'id':'not-boss','name':'Boss A','kind':'route'}}
        data={'dungeons':{1:{'id':'one','instanceID':509,'routes':{1:{'stops':stops}}}}}
        journal={'one':{'new-identity':{'creatureID':999}}}
        routes,extra,count=IMPORTER.build_route_bosses(data,journal,creatures,
            {1:{509},2:{533},3:{509},4:{509}},{})
        self.assertEqual(set(routes['one']),{'good'})
        self.assertEqual(set(extra),{1})
        self.assertEqual(count,1)
        self.assertEqual(routes['one']['good']['creatureID'],1)
        self.assertEqual(routes['one']['good']['displayID'],301)
        self.assertEqual(routes['one']['good']['instanceID'],509)
        self.assertTrue(routes['one']['good']['reference'])
        self.assertEqual(journal,{'one':{'new-identity':{'creatureID':999}}})

    def test_scripted_original_boss_is_historical_not_a_custom_identity(self):
        creatures={1:{'name':'Scripted Boss','displayID':301,'displayIDs':[301]},
            2:{'name':'Ambiguous','displayID':302,'displayIDs':[302]},
            3:{'name':'Ambiguous','displayID':303,'displayIDs':[303]}}
        def dungeon(key,instance):
            return {'id':key,'instanceID':instance,'routes':{1:{'stops':{
                1:{'id':key+':boss','name':'Scripted Boss','kind':'boss'},
                2:{'id':key+':ambiguous','name':'Ambiguous','kind':'boss'}}}}}
        data={'dungeons':{1:dungeon('classic',409),2:dungeon('new',2959)}}
        routes,extra,count=IMPORTER.build_route_bosses(data,{},creatures,{}, {}, {'classic'})
        self.assertEqual(set(routes),{'classic'})
        self.assertEqual(set(routes['classic']),{'classic:boss'})
        row=routes['classic']['classic:boss']
        self.assertEqual(row['creatureID'],1)
        self.assertEqual(row['displayID'],301)
        self.assertEqual(row['matchedBy'],'exact-unique-classic-template-name')
        self.assertIn('unverified',row['referenceFlavor'])
        self.assertEqual(count,1)

    def test_artwork_crop_preserves_actual_aspect(self):
        for width,height in [(256,128),(128,128),(512,64)]:
            left,right,top,bottom=IMPORTER.art_crop(width,height)
            self.assertTrue(0<=left<right<=1)
            self.assertTrue(0<=top<bottom<=1)
            self.assertAlmostEqual(width*(right-left)/(height*(bottom-top)),174/96)
        with self.assertRaises(ValueError):IMPORTER.art_crop(0,128)

    def test_custom_card_references_only_its_real_first_floor(self):
        data={'dungeons':{1:{'id':'new','floorIDs':{1:501,2:502}}},
            'floors':{501:{'tiles':{1:{1:10}}},502:{'tiles':{1:{1:11}}}}}
        result,stats=IMPORTER.build_instances(data,{'instances':{},'assets':{}})
        self.assertEqual(result['new']['mapFloorID'],501)
        self.assertNotIn('texture',result['new'])
        self.assertEqual(stats['originalMapThumbnails'],1)
        data['floors']={}
        with self.assertRaises(ValueError):IMPORTER.build_instances(data,{'instances':{},'assets':{}})

    def test_generated_catalogue_covers_real_instances_without_images(self):
        art=IMPORTER.own_table(ROOT/'PahnsCodex/Data/GuideArt.lua','PC.Data.GuideArt')
        data=IMPORTER.own_table(ROOT/'PahnsCodex/Data/Dungeons.lua','PC.DungeonData')
        dungeons={row['id']:row for row in data['dungeons'].values()}
        self.assertEqual(set(art['instances']) | {'hyjalsummit','barrowdeeps'},set(dungeons))
        self.assertEqual(art['stats']['instances'],41)
        self.assertEqual(art['stats']['nativeScenicCards'],32)
        self.assertEqual(art['stats']['originalMapThumbnails'],9)
        for key,entry in art['instances'].items():
            if entry.get('mapFloorID'):
                self.assertEqual(entry['mapFloorID'],dungeons[key]['floorIDs'][1])
                self.assertTrue(data['floors'][entry['mapFloorID']]['tiles'])
            else:
                self.assertTrue(entry['texture'].startswith('Interface\\LFGFrame\\'))
                self.assertTrue(all(0<=value<=1 for value in entry['texCoord'].values()))

    def test_ragefire_creature_ids_are_not_display_ids(self):
        art=IMPORTER.own_table(ROOT/'PahnsCodex/Data/GuideArt.lua','PC.Data.GuideArt')
        for npc,display in {11517:11611,11518:11429,11519:2007,11520:7970}.items():
            self.assertEqual(art['bosses'][npc]['displayID'],display)
            self.assertTrue(art['bosses'][npc]['reference'])
        journal=IMPORTER.own_table(ROOT/'tools/reference_journal.lua','PC.Data.JournalBosses')
        references={(row['creatureID'],IMPORTER.normal_name(row['name']))
            for bosses in journal.values() for row in bosses.values() if row.get('creatureID')}
        references.update((row['creatureID'],IMPORTER.normal_name(row['name']))
            for bosses in art.get('routeBosses',{}).values() for row in bosses.values())
        self.assertGreaterEqual(len(art['bosses']),230)
        for npc,row in art['bosses'].items():
            self.assertIn((npc,IMPORTER.normal_name(row['name'])),references)
            self.assertGreater(row['displayID'],0)

    def test_independent_portraits_do_not_require_or_invent_loot_records(self):
        art=IMPORTER.own_table(ROOT/'PahnsCodex/Data/GuideArt.lua','PC.Data.GuideArt')
        journal=IMPORTER.own_table(ROOT/'tools/reference_journal.lua','PC.Data.JournalBosses')
        for route in ('ruinsofahnqiraj:1:2','ruinsofahnqiraj:2:2'):
            portrait=art['routeBosses']['ruinsofahnqiraj'][route]
            self.assertEqual(portrait['creatureID'],15341)
            self.assertEqual(portrait['displayID'],15376)
            self.assertEqual(portrait['instanceID'],509)
            self.assertEqual(portrait['matchedBy'],'exact-route-name-and-instance-spawn')
            self.assertNotIn('itemIDs',portrait)
            self.assertNotIn(route,journal['ruinsofahnqiraj'])
        variant=art['bosses'][11120]
        self.assertEqual(variant['displayID'],10637)
        self.assertEqual(list(variant['displayIDs'].values()),[10637,10638,10639,10640])
        self.assertTrue(variant['appearanceVariant'])


if __name__=='__main__':unittest.main()
