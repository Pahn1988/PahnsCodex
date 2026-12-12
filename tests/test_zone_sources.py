"""Global source identities, coordinate frames and pooled-data isolation."""
from pathlib import Path
import hashlib,json,sys,unittest
from lupa.lua51 import LuaRuntime
ROOT=Path(__file__).resolve().parents[1]
sys.path.insert(0,str(ROOT/'tools'))
import import_zone_sources as source

class ZoneSources(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.facts=json.loads(source.FACTS.read_text());cls.manifest=json.loads(source.MANIFEST.read_text())
        cls.lua=LuaRuntime(unpack_returned_tuples=True)
        cls.lua.execute('PC={Data={},Util={}}')
        for name in ('Quests/QuestPoints.lua','Data/Quests.lua','Data/Professions.lua','Data/Wowhead.lua'):
            cls.lua.execute('assert(loadfile(...))("PahnsCodex", PC)',str(ROOT/'PahnsCodex'/name))
        cls.lua.execute('before={};for id,q in pairs(PC.Data.Quests) do before[id]=#q.starts end')
        cls.lua.execute('assert(loadfile(...))("PahnsCodex", PC)',str(ROOT/'PahnsCodex/Data/ZoneSources.lua'))
        cls.pc=cls.lua.globals().PC

    def test_exact_source_snapshot_is_reproducible(self):
        self.assertEqual(hashlib.sha256(source.FACTS.read_bytes()).hexdigest(),self.manifest['factsSHA256'])
        self.assertEqual(source.build(),(ROOT/'PahnsCodex/Data/ZoneSources.lua').read_text())

    def test_both_continents_and_every_new_zone_have_reviewed_givers(self):
        maps=set(self.manifest['giverMaps'])
        self.assertTrue(set(range(1411,1459))-{1414,1415,1430}<=maps)
        self.assertTrue({2482,2521,2548,2652}<=maps)
        self.assertGreater(self.manifest['questCount'],3400)
        self.assertGreater(self.manifest['giverNPCs'],1400)

    def test_publication_never_mutates_shared_empty_start_arrays(self):
        before=self.lua.globals().before
        for qid,quest in self.pc.Data.Quests.items():
            if str(qid)not in self.facts['quests']:
                additional=self.facts['wowhead']['questUpdates'].get(str(qid),{}).get('fields',{})
                expected=len(additional['starts']) if 'starts' in additional else before[qid]
                self.assertEqual(len(quest.starts),expected,qid)
            # This catches cross-quest pool mutation and duplicate source clouds.
            self.assertLess(len(quest.starts),25,qid)

    def test_every_new_giver_position_belongs_to_that_exact_quest(self):
        for qid,patch in self.facts['quests'].items():
            quest=self.pc.Data.Quests[int(qid)];expected=set(patch['givers'])
            self.assertGreater(len(quest.starts),0,qid)
            for point in quest.starts.values():
                point=self.pc.GetQuestPoint(self.pc,point)
                self.assertIn(point.npcID,expected,qid)
                self.assertTrue(point.confirmed)
                self.assertTrue(0<=point.x<=1 and 0<=point.y<=1)

    def test_quest_locations_and_unlocks(self):
        quests=self.pc.Data.Quests
        for qid, giver in [(92014,249234),(97009,267097),(91772,248415)]:
            self.assertEqual(len(quests[qid].starts),1)
            self.assertEqual(quests[qid].starts[1].npcID,giver)
        self.assertEqual(quests[95316].preQuestSingle[1],95380)
        self.assertEqual(set(quests[96435].preQuestGroup.values()),{95378,95379})
        self.assertEqual(quests[96265].ends[1].npcID,268606)
        self.assertEqual(quests[96266].starts[1].mapID,1452)
        self.assertEqual(quests[96266].preQuestSingle[1],96265)
        self.assertEqual(quests[96266].requiredFaction,"Alliance")
        self.assertTrue(quests[96917].availabilityUnknown)
        self.assertEqual(quests[96917].starts[1].npcID,267525)
        for qid,idx,npc,mid in [(96476,1,221832,1448),(96476,2,221587,1448),(86814,1,235892,1447)]:
            point=quests[qid].objectives[idx].points[1]
            self.assertEqual((point.npcID,point.mapID),(npc,mid))

    def test_invoker_patterns(self):
        for spell,item in [(435841,215369),(435848,215370)]:
            for npc in (3364,4168):
                self.assertIn([spell,npc,item],self.facts['recipeRelations'])

    def test_map_starter_index_contains_each_quest_once_on_its_real_maps(self):
        for mid,ids in self.pc.Data.QuestStarterIndex.items():
            values=list(ids.values());self.assertEqual(values,sorted(set(values)))
            for qid in values:
                points=[self.pc.GetQuestPoint(self.pc,p)for p in self.pc.Data.Quests[qid].starts.values()]
                self.assertIn(mid,{p.mapID for p in points})

    def test_recipe_sources_match_current_client_teaching_item_and_vendor(self):
        pairs=set()
        for spell,npc,item in self.facts['recipeRelations']:
            self.assertNotIn((spell,npc),pairs);pairs.add((spell,npc))
            recipe=self.pc.ProfessionData.recipes[spell];self.assertEqual(recipe.itemID,item)
            rows=[r for r in recipe.sources.values()if r.kind=='vendor' and r.sourceID==npc]
            self.assertEqual(len(rows),1,(spell,npc));self.assertTrue(rows[0].confirmed)
            self.assertTrue(rows[0].sourceVerified)
            vendor=self.pc.ProfessionData.sources['npc:'+str(npc)]
            self.assertNotEqual(vendor.locationReference,'ClassicReference')
            for point in vendor.locations.values():self.assertTrue(0<=point.x<=1 and 0<=point.y<=1)

    def test_confirmed_givers_are_also_indexed_for_overview_maps(self):
        for mid,ids in self.pc.Data.QuestStarterIndex.items():
            overview=list(self.pc.Data.QuestOverviewStarterIndex[mid].values())
            self.assertEqual(len(overview),len(set(overview)))
            self.assertTrue(set(ids.values())<=set(overview))

    def test_kelsey_yance_example_has_real_booty_bay_recipe_positions(self):
        pairs=[r for r in self.facts['recipeRelations']if r[1]==2664]
        items={r[2]for r in pairs}
        self.assertTrue({13940,13941,13943}<=items)
        vendor=self.pc.ProfessionData.sources['npc:2664']
        self.assertEqual(vendor.locations[1].mapID,1434)
        self.assertAlmostEqual(vendor.locations[1].x,.2823,places=3)

    def test_forever_captures_keep_exact_native_indices_and_approximation(self):
        self.assertEqual(len(self.facts['observedObjectives']),131)
        for qid,rows in self.facts['observedObjectives'].items():
            objs=[r for r in self.pc.Data.Quests[int(qid)].objectives.values()if r.observed and r.indexVerified]
            self.assertEqual({o.index for o in objs},{o['index']for o in rows})
            for obj in objs:
                for point in obj.points.values():
                    self.assertTrue(point.approximate and point.confirmed)
                    self.assertEqual(point.sourceVersion,'QuestDB-v0.2.3')

    def test_literal_reader_rejects_dynamic_ids_and_ignores_nested_metadata(self):
        body='qg=12, groups={ qg=99, i(5) }, coord={1,2,MAP.RIVERGLADES}, names="qg=44"'
        self.assertEqual(source.integer(source.field(body,'qg')),12)
        self.assertIsNone(source.integer('getNPC()'))
        self.assertEqual(source.int_array('{1,2,2}'),[1,2])
        self.assertEqual(source.int_array('{1,GetNPC()}'),[])
        self.assertEqual(len(list(source.blocks('-- q(99,{})\nq(1,{name="{",groups={i(3)}})','q'))),1)

    def test_wowhead_vendor_corrections_keep_identity_faction_and_unique_offers(self):
        expected={734:1434,2698:1424,11557:1448,12942:1422,12943:1420,253139:1443}
        for npc,mid in expected.items():
            row=self.pc.ProfessionData.sources['npc:'+str(npc)]
            self.assertEqual(row.locations[1].mapID,mid,npc)
            self.assertTrue(row.sourceVerified)
        self.assertEqual(self.pc.ProfessionData.sources['npc:251905'].name,'Zerril Softbreeze')
        for spell,npc,faction in [(19067,12942,'Alliance'),(19067,12943,'Horde')]:
            recipe=self.pc.ProfessionData.recipes[spell]
            offers=[s for s in recipe.sources.values()if s.kind=='vendor'and s.sourceID==npc]
            self.assertEqual(len(offers),1);self.assertTrue(offers[0].confirmed)
            self.assertEqual(self.pc.ProfessionData.sources['npc:'+str(npc)].faction,faction)

    def test_mooncloth_boots_have_the_exact_quest_source_and_correct_meilosh_map(self):
        recipe=self.pc.ProfessionData.recipes[19435]
        self.assertEqual(recipe.requiredSkill,290)  # Crafting rank, not the recovery-dialog condition.
        rows=[s for s in recipe.sources.values()if s.kind=='quest'and s.sourceID==6032]
        self.assertEqual(len(rows),1);self.assertTrue(rows[0].confirmed)
        self.assertEqual(self.pc.ProfessionData.sources['quest:6032'].locations[1].mapID,1448)
        for key in ('referenceStarts','referenceEnds'):
            points=self.pc.Data.Quests[6032][key]
            self.assertEqual(len(points),1);self.assertEqual(points[1].npcID,11557)
            self.assertEqual(points[1].mapID,1448)

    def test_hyjal_spawn_facts_follow_live_objective_progress_without_duplicate_pins(self):
        self.lua.execute('''
            PC.db={};PC.Util.IsPublic=function()return true end
            PC.Util.IsNumber=function(v)return type(v)=="number" and v==v and math.abs(v)<math.huge end
            PC.RegisterModule=function()end
        ''')
        self.lua.execute('assert(loadfile(...))("PahnsCodex", PC)',str(ROOT/'PahnsCodex/Quests/Quests.lua'))
        self.lua.execute('''
            local quest={id=95319,title="Secret of the Slime",isComplete=false,objectiveStates={
                {index=1,type="item",text="Fel-Slime Crystal",finished=true},
                {index=2,type="item",text="Pristine Fel-Slime Crystal",finished=false}}}
            local pins,has=PC.Quests:BuildCatalogDestinations(quest)
            assert(has and #pins==1 and pins[1].objectiveID==268990)
            assert(pins[1].mapID==2482 and pins[1].catalogSource=="Wowhead")
            quest.objectiveStates[1].finished=false
            pins=PC.Quests:BuildCatalogDestinations(quest)
            local seen={};assert(#pins>1)
            for _,p in ipairs(pins)do assert(not seen[p.id]);seen[p.id]=true end
            quest.objectiveStates[1].finished=true;quest.objectiveStates[2].finished=true
            pins,has=PC.Quests:BuildCatalogDestinations(quest)
            assert(has and #pins==0)
        ''')

if __name__=='__main__':unittest.main()
