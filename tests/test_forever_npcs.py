"""Validate primary NPC facts without executing downloaded HTML or scripts."""
from pathlib import Path
import json
import sys
import unittest

ROOT=Path(__file__).resolve().parents[1]
sys.path.insert(0,str(ROOT/'tools'))
import import_forever_npc_data as npc
from import_journal_data import own_table


def page(rows=(),count=10,model=77,name='Boss',identifier=123):
    return ('var g_pageInfo = {type: 1, typeId: '+str(identifier)+', name: "Boss"};\n'
            'WH.Gatherer.addData(1, 16, '+json.dumps({str(identifier):{'name_enus':name,'model':model}})+');\n'
            "new Listview({template: 'item', id: 'drops', _totalCount: "+str(count)+', data:'+json.dumps(list(rows))+'});')


class ForeverNPCFacts(unittest.TestCase):
    def test_exact_identity_and_model_required(self):
        row=npc.parse_page(page(),123,['Boss'])
        self.assertEqual(row['displayID'],77)
        self.assertEqual(row['creatureID'],123)
        self.assertIsNone(npc.parse_page(page(name='Different boss'),123,['Boss']))
        self.assertIsNone(npc.parse_page(page(model=True),123,['Boss']))
        with self.assertRaises(ValueError):npc.parse_page(page(identifier=999),123,['Boss'])

    def test_only_specific_observed_forever_normal_drops_are_retained(self):
        good={'id':1001,'specificDrop':True,'modes':{'1':{'count':2,'outof':10}}}
        old=dict(good,id=2002,classicEra=1)
        other_mode={'id':3003,'specificDrop':True,'modes':{'9':{'count':9,'outof':10}}}
        world=dict(good,id=4004,specificDrop=False)
        row=npc.parse_page(page([good,old,other_mode,world,good]),123,['Boss'])
        self.assertEqual(row['itemIDs'],[1001,3003])
        self.assertEqual(npc.parse_page(page([good],count=0),123,['Boss'])['itemIDs'],[])

    def test_raid_mode_needs_positive_current_observations(self):
        good={'id':3003,'specificDrop':True,'modes':{'9':{'count':9,'outof':10}}}
        legacy=dict(good,id=4004,classicEra=True)
        override={'id':5005,'specificDrop':True,'modes':{'9':{'count':-1,'outof':0,'percentOverride':50}}}
        self.assertEqual(npc.parse_page(page([good,legacy,override]),123,['Boss'])['itemIDs'],[3003])
        self.assertEqual(npc.parse_page(page([good],count=0),123,['Boss'])['itemIDs'],[])

    def test_related_npc_payload_does_not_replace_the_requested_npc(self):
        text='WH.Gatherer.addData(1, 16, {"999":{"name_enus":"Other","model":888}});\n'+page()
        self.assertEqual(npc.parse_page(text,123,['Boss'])['displayID'],77)
        self.assertIsNone(npc.parse_page(page().replace('addData(1, 16,','addData(1, 3,'),123,['Boss']))

    def test_shipped_records_retain_source_identity_and_selected_known_facts(self):
        data=own_table(ROOT/'tools/reference_forever_npcs.lua','PC.Data.ForeverNPCs')
        catalog=own_table(ROOT/'tools/reference_forever_npcs.lua','PC.Data.ForeverNPCCatalog')
        self.assertEqual(data[258905]['displayID'],144475)
        self.assertEqual(data[247032]['displayID'],130235)
        self.assertEqual(catalog['dataEnvironment'],16)
        self.assertFalse(catalog['completeLootCatalog'])
        self.assertEqual(len(data),102)
        for identifier,row in data.items():
            self.assertEqual(row['creatureID'],identifier)
            self.assertGreater(row['displayID'],0)
            self.assertIn(str(identifier),catalog['files'])
            self.assertTrue(row['sourceURL'].startswith('https://www.wowhead.com/forever/npc='))
            self.assertEqual(list(row['itemIDs'].values()),sorted(set(row['itemIDs'].values())))
        self.assertEqual(data[12118]['itemIDs'],{},'Classic-Era raid drops are not passed off as Forever observations')


if __name__=='__main__':unittest.main()
