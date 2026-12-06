"""Protect exact rank spells, teacher relations and non-trainer acquisition."""
from pathlib import Path
import hashlib,json,sys,unittest
ROOT=Path(__file__).resolve().parents[1]
sys.path.insert(0,str(ROOT/'tools'))
import import_profession_ranks as ranks

class RankFacts(unittest.TestCase):
    @classmethod
    def setUpClass(cls):cls.data=json.loads(ranks.FACTS.read_text())
    def test_release_is_reproducible_without_network_or_foreign_lua_execution(self):
        manifest=json.loads(ranks.MANIFEST.read_text())
        self.assertEqual(hashlib.sha256(ranks.FACTS.read_bytes()).hexdigest(),manifest['factsSHA256'])
        self.assertEqual(ranks.build(),(ROOT/'PahnsCodex/Data/ProfessionRanks.lua').read_text())
    def test_every_profession_has_four_complete_distinct_ranks(self):
        self.assertEqual(len(self.data['professions']),12)
        seen=set()
        for prof in self.data['professions'].values():
            self.assertEqual([r['cap']for r in prof['ranks']],[75,150,225,300])
            for row in prof['ranks']:
                self.assertNotIn(row['id'],seen);seen.add(row['id'])
                refs=[s['npcID']for s in row['sourceRefs']]
                self.assertEqual(len(refs),len(set(refs)))
                self.assertTrue(refs)
                self.assertTrue(set(refs)<=set(map(int,self.data['sources'])))
    def test_exact_rank_spell_is_in_each_selected_teacher_group(self):
        for prof in self.data['professions'].values():
            for row in prof['ranks']:
                if row['method']!='trainer':continue
                for ref in row['sourceRefs']:
                    group=self.data['teacherGroups'][ref['selector']]
                    self.assertEqual(group['spellID'],row['spellID'])
                    self.assertIn(group['file'],self.data['attInputSHA256'])
    def test_secondary_expert_is_a_real_teaching_book(self):
        for prof,item,spell in [(129,16084,7924),(185,16072,3413),(356,16083,7732)]:
            row=self.data['professions'][str(prof)]['ranks'][2]
            self.assertEqual((row['method'],row['itemID'],row['spellID'],row['requiredSkill']),('book',item,spell,125))
            self.assertNotIn('selector',row['sourceRefs'][0])
    def test_artisan_secondary_uses_correct_faction_quest_instead_of_breadcrumbs(self):
        expected={129:{6624,6622},185:{6610},356:{6607}}
        for prof,quests in expected.items():
            row=self.data['professions'][str(prof)]['ranks'][3]
            self.assertEqual(row['method'],'quest')
            self.assertEqual(row['requiredSkill'],225)
            self.assertEqual({s['questID']for s in row['sourceRefs']},quests)
    def test_annora_has_dungeon_identity_without_guessed_coordinates(self):
        row=self.data['sources']['11073'];self.assertEqual(row['dungeonID'],'uldaman')
        self.assertNotIn('x',row);self.assertNotIn('y',row)
        rank=self.data['professions']['333']['ranks'][3]
        self.assertEqual(rank['sourceRefs'][0]['npcID'],11073)
        self.assertEqual(rank['requiredSkill'],225)
        self.assertEqual(rank['abilitySkillBoundary'],200)
    def test_new_zones_are_supported_by_exact_forever_map_constants(self):
        maps={row.get('mapID')for row in self.data['sources'].values()}
        self.assertTrue({2482,2521,2548}<=maps)
        self.assertTrue(all(0<=row['x']<=1 and 0<=row['y']<=1 for row in self.data['sources'].values()if 'x'in row))
    def test_unrelated_recipe_groups_never_become_rank_teachers(self):
        self.assertNotIn('COOKING_EXPERT',self.data['teacherGroups'])
        self.assertNotIn('FIRST_AID_ARTISAN',self.data['teacherGroups'])
        self.assertIn('COOKING_JOURNEYMAN',self.data['teacherGroups'])
        self.assertEqual(len(self.data['sources']),302)
if __name__=='__main__':unittest.main()
