#!/usr/bin/env python3
"""Compile reviewed Forever quest-giver and recipe-vendor facts; never run upstream Lua.

Normal reproduction uses the reviewed JSON. --review takes pinned local source
snapshots and extracts only numeric IDs, coordinates, names and prerequisites.
The original runtime catalogues remain independent, attributed snapshots.
"""
from __future__ import annotations
import argparse, hashlib, json, re, zipfile
from collections import defaultdict, Counter
from pathlib import Path
from forever_tables import world_areas
from import_quest_data import read_packed_table, parse_spawns, generated_catalog, SEPARATOR, lua
ROOT=Path(__file__).resolve().parents[1]
REV='8cdb0290d2e3604b20ea9a686392b4167c319eae'
QSHA='3d4cd6375cdac0820ac0eaad239814a141756ca9413a46db949fc0494e07510d'
QVERSION='QuestDB-v0.2.3'
QURL='https://mediafilez.forgecdn.net/files/10147/170/QuestDB-QuestDB-v0.2.3.zip'
REVIEW_DATE='2026-12-12'
FACTS=ROOT/'tools/zone_source_facts.json'
MANIFEST=ROOT/'tools/zone_source_manifest.json'
RECIPE_ADDITIONS=ROOT/'tools/recipe_additions.json'


def mask_lua(text, strings=True):
    """Keep offsets while removing comments, and optionally string literals."""
    pattern=r'--\[(=*)\[[\s\S]*?\]\1\]|--[^\r\n]*|"(?:\\.|[^"\\])*"|\'(?:\\.|[^\'\\])*\''
    def replace(m):
        value=m.group()
        return ''.join('\n' if c=='\n' else ' ' for c in value) if strings or value.startswith('--') else value
    return re.sub(pattern,replace,text)


def blocks(text, call):
    mask=mask_lua(text);mates={};stack=[]
    for i,c in enumerate(mask):
        if c=='{':stack.append(i)
        elif c=='}':
            if not stack:raise ValueError('Unbalanced upstream literal')
            mates[stack.pop()]=i
    if stack:raise ValueError('Unbalanced upstream literal')
    for m in re.finditer(r'\b'+re.escape(call)+r'\(\s*(\d+)\s*,\s*\{',mask):
        start=m.end()-1;end=mates[start]
        yield int(m[1]),text[start+1:end],m.start(),end+1


def field(body,key):
    mask=mask_lua(body);depth=0
    for m in re.finditer(r'[{}]|\b'+re.escape(key)+r'\s*=',mask):
        token=m.group()
        if token=='{':depth+=1
        elif token=='}':depth-=1
        elif depth==0:
            start=m.end();end=start;d=0
            while end<len(mask):
                c=mask[end]
                if c in '{([':d+=1
                elif c in '})]':d-=1
                elif c==',' and d==0:break
                end+=1
            return mask_lua(body[start:end],False).strip()


def integer(value):
    return int(value) if value and re.fullmatch(r'[1-9]\d*',value) else None


def int_array(value):
    if not value or not re.fullmatch(r'\{[\d,\s]+\}',value):return []
    return sorted(set(map(int,re.findall(r'\d+',value))))


