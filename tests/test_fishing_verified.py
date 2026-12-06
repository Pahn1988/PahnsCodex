"""Published Forever ranges are independent of a player's current skill."""
import hashlib
import json
from pathlib import Path
import sys
import unittest

ROOT=Path(__file__).resolve().parents[1]
sys.path.insert(0,str(ROOT/'tools'))
import import_fishing_verified as fishing
from import_journal_data import own_table


class VerifiedFishing(unittest.TestCase):
    def test_published_ranges_are_reviewed_individually(self):
        facts=json.loads((ROOT/'tools/fishing_verified_facts.json').read_text())
        self.assertEqual(len(facts['rows']),6)
        self.assertEqual(len(facts['zones']),60)
        self.assertEqual(facts['zones']['405'],{'min':130,'full':225,'sourceVerified':True})
        self.assertEqual(facts['zones']['1227']['full'],425)
        self.assertNotIn('99999',facts['zones'])
        river=facts['zones']['16591']
        self.assertEqual((river['min'],river['full']),(126,225))
        source=facts['additionalSources'][river['sourceName']]
        self.assertEqual(source['explicitZones']['16591'],{'min':126,'full':225})
        self.assertEqual(river['sourceURL'],source['sourceURL'])
        self.assertEqual(river['sourceSHA256'],source['sourceSHA256'])

    def test_release_matches_reviewed_facts(self):
        raw=(ROOT/'tools/fishing_verified_facts.json').read_bytes()
        manifest=json.loads((ROOT/'tools/fishing_verified_manifest.json').read_text())
        self.assertEqual(hashlib.sha256(raw).hexdigest(),manifest['factsSHA256'])
        self.assertEqual(fishing.build(),(ROOT/'PahnsCodex/Data/FishingVerified.lua').read_text())

    def test_level_fallback_is_the_current_reviewed_forever_catalog(self):
        catalog=own_table(ROOT/'PahnsCodex/Data/Zones.lua','PC.Data.ZoneLevelCatalog')
        ranges=own_table(ROOT/'PahnsCodex/Data/Zones.lua','PC.Data.ZoneLevels')
        review=json.loads((ROOT/'tools/zone_level_review.json').read_text())
        self.assertEqual(catalog['flavor'],'Forever')
        self.assertTrue(catalog['sourceVerified'])
        self.assertEqual(len(ranges),44)
        self.assertTrue(review['parsedForeverRangesEqualPinnedCatalog'])
        self.assertEqual(list(ranges[1443][1].values()),[31,45])


if __name__=='__main__':unittest.main()
