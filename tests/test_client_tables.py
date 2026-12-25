"""Reject incomplete or ambiguous client exports before replacing the packaged data."""
from pathlib import Path
import sys
import unittest
from unittest.mock import patch

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "tools"))
import forever_tables
import refresh_catalog as catalog
from tempfile import TemporaryDirectory
import import_fog_data as fog
import import_navigation_anchors as navigation


class ClientTableTests(unittest.TestCase):
    def test_only_published_forever_builds(self):
        live = b'# seqn = 1\nus|a|b||11|1.60.1.11|c\neu|a|b||10|1.60.1.10|d\r\n'
        self.assertEqual(catalog.latest_build(live), "1.60.1.10")
        for bad in (b"", live.replace(b"eu|", b"xx|"), live.replace(b"||10|", b"||12|"),
                    live.replace(b".10|", b".10~99|")):
            with self.assertRaises(ValueError):
                catalog.latest_build(bad)

    def test_no_catalog_overwrite_from_unreviewed_or_truncated_exports(self):
        with TemporaryDirectory() as folder:
            with self.assertRaisesRegex(ValueError, "require review"):
                catalog.compare_release(Path(folder), "1.60.1.99999", write=True)
            (Path(folder) / "Item.csv").write_text("ID,Name")
            with self.assertRaisesRegex(ValueError, "Unexpected Item export"):
                catalog.compare_release(Path(folder), catalog.BUILD, write=True)

    def test_wrong_recipe_product_is_rejected(self):
        from types import SimpleNamespace
        recipe = SimpleNamespace(professionID=171, craftedItemID=266144, sources={},
                                 names={"enUS":"A", "deDE":"A"})
        def rows(folder, table):
            if table.startswith("SpellName"):
                return [{"ID":"1277779","Name_lang":"A"}]
            return []
        with patch.object(catalog, "records", rows):
            with self.assertRaisesRegex(ValueError, "Review product"):
                catalog.check_recipes(None, {1277779:recipe}, {(1277779,171)}, {}, {1277779:{266145}})

    def test_base_exclusions_preserve_supplement_links(self):
        scrolls = {9957: {7994}, 9513: {7678, 18160}}
        ranks = {7994: (164, 205), 7678: (185, 60), 18160: (185, 60)}
        chosen = catalog.professions.select_scrolls({9957, 9513}, scrolls, ranks)
        self.assertEqual(chosen, {9513: 7678})
        self.assertEqual(scrolls, {9957: {7994}, 9513: {7678, 18160}})

    def test_two_zone_maps_for_one_area_need_review(self):
        tables = {
            "UiMap": [{"ID": "11", "Type": "3"}, {"ID": "12", "Type": "3"}],
            "UiMapAssignment": [{"AreaID": "7", "UiMapID": "11"}, {"AreaID": "7", "UiMapID": "12"}],
        }
        with patch.object(forever_tables, "rows", lambda _, name: tables[name]):
            with self.assertRaisesRegex(ValueError, "Ambiguous zone"):
                forever_tables.world_areas(None)

    def test_missing_last_tile_is_an_error(self):
        tables = {
            "UiMapXMapArt": [{"UiMapArtID": "1"}],
            "WorldMapOverlayTile": [dict(WorldMapOverlayID="7", RowIndex="0", ColIndex="0",
                                         LayerIndex="0", FileDataID="123")],
            "WorldMapOverlay": [dict(UiMapArtID="1", ID="7", TextureWidth="257",
                                     TextureHeight="256", OffsetX="0", OffsetY="0", Flags="0")],
        }
        with patch.object(fog, "rows", lambda _, name: tables[name]):
            with self.assertRaisesRegex(ValueError, "Incomplete tile grid"):
                fog.build(None)

    def test_anchors_are_not_limited_to_map_pins(self):
        paths = [{"FromTaxiNode":"84", "ToTaxiNode":"85"}]
        node = dict(ID="84", Flags="3", ContinentID="0", Pos_0="1", Pos_1="2", Pos_2="3")
        tables = {"TaxiPath":paths, "TaxiNodes":[node, node]}
        with patch.object(navigation, "rows", lambda _, name: tables[name]):
            with self.assertRaisesRegex(ValueError, "Invalid flight node"):
                navigation.build(None)
            for change in ({"ID":"99"}, {"ContinentID":"30"}, {"Flags":"0"}):
                tables["TaxiNodes"] = [node, dict(node, **change)]
                with self.assertRaisesRegex(ValueError, "coverage"):
                    navigation.build(None)


if __name__ == "__main__":
    unittest.main()
