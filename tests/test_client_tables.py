"""Reject incomplete or ambiguous client exports before replacing the packaged data."""
from pathlib import Path
import sys
import unittest
from unittest.mock import patch

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "tools"))
import forever_tables
import import_fog_data as fog
import import_navigation_anchors as navigation


class ClientTableTests(unittest.TestCase):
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
        self.assertTrue({84, 85, 87} <= navigation.NODE_IDS)
        node = dict(ID="84", Flags="3", Pos_0="1", Pos_1="2", Pos_2="3")
        with patch.object(navigation, "rows", return_value=[node, node]):
            with self.assertRaisesRegex(ValueError, "Invalid flight node"):
                navigation.build(None)
        with patch.object(navigation, "rows", return_value=[node]):
            with self.assertRaisesRegex(ValueError, "coverage"):
                navigation.build(None)


if __name__ == "__main__":
    unittest.main()
