"""Verify the client joins, including identity and evidence preservation."""
import copy
from pathlib import Path
import sys
import tempfile
import unittest
from unittest.mock import patch

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "tools"))
import import_profession_data as IMPORTER


class RequirementJoinTests(unittest.TestCase):
    def setUp(self):
        self.ranks = {item: (333, 300) for item in IMPORTER.ENCHANTS.values()}
        self.recipes = {spell: {"id": spell, "itemID": item, "professionID": 333, "requiredSkill": 320,
                               "borrowed": {"sources": "Vanilla"}, "known": False,
                               "sources": [{"kind": "vendor", "sourceID": 256732, "confirmed": True,
                                            "cost": [{"c": 3402, "n": 240}]}]}
                        for spell, item in IMPORTER.ENCHANTS.items()}

    def test_four_references_preserve_source_and_knowledge_evidence(self):
        before = copy.deepcopy(self.recipes)
        self.recipes[999] = {"id": 999, "requiredSkill": 320}
        supplement = IMPORTER.apply_requirements(self.recipes, self.ranks)
        self.assertEqual(len(supplement["requirements"]), 4)
        for spell, original in before.items():
            row = self.recipes[spell]
            self.assertEqual(row["requiredSkill"], 300)
            self.assertEqual(row["sources"], original["sources"])
            self.assertEqual(row["borrowed"], original["borrowed"])
            self.assertIs(row["known"], False)
            self.assertEqual(row["requiredSkillProvenance"]["previousRequiredSkill"], 320)
            self.assertIs(row["requiredSkillProvenance"]["reference"], True)
        self.assertEqual(self.recipes[999], {"id": 999, "requiredSkill": 320})
        # Applying the same pinned snapshot is deterministic and idempotent.
        after = copy.deepcopy(self.recipes)
        IMPORTER.apply_requirements(self.recipes, self.ranks)
        self.assertEqual(self.recipes, after)

    def test_wrong_item_rejects_the_whole_join(self):
        self.recipes[1220624]["itemID"] = 999999
        before = copy.deepcopy(self.recipes)
        with self.assertRaisesRegex(ValueError, "identity"):
            IMPORTER.apply_requirements(self.recipes, self.ranks)
        self.assertEqual(self.recipes, before)

    def test_wrong_profession_rejects_the_whole_join(self):
        self.recipes[1219579]["professionID"] = 171
        with self.assertRaisesRegex(ValueError, "identity"):
            IMPORTER.apply_requirements(self.recipes, self.ranks)

    def test_a_different_current_requirement_requires_review(self):
        self.recipes[1219579]["requiredSkill"] = 275
        before = copy.deepcopy(self.recipes)
        with self.assertRaisesRegex(ValueError, "existing requirement"):
            IMPORTER.apply_requirements(self.recipes, self.ranks)
        self.assertEqual(self.recipes, before)

    def test_changed_source_bytes_are_rejected(self):
        with tempfile.TemporaryDirectory() as folder:
            path = Path(folder)
            (path / "ItemSparse.csv").write_text("ID,RequiredSkill,RequiredSkillRank\n274393,333,1\n")
            with self.assertRaisesRegex(ValueError, "Expected ItemSparse"):
                list(IMPORTER.client_rows(path, "ItemSparse"))

    def test_wrong_item_pair_even_if_rank_matches(self):
        self.recipes[1219579]["itemID"] = 274394
        with self.assertRaisesRegex(ValueError, "identity"):
            IMPORTER.apply_requirements(self.recipes, self.ranks)

    def test_unreviewed_client_rank_rejects_all_changes(self):
        self.ranks[274401] = (333, 299)
        before = copy.deepcopy(self.recipes)
        with self.assertRaisesRegex(ValueError, "rank"):
            IMPORTER.apply_requirements(self.recipes, self.ranks)
        self.assertEqual(self.recipes, before)

    def test_books_scrolls_and_products_have_distinct_joins(self):
        tables = {
            "SpellEffect": [dict(DifficultyID="0", SpellID="7", Effect="24", EffectItemType="42"),
                            dict(DifficultyID="0", SpellID="8", Effect="36", EffectTriggerSpell="9")],
            "ItemEffect": [dict(ID="1", SpellID="7", TriggerType="6"),
                           dict(ID="2", SpellID="8", TriggerType="0")],
            "ItemXItemEffect": [dict(ItemID="10", ItemEffectID="1"), dict(ItemID="11", ItemEffectID="2")],
            "ItemSparse": [dict(ID="10", RequiredSkill="333", RequiredSkillRank="75"),
                           dict(ID="11", RequiredSkill="2942", RequiredSkillRank="125")],
            "SkillLine": [dict(ID="2942", ParentSkillLineID="129")],
        }
        with patch.object(IMPORTER, "client_rows", lambda _, name: tables[name]):
            items, ranks, products = IMPORTER.recipe_items(None, {7, 9})
            self.assertEqual(items, {7: 10, 9: 11})
            self.assertEqual(products, {7: {42}})
            self.assertEqual(ranks, {10: (333, 75), 11: (129, 125)})
            tables["ItemXItemEffect"].append(dict(ItemID="12", ItemEffectID="1"))
            tables["ItemSparse"].append(dict(ID="12", RequiredSkill="333", RequiredSkillRank="75"))
            with self.assertRaisesRegex(ValueError, "Review teaching items"):
                IMPORTER.recipe_items(None, {7, 9})


if __name__ == "__main__":
    unittest.main()
