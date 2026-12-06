#!/usr/bin/env python3
"""Reproduce factual native-art references; execute neither SQL nor source Lua."""
from __future__ import annotations

import argparse
import gzip
import hashlib
import json
from pathlib import Path
import re
import sys

ROOT = Path(__file__).resolve().parents[1]
# Sibling parsers are PahnsCodex code; source files remain inert literal data.
if str(ROOT / 'tools') not in sys.path:
    sys.path.insert(0,str(ROOT / 'tools'))
from import_journal_data import own_table, normal_name
from import_dungeon_data import lua_value

CLASSIC_REPOSITORY = 'https://github.com/cmangos/classic-db'
CLASSIC_REVISION = '04bc47631b680b99cdfeee88488dafb5e871c207'
CLASSIC_FILES = {
    'LICENSE.md': '8b1ba204bb69a0ade2bfcf65ef294a920f6bb361b317dba43c7ef29d96332b9b',
    'Full_DB/ClassicDB_1_12_1_z2815.sql.gz': '4f92db520868ab4e566726f68b5b2e380ae781209beaf22237b4f7f04600d0c0',
}
MANIFEST_SHA256='0873282b6bf988027b3846df15b492e6a793d2eb3f8af98afa4175057d4a31e1'

ESCAPES = {'0':'\0','b':'\b','n':'\n','r':'\r','t':'\t','Z':'\x1a'}

def sql_values(text, table):
    """Yield unquoted string/None values from INSERT INTO `table` VALUES tuples."""
    prefix = re.compile(r'INSERT\s+INTO\s+`' + re.escape(table) + r'`\s+VALUES\s*', re.I)
    for match in prefix.finditer(text):
        index = match.end()
        while True:
            while text[index].isspace(): index += 1
            if text[index] == ';': break
            if text[index] != '(': raise ValueError('Expected SQL row')
            index += 1
            row = []
            while True:
                while text[index].isspace(): index += 1
                if text[index] == "'":
                    index += 1; value = []
                    while True:
                        char = text[index]; index += 1
                        if char == '\\':
                            char = text[index]; index += 1
                            value.append(ESCAPES.get(char, char))
                        elif char == "'":
                            if text[index] == "'": value.append("'"); index += 1
                            else: break
                        else: value.append(char)
                    value = ''.join(value)
                else:
                    start = index
                    while text[index] not in ',)': index += 1
                    value = text[start:index].strip()
                    if value.upper() == 'NULL': value = None
                row.append(value)
                while text[index].isspace(): index += 1
                delimiter = text[index]; index += 1
                if delimiter == ')': break
                if delimiter != ',': raise ValueError('Expected SQL field separator')
            yield row
            while text[index].isspace(): index += 1
            delimiter = text[index]; index += 1
            if delimiter == ';': break
            if delimiter != ',': raise ValueError('Expected SQL row separator')

def creature_displays(text):
    create = re.search(r'CREATE\s+TABLE\s+`creature_template`\s*\((.*?)\)\s*ENGINE', text, re.S|re.I)
    if not create: raise ValueError('Missing creature_template schema')
    columns = re.findall(r'^\s*`([^`]+)`', create[1], re.M)
    indexes = {name:columns.index(name) for name in ('Entry','Name','ModelId1','ModelId2','ModelId3','ModelId4')}
    records = {}
    for row in sql_values(text, 'creature_template'):
        if len(row) != len(columns): raise ValueError('Unexpected creature_template tuple width')
        npc = int(row[indexes['Entry']]); name = row[indexes['Name']]
        models = [int(row[indexes['ModelId'+str(i)]]) for i in range(1,5)]
        displays = list(dict.fromkeys(model for model in models if model > 0))
        if npc in records: raise ValueError('Duplicate creature template')
        if models[0] > 0:
            records[npc] = {'name':name,'displayID':models[0],'displayIDs':displays}
    return records, columns, indexes


def read_source(directory: Path) -> str:
    blobs={}
    for relative,digest in CLASSIC_FILES.items():
        path=directory/relative
        if not path.is_file(): path=directory/Path(relative).name
        data=path.read_bytes()
        if hashlib.sha256(data).hexdigest()!=digest:
            raise ValueError('Unreviewed ClassicDB bytes: '+relative)
        blobs[relative]=data
    return gzip.decompress(blobs['Full_DB/ClassicDB_1_12_1_z2815.sql.gz']).decode('utf-8')


