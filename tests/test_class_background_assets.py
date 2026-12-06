"""Verify the shipped image bytes independently of the renderer's API stubs."""
from pathlib import Path
import importlib.util
import math
import re
import struct
import unittest

from PIL import Image, ImageChops, ImageStat

ROOT = Path(__file__).resolve().parents[1]
spec = importlib.util.spec_from_file_location('class_background_assets', ROOT / 'tools/class_background_assets.py')
art = importlib.util.module_from_spec(spec)
spec.loader.exec_module(art)


class ClassBackgroundAssets(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.manifest, cls.allowed = art.validate_assets()

    def test_nine_approved_class_sources_are_kept_outside_the_install_folder(self):
        self.assertEqual(len(self.manifest['assets']), 9)
        self.assertEqual(len(self.allowed), 19)  # nine sources, nine textures, overview
        for entry in self.manifest['assets']:
            source = ROOT / entry['source']
            self.assertFalse(source.is_relative_to(ROOT / 'PahnsCodex'))
            with Image.open(source) as image:
                self.assertEqual(image.width, image.height)
                self.assertGreaterEqual(image.width, 1024)

    def test_every_shipped_texture_decodes_as_opaque_native_blp(self):
        for entry in self.manifest['assets']:
            with self.subTest(class_token=entry['class']):
                with Image.open(ROOT / entry['runtime']) as image:
                    self.assertEqual(image.format, 'BLP')
                    self.assertEqual(image.size, (1024, 1024))
                    image.load()
                    self.assertEqual(image.mode, 'RGB')

    def test_complete_mip_chains_stay_under_seven_mebibytes_for_all_classes(self):
        sizes = [art.check_blp((ROOT / entry['runtime']).read_bytes())
                 for entry in self.manifest['assets']]
        self.assertTrue(all(info['mip_levels'] == 11 for info in sizes))
        self.assertLess(sum(info['file_bytes'] for info in sizes), 7 * 1024 * 1024)
        self.assertTrue(all(info['texture_bytes'] < 700 * 1024 for info in sizes))

    def test_encoding_preserves_the_approved_scene_colors_and_orientation(self):
        for entry in self.manifest['assets']:
            with self.subTest(class_token=entry['class']):
                with Image.open(ROOT / entry['source']) as source, Image.open(ROOT / entry['runtime']) as texture:
                    reference = source.convert('RGB').resize((1024, 1024), Image.Resampling.LANCZOS)
                    diff = ImageChops.difference(reference, texture.convert('RGB'))
                    rms = ImageStat.Stat(diff).rms
                    # An upside-down, stretched, mislabeled or badly quantized
                    # scene cannot pass merely because its header is valid.
                    self.assertLess(math.sqrt(sum(value * value for value in rms) / 3), 8)

    def test_corrupt_containers_and_out_of_bounds_mips_are_rejected(self):
        data = bytearray((ROOT / self.manifest['assets'][0]['runtime']).read_bytes())
        for damaged in (bytes(data[:100]), b'BAD!' + bytes(data[4:]), bytes(data[:-1])):
            with self.assertRaises(ValueError):
                art.check_blp(damaged)
        struct.pack_into('<I', data, 20, len(data) + 8)
        with self.assertRaises(ValueError):
            art.check_blp(bytes(data))

    def test_runtime_class_bindings_match_the_shipped_files(self):
        ui = (ROOT / 'PahnsCodex/Core/Backgrounds.lua').read_text()
        table = re.search(r'local CLASS_BACKGROUNDS=\{(.*?)\}', ui, re.S).group(1)
        self.assertEqual(dict(re.findall(r'(\w+)="(\w+)"', table)), art.CLASSES)


if __name__ == '__main__':
    unittest.main()
