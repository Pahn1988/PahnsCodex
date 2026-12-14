"""Decode the actual new window textures and verify their approved source link."""
from pathlib import Path
import math
import re
import sys
import unittest

from PIL import Image, ImageChops, ImageStat

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / 'tools'))
import window_background_assets as art


class WindowBackgroundAssets(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.manifest, cls.allowed = art.validate_assets()

    def test_registered_window_sources_and_runtime_files(self):
        self.assertEqual(len(self.allowed), 10)
        self.assertEqual({entry['page'] for entry in self.manifest['assets']}, {'quests', 'recipes', 'settings', 'biomes', 'factions'})
        for entry in self.manifest['assets']:
            source = ROOT / entry['source']
            self.assertFalse(source.is_relative_to(ROOT / 'PahnsCodex'))
            with Image.open(source) as image:
                self.assertEqual(image.width, image.height)
                self.assertGreaterEqual(image.width, 1024)

    def test_native_opaque_texture_decoding_mipmaps_and_size(self):
        total = 0
        for entry in self.manifest['assets']:
            texture = ROOT / entry['runtime']
            edge = 512 if entry['page'] == 'factions' else 1024
            info = art.check_blp(texture.read_bytes(), edge)
            total += info['file_bytes']
            self.assertEqual(info['mip_levels'], edge.bit_length())
            with Image.open(texture) as image:
                self.assertEqual(image.format, 'BLP')
                self.assertEqual(image.size, (edge, edge))
                image.load()
                self.assertEqual(image.mode, 'RGB')
        self.assertLess(total, 3 * 1024 * 1024)

    def test_approved_colors_detail_and_orientation_survive_encoding(self):
        for entry in self.manifest['assets']:
            with self.subTest(page=entry['page']):
                with Image.open(ROOT / entry['source']) as source, Image.open(ROOT / entry['runtime']) as texture:
                    reference = source.convert('RGB').resize(texture.size, Image.Resampling.LANCZOS)
                    diff = ImageChops.difference(reference, texture.convert('RGB'))
                    self.assertLess(math.sqrt(sum(v*v for v in ImageStat.Stat(diff).rms) / 3), 8)

    def test_runtime_mappings_only_name_the_shipped_files(self):
        lua = (ROOT / 'PahnsCodex/Core/Backgrounds.lua').read_text()
        table = re.search(r'local WINDOW_BACKGROUNDS=\{(.*?)\}', lua, re.S).group(1)
        self.assertEqual(dict(re.findall(r'(\w+)="(\w+)"', table)), art.WINDOWS)


if __name__ == '__main__':
    unittest.main()
