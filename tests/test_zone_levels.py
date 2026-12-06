"""Verify bounded zone references, source pinning and preservation of range gaps."""
import hashlib
import importlib.util
from pathlib import Path
import re
import tempfile
import unittest
from unittest.mock import patch

ROOT = Path(__file__).resolve().parents[1]
SPEC = importlib.util.spec_from_file_location("zone_importer", ROOT / "tools/import_zone_levels.py")
IMPORTER = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(IMPORTER)


def source(base, overrides, tail=""):
    return ("local _, MapUtils = ...\nlocal zoneLevels = {}\n" + base
            + "\nif MapUtils:IsForever() then\n" + overrides
            + "\nend\nlocal zoneFishing = {}\n" + tail)


class ZoneReferenceTests(unittest.TestCase):
    def test_forever_overrides_keep_separate_level_ranges(self):
        text = source("zoneLevels[1420] = {1, 12}\nzoneLevels[1436] = {10, 20}",
                      "zoneLevels[1420] = {{1, 13}, {53, 60}}\nzoneLevels[2521] = {1, 13}")
        levels = IMPORTER.parse_zone_levels(text)
        self.assertEqual(levels[1420], [[1, 13], [53, 60]])
        self.assertEqual(levels[1436], [[10, 20]])
        self.assertEqual(levels[2521], [[1, 13]])
        self.assertEqual(len(levels), 3)
        self.assertNotEqual(levels[1420], [[1, 60]])

    def test_only_literal_numeric_assignments_are_accepted(self):
        for invalid in ("{1, GetMaxLevel()}", "{1, 0/0}", "{true, 60}", "{1, 60}; dangerous()"):
            with self.subTest(invalid=invalid), self.assertRaises(ValueError):
                IMPORTER.parse_zone_levels(source("zoneLevels[1420] = " + invalid, ""))
        with self.assertRaisesRegex(ValueError, "Unexpected source syntax"):
            IMPORTER.parse_zone_levels(source("dangerous()", ""))

    def test_bad_ranges_duplicates_and_incomplete_blocks_are_rejected(self):
        for invalid in ("{0, 20}", "{20, 10}", "{{1, 20}, {15, 30}}", "{{30, 40}, {1, 10}}", "{}"): 
            with self.subTest(invalid=invalid), self.assertRaises(ValueError):
                IMPORTER.parse_ranges(invalid)
        with self.assertRaisesRegex(ValueError, "duplicate"):
            IMPORTER.parse_zone_levels(source("zoneLevels[1420]={1,12}\nzoneLevels[1420]={1,13}", ""))
        with self.assertRaisesRegex(ValueError, "Incomplete"):
            IMPORTER.parse_zone_levels(source("zoneLevels[1420]={1,12}", "").replace("\nend\n", "\n"))
        with self.assertRaisesRegex(ValueError, "boundary"):
            IMPORTER.parse_zone_levels("local zoneLevels = {}")

    def test_fishing_and_runtime_below_boundary_are_never_imported(self):
        text = source("zoneLevels[1420]={1,12}", "zoneLevels[1420]={1,13}",
                      "zoneLevels[9999]={1,100}\nzoneFishing[1420]=999\nerror('must never execute')")
        self.assertEqual(IMPORTER.parse_zone_levels(text), {1420: [[1, 13]]})

    def snapshot(self):
        temp = tempfile.TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        directory = Path(temp.name)
        raw = source("\n".join(f"zoneLevels[{1000+i}]={{1,12}}" for i in range(40)),
                     "zoneLevels[1000]={1,13}\n" + "\n".join(f"zoneLevels[{2000+i}]={{30,40}}" for i in range(4))).encode()
        license_raw = b"Reviewed GPL version 3 fixture\n"
        (directory / "zonelevels.lua").write_bytes(raw)
        (directory / "LICENSE").write_bytes(license_raw)
        for name, digest in (("SOURCE_SHA256", hashlib.sha256(raw).hexdigest()),
                             ("LICENSE_SHA256", hashlib.sha256(license_raw).hexdigest())):
            current = patch.object(IMPORTER, name, digest)
            current.start()
            self.addCleanup(current.stop)
        return directory, raw, license_raw

    def test_changed_source_or_license_fails_before_import(self):
        directory, raw, _ = self.snapshot()
        self.assertEqual(len(IMPORTER.read_reference(directory)), 44)
        (directory / "zonelevels.lua").write_bytes(raw + b"\n")
        with self.assertRaisesRegex(ValueError, "source bytes"):
            IMPORTER.read_reference(directory)
        (directory / "zonelevels.lua").write_bytes(raw)
        (directory / "LICENSE").write_text("Different license")
        with self.assertRaisesRegex(ValueError, "source license"):
            IMPORTER.read_reference(directory)

    def test_git_import_reads_pinned_objects_instead_of_newer_working_tree(self):
        directory, raw, license_raw = self.snapshot()
        (directory / ".git").mkdir()
        (directory / "zonelevels.lua").write_text("newer_unreviewed_runtime()")
        with patch.object(IMPORTER.subprocess, "check_output",
                          side_effect=[IMPORTER.REVISION + "\n", raw, license_raw]) as command:
            self.assertEqual(len(IMPORTER.read_reference(directory)), 44)
        self.assertEqual(command.call_args_list[0].args[0], ["git", "rev-parse", IMPORTER.REVISION + "^{commit}"])
        self.assertEqual(command.call_args_list[1].args[0], ["git", "show", IMPORTER.REVISION + ":zonelevels.lua"])
        self.assertEqual(command.call_args_list[2].args[0], ["git", "show", IMPORTER.REVISION + ":LICENSE"])

    def test_shipped_catalog_contains_known_forever_ranges_and_reference_provenance(self):
        generated = (ROOT / "PahnsCodex/Data/Zones.lua").read_text()
        rows = {int(match[1]): IMPORTER.parse_ranges(match[2]) for match in
                re.finditer(r"^\s*\[(\d+)\]=(\{.*\}),$", generated, re.MULTILINE)}
        self.assertEqual(len(rows), 44)
        self.assertEqual(rows[1420], [[1, 13], [53, 60]])
        self.assertEqual(rows[1445], [[35, 45], [53, 53], [60, 60]])
        self.assertEqual(rows[2482], [[55, 60]])
        self.assertEqual(rows[2521], [[1, 13]])
        self.assertEqual(rows[2548], [[36, 47]])
        self.assertEqual(rows[2652], [[38, 45]])
        self.assertNotIn(1453, rows)  # No invented Stormwind leveling range.
        self.assertIn('revision="' + IMPORTER.REVISION + '"', generated)
        self.assertIn("isReference=true, verifiedInClient=false", generated)
        self.assertEqual(IMPORTER.render(rows), generated)


if __name__ == "__main__":
    unittest.main()
