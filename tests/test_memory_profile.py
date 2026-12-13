"""Static data supplements need the same inputs as in the addon manifest."""
from pathlib import Path
import sys
import unittest

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / 'tools'))
from memory_profile import data_files, profile_files


class MemoryProfileTests(unittest.TestCase):
    def test_supplements_load_in_manifest_order(self):
        names = ('RecipeCategories.lua', 'QuestTurnIns.lua', 'RecipeSources.lua')
        files = {path.name: path for path in data_files()}
        rows = profile_files([files[name] for name in names], 1)
        self.assertEqual([Path(row['file']).name for row in rows], list(names))
        for row in rows:
            self.assertGreater(row['table_slots'], 0)
            self.assertLess(row['retained_mib_after_host_gc'], 1)


if __name__ == '__main__':
    unittest.main()
