#!/usr/bin/env python3
"""Emit reviewed current-Forever NPC facts and encounter identity links."""
import argparse
from collections import Counter
import re
import hashlib
import json
from pathlib import Path
from import_dungeon_data import lua_value
from import_journal_data import own_table

ROOT=Path(__file__).resolve().parents[1]


def build():
    path=ROOT/'tools/guide_supplement_facts.json'
    raw=path.read_bytes()
    manifest=json.loads((ROOT/'tools/guide_supplement_manifest.json').read_text())
    if hashlib.sha256(raw).hexdigest()!=manifest['factsSHA256']:
        raise ValueError('Unreviewed guide facts')
    facts=json.loads(raw)
    if facts.get('kind')!='pahnscodex-confirmed-guide-facts':raise ValueError('Unexpected guide facts')
    npcs={int(key):row for key,row in facts['npcs'].items()}
    for identifier,row in npcs.items():
        if identifier<=0 or row.get('creatureID')!=identifier or row.get('confirmed')is not True or row.get('reference')is not False:
            raise ValueError('NPC evidence identity differs')
        if type(row.get('displayID'))is not int or row['displayID']<=0:raise ValueError('Invalid native display ID')
        if any(type(item)is not int or item<=0 for item in row['itemIDs']):raise ValueError('Invalid observed item ID')
        if row['itemIDs']!=sorted(set(row['itemIDs'])):raise ValueError('Duplicate/unsorted item observations')
    instances={d['id']:d for d in own_table(ROOT/'PahnsCodex/Data/Dungeons.lua','PC.DungeonData')['dungeons'].values()}
    for key,row in facts.get('instances',{}).items():
        raid=instances[key]
        if not raid['raid'] or row['instanceID']!=raid['instanceID'] or row['name']!=raid['name']:
            raise ValueError('Raid map and guide refer to different instances')
        placed={s['id'] for route in raid['routes'].values() for s in route['stops'].values()}
        remaining=[boss for boss in facts['extraBosses'][key] if boss['id'] not in placed]
        if remaining:
            facts['extraBosses'][key]=remaining
        else:
            del facts['extraBosses'][key]
    for dungeon,rows in facts['bosses'].items():
        for row in rows.values():
            members=row['memberCreatureIDs']
            if row.get('portraitCreatureID')is not None and row['portraitCreatureID']not in members:raise ValueError('Portrait is not a member of this encounter')
            known={item for npc in members if npc in npcs for item in npcs[npc]['itemIDs']}
            for key in row.get('sourceEvidenceKeys',[]):
                source=facts['activeSources'][key]
                expected=facts['attFiles'].get(source['file']) or facts.get('additionalLootFiles',{}).get(source['file'],{}).get('sha256')
                if source.get('activeForever')is not True or not expected or source['fileSHA256']!=expected:
                    raise ValueError('Inactive or unreviewed guide source')
                if source.get('instanceID')is not None and source['instanceID']!=instances[dungeon]['instanceID']:
                    raise ValueError('Guide source belongs to a different instance')
                if not set(source['memberCreatureIDs']).intersection(members):
                    raise ValueError('Guide source belongs to a different encounter member')
                if 'COMMON_BOSS_DROPS' not in key and not set(source['memberCreatureIDs'])<=set(members):
                    raise ValueError('A grouped source cannot establish every individual member drop')
                unconfirmed=set(source.get('unconfirmedItemIDs',[]))
                if not unconfirmed<=set(source['itemIDs']):
                    raise ValueError('Unconfirmed item marker has no matching source row')
                known.update(set(source['itemIDs'])-unconfirmed)
            if not set(row['itemIDs'])<=known:raise ValueError('Unconfirmed drop added to guide')
    # Keep the audit trail in the source snapshot. The guide only needs the
    # validated records and the catalog hash that identifies that snapshot.
    for row in npcs.values():
        for field in ('referenceFlavor', 'evidence', 'modelSource', 'modelSourceKey'):
            row.pop(field, None)
    for rows in facts['bosses'].values():
        for row in rows.values():
            for field in ('sourceEvidenceKeys', 'sourceBossID', 'sourceEncounterID', 'zoneEvidence', 'completeLootCatalog'):
                row.pop(field, None)
    catalog={'date':facts['date'],'confirmedOnly':True,'completeLootCatalog':False,'verifiedInClient':False,
             'factsSHA256':manifest['factsSHA256'],'attRevision':facts['attRevision'],
             'npcCount':len(npcs),'instanceCount':len(facts['bosses'])}
    # NPCs and encounters frequently describe the same immutable drops.
    # Preserve the independent evidence in JSON and share the arrays in Lua.
    lists=Counter(tuple(row['itemIDs']) for row in npcs.values())
    lists.update(tuple(row['itemIDs']) for group in facts['bosses'].values() for row in group.values())
    shared=[list(ids) for ids,count in lists.items() if count>1]
    pool={lua_value(ids):'loot[%d]'%(i+1) for i,ids in enumerate(shared)}
    def emit(records):
        return re.sub(r'(?<=itemIDs=)\{[0-9,]*\}', lambda m: pool.get(m[0],m[0]),lua_value(records))
    return ('-- Generated by tools/import_guide_supplement.py. Numeric source facts only.\n'
        '-- Reviewed active Forever sources and positive observations; no Classic Era fallback loot.\n'
        '-- See ThirdParty/Notices/NOTICE-GuideSupplement.md.\n'
        'local _,PC=...\nPC.Data=PC.Data or {}\n'
        'PC.Data.GuideEvidenceCatalog='+lua_value(catalog)+'\n'
        'local loot='+lua_value(shared)+'\n'
        'PC.Data.GuideNPCs='+emit(npcs)+'\n'
        'PC.Data.GuideBosses='+emit(facts['bosses'])+'\n'
        'PC.Data.GuideExtraBosses='+lua_value(facts.get('extraBosses',{}))+'\n')


if __name__=='__main__':
    parser=argparse.ArgumentParser(description=__doc__);parser.add_argument('--check',action='store_true');args=parser.parse_args()
    result=build();target=ROOT/'PahnsCodex/Data/GuideSupplement.lua'
    if args.check:
        if target.read_text()!=result:raise SystemExit('Guide supplement is stale')
    else:target.write_text(result,encoding='utf-8')
    print('Confirmed Forever guide facts verified.')
