"""Run the complete zone sweep through actual runtime modules."""
from pathlib import Path
import sys,unittest
ROOT=Path(__file__).resolve().parents[1]
sys.path.insert(0,str(ROOT/'tools'))
from audit_zone_layers import audit
class ZoneLayers(unittest.TestCase):
    def test_every_zone_keeps_filters_locations_and_native_ownership(self):
        result=audit()['result']
        self.assertEqual(result['mapCount'],50)
        self.assertEqual(result['levelMaps'],44)
        self.assertEqual(result['entranceMaps'],result['mapCount'])
        self.assertEqual(result['completeLearnedSourceChecks'],result['mapCount'])
        self.assertGreater(result['fishingMaps'],35)
        self.assertGreater(result['questEligibilityCases'],600)
        self.assertGreater(result['professionZoneCases'],1000)
        self.assertEqual(result['navigationWrites'],0)
        self.assertEqual(result['runtimeErrors'],0)
        self.assertEqual(result['riverglades'],'Fishing 126–225')
        for row in result['maps'].values():
            if row['fishing']:
                self.assertRegex(row['fishing'],r'^Fishing [0-9]+–[0-9]+$')
if __name__=='__main__':unittest.main()
