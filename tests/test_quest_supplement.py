"""Verify source-only quest starts cannot become objectives or false evidence."""
import copy
import hashlib
import importlib.util
from pathlib import Path
import tempfile
import unittest
from unittest.mock import patch

ROOT = Path(__file__).resolve().parents[1]
SPEC = importlib.util.spec_from_file_location("quest_importer", ROOT / "tools/import_quest_data.py")
IMPORTER = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(IMPORTER)


class QuestStartSupplementTests(unittest.TestCase):
    def source(self, rows):
        temp = tempfile.TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        root = Path(temp.name)
        text = ("-- MIT License\n-- ATT commit: " + IMPORTER.ATT_QUEST_REVISION
                + "\n-- Forever map frame applied\nns.ATT_QUESTS = {\n" + rows + "\n}\n")
        sources = {"Data/ATT_Quests.lua": text, "LICENSE.txt": "MIT License\n",
                   "THIRD_PARTY_LICENSES.txt": "AllTheThings MIT\n"}
        for name, content in sources.items():
            path = root / name
            path.parent.mkdir(parents=True, exist_ok=True)
            path.write_text(content)
        hashes = {name: hashlib.sha256(content.encode()).hexdigest() for name, content in sources.items()}
        pin = patch.object(IMPORTER, "DONDATA_HASHES", hashes)
        pin.start()
        self.addCleanup(pin.stop)
        return root

    @staticmethod
    def row(quest=100, coordinates="1412,33.4,22.4", giver="{259119}", flags="nil", origin="nil"):
        return f'[{quest}]={{{coordinates},nil,50,nil,{giver},{flags},nil,nil,nil,nil,"A name, with commas",{origin}}},'

    def test_source_coordinates_are_not_converted_from_era_again(self):
        source = self.source(self.row())
        points = IMPORTER.read_att_quest_starts(source)
        point = points[100]
        self.assertEqual(point["mapID"], 1412)
        self.assertAlmostEqual(point["x"], .334)
        self.assertAlmostEqual(point["y"], .224)
        self.assertEqual(point["npcID"], 259119)
        self.assertEqual(point["locationReference"], "ATTReference")
        self.assertIs(point["reference"], True)
        self.assertNotIn("confirmed", point)
        self.assertNotIn("approximate", point)

    def test_item_starts_multiple_givers_and_old_content_are_excluded(self):
        source = self.source("\n".join([
            self.row(), self.row(101, giver="{1,2}"), self.row(102, giver="nil"),
            self.row(103, flags='"ib"'), self.row(104, origin='"o"'), self.row(105, origin='"of"'),
        ]))
        self.assertEqual(set(IMPORTER.read_att_quest_starts(source)), {100})

    def test_invalid_coordinates_never_create_pins(self):
        source = self.source("\n".join([
            self.row(100, coordinates="1412,-1,-1"), self.row(101, coordinates="0,20,30"),
            self.row(102, coordinates="1412,101,30"), self.row(103, coordinates="1412,20,nil"),
            self.row(104, coordinates="1412,nan,30"), self.row(105, coordinates="nil,20,30"),
        ]))
        self.assertEqual(IMPORTER.read_att_quest_starts(source), {})

    def test_only_existing_harvest_ids_with_empty_positions_are_selected(self):
        original = {100: {"_starts": [], "coverage": "observed", "ends": ["known"], "objectives": ["observed"]},
                    101: {"_starts": [("n", 2)]}, 102: {"_starts": []},
                    103: {"_starts": [("n", 3)]}}
        before = copy.deepcopy(original)
        candidates = {quest: {"mapID": 1412, "x": .3, "y": .4} for quest in (100, 101, 102, 103, 999)}
        # 101 has a recorded position; 102 is an inherited Classic quest;
        # 103 has a giver relationship but no position; 999 is not cataloged.
        selected = IMPORTER.select_att_starts(original, {100, 101, 103, 999},
                                              {"n2": [(1412, 3000, 4000)], "n3": []}, candidates)
        self.assertEqual(set(selected), {100, 103})
        self.assertEqual(original, before)

    def test_changed_source_bytes_require_review(self):
        source = self.source(self.row())
        (source / "Data/ATT_Quests.lua").write_text("ns.ATT_QUESTS = {}")
        with self.assertRaisesRegex(ValueError, "Unreviewed DonData source"):
            IMPORTER.read_att_quest_starts(source)

    def test_duplicate_ids_are_not_silently_overwritten(self):
        source = self.source(self.row() + "\n" + self.row())
        with self.assertRaisesRegex(ValueError, "Duplicate ATT quest id"):
            IMPORTER.read_att_quest_starts(source)

    def test_tuple_parser_preserves_nil_slots_and_nested_groups(self):
        fields = IMPORTER.split_lua_fields('1412,33.4,22.4,nil,50,{1,2},{259119},nil,nil,nil,nil,nil,"A, B"')
        self.assertEqual(fields[3], "nil")
        self.assertEqual(fields[5], "{1,2}")
        self.assertEqual(fields[6], "{259119}")
        self.assertEqual(fields[12], '"A, B"')


if __name__ == "__main__":
    unittest.main()
