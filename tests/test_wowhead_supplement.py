"""The bounded public database supplement must preserve identities and gaps."""
from pathlib import Path
import json
import sys
import unittest

ROOT=Path(__file__).resolve().parents[1]
sys.path.insert(0,str(ROOT/'tools'))
import import_wowhead_supplement as supplement


class WowheadSupplement(unittest.TestCase):
    def test_exact_page_type_id_and_game_flavor(self):
        text='var g_pageInfo = {"type":5,"typeId":99,"name":"Quest"}; https://www.wowhead.com/forever/quest=99 WH.Gatherer.addData(5, 16, {"99":{"name_enus":"Quest"}});'
        self.assertEqual(supplement.identity(text,'quest',99),'Quest')
        for kind,identifier in [('npc',99),('quest',98)]:
            with self.assertRaises(ValueError):supplement.identity(text,kind,identifier)
        with self.assertRaises(ValueError):supplement.identity(text.replace('/forever/','/classic/'),'quest',99)
        with self.assertRaises(ValueError):supplement.identity(text.replace('addData(5, 16,','addData(5, 3,'),'quest',99)

    def test_source_lists_accept_multiline_layout_without_execution(self):
        text="new Listview({\n template: 'npc',\n id: 'sold-by', data: [{\"id\":123}] });"
        self.assertEqual(supplement.listview(text,'sold-by'),[{'id':123}])
        self.assertEqual(supplement.listview(text,'dropped-by'),[])
        with self.assertRaises(ValueError):supplement.listview(text.replace('[{"id":123}]','[evil()]'),'sold-by')

    def test_only_valid_normalized_coordinates_are_emitted(self):
        points=supplement.positions([[25,75],[25,75],[-1,-1],[True,3],[float('nan'),1],['',1]],2548,'source')
        self.assertEqual(len(points),1)
        self.assertEqual((points[0]['x'],points[0]['y']),(.25,.75))
        self.assertTrue(points[0]['reference'])
        self.assertEqual(supplement.positions([[1,2]],True,'source'),[])

    def test_removed_rows_and_legacy_fallback_are_not_current_sources(self):
        self.assertTrue(supplement.current({'envChange':{'status':'new'}}))
        self.assertFalse(supplement.current({'classicEra':1}))
        self.assertFalse(supplement.current({'envChange':{'status':'removed'}}))
        self.assertEqual(supplement.change_state({'envChange':{'status':'updated','before':{'text':'foreign prose'}}}),{'envChange':{'status':'updated'}})

    def test_snapshot_reproduces_shipped_data_and_stated_new_zone_points(self):
        output,catalog=supplement.build()
        self.assertEqual(output,supplement.OUTPUT.read_text())
        self.assertGreaterEqual(catalog['stats']['quests'],13)
        self.assertGreaterEqual(catalog['stats']['recipeSources'],37)
        facts=json.loads(supplement.FACTS.read_text())
        point_sets=facts['npc-255770']['maps']['16591']
        self.assertEqual(point_sets[0]['uiMapId'],2548)
        self.assertGreater(len(point_sets[0]['coords']),20)
        for spell in (2671,7636,8366,8368,8778,9942):
            self.assertIn(f'spell-{spell}',facts)
            self.assertNotIn(f'spell-{spell}',catalog['pages'])
        self.assertFalse(catalog['verifiedInClient'])
        self.assertFalse(catalog['complete'])

    def test_identity_mismatch_prevents_cross_quest_and_cross_recipe_imports(self):
        page={'kind':'quest','id':93225,'name':'Wrong quest','requirements':[],'maps':{}}
        with self.assertRaises(ValueError):supplement.compile_facts({'quest-93225':page},{'approvedQuestFrames':{}},{93225:{'name':'Carved Centaur Totems'}},{}, {})


if __name__=='__main__':unittest.main()