def creature_spawns(text: str) -> dict[int, set[int]]:
    """Read only explicit creature-to-game-instance relations, not coordinates."""
    create=re.search(r'CREATE\s+TABLE\s+`creature`\s*\((.*?)\)\s*ENGINE',text,re.S|re.I)
    if not create:raise ValueError('Missing creature schema')
    columns=re.findall(r'^\s*`([^`]+)`',create[1],re.M)
    npc_index,map_index=(columns.index(name) for name in ('id','map'))
    spawns={}
    for row in sql_values(text,'creature'):
        if len(row)!=len(columns):raise ValueError('Unexpected creature tuple width')
        npc,instance=int(row[npc_index]),int(row[map_index])
        if npc>0 and instance>1:spawns.setdefault(npc,set()).add(instance)
    return spawns


def appearance(npc: int, row: dict) -> dict | None:
    display=row.get('displayID')
    if type(display) is not int or display<=0:return None
    result={'displayID':display,'name':row['name'],'reference':True,
        'sourceKey':'ClassicDB:creature_template:'+str(npc)}
    if len(row['displayIDs'])>1:
        # Each entry is an actual recorded appearance of this exact NPC. The
        # first recorded one is a reference, not a claim of a canonical or live
        # Forever appearance; preserve alternatives instead of inventing one.
        result['displayIDs']=row['displayIDs']
        result['appearanceVariant']=True
    return result


def build_bosses(journal: dict, creatures: dict) -> tuple[dict, dict]:
    result={}; routes=0; names_rejected=set(); multiple=set(); missing=set()
    for bosses in journal.values():
        for reference in bosses.values():
            npc=reference.get('creatureID')
            if type(npc) is not int or npc<=0: continue
            row=creatures.get(npc)
            if not row: missing.add(npc);continue
            if normal_name(row['name'])!=normal_name(reference.get('name','')):
                names_rejected.add(npc);continue
            if len(row['displayIDs'])!=1:
                multiple.add(npc)
            record=appearance(npc,row)
            if not record:continue
            result[npc]=record
            routes+=1
    return dict(sorted(result.items())),{'uniqueBossPortraits':len(result),'matchedRouteBossRecords':routes,
        'nameRejectedNPCs':sorted(names_rejected),'multipleDisplayNPCs':sorted(multiple),'missingNPCs':sorted(missing)}


def build_route_bosses(dungeons: dict, journal: dict, creatures: dict,
                      spawns: dict, existing: dict,
                      classic_dungeon_ids: set | None = None) -> tuple[dict, dict, int]:
    """Bind missing portraits independently of loot, with exact instance proof."""
    lookup={};names={}
    for npc,row in creatures.items():
        names.setdefault(normal_name(row['name']),set()).add(npc)
        for instance in spawns.get(npc,set()):
            lookup.setdefault((instance,normal_name(row['name'])),set()).add(npc)
    routes,additions,count={}, {},0
    for dungeon in dungeons['dungeons'].values():
        instance=dungeon.get('instanceID')
        if type(instance) is not int or instance<=1:continue
        for route in dungeon['routes'].values():
            for stop in route['stops'].values():
                if stop.get('kind') not in ('boss','rare','optional'):continue
                ref=journal.get(dungeon['id'],{}).get(stop['id'],{})
                old_npc=ref.get('creatureID')
                if old_npc in existing:continue
                name=normal_name(stop.get('name',''))
                candidates=lookup.get((instance,name),set())
                method='exact-route-name-and-instance-spawn'
                if not candidates and dungeon['id'] in (classic_dungeon_ids or set()):
                    # Classic scripted bosses often have no static spawn row.
                    # For the already classified original instances, a globally
                    # unique exact Classic template name can illustrate the
                    # historical appearance. This never creates live identity,
                    # loot, navigation or a custom-Forever creature association.
                    candidates=names.get(name,set())
                    method='exact-unique-classic-template-name'
                if len(candidates)!=1:continue
                npc=next(iter(candidates))
                # A separately addressed native/Forever identity must never be
                # replaced with a similarly named historical creature.
                if old_npc is not None and old_npc!=npc:continue
                record=appearance(npc,creatures[npc])
                if not record:continue
                additions[npc]=record
                route_record=dict(record,creatureID=npc,instanceID=instance,
                    matchedBy=method)
                if method=='exact-unique-classic-template-name':
                    route_record['referenceFlavor']='Classic exact-name appearance; current Forever identity unverified'
                routes.setdefault(dungeon['id'],{})[stop['id']]=route_record
                count+=1
    return routes,additions,count


def art_crop(width: int, height: int) -> list[float]:
    """Centre-crop real artwork to the Guide's 174x96 card without stretching."""
    if type(width) is not int or type(height) is not int or min(width,height)<=0:
        raise ValueError('Invalid original artwork dimensions')
    ratio=174/96
    if width/height>ratio:
        margin=(1-height*ratio/width)/2
        return [margin,1-margin,0,1]
    margin=(1-width/ratio/height)/2
    return [0,1,margin,1-margin]