def review(research, client_tables):
    # Direct Wowhead checks are a separately reviewed snapshot. Re-extracting
    # QuestDB/ATT must not discard those independent corrections.
    previous=json.loads(FACTS.read_text()) if FACTS.exists() else {}
    if previous and hashlib.sha256(FACTS.read_bytes()).hexdigest()!=json.loads(MANIFEST.read_text())['factsSHA256']:
        raise ValueError('Unreviewed previous zone-source facts')
    archive=research/'questdb.zip'
    if hashlib.sha256(archive.read_bytes()).hexdigest()!=QSHA:raise ValueError('Unreviewed QuestDB archive')
    qroot=research/'questdb/QuestDB';core=qroot/'Data/Forever/_core';loc=qroot/'Data/Forever/enUS'
    if 'Copyright (c) 2026 Pimptasty' not in (qroot/'LICENSE').read_text():raise ValueError('Missing MIT attribution')
    areas=world_areas(client_tables)
    native=read_packed_table(core/'Harvest.lua','LoadQuests')
    templates=read_packed_table(core/'Quests.lua','LoadQuests')
    texts=read_packed_table(loc/'Text.lua','LoadText');texts.update(read_packed_table(loc/'HarvestText.lua','LoadText'))
    npc_spawns=read_packed_table(core/'NPCSpawns.lua','LoadNPCSpawns');npc_spawns.update(read_packed_table(core/'HarvestNPCs.lua','LoadNPCSpawns'))
    names={k:v.split(SEPARATOR)[0] for k,v in read_packed_table(loc/'NPCText.lua','LoadNPCText').items()}
    names.update({k:v.split(SEPARATOR)[0] for k,v in read_packed_table(loc/'HarvestNPCText.lua','LoadNPCText').items()})
    tree={r['path']:r for r in json.loads((research/'att-tree.json').read_text())['tree']}
    inputs=json.loads((research/'att-zone-inputs.json').read_text())
    constants='.contrib/.db/forever/.config/constants/maps.lua'
    inputs.append({'path':constants})
    for path in ('.contrib/.db/forever/.config/constants/races.lua','.contrib/.db/shared/constants/raceIDs.lua','.contrib/.db/shared/constants/classIDs.lua'):inputs.append({'path':path})
    source_files=[];sources=[]
    for item in sorted(inputs,key=lambda x:x['path']):
        path=item['path'];raw=(research/'att'/path).read_bytes()
        if hashlib.sha1(b'blob '+str(len(raw)).encode()+b'\0'+raw).hexdigest()!=tree[path]['sha']:raise ValueError('ATT source changed: '+path)
        sources.append({'path':path,'sha256':hashlib.sha256(raw).hexdigest(),'bytes':len(raw)})
        source_files.append((path,raw.decode('utf-8-sig')))
    maps={k:int(v) for k,v in re.findall(r'^\s*([A-Z][A-Z_0-9]+)\s*=\s*(\d+);',dict(source_files)[constants],re.M)}
    symbols={};groups={}
    for path,text in source_files:
        if 'constants' not in path:continue
        literal=mask_lua(text,False)
        symbols.update({k:int(v)for k,v in re.findall(r'^([A-Z][A-Z_0-9]+)\s*=\s*(\d+);',literal,re.M)})
        groups.update(dict(re.findall(r'^([A-Z][A-Z_0-9]+)\s*=\s*(\{[^{}]*\});',literal,re.M)))
    def symbol_ids(value,seen=()):
        if value in symbols:return [symbols[value]]
        if value in groups and value not in seen:return symbol_ids(groups[value],(*seen,value))
        if value and re.fullmatch(r'\{[A-Z_0-9,\s]+\}',value):
            tokens=re.findall(r'[A-Z][A-Z_0-9]*|\d+',value)
            if all(t in symbols or t.isdigit()for t in tokens):return sorted({int(t)if t.isdigit()else symbols[t]for t in tokens})
        if value:
            exclude=re.fullmatch(r'exclude\(\s*([A-Z_0-9]+)\s*,\s*([A-Z_0-9]+)\s*\)',value)
            if exclude:
                left,right=symbol_ids(exclude[1],seen),symbol_ids(exclude[2],seen)
                if left is not None and right is not None:return sorted(set(right)-set(left))
    def inactive(body):
        timeline=field(body,'timeline') or ''
        return bool(field(body,'u')) or 'REMOVED' in timeline or 'UNOBTAINABLE' in timeline or 'NOT_IMPLEMENTED' in timeline
    # Only current-Forever constants whose exact UiMapID exists in the
    # current-client outdoor mapping can supply a fallback coordinate.
    outdoor={v[1] for v in areas.values() if v[1] and v[2] in (0,1)}
    # Zephras is an outdoor zone on its own world MapID, not Kalimdor/Kingdoms.
    # Current Forever zone roots establish that identity without treating every
    # non-0/1 MapID as an instance or changing any coordinate frame.
    for path,text in source_files:
        if '/zones/' in path:
            for root in re.findall(r'\bmaproot\([^\{]+',mask_lua(text)):
                for name in re.findall(r'MAP\.([A-Z_0-9]+)',root):
                    if name in maps and maps[name] not in (947,1414,1415):outdoor.add(maps[name])
    def coord(value):
        if not value:return None
        m=re.fullmatch(r'\{\s*(\d+(?:\.\d+)?)\s*,\s*(\d+(?:\.\d+)?)\s*,\s*MAP\.([A-Z_0-9]+)\s*,?\s*\}',value)
        if m and m[3] in maps and maps[m[3]] in outdoor:
            x,y=float(m[1])/100,float(m[2])/100
            if 0<=x<=1 and 0<=y<=1:return [maps[m[3]],round(x,4),round(y,4)]
    giver_proof=defaultdict(set);att_quest={};vendors={};skipped=Counter()
    for path,text in source_files:
        if not '/zones/' in path or '.metadata' in path:continue
        for qid,body,_,_ in blocks(text,'q'):
            if inactive(body):continue
            qg=integer(field(body,'qg'));givers=[qg] if qg else int_array(field(body,'qgs'))
            if not givers:continue
            point=coord(field(body,'coord'))
            if not point and len(givers)==1:
                # A roaming giver can have several recorded locations. Keep a
                # previously verified spot if it still appears in the list.
                choices=[coord(v) for v in re.findall(r'\{[^{}]+\}',field(body,'coords') or '')]
                choices=[v for v in choices if v]
                if choices:
                    prior=previous.get('questGivers',{}).get(str(givers[0]),{}).get('points',[])
                    point=next((v for v in choices if v in prior),choices[0])
            data={'givers':givers,'minLevel':integer(field(body,'lvl')),'point':point,'sourceFile':path}
            # Current native captures override donor metadata. ATT's own exact
            # level/prerequisite fields fill gaps; no fabricated level 1.
            prereq=field(body,'sourceQuest');group=field(body,'sourceQuests')
            if integer(prereq):data['preQuestSingle']=[int(prereq)]
            if int_array(group):data['preQuestGroup']=int_array(group)
            race=field(body,'races')
            if race in ('ALLIANCE_ONLY','HORDE_ONLY'):
                data['requiredFaction']=race.removesuffix('_ONLY').title();data['clearRaceMask']=True
            elif race:
                races=symbol_ids(race)
                if races:data['requiredRaceIDs']=races;data['clearRaceMask']=True
                else:data['availabilityUnknown']=True
            classes=field(body,'classes')
            if classes:
                values=symbol_ids(classes)
                if values:data['requiredClasses']=sum(2**(c-1)for c in values)
                else:data['availabilityUnknown']=True
            alt=field(body,'altQuests')
            if alt:
                if int_array(alt):data['exclusiveTo']=int_array(alt)
                else:data['availabilityUnknown']=True
            att_quest.setdefault(qid,data);giver_proof[qid].update(givers)
        # Do not mistake drops, quest rewards or mail items for vendor stock.
        masked=mask_lua(text)
        for start in re.finditer(r'\bn\(\s*VENDORS\s*,\s*\{',masked):
            opening=start.end()-1;depth=1;end=opening+1
            while depth:
                c=masked[end];depth+=int(c=='{')-int(c=='}');end+=1
            subset=text[opening+1:end-1]
            for npc,body,begin,finish in blocks(subset,'n'):
                if inactive(body):continue
                itemids=set(map(int,re.findall(r'\bi\(\s*(\d+)\b',mask_lua(body))))
                # Explicit numeric item selections only; dynamic sym selectors
                # are not expanded or interpreted as individual stock facts.
                clean=mask_lua(body,False)
                for select in re.finditer(r'\{\s*"select"\s*,\s*"itemID"\s*,([\d,\s]+)\}',clean):itemids.update(map(int,re.findall(r'\d+',select[1])))
                for item,record,_,_ in blocks(body,'i'):
                    if inactive(record):itemids.discard(item)
                if not itemids:continue
                point=coord(field(body,'coord'))
                comment=re.search(r'^\s*--\s*([^\r\n]+)',body)
                label=names.get(npc) or (comment[1].split(' <')[0].strip() if comment else None)
                race=field(body,'races');faction=race.removesuffix('_ONLY').title() if race in ('ALLIANCE_ONLY','HORDE_ONLY') else None
                row=vendors.setdefault(npc,{'items':set(),'points':[],'name':label,'faction':faction,'files':set()})
                row['items'].update(itemids);row['files'].add(path)
                if point and point not in row['points']:row['points'].append(point)
    base=generated_catalog(ROOT/'PahnsCodex/Data/Quests.lua')
    profession=generated_catalog(ROOT/'PahnsCodex/Data/Professions.lua',namespace='PC')['ProfessionData']
    additions=json.loads(RECIPE_ADDITIONS.read_text())
    for spell,record in additions['recipes'].items():
        if int(spell) in profession['recipes']:raise ValueError('Recipe addition already exists in base catalogue')
        profession['recipes'][int(spell)]=record
    item_spells=defaultdict(list)
    for spell,record in profession['recipes'].items():
        if record.get('itemID'):item_spells[record['itemID']].append(spell)
    npc_points={}
    def positions(npc,fallback=()):
        if npc not in npc_points:
            # One genuine source sample per NPC/map, never a cloud of spawns.
            places,_=parse_spawns(npc_spawns[npc],areas) if npc in npc_spawns else ([],0)
            bymap={}
            for mid,x,y in places:
                if mid in outdoor:bymap.setdefault(mid,[mid,x/10000,y/10000])
            if not bymap:
                for point in fallback:
                    if point[0] in outdoor:bymap.setdefault(point[0],point)
            npc_points[npc]=sorted(bymap.values())
        return npc_points[npc]
    quests={};native_rows={**templates,**native}
    for qid,packed in sorted(native_rows.items()):
        f=packed.split(SEPARATOR)+['']*29
        if f[28] or qid not in base['Quests']:continue
        npcids=[int(x) for x in f[7].split(',') if x]
        # A harvested live giver or a matching current-Forever ATT relationship
        # is independent evidence; ordinary donor references remain excluded.
        verified=[n for n in npcids if qid in native or n in giver_proof[qid]]
        att=att_quest.get(qid,{})
        if not verified and qid in native:verified=att.get('givers',[])
        if not verified:continue
        pointids=[]
        for npc in sorted(set(verified)):
            fallback=[att['point']] if att.get('point') and len(att.get('givers',[]))==1 and npc in att['givers'] else []
            if positions(npc,fallback):pointids.append(npc)
        if not pointids:continue
        patch={'givers':pointids,'source':'AllTheThings-Forever'}
        for key in ('requiredFaction','requiredRaceIDs','requiredClasses','clearRaceMask','exclusiveTo','availabilityUnknown'):
            if key in att:patch[key]=att[key]
        if qid in native:
            if f[0] not in ('','?'):patch['minLevel']=int(f[0])
            if f[1]:patch['level']=int(f[1])
            for key,idx in [('requiredRaces',3),('requiredClasses',4)]:
                if f[idx]:patch[key]=int(f[idx])
            for key,idx in [('preQuestSingle',18),('preQuestActive',19),('preQuestGroup',20),('exclusiveTo',21)]:
                if f[idx]:patch[key]=sorted(set(map(int,f[idx].split(','))))
        if patch.get('minLevel') is None and base['Quests'][qid].get('minLevel') is None and att.get('minLevel'):patch['minLevel']=att['minLevel']
        if not any(base['Quests'][qid].get(k) or patch.get(k) for k in ('preQuestSingle','preQuestGroup')):
            for key in ('preQuestSingle','preQuestGroup'):
                if att.get(key):patch[key]=att[key]
        quests[qid]=patch
    recipe_vendors={};relations=[]
    for npc,row in sorted(vendors.items()):
        spells=sorted({spell for item in row['items'] for spell in item_spells[item]})
        if not spells:continue
        places=positions(npc,row['points'])
        recipe_vendors[npc]={'name':row['name'] or 'NPC '+str(npc),'faction':row['faction'],'points':places,'sourceFiles':sorted(row['files'])}
        for spell in spells:relations.append([spell,npc,profession['recipes'][spell]['itemID']])
    # The current Forever source now enables the cache's recipe rows. Its
    # object identity and quest unlock do not supply a floor coordinate.
    object_sources=[]
    for path,text in source_files:
        if not path.endswith('/dire maul.lua'):continue
        for identifier,body,_,_ in blocks(text,'o'):
            if identifier!=179501 or inactive(body) or integer(field(body,'sourceQuest'))!=5525:continue
            items=set(map(int,re.findall(r'\bi\(\s*(\d+)\b',mask_lua(body))))
            recipes=sorted([[spell,item]for item in items for spell in item_spells[item]])
            if recipes:object_sources.append({'id':179501,'name':"Knot Thimblejack's Cache",'dungeonID':'diremaul_north',
                'requiredQuest':5525,'recipes':recipes,'sourceFile':path})
    objectives={}
    for qid,row in read_packed_table(core/'HarvestPlaces.lua','LoadObjectivePlaces').items():
        # The source records progress with native objective indices. Retain the
        # approximation marker and never rematch by translated objective text.
        if qid not in base['Quests']:continue
        parts=[]
        for group in row.split('|'):
            index,spawn=group.split(':',1);places,_=parse_spawns(spawn,areas)
            pts=[list(p) for p in places]
            if pts:parts.append({'index':int(index),'points':pts})
        if parts:objectives[qid]=parts
    used={n for q in quests.values() for n in q['givers']}
    facts={'kind':'reviewed-forever-zone-sources','date':REVIEW_DATE,
        'questDB':{'version':QVERSION,'archiveSHA256':QSHA,'url':QURL,
                   'files':{str(p.relative_to(qroot)):hashlib.sha256(p.read_bytes()).hexdigest() for p in sorted(qroot.rglob('*.lua'))}},
        'allTheThings':{'revision':REV,'url':'https://github.com/ATTWoWAddon/AllTheThings/tree/'+REV,'files':sources},
        'questGivers':{n:{'name':names.get(n),'points':npc_points[n]} for n in sorted(used)},
        'quests':quests,'recipeVendors':recipe_vendors,'recipeRelations':relations,'observedObjectives':objectives,
        'recipeObjects':object_sources,
        'recipeAdditionsSHA256':hashlib.sha256(RECIPE_ADDITIONS.read_bytes()).hexdigest()}
    if previous.get('wowhead'):facts['wowhead']=previous['wowhead']
    FACTS.write_text(json.dumps(facts,ensure_ascii=False,indent=2)+'\n')
    manifest={'factsSHA256':hashlib.sha256(FACTS.read_bytes()).hexdigest(),'questCount':len(quests),'giverNPCs':len(used),
              'giverPoints':sum(len(npc_points[n]) for n in used),'giverMaps':sorted({p[0] for n in used for p in npc_points[n]}),
              'recipeVendors':len(recipe_vendors),'recipeRelations':len(relations),'recipesWithVendors':len({r[0] for r in relations}),
              'vendorMaps':sorted({p[0] for v in recipe_vendors.values() for p in v['points']}),'observedObjectiveQuests':len(objectives)}
    direct=facts.get('wowhead')
    if direct:
        manifest.update(wowheadVendorNPCs=len(direct['vendorReview']),wowheadVendorCorrections=len(direct['vendorPositions']),
            wowheadObjectiveQuests=len(direct['objectives']),wowheadObjectivePoints=sum(len(r['points'])for rows in direct['objectives'].values()for r in rows),
            wowheadQuestCoordinateCorrections=len(direct['questCoordinates']))
    MANIFEST.write_text(json.dumps(manifest,indent=2)+'\n');print(json.dumps(manifest,indent=2))


