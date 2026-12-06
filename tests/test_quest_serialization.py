"""Verify static sharing preserves values, list order and source-point identity."""
import importlib.util
from pathlib import Path
import tempfile
import sys
import unittest
from lupa.lua51 import LuaRuntime

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0,str(ROOT / "tools"))
SPEC = importlib.util.spec_from_file_location("quest_importer_pooled", ROOT / "tools/import_quest_data.py")
IMPORTER = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(IMPORTER)


class QuestSerializationTests(unittest.TestCase):
    def load(self, data):
        temp = tempfile.TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        path = Path(temp.name) / "Quests.lua"
        path.write_text(IMPORTER.pooled_catalog(data))
        runtime = LuaRuntime(unpack_returned_tuples=True)
        runtime.execute("pc={Data={untouched='Other data'}}")
        runtime.eval("function(path) assert(loadfile(path))('PahnsCodex',pc)end")(str(path))
        return runtime, path

    def test_equal_lists_share_without_merging_independent_source_points(self):
        first = {"mapID": 37, "x": .1, "y": .2, "npcID": 1, "source": "Actual reference"}
        second = dict(first)
        runtime, _ = self.load({"Quests": {1: {"starts": [first], "ends": [first], "objectives": []},
                                                   2: {"starts": [second], "ends": [], "objectives": []}}})
        self.assertTrue(runtime.eval("pc.Data.Quests[1].starts==pc.Data.Quests[1].ends"))
        self.assertTrue(runtime.eval("pc.Data.Quests[1].starts[1]~=pc.Data.Quests[2].starts[1]"))
        self.assertTrue(runtime.eval("pc.Data.Quests[1].objectives==pc.Data.Quests[2].ends"))
        self.assertEqual(runtime.eval("pc.Data.untouched"), "Other data")

    def test_array_constructor_preserves_full_order_and_compact_array_storage(self):
        first, second = {"mapID": 37, "x": .1, "y": .2}, {"mapID": 47, "x": .3, "y": .4}
        runtime, _ = self.load({"Quests": {1: {"starts": [first, second]}, 2: {"starts": [second, first]}}})
        self.assertEqual(runtime.eval("#pc.Data.Quests[1].starts"), 2)
        self.assertEqual(runtime.eval("pc.Data.Quests[1].starts[2].mapID"), 47)
        self.assertEqual(runtime.eval("pc.Data.Quests[2].starts[2].mapID"), 37)
        self.assertTrue(runtime.eval("pc.Data.Quests[1].starts~=pc.Data.Quests[2].starts"))

    def test_roundtrip_all_scalars_and_metadata_is_deterministic(self):
        data = {"QuestCatalog": {"unicode": "Schätze · Natur", "exact": .4889, "flag": True,
                                  "not_known": False, "absent": None, "newline": "one\ntwo"}, "Quests": {}}
        runtime, path = self.load(data)
        self.assertEqual(runtime.eval("pc.Data.QuestCatalog.unicode"), "Schätze · Natur")
        self.assertEqual(runtime.eval("pc.Data.QuestCatalog.exact"), .4889)
        self.assertIs(runtime.eval("pc.Data.QuestCatalog.flag"), True)
        self.assertIs(runtime.eval("pc.Data.QuestCatalog.not_known"), False)
        self.assertIsNone(runtime.eval("pc.Data.QuestCatalog.absent"))
        # The sentinel belongs to a different addon data file and is deliberately
        # excluded from the importer's own three-root catalog re-emission.
        loaded = IMPORTER.generated_catalog(path)
        loaded.pop("untouched", None)
        self.assertEqual(IMPORTER.pooled_catalog(loaded), path.read_text())

    def test_existing_source_points_are_joined_by_identity_not_coordinates(self):
        first, second = {"mapID": 37, "x": .1, "y": .2}, {"mapID": 37, "x": .1, "y": .2}
        joined = IMPORTER.join_records(["a", "a", "b"], {"a": [first], "b": [second]})
        self.assertEqual(len(joined), 2)
        self.assertIs(joined[0], first)
        self.assertIs(joined[1], second)
        result = IMPORTER.point_records([(37, 4889, 3644)], npc_id=103, label="Actual source", observed=True)
        self.assertEqual(result[0]["x"], .4889)
        self.assertEqual(result[0]["y"], .3644)
        self.assertEqual(result[0]["npcID"], 103)
        self.assertIs(result[0]["approximate"], True)

    def test_compact_points_retain_every_named_field_and_source_identity(self):
        first = {"mapID": 37, "x": .1, "y": .2, "npcID": 123, "label": "Actual source",
                 "source": "LibQuestDB", "reference": True, "approximate": True}
        second = dict(first, x=.3)
        data = {"Quests": {1: {"starts": [first, second], "ends": [first], "objectives": []}}}
        runtime, path = self.load(data)
        self.assertEqual(runtime.eval("pc.Data.Quests[1].starts[1].npcID"), 123)
        self.assertEqual(runtime.eval("pc.Data.Quests[1].starts[1].x"), .1)
        self.assertEqual(runtime.eval("pc.Data.Quests[1].starts[2].x"), .3)
        self.assertEqual(runtime.eval("pc.Data.Quests[1].starts[1].source"), "LibQuestDB")
        self.assertTrue(runtime.eval("pc.Data.Quests[1].starts[1]==pc.Data.Quests[1].ends[1]"))
        self.assertTrue(runtime.eval("getmetatable(pc.Data.Quests[1].starts[1])==getmetatable(pc.Data.Quests[1].starts[2])"))
        loaded = IMPORTER.generated_catalog(path)
        loaded.pop("untouched", None)
        self.assertEqual(loaded["Quests"][1]["starts"][1], first)
        self.assertEqual(IMPORTER.pooled_catalog(loaded), path.read_text())

    def test_only_own_generated_data_can_be_reemitted(self):
        with tempfile.TemporaryDirectory() as temp:
            path = Path(temp) / "foreign.lua"
            path.write_text("return {}")
            with self.assertRaisesRegex(ValueError, "Only the importer's own"):
                IMPORTER.generated_catalog(path)

    def test_profession_pool_preserves_named_data_and_mutable_overlay_boundaries(self):
        with tempfile.TemporaryDirectory() as temp:
            path = Path(temp) / "Professions.lua"
            root = {"ProfessionData": {"recipes": {1: {"id": 1, "sources": []}, 2: {"id": 2, "sources": []}},
                                        "sources": {"npc:1": {"locations": [{"mapID": 37, "x": .1, "y": .2}]}}}}
            comments = ["-- Generated by tools/import_profession_data.py; do not edit."]
            path.write_text(IMPORTER.pooled_catalog(root, namespace="PC", preamble=comments))
            loaded = IMPORTER.generated_catalog(path, namespace="PC")
            self.assertEqual(loaded["ProfessionData"]["recipes"][1]["id"], 1)
            self.assertEqual(loaded["ProfessionData"]["sources"]["npc:1"]["locations"][1]["x"], .1)
            self.assertEqual(IMPORTER.pooled_catalog(loaded, namespace="PC", preamble=comments), path.read_text())


if __name__ == "__main__":
    unittest.main()