def build_instances(dungeons: dict, manifest: dict) -> tuple[dict,dict]:
    result={}; scenic=0; thumbnails=0
    bindings=manifest['instances'];assets=manifest['assets']
    for dungeon in dungeons['dungeons'].values():
        key=dungeon['id'];name=bindings.get(key)
        if name:
            asset=assets[name]
            if asset['sourcePath']!='LFGFRAME/'+name or not re.fullmatch(r'[0-9a-f]{40}',asset['gitBlob']):
                raise ValueError('Unreviewed native artwork record')
            result[key]={'texture':'Interface\\LFGFrame\\'+name.removesuffix('.PNG'),
                'texCoord':art_crop(asset['width'],asset['height']),'sourceFile':asset['sourcePath']}
            scenic+=1
        else:
            floor=dungeon.get('floorIDs',{}).get(1)
            metadata=dungeons.get('floors',{}).get(floor)
            if type(floor) is not int or not metadata or not metadata.get('tiles'):
                raise ValueError('No genuine source map for '+key)
            result[key]={'mapFloorID':floor,'sourceKind':'original-instance-floor-thumbnail'}
            thumbnails+=1
    if set(bindings)-set(result):raise ValueError('Artwork binding references unknown dungeon')
    return dict(sorted(result.items())),{'instances':len(result),'nativeScenicCards':scenic,'originalMapThumbnails':thumbnails}


def generate(directory: Path, root: Path = ROOT) -> str:
    manifest_path=root/'tools/guide_art_manifest.json'
    raw=manifest_path.read_bytes()
    if hashlib.sha256(raw).hexdigest()!=MANIFEST_SHA256:raise ValueError('Unreviewed artwork manifest')
    manifest=json.loads(raw)
    journal=own_table(root/'PahnsCodex/Data/DungeonGuide.lua','PC.Data.JournalBosses')
    dungeons=own_table(root/'PahnsCodex/Data/Dungeons.lua','PC.DungeonData')
    source_text=read_source(directory)
    creatures,_,_=creature_displays(source_text)
    bosses,stats=build_bosses(journal,creatures)
    route_bosses,additional_bosses,additional_routes=build_route_bosses(
        dungeons,journal,creatures,creature_spawns(source_text),bosses,set(manifest['instances']))
    bosses.update(additional_bosses);bosses=dict(sorted(bosses.items()))
    stats['uniqueBossPortraits']=len(bosses)
    stats['matchedRouteBossRecords']+=additional_routes
    stats['independentRouteBossRecords']=additional_routes
    instances,instance_stats=build_instances(dungeons,manifest);stats.update(instance_stats)
    source={'creatureDisplays':{'name':'CMaNGOS ClassicDB','repository':CLASSIC_REPOSITORY,
        'revision':CLASSIC_REVISION,'license':'GPL-3.0','files':CLASSIC_FILES,
        'table':'creature_template','displayColumn':'ModelId1',
        'matching':'Exact NPC ID and normalized English name; independent same-instance spawn or globally unique original-instance template-name appearance references',
        'appearanceSelection':'First positive recorded ModelId1; alternative appearances retained, never a canonical/live claim',
        'referenceFlavor':'Classic world-template display reference; not a live Forever capture'},
        'nativeArtwork':manifest['source'],'nativeArtworkFiles':manifest['assets'],
        'manifestSHA256':MANIFEST_SHA256,'verifiedInClient':False}
    data={'source':source,'instances':instances,'bosses':bosses,'routeBosses':route_bosses,'stats':stats}
    return ('-- Generated by tools/import_guide_art.py. No artwork bytes or foreign runtime code.\n'
        '-- Creature display facts: CMaNGOS ClassicDB, GPLv3; native artwork stays in the game client.\n'
        '-- See ThirdParty/Notices/NOTICE-GuideArt.md and ClassicDB-LICENSE.txt.\n'
        'local _, PC = ...\nPC.Data = PC.Data or {}\nPC.Data.GuideArt = '+lua_value(data)+'\n')


def main():
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--classic-db',required=True,type=Path,help='Pinned ClassicDB checkout or flat mirror')
    parser.add_argument('--check',action='store_true')
    options=parser.parse_args()
    output=ROOT/'PahnsCodex/Data/GuideArt.lua'
    generated=generate(options.classic_db)
    if options.check:
        if output.read_text(encoding='utf-8')!=generated:raise SystemExit('Guide art references are not reproducible')
        print('Guide art references match their reviewed sources.')
    else:
        output.write_text(generated,encoding='utf-8')
        print(str(output))

if __name__=='__main__':main()
