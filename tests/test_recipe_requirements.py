"""Verify the bounded ATT join, including identity and evidence preservation."""
import copy
import hashlib
import importlib.util
from pathlib import Path
import tempfile
import unittest
from unittest.mock import patch

ROOT = Path(__file__).resolve().parents[1]
SPEC = importlib.util.spec_from_file_location("profession_importer", ROOT / "tools/import_profession_data.py")
IMPORTER = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(IMPORTER)


class RequirementJoinTests(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory()
        self.addCleanup(self.temp.cleanup)
        self.root = Path(self.temp.name)
        self.texts = {
            "LICENSE": "MIT License\n",
            IMPORTER.ATT_ENCHANTING: "\n".join(
                f"i({item}, {spell});" for spell, (item, _) in IMPORTER.ATT_ITEM_REQUIREMENTS.items()),
            IMPORTER.ATT_REQUIREMENTS: "\n".join(
                f"\t[{spell}] = {rank}," for spell, (_, rank) in IMPORTER.ATT_ITEM_REQUIREMENTS.items()),
        }
        for name, text in self.texts.items():
            target = self.root / name
            target.parent.mkdir(parents=True, exist_ok=True)
            target.write_text(text)
        self.hashes = {name: hashlib.sha256(text.encode()).hexdigest() for name, text in self.texts.items()}
        self.pin_patch = patch.object(IMPORTER, "ATT_HASHES", self.hashes)
        self.pin_patch.start()
        self.addCleanup(self.pin_patch.stop)
        self.recipes = {spell: {"id": spell, "itemID": item, "professionID": 333, "requiredSkill": 320,
                               "borrowed": {"sources": "Vanilla"}, "known": False,
                               "sources": [{"kind": "vendor", "sourceID": 256732, "confirmed": True,
                                            "cost": [{"c": 3402, "n": 240}]}]}
                        for spell, (item, _) in IMPORTER.ATT_ITEM_REQUIREMENTS.items()}

    def test_four_references_preserve_source_and_knowledge_evidence(self):
        before = copy.deepcopy(self.recipes)
        self.recipes[999] = {"id": 999, "itemID": 100, "requiredSkill": 320}
        supplement = IMPORTER.apply_att_requirements(self.recipes, self.root)
        self.assertEqual(len(supplement["requirements"]), 4)
        for spell, original in before.items():
            row = self.recipes[spell]
            self.assertEqual(row["requiredSkill"], 300)
            self.assertEqual(row["sources"], original["sources"])
            self.assertEqual(row["borrowed"], original["borrowed"])
            self.assertIs(row["known"], False)
            self.assertEqual(row["requiredSkillProvenance"]["previousRequiredSkill"], 320)
            self.assertIs(row["requiredSkillProvenance"]["reference"], True)
        self.assertEqual(self.recipes[999], {"id": 999, "itemID": 100, "requiredSkill": 320})
        # Applying the same pinned snapshot is deterministic and idempotent.
        after = copy.deepcopy(self.recipes)
        IMPORTER.apply_att_requirements(self.recipes, self.root)
        self.assertEqual(self.recipes, after)

    def test_wrong_item_rejects_the_whole_join(self):
        self.recipes[1220624]["itemID"] = 999999
        before = copy.deepcopy(self.recipes)
        with self.assertRaisesRegex(ValueError, "identity"):
            IMPORTER.apply_att_requirements(self.recipes, self.root)
        self.assertEqual(self.recipes, before)

    def test_wrong_profession_rejects_the_whole_join(self):
        self.recipes[1219579]["professionID"] = 171
        with self.assertRaisesRegex(ValueError, "identity"):
            IMPORTER.apply_att_requirements(self.recipes, self.root)

    def test_a_different_current_requirement_requires_review(self):
        self.recipes[1219579]["requiredSkill"] = 275
        before = copy.deepcopy(self.recipes)
        with self.assertRaisesRegex(ValueError, "existing requirement"):
            IMPORTER.apply_att_requirements(self.recipes, self.root)
        self.assertEqual(self.recipes, before)

    def test_changed_source_bytes_are_rejected(self):
        (self.root / IMPORTER.ATT_REQUIREMENTS).write_text("\t[1219579] = 1,")
        with self.assertRaisesRegex(ValueError, "Unreviewed AllTheThings source"):
            IMPORTER.apply_att_requirements(self.recipes, self.root)

    def test_source_identity_must_agree_even_with_an_updated_hash(self):
        path = self.root / IMPORTER.ATT_ENCHANTING
        path.write_text(path.read_text().replace("274393", "274394"))
        self.hashes[IMPORTER.ATT_ENCHANTING] = hashlib.sha256(path.read_bytes()).hexdigest()
        with self.assertRaisesRegex(ValueError, "teaching item"):
            IMPORTER.apply_att_requirements(self.recipes, self.root)


if __name__ == "__main__":
    unittest.main()
