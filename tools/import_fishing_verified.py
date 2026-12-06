#!/usr/bin/env python3
"""Emit reviewed numeric ranges from the current Forever fishing guide."""
import argparse
import hashlib
import json
from pathlib import Path
from import_dungeon_data import lua_value

ROOT=Path(__file__).resolve().parents[1]


def build():
    raw=(ROOT/'tools/fishing_verified_facts.json').read_bytes()
    manifest=json.loads((ROOT/'tools/fishing_verified_manifest.json').read_text())
    if hashlib.sha256(raw).hexdigest()!=manifest['factsSHA256']:
        raise ValueError('Unreviewed fishing facts')
    facts=json.loads(raw)
    if facts['kind']!='reviewed-forever-fishing-guide':raise ValueError('Unexpected fishing facts')
    zones={int(k):v for k,v in facts['zones'].items()}
    additional=facts.get('additionalSources',{})
    for area,row in zones.items():
        if area<=0 or type(row['min'])is not int or type(row['full'])is not int or not 0<row['min']<=row['full']<=500:
            raise ValueError('Invalid fishing range')
        if row.get('sourceVerified')is not True:raise ValueError('Unreviewed fishing range')
        if row.get('sourceURL'):
            source=additional.get(row.get('sourceName'))
            if not source or source['sourceURL']!=row['sourceURL'] or source['sourceSHA256']!=row.get('sourceSHA256'):
                raise ValueError('Undocumented supplemental fishing source')
            if str(area)not in source['explicitZones'] or source['explicitZones'][str(area)]!={'min':row['min'],'full':row['full']}:
                raise ValueError('Supplemental range is not an explicit published zone row')
    catalog={k:facts[k]for k in ('date','sourceURL','sourceSHA256','sourceDateModified')}
    catalog['sourceVerified']=True
    return ('-- Generated from reviewed numeric Forever guide facts. No guide text or HTML.\n'
            '-- See ThirdParty/Notices/NOTICE-Fishing-Verified.md.\nlocal _,PC=...\nPC.Data=PC.Data or {}\n'
            'PC.Data.FishingGuideCatalog='+lua_value(catalog)+'\n'
            'PC.Data.FishingGuideZones='+lua_value(zones)+'\n')


if __name__=='__main__':
    p=argparse.ArgumentParser(description=__doc__);p.add_argument('--check',action='store_true');args=p.parse_args()
    result=build();target=ROOT/'PahnsCodex/Data/FishingVerified.lua'
    if args.check:
        if target.read_text()!=result:raise SystemExit('Fishing facts are stale')
    else:target.write_text(result,encoding='utf-8')
    print('Reviewed Forever fishing ranges verified.')
