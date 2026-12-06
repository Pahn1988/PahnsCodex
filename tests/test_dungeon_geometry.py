"""Verify original-client parchment registration and complete annotation transforms."""
import copy
import json
from pathlib import Path
import sys
import unittest

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "tools"))
from dungeon_geometry import compose, fit_reference, parchment_tiles, reproject_catalog, transform


class DungeonGeometryTests(unittest.TestCase):
    def test_fit_recovers_an_independent_affine_and_world_composition(self):
        expected = [.8, .1, .04, -.07, .9, .08]
        landmarks = []
        for x, y in ((.1, .1), (.8, .15), (.2, .85), (.75, .75), (.5, .4)):
            u, v = transform(expected, x, y)
            landmarks.append({"source": [x, y], "pixel": [u * 1002, v * 668]})
        actual, error = fit_reference(landmarks, 1002, 668)
        self.assertLess(error, 1e-9)
        for value, reference in zip(actual, expected):
            self.assertAlmostEqual(value, reference, places=12)
        world_projection = [.002, -.001, .2, -.0015, .0003, .4]
        world = (25, -18)
        self.assertEqual(len(compose(actual, world_projection)), 6)
        for value, reference in zip(transform(compose(actual, world_projection), *world),
                                    transform(actual, *transform(world_projection, *world))):
            self.assertAlmostEqual(value, reference, places=12)

    def test_reference_registration_rejects_degenerate_or_invalid_landmarks(self):
        line = [{"source": [x, x], "pixel": [x * 1002, x * 668]} for x in (.1, .3, .6, .8)]
        with self.assertRaisesRegex(ValueError, "collinear"):
            fit_reference(line, 1002, 668)
        with self.assertRaisesRegex(ValueError, "four"):
            fit_reference(line[:3], 1002, 668)
        line[0]["source"] = [float("nan"), .1]
        with self.assertRaisesRegex(ValueError, "Invalid"):
            fit_reference(line, 1002, 668)

    def test_every_annotation_uses_one_registration_and_other_floors_are_untouched(self):
        point = {"floorID": 1029592, "x": .4, "y": .6}
        other = {"floorID": 1029591, "x": .4, "y": .6}
        route = {key: [copy.deepcopy(point), copy.deepcopy(other)] for key in ("stops", "links", "notes")}
        route["paths"] = [{"floorID": 1029592, "points": [.4, .6, .7, .2]},
                          {"floorID": 1029591, "points": [.4, .6, .7, .2]}]
        affine = [1, .05, -.1, .07, 1, -.1]
        reproject_catalog({"routes": [route]}, 1029592, affine)
        expected = transform(affine, .4, .6)
        for key in ("stops", "links", "notes"):
            self.assertEqual((route[key][0]["x"], route[key][0]["y"]), expected)
            self.assertEqual(route[key][1], other)
        self.assertEqual(route["paths"][0]["points"], [*expected, *transform(affine, .7, .2)])
        self.assertEqual(route["paths"][1]["points"], [.4, .6, .7, .2])
        with self.assertRaisesRegex(ValueError, "outside"):
            reproject_catalog({"routes": [route]}, 1029592, [1, 0, 2, 0, 1, 0])

    def test_original_tile_family_covers_the_full_parchment_without_stretching_padding(self):
        record = json.loads((ROOT / "tools/dungeon_supplement.json").read_text())["nativeMaps"][0]
        expected = [237732, 237736, 237737, 237738, 237739, 237740,
                    237741, 237742, 237743, 237733, 237734, 237735]
        self.assertEqual(record["fileIDs"], expected)
        tiles = parchment_tiles(record["fileIDs"])
        self.assertEqual(sum(tile[3] * tile[4] for tile in tiles), 1002 * 668)
        self.assertEqual(tiles[3][3:5], [234, 256])
        self.assertEqual(tiles[8][3:5], [256, 156])
        self.assertEqual(tiles[11][3:5], [234, 156])
        self.assertEqual(tiles[11][5:13], [0, 0, 0, 156 / 256, 234 / 256, 0, 234 / 256, 156 / 256])
        self.assertTrue(all(isinstance(tile[0], int) for tile in tiles))
        with self.assertRaises(ValueError):
            parchment_tiles(expected[:-1] + [expected[0]])

    def test_underbelly_landmarks_retain_measurement_and_client_uncertainty(self):
        supplement = json.loads((ROOT / "tools/dungeon_supplement.json").read_text())
        record = supplement["nativeMaps"][0]
        calibration = record["calibration"]
        affine, residual = fit_reference(calibration["landmarks"], 1002, 668)
        self.assertLess(residual, calibration["maxResidualPixels"])
        self.assertFalse(calibration["verifiedInClient"])
        self.assertTrue(calibration["reference"] and calibration["isApproximate"])
        self.assertGreater(calibration["measurementUncertaintyPixels"], residual)
        # These are distinct recognizable parchment features, not the old image coordinates.
        atrexis = transform(affine, .5371, .5124)
        self.assertTrue(.47 < atrexis[0] < .49 and .44 < atrexis[1] < .48)
        lyn = transform(affine, .6855, .1757)
        self.assertTrue(.60 < lyn[0] < .63 and .11 < lyn[1] < .15)
        self.assertNotIn("nativeMapID", record)
        proof = supplement["sources"][record["sourceKey"]]
        self.assertEqual(proof["floorProof"]["symbol"], "DUNGEON_FLOOR_DALARAN2")
        self.assertEqual(proof["texturePathProof"]["pathTemplate"], "interface/worldmap/dalaran/dalaran2_%d.blp")


if __name__ == "__main__":
    unittest.main()
