"""Check the actual shipped alpha textures, not merely their filenames."""
from collections import deque
import json
from pathlib import Path
import sys
import unittest
from PIL import Image

ROOT=Path(__file__).resolve().parents[1]
sys.path.insert(0,str(ROOT/'tools'))
from navigation_assets import check_blp,validate_assets

class NavigationAssets(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.manifest,cls.paths=validate_assets(ROOT)

    def test_complete_source_and_runtime_set(self):
        self.assertEqual(len(self.paths),2)
        self.assertEqual([a['name']for a in self.manifest['assets']],['DirectionArrow'])

    def test_actual_decoded_alpha_and_resolution(self):
        for asset in self.manifest['assets']:
            image=Image.open(ROOT/asset['runtime']).convert('RGBA')
            self.assertEqual(image.size,(256,256))
            for point in ((0,0),(255,0),(0,255),(255,255)):self.assertEqual(image.getpixel(point)[3],0)
            self.assertGreaterEqual(image.getpixel((128,128))[3],240)

    def test_no_interior_gaps_in_decoded_sprites(self):
        for asset in self.manifest['assets']:
            image=Image.open(ROOT/asset['runtime']).convert('RGBA');width,height=image.size
            alpha=image.getchannel('A');mask=[alpha.getpixel((x,y))>=192 for y in range(height)for x in range(width)]
            seen=set()
            for initial,solid in enumerate(mask):
                if solid or initial in seen:continue
                queue=deque([initial]);seen.add(initial);area=0;edge=False
                while queue:
                    index=queue.popleft();area+=1;x,y=index%width,index//width
                    edge=edge or x==0 or y==0 or x==width-1 or y==height-1
                    for xx,yy in ((x-1,y),(x+1,y),(x,y-1),(x,y+1)):
                        if 0<=xx<width and 0<=yy<height:
                            other=yy*width+xx
                            if not mask[other]and other not in seen:seen.add(other);queue.append(other)
                self.assertTrue(edge or area<=4,'A visible enclosed gap exists in '+asset['name'])

    def test_small_complete_mipmapped_payload(self):
        self.assertLess(sum(a['texture']['texture_bytes']for a in self.manifest['assets']),180*1024)
        for asset in self.manifest['assets']:self.assertEqual(asset['texture']['mip_levels'],9)

    def test_malformed_native_containers_rejected(self):
        data=(ROOT/self.manifest['assets'][0]['runtime']).read_bytes()
        for damaged in (data[:50],data[:-1],data+b'x',data[:12]+b'\0'*8+data[20:]):
            with self.assertRaises(ValueError):check_blp(damaged)

if __name__=='__main__':unittest.main()
