"""Verify packed quest facts, source identity and bounded decoded-point retention."""
from pathlib import Path
import sys
import tempfile
import unittest
from lupa.lua51 import LuaRuntime

ROOT=Path(__file__).resolve().parents[1]
sys.path.insert(0,str(ROOT/'tools'))
from import_quest_data import packed_catalog, generated_catalog
from quest_point_storage import confirmed_catalog
from import_journal_data import own_table


class QuestPointStorage(unittest.TestCase):
    def setUp(self):
        self.folder=tempfile.TemporaryDirectory()
        self.addCleanup(self.folder.cleanup)
        self.path=Path(self.folder.name)/'Quests.lua'

    def load(self,data):
        self.path.write_text(packed_catalog(data))
        runtime=LuaRuntime(unpack_returned_tuples=True)
        runtime.execute('pc={}')
        load=runtime.eval('function(path)assert(loadfile(path))("PahnsCodex",pc)end')
        load(str(ROOT/'PahnsCodex/Quests/QuestPoints.lua'));load(str(self.path))
        return runtime

    def test_equal_source_coordinates_remain_independent_and_prerequisite_ids_remain_ids(self):
        point={'mapID':37,'x':.1,'y':.2,'npcID':123,'reference':True}
        data={'Quests':{1:{'starts':[point],'ends':[point],'objectives':[],'preQuestSingle':[1]},
                        2:{'starts':[dict(point)],'ends':[],'objectives':[]}}}
        runtime=self.load(data)
        self.assertTrue(runtime.eval('pc:GetQuestPoint(pc.Data.Quests[1].starts[1])==pc:GetQuestPoint(pc.Data.Quests[1].ends[1])'))
        self.assertTrue(runtime.eval('pc:GetQuestPoint(pc.Data.Quests[1].starts[1])~=pc:GetQuestPoint(pc.Data.Quests[2].starts[1])'))
        decoded=generated_catalog(self.path)
        self.assertEqual(decoded['Quests'][1]['preQuestSingle'][1],1)
        self.assertEqual(decoded['Quests'][1]['starts'][1],point)
        self.assertEqual(own_table(self.path,'PC.Data.Quests')[1]['preQuestSingle'][1],1)
        self.assertEqual(own_table(self.path,'PC.Data.Quests')[1]['starts'][1],point)

    def test_higher_precision_values_are_never_rounded(self):
        point={'mapID':37,'x':.5379999999999999,'y':.812,'source':'Exact original'}
        runtime=self.load({'Quests':{1:{'starts':[point],'ends':[],'objectives':[]}}})
        self.assertEqual(runtime.eval('pc:GetQuestPoint(pc.Data.Quests[1].starts[1]).x'),point['x'])
        self.assertEqual(generated_catalog(self.path)['Quests'][1]['starts'][1],point)

    def test_points_are_lazy_and_weak_cache_does_not_retain_old_zones(self):
        self.load({'Quests':{1:{'starts':[{'mapID':37,'x':.1,'y':.2}],'ends':[],'objectives':[]}}})
        runtime=self.load({'Quests':{1:{'starts':[{'mapID':37,'x':.1,'y':.2}],'ends':[],'objectives':[]}}})
        runtime.execute('weak=setmetatable({},{__mode="v"});weak[1]=pc:GetQuestPoint(pc.Data.Quests[1].starts[1]);collectgarbage("collect")')
        self.assertTrue(runtime.eval('weak[1]==nil'))
        self.assertEqual(runtime.eval('pc:GetQuestPoint(pc.Data.Quests[1].starts[1]).x'),.1)
        self.assertTrue(runtime.eval('pc:GetQuestPoint(0)==nil and pc:GetQuestPoint(999999)==nil'))
        self.assertEqual(runtime.eval('pc.Data.QuestStarterIndex[37][1]'),1)

    def test_shipping_filter_keeps_actual_observations_and_metadata_without_reference_positions(self):
        actual={'mapID':37,'x':.1,'y':.2}
        reference={'mapID':47,'x':.3,'y':.4,'reference':True}
        source={'Quests':{1:{'name':'Known metadata','coverage':'reference','starts':[reference],
                             'ends':[],'objectives':[]},
                          2:{'coverage':'observed','starts':[],'ends':[],
                             'objectives':[{'points':[actual,reference]}]}}}
        shipped=confirmed_catalog(source)
        self.assertEqual(shipped['Quests'][1]['name'],'Known metadata')
        self.assertEqual(shipped['Quests'][1]['starts'],{})
        self.assertEqual(shipped['Quests'][1]['referenceStarts'],{1:reference})
        self.assertTrue(shipped['Quests'][1]['referenceStarts'][1]['reference'])
        self.assertEqual(shipped['Quests'][2]['objectives'][0]['points'],{1:actual})
        self.assertEqual(source['Quests'][1]['starts'],[reference])
        self.assertEqual(shipped['QuestCatalog']['unconfirmedPointReferencesExcluded'],2)

    def test_overview_references_roundtrip_without_becoming_confirmed_targets(self):
        start={'mapID':1429,'x':.1,'y':.2,'npcID':197,'reference':True}
        end={'mapID':1436,'x':.3,'y':.4,'npcID':234,'reference':True}
        data=confirmed_catalog({'Quests':{1:{'coverage':'reference','starts':[start],'ends':[end],'objectives':[]}}})
        runtime=self.load(data)
        self.assertEqual(runtime.eval('#pc.Data.Quests[1].starts'),0)
        self.assertEqual(runtime.eval('#pc.Data.Quests[1].ends'),0)
        self.assertEqual(runtime.eval('pc:GetQuestPoint(pc.Data.Quests[1].referenceStarts[1]).npcID'),197)
        self.assertTrue(runtime.eval('pc:GetQuestPoint(pc.Data.Quests[1].referenceEnds[1]).reference'))
        self.assertIsNone(runtime.eval('pc:GetQuestPoint(pc.Data.Quests[1].referenceEnds[1]).confirmed'))
        self.assertEqual(runtime.eval('pc.Data.QuestOverviewStarterIndex[1429][1]'),1)
        self.assertIsNone(runtime.eval('pc.Data.QuestStarterIndex[1429]'))
        decoded=generated_catalog(self.path)
        self.assertEqual(decoded['Quests'][1]['referenceStarts'][1],start)
        self.assertEqual(decoded['Quests'][1]['referenceEnds'][1],end)


if __name__=='__main__':unittest.main()