def build():
    raw=FACTS.read_bytes();manifest=json.loads(MANIFEST.read_text())
    if hashlib.sha256(raw).hexdigest()!=manifest['factsSHA256']:raise ValueError('Unreviewed zone-source facts')
    facts=json.loads(raw)
    if facts['kind']!='reviewed-forever-zone-sources':raise ValueError('Wrong facts schema')
    additions=RECIPE_ADDITIONS.read_bytes()
    if hashlib.sha256(additions).hexdigest()!=facts['recipeAdditionsSHA256']:raise ValueError('Recipe additions changed since review')
    out=['-- Generated by tools/import_zone_sources.py; factual Forever source relations only.',
         '-- MIT: LibQuestDB / AllTheThings. See ThirdParty/Notices/NOTICE-ZoneSources.md.',
         'local _,PC=...','local Q=PC.Data.Quests','local P=PC.ProfessionData','local N={}',
         'local function copy(t)local out={};for k,v in pairs(t or {}) do out[k]=v end;return out end']
    additions=json.loads(additions)
    for spell,record in sorted(additions['recipes'].items(),key=lambda x:int(x[0])):
        out.append('if not P.recipes['+spell+'] then P.recipes['+spell+']='+lua(record)+' end')
    for npc,row in sorted(facts['questGivers'].items(),key=lambda x:int(x[0])):
        direct=facts.get('wowhead',{}).get('vendorPositions',{}).get(npc)
        places=[[p['mapID'],p['x'],p['y']] for p in direct['locations']] if direct else row['points']
        points=[{'mapID':p[0],'x':p[1],'y':p[2],'npcID':int(npc),'label':direct['name'] if direct else row['name'],'confirmed':True,'sourceVerified':True,'source':'Wowhead' if direct else 'ForeverZoneSources'} for p in places]
        if direct:
            for point in points:point['sourceURL']=direct['sourceURL']
        out.append('N['+npc+']='+lua(points))
    # Merge any earlier verified starts, without retaining duplicate identity or
    # duplicate coordinates from a second independently reviewed publication.
    out+=['local function addUnique(target,point)',
          ' for _,old in ipairs(target) do',
          '  if PC.GetQuestPoint then old=PC:GetQuestPoint(old) end',
          '  if old and old.mapID==point.mapID and (old.npcID==point.npcID or old.x==point.x and old.y==point.y) then return end',
          ' end', ' target[#target+1]=point','end',
          '-- Each patch is a fresh record. Never write into a pooled quest or start list.',
          'local function quest(id,clearRaceMask,q,npc,...)',
          ' local original=Q[id];if not original then return end',
          ' for key,value in pairs(original) do if q[key]==nil then q[key]=value end end',
          ' if clearRaceMask then q.requiredRaces=nil end',
          ' local points=N[npc]',
          ' if not ... and #points==1 and (not q.starts or #q.starts==0) then',
          '  q.starts=points',
          ' else',
          '  q.starts=copy(q.starts)',
          '  for _,point in ipairs(points) do addUnique(q.starts,point) end',
          '  for i=1,select("#",...) do',
          '   for _,point in ipairs(N[select(i,...)]) do addUnique(q.starts,point) end',
          '  end',
          ' end',
          ' Q[id]=q',
          'end']
    for qid,patch in sorted(facts['quests'].items(),key=lambda x:int(x[0])):
        props={k:v for k,v in patch.items() if k not in ('givers','source','clearRaceMask')}
        givers=','.join(map(str,patch['givers']))
        clear=lua(bool(patch.get('clearRaceMask')))
        out.append(f'quest({qid},{clear},{lua(props)},{givers})')
    # Independent Forever chain checks. Copy pooled records before changing
    # any relationship. See NOTICE-ZoneSources for sources and exact scope.
    chain=(92914,96010,96018,93016,93394,93341,93594,93404,93601,93604,93606,93609)
    previous=dict(zip(chain[1:],chain))
    previous.update({93450:93394,93546:93450})
    out+=['-- Shen\'dralas unlocks and the Vindael branch.',
          'for id,previous in pairs('+lua(previous)+') do',
          ' if Q[id] then local q=copy(Q[id]);q.preQuestSingle={previous};',
          '  if id==93546 then q.preQuestGroup=nil end',
          '  Q[id]=q end','end']
    for qid,records in sorted(facts['observedObjectives'].items(),key=lambda x:int(x[0])):
        objs=[]
        for record in records:
            points=[{'mapID':p[0],'x':p[1]/10000,'y':p[2]/10000,'approximate':True,'confirmed':True,'source':'LibQuestDB','sourceVersion':facts['questDB']['version']} for p in record['points']]
            objs.append({'type':'event','index':record['index'],'indexVerified':True,'observed':True,'points':points})
        out.append('do local original=Q['+qid+'];if original then local q=copy(original);Q['+qid+']=q;local keep={};for _,o in ipairs(q.objectives or {}) do if not (o.observed==true and o.indexVerified==true) then keep[#keep+1]=o end end;for _,o in ipairs('+lua(objs)+') do keep[#keep+1]=o end;q.objectives=keep end end')
    for npc,row in sorted(facts['recipeVendors'].items(),key=lambda x:int(x[0])):
        source={'name':row['name'],'faction':row['faction'],'locations':[{'mapID':p[0],'x':p[1],'y':p[2]} for p in row['points']],
                'locationReference':'ForeverZoneSources','sourceVerified':True}
        out.append('do local s=copy(P.sources["npc:'+npc+'"]);local v='+lua(source)+';for k,value in pairs(v) do s[k]=value end;P.sources["npc:'+npc+'"] =s end')
    # Existing historical cost/stock assumptions are deliberately not promoted.
    out+=['local function vendor(spell,npc,item,requiredQuest,questName)',
          ' local r=P.recipes[spell];if not r or r.itemID~=item then return end',
          ' r.sources=copy(r.sources);local cost;for i=#r.sources,1,-1 do local s=r.sources[i];if s.kind=="vendor" and s.sourceID==npc then if s.confirmed==true and not s.borrowed then cost=s.cost end;table.remove(r.sources,i) end end',
          ' r.sources[#r.sources+1]={kind="vendor",sourceID=npc,confirmed=true,sourceVerified=true,source="ForeverZoneSources",cost=cost,requiredQuest=requiredQuest,questName=questName}', 'end']
    requirements={(r['spellID'],r['npcID'],r['itemID']):r for r in additions['vendorRequirements']}
    for spell,npc,item in facts['recipeRelations']:
        quest=requirements.pop((spell,npc,item),None)
        args=','+str(quest['questID'])+','+lua(quest['name']) if quest else ''
        out.append(f'vendor({spell},{npc},{item}{args})')
    if requirements:raise ValueError('Quest requirement has no matching vendor offer')
    for source in facts.get('recipeObjects',[]):
        identifier=source['id']
        entity={'id':identifier,'name':source['name'],'dungeonID':source['dungeonID'],'requiredQuest':source['requiredQuest'],
            'locations':[],'locationReference':'ForeverZoneSources','sourceVerified':True}
        out.append('P.sources["object:'+str(identifier)+'"]='+lua(entity))
        for spell,item in source['recipes']:
            relation={'kind':'object','sourceID':identifier,'confirmed':True,'sourceVerified':True,'source':'ForeverZoneSources'}
            out.append('do local r=P.recipes['+str(spell)+'];if r and r.itemID=='+str(item)+' then r.sources=copy(r.sources);local found=false;for _,s in ipairs(r.sources)do if s.kind=="object" and s.sourceID=='+str(identifier)+' then found=true end end;if not found then r.sources[#r.sources+1]='+lua(relation)+';r.sourceTotals=copy(r.sourceTotals);r.sourceTotals.object=(r.sourceTotals.object or 0)+1 end end end')
    direct=facts.get('wowhead',{})
    for qid,record in sorted(direct.get('questUpdates',{}).items()):
        # Preserve any existing quest data when adding a verified turn-in.
        out.append('do local q=copy(Q['+qid+']);for k,v in pairs('+lua(record['fields'])+') do q[k]=v end;Q['+qid+']=q end')
    for qid,npcs in sorted(direct.get('questCoordinates',{}).items(),key=lambda x:int(x[0])):
        if any(str(npc) not in facts['questGivers'] for npc in npcs):raise ValueError('Quest coordinate correction lacks an exact giver identity')
        wanted={npc:True for npc in npcs}
        out.append('do local original=Q['+qid+'];if original then local q=copy(original);local wanted='+lua(wanted)+';for _,key in ipairs({"starts","ends","referenceStarts","referenceEnds"})do if q[key]then local list={};for _,raw in ipairs(q[key])do local p=PC.GetQuestPoint and PC:GetQuestPoint(raw)or raw;if p and wanted[p.npcID]then for _,new in ipairs(N[p.npcID])do addUnique(list,new)end;else list[#list+1]=raw end end;q[key]=list end end;Q['+qid+']=q end end')
    for npc,row in sorted(direct.get('vendorPositions',{}).items(),key=lambda x:int(x[0])):
        source={'name':row['name'],'locations':row['locations'],'locationReference':'WowheadForever',
                'sourceVerified':True,'sourceURL':row['sourceURL']}
        out.append('do local s=copy(P.sources["npc:'+npc+'"]);local v='+lua(source)+';for k,value in pairs(v)do s[k]=value end;P.sources["npc:'+npc+'"] =s end')
    for qid,records in sorted(direct.get('objectives',{}).items(),key=lambda x:int(x[0])):
        for record in records:
            objective={k:record[k] for k in ('type','id','index','points')}
            objective['indexVerified']=True
            out.append('do local original=Q['+qid+'];if original then local q=copy(original);local list=copy(q.objectives);local new='+lua(objective)+';local match;local observed=false;for i,o in ipairs(list)do if o.observed and o.indexVerified and o.index==new.index then observed=true end;if not match and o.type==new.type and o.id==new.id then match=i end end;if not observed then if match then local old=list[match];if #(old.points or {})==0 then local o=copy(old);o.points=new.points;o.index=new.index;o.indexVerified=true;list[match]=o end;else list[#list+1]=new end end;q.objectives=list;Q['+qid+']=q end end')
    for record in direct.get('recipeSources',[]):
        spell,kind,identifier=record['spellID'],record['kind'],record['sourceID']
        entity={'id':identifier,'name':record['name'],'locations':record['locations'],'locationReference':'WowheadForever',
                'sourceVerified':True,'sourceURL':record['sourceURL']}
        relation={'kind':kind,'sourceID':identifier,'confirmed':True,'sourceVerified':True,'source':'WowheadForever','sourceURL':record['sourceURL']}
        source_key=('quest:' if kind=='quest' else 'npc:')+str(identifier)
        out.append('do local s=copy(P.sources['+lua(source_key)+']);for k,v in pairs('+lua(entity)+')do s[k]=v end;P.sources['+lua(source_key)+']=s end')
        out.append('do local original=P.recipes['+str(spell)+'];if original then local r=copy(original);r.sources=copy(r.sources);local found=false;for i,s in ipairs(r.sources)do if s.kind=='+lua(kind)+' and s.sourceID=='+str(identifier)+' then r.sources[i]='+lua(relation)+';found=true end end;if not found then r.sources[#r.sources+1]='+lua(relation)+';r.sourceTotals=copy(r.sourceTotals);r.sourceTotals['+lua(kind)+']=(r.sourceTotals['+lua(kind)+']or 0)+1 end;P.recipes['+str(spell)+']=r end end')
    out+=['-- Build only the small giver index once; no spawn expansion on movement.',
          'local index={};for id,q in pairs(Q) do if not q.hidden then local seen={};for _,p in ipairs(q.starts or {}) do if PC.GetQuestPoint then p=PC:GetQuestPoint(p) end;if p and p.mapID and not seen[p.mapID] then seen[p.mapID]=true;local z=index[p.mapID] or {};index[p.mapID]=z;z[#z+1]=id end end end end',
          'for _,z in pairs(index) do table.sort(z) end;PC.Data.QuestStarterIndex=index',
          'local overview=PC.Data.QuestOverviewStarterIndex; if overview then for map,ids in pairs(index) do local merged=copy(overview[map]);local seen={};for _,id in ipairs(merged)do seen[id]=true end;for _,id in ipairs(ids)do if not seen[id]then merged[#merged+1]=id;seen[id]=true end end;table.sort(merged);overview[map]=merged end end',
          'PC.Data.ZoneSourceCatalog='+lua({k:v for k,v in manifest.items() if k!='factsSHA256'})]
    return '\n'.join(out)+'\n'

if __name__=='__main__':
    parser=argparse.ArgumentParser(description=__doc__);parser.add_argument('--review',type=Path);parser.add_argument('--check',action='store_true')
    parser.add_argument('--client-tables', type=Path, help='Forever CSV directory for --review')
    args = parser.parse_args()
    if args.review:
        if not args.client_tables:
            parser.error('--review requires --client-tables')
        review(args.review, args.client_tables)
    result=build();target=ROOT/'PahnsCodex/Data/ZoneSources.lua'
    if args.check:
        if target.read_text()!=result:raise SystemExit('Zone-source catalogue stale')
    else:target.write_text(result)
    print('Reviewed zone sources verified.')
