#!/usr/bin/env python3
"""Fill reviewed quest and recipe gaps with small, attributed Forever facts.

HTML is inert input, never executed or distributed. The fact-only snapshot
keeps this supplement reproducible without storing website code or prose.
"""
from __future__ import annotations

import argparse
import hashlib
from html import unescape
import json
from pathlib import Path
import re

from import_journal_data import normal_name, own_table
from import_dungeon_data import lua_value

ROOT=Path(__file__).resolve().parents[1]
FACTS=ROOT/'tools/wowhead_supplement_facts.json'
MANIFEST=ROOT/'tools/wowhead_supplement_manifest.json'
OUTPUT=ROOT/'PahnsCodex/Data/Wowhead.lua'
TYPE_IDS={'quest':5,'spell':6,'item':3,'npc':1,'object':2}


def positive(value):
    return type(value) is int and 0<value<2**31


def identity(text,kind,identifier):
    match=re.search(r'g_pageInfo\s*=\s*\{\s*"?type"?:\s*(\d+),\s*"?typeId"?:\s*(\d+),\s*"?name"?:\s*("(?:\\.|[^"\\])*")',text)
    if not match or int(match[1])!=TYPE_IDS[kind] or int(match[2])!=identifier:
        raise ValueError('Wrong page identity')
    if f'www.wowhead.com/forever/{kind}={identifier}' not in text:
        raise ValueError('Page does not identify the Forever URL')
    own_record=False
    for payload in re.finditer(r'WH\.Gatherer\.addData\('+str(TYPE_IDS[kind])+r',\s*16,\s*',text):
        rows,_=json.JSONDecoder().raw_decode(text[payload.end():])
        if isinstance(rows,dict) and str(identifier) in rows:own_record=True
    if not own_record:raise ValueError('Missing exact Forever-environment entity record')
    return json.loads(match[3])


def listview(text,key):
    match=re.search(r"new Listview\(\{\s*template:\s*'[^']+',\s*id:\s*'"+re.escape(key)+"'",text)
    if not match:return []
    tail=text[match.end():].split('new Listview(',1)[0]
    data=re.search(r'\bdata\s*:\s*\[',tail)
    if not data:return []
    rows,_=json.JSONDecoder().raw_decode(tail[data.end()-1:])
    return rows if isinstance(rows,list) else []


def change_state(row):
    row=dict(row)
    if 'envChange' in row:row['envChange']={'status':row['envChange'].get('status')}
    return row


def extract(text,kind,identifier):
    name=identity(text,kind,identifier)
    result={'name':name,'id':identifier,'kind':kind}
    if kind=='quest':
        marker=re.search(r'new Mapper\(',text)
        result['maps']=json.JSONDecoder().raw_decode(text[marker.end():])[0]['objectives'] if marker else {}
        start=text.find('<h1 class="heading-size-1"')
        main=text[start:] if start>=0 else ''
        table=re.search(r'<table class="icon-list">(.*?)</table>',main,re.S)
        requirements=[]
        for row in re.findall(r'<tr\b[^>]*data-icon-list-quantity[^>]*>.*?</tr>',table[1] if table else '',re.S):
            count=re.search(r'data-icon-list-quantity="(\d+)"',row)
            targets=re.findall(r'href="/forever/(item|npc|object)=(\d+)[^"]*"[^>]*>(.*?)</a>',row,re.S)
            if len(targets)!=1 or not count:continue
            entity,identifier_raw,label=targets[0]
            requirements.append({'type':{'npc':'monster','item':'item','object':'object'}[entity],
                'id':int(identifier_raw),'count':int(count[1]),'name':unescape(re.sub('<[^>]+>','',label)),
                'slain':bool(re.search(r'</a>\s+slain\b',row))})
        result['requirements']=requirements
    elif kind=='spell':
        marker=re.search(r'\$\.extend\(g_spells\['+str(identifier)+r'\],\s*',text)
        if not marker:raise ValueError('Missing own spell metadata')
        tail=re.sub(r'([,{])\s*difficulties\s*:',r'\1"difficulties":',text[marker.end():],count=1)
        metadata,_=json.JSONDecoder().raw_decode(tail)
        result['metadata']=change_state({k:metadata[k] for k in ('id','name','skill','creates','learnedat','envChange') if k in metadata})
        result['trainers']=[change_state({k:r[k] for k in ('id','name','location','envChange','classicEra') if k in r}) for r in listview(text,'taught-by-npc')]
        result['items']=[change_state({k:r[k] for k in ('id','name','sourcemore','envChange','classicEra') if k in r}) for r in listview(text,'taught-by-item')]
    elif kind=='item':
        result['vendors']=[change_state({k:r[k] for k in ('id','name','react','location','envChange','classicEra') if k in r}) for r in listview(text,'sold-by')]
        result['objects']=[{k:r[k] for k in ('id','name','count','outof','classicEra') if k in r} for r in listview(text,'contained-in-object')]
    else:
        marker=re.search(r'(?:var\s+)?g_mapperData\s*=\s*',text)
        result['maps']=json.JSONDecoder().raw_decode(text[marker.end():])[0] if marker else {}
    return result


def current(row):
    return not row.get('classicEra') and row.get('envChange',{}).get('status') not in ('removed','retired')


def positions(rows,map_id,source_url,kind=None,identifier=None,label=None):
    result=[];seen=set()
    if not positive(map_id):return result
    for xy in rows:
        if not isinstance(xy,list) or len(xy)!=2 or any(type(n) not in (int,float) or not 0<=n<=100 for n in xy):continue
        x,y=xy[0]/100,xy[1]/100
        if (x,y) in seen:continue
        seen.add((x,y))
        point={'mapID':map_id,'x':round(x,6),'y':round(y,6),'source':'Wowhead','reference':True,'sourceURL':source_url}
        if label:point['label']=label
        if kind=='npc':point['npcID']=identifier
        elif kind=='object':point['objectID']=identifier
        result.append(point)
    return result


def compile_facts(facts,manifest,quests,profession_data,areas):
    quest_updates={};recipe_updates={};sources={};skipped=[]
    approved=manifest['approvedQuestFrames']
    entities={}
    for key,page in facts.items():
        if page['kind'] not in ('npc','object'):continue
        key_name=f"{page['kind']}:{page['id']}";loc=[]
        for _,levels in page.get('maps',{}).items():
            for level in levels:
                # Entity pages supply their actual UiMapID, not just an AreaID.
                loc.extend(positions(level.get('coords',[]),level.get('uiMapId'),manifest['pages'][key]['url'],page['kind'],page['id'],page['name']))
        entities[key_name]={'id':page['id'],'name':page['name'],'locations':loc,'locationReference':'WowheadForeverReference','approximate':False}
    for key,page in facts.items():
        if page['kind']!='quest':continue
        base=quests.get(page['id'])
        if not base or normal_name(base.get('name',''))!=normal_name(page['name']):raise ValueError('Quest name mismatch: '+key)
        update={'name':base['name'],'starts':[],'ends':[],'objectives':[]}
        for requirement in page['requirements']:
            kind=requirement['type']
            # Non-kill interactions with an NPC are event objectives, not kills.
            if kind=='monster' and not requirement['slain']:kind='event'
            objective={'type':kind,'id':requirement['id'],'count':requirement['count'],'name':requirement['name'],'points':[]}
            update['objectives'].append(objective)
        for area,zone in page['maps'].items():
            frame=approved.get(area)
            if frame is None:
                if any(p.get('point') in ('requirement','sourcerequirement') for level in zone.get('levels',[]) for p in level):skipped.append(key+':unreviewed-area:'+area)
                continue
            if areas.get(int(area),{}).get('uiMapID')!=frame:raise ValueError('Reviewed AreaID/UiMapID binding changed')
            for level in zone.get('levels',[]):
                for entry in level:
                    entity='npc' if entry.get('type')==1 else 'object' if entry.get('type')==2 else None
                    if not entity or not positive(entry.get('id')):continue
                    points=positions(entry.get('coords') or [entry.get('coord',[])],frame,manifest['pages'][key]['url'],entity,entry['id'],entry.get('name'))
                    role=entry.get('point')
                    if role in ('start','end'):
                        update['starts' if role=='start' else 'ends'].extend(points);continue
                    for objective in update['objectives']:
                        if role=='sourcerequirement' and objective['type']=='item' and normal_name(entry.get('item',''))==normal_name(objective['name']):objective['points'].extend(points)
                        elif role=='requirement' and objective['id']==entry['id'] and objective['type']!='item':objective['points'].extend(points)
        # Explicit item-to-source relationships can provide missing quest points.
        for objective in update['objectives']:
            if not objective['points'] and objective['type'] in ('monster','event'):
                entity=entities.get('npc:'+str(objective['id']))
                if entity and normal_name(entity['name'])==normal_name(objective['name']):
                    objective['points'].extend(p for p in entity['locations'] if p['mapID'] in approved.values())
            if objective['type']!='item' or objective['points']:continue
            # A quest mapper can omit current spawns on a new zone map. Join
            # only its stated item-source NPC IDs to exact NPC-page UiMapIDs.
            related_npcs=set()
            for zone in page['maps'].values():
                for level in zone.get('levels',[]):
                    for point in level:
                        if point.get('point')=='sourcerequirement' and point.get('type')==1 and normal_name(point.get('item',''))==normal_name(objective['name']):related_npcs.add(point.get('id'))
            for npc_id in sorted(n for n in related_npcs if positive(n)):
                entity=entities.get('npc:'+str(npc_id))
                if entity:objective['points'].extend(p for p in entity['locations'] if p['mapID'] in approved.values())
            if objective['points']:continue
            item=facts.get('item-'+str(objective['id']),{})
            related=[('npc',r) for r in item.get('vendors',[]) if current(r)]
            related.extend(('object',r) for r in item.get('objects',[]) if current(r) and positive(r.get('count')) and positive(r.get('outof')))
            for kind,row in related:
                entity=entities.get(kind+':'+str(row['id']))
                if entity:objective['points'].extend(entity['locations'])
        # Keep observed objective positions and their verified indices untouched.
        old_objectives=list(base.get('objectives',{}).values())
        if old_objectives:
            update['objectives']=[o for o in update['objectives'] if any(old.get('type')==o['type'] and old.get('id')==o['id'] and not old.get('points') for old in old_objectives)]
        if base.get('starts'):update['starts']=[]
        if base.get('ends'):update['ends']=[]
        if update['starts'] or update['ends'] or any(o['points'] for o in update['objectives']):
            # Exact quest/entity identities and reviewed Forever map frames
            # establish these source facts independently of a local capture.
            update['confirmed']=True
            for point in update['starts']+update['ends']+[p for o in update['objectives']for p in o['points']]:
                point['confirmed']=True;point['reference']=False
            quest_updates[page['id']]=update
    for key,page in facts.items():
        if page['kind']!='spell':continue
        base=profession_data['recipes'].get(page['id']);meta=page['metadata']
        if not base or normal_name(base['names']['enUS'])!=normal_name(page['name']):raise ValueError('Recipe name mismatch: '+key)
        if meta.get('id')!=page['id'] or base.get('professionID') not in meta.get('skill',[]) or not current(meta):continue
        creates=meta.get('creates',[])
        if creates and base.get('craftedItemID')!=creates[0]:raise ValueError('Recipe output identity mismatch')
        update={'name':base['names']['enUS'],'sources':[]}
        existing={(v['kind'],v['sourceID']) for v in base.get('sources',{}).values()}
        def add(kind,row):
            identifier=row.get('id')
            if not positive(identifier) or not current(row) or (kind,identifier) in existing:return
            existing.add((kind,identifier))
            update['sources'].append({'kind':kind,'sourceID':identifier,'confirmed':False,'sourceURL':manifest['pages'][key]['url'],'reference':True})
            source_key=('quest:' if kind=='quest' else 'npc:')+str(identifier)
            if source_key not in profession_data['sources'] and source_key not in sources:
                sources[source_key]=dict(entities.get(source_key) or {'id':identifier,'name':row.get('name',''),'locations':[],'locationReference':'WowheadForeverReference'})
                react=row.get('react',[])
                if len(react)==2:
                    if react[0] in (0,1) and react[1]==-1:sources[source_key]['faction']='Alliance'
                    elif react[1] in (0,1) and react[0]==-1:sources[source_key]['faction']='Horde'
        for row in page.get('trainers',[]):add('trainer',row)
        for item in page.get('items',[]):
            if not positive(item.get('id')) or not current(item):continue
            if base.get('itemID') and base['itemID']!=item['id']:continue
            update['itemID']=item['id']
            for row in facts.get('item-'+str(item['id']),{}).get('vendors',[]):add('vendor',row)
            for source in item.get('sourcemore',[]):
                quest=quests.get(source.get('ti')) if source.get('t')==5 else None
                if quest and normal_name(quest.get('name',''))==normal_name(source.get('n','')):add('quest',{'id':source['ti'],'name':quest['name']})
        if not base.get('requiredSkill') and positive(meta.get('learnedat')):update['requiredSkill']=meta['learnedat']
        if update['sources']:recipe_updates[page['id']]=update
    return {'quests':quest_updates,'recipes':recipe_updates,'sources':sources},sorted(set(skipped))


APPLY=r'''
-- Fill only reviewed gaps; never mutate arrays shared by the original pools.
local function copy(t) local out={} for k,v in pairs(t or {}) do out[k]=v end return out end
local function array(t) local out={} for i,v in ipairs(t or {}) do out[i]=v end return out end
for id,delta in pairs(PC.Data.WowheadSupplement.quests) do
    local original=PC.Data.Quests[id]
    if original and original.name==delta.name and delta.confirmed==true then
        local row=copy(original)
        for _,key in ipairs({"starts","ends"}) do if #(row[key] or {})==0 and #delta[key]>0 then row[key]=delta[key] end end
        if #(original.objectives or {})==0 then row.objectives=delta.objectives
        else
            row.objectives=array(original.objectives)
            for i,old in ipairs(row.objectives) do
                for _,new in ipairs(delta.objectives) do
                    if old.type==new.type and old.id==new.id and #(old.points or {})==0 and #new.points>0 then
                        local objective=copy(old);objective.points=new.points;row.objectives[i]=objective
                    end
                end
            end
        end
        row.wowheadSupplement=true
        PC.Data.Quests[id]=row
        if PC.Data.QuestStarterIndex and #(original.starts or {})==0 and #(row.starts or {})>0 then
            local seen={}
            for _,point in ipairs(row.starts) do
                if PC.GetQuestPoint then point=PC:GetQuestPoint(point) end
                if type(point)=="table" and not seen[point.mapID] then
                    seen[point.mapID]=true
                    local zone=PC.Data.QuestStarterIndex[point.mapID] or {}
                    PC.Data.QuestStarterIndex[point.mapID]=zone
                    local present=false
                    for _,questID in ipairs(zone) do if questID==id then present=true;break end end
                    if not present then zone[#zone+1]=id end
                end
            end
        end
    end
end
local professions=PC.ProfessionData
for key,source in pairs(PC.Data.WowheadSupplement.sources) do if not professions.sources[key] then professions.sources[key]=source end end
for id,delta in pairs(PC.Data.WowheadSupplement.recipes) do
    local original=professions.recipes[id]
    if original and original.names and original.names.enUS==delta.name then
        local row=copy(original);row.sources=array(original.sources);row.sourceTotals=copy(original.sourceTotals)
        for _,source in ipairs(delta.sources) do
            row.sources[#row.sources+1]=source
            row.sourceTotals[source.kind]=(row.sourceTotals[source.kind] or 0)+1
        end
        if not row.itemID then row.itemID=delta.itemID end
        if not row.requiredSkill then row.requiredSkill=delta.requiredSkill end
        row.wowheadSupplement=true;professions.recipes[id]=row
    end
end
'''


def build(source=None):
    raw=FACTS.read_bytes();manifest=json.loads(MANIFEST.read_text())
    if manifest.get('kind')!='reviewed-wowhead-forever-gap-supplement':raise ValueError('Wrong source manifest')
    if hashlib.sha256(raw).hexdigest()!=manifest['factsSHA256']:raise ValueError('Unreviewed fact snapshot')
    facts=json.loads(raw)
    if source:
        for key,page in facts.items():
            data=(source/(key+'.html')).read_bytes()
            if hashlib.sha256(data).hexdigest()!=manifest['pages'][key]['sha256']:raise ValueError('Unreviewed HTML: '+key)
            if extract(data.decode('utf-8'),page['kind'],page['id'])!=page:raise ValueError('Fact extraction differs: '+key)
    # Fill the actual installed catalog. An offline reference that was removed
    # from that catalog must not suppress a reviewed live-source replacement.
    quests=own_table(ROOT/'PahnsCodex/Data/Quests.lua','PC.Data.Quests')
    professions=own_table(ROOT/'PahnsCodex/Data/Professions.lua','PC.ProfessionData')
    areas=own_table(ROOT/'PahnsCodex/Data/Quests.lua','PC.Data.Areas')
    # Keep the reviewed snapshot intact, but omit pages for recipes no
    # longer in the install. Remaining pages still pass all identity checks.
    omitted={key for key,page in facts.items() if page['kind']=='spell'
             and page['id'] not in professions['recipes']}
    for key in omitted:
        del facts[key]
        del manifest['pages'][key]
    supplement,skipped=compile_facts(facts,manifest,quests,professions,areas)
    catalog={'retrievedDate':manifest['retrievedDate'],'source':'Wowhead Forever','dataEnvironment':16,'factsSHA256':manifest['factsSHA256'],
        'reference':True,'verifiedInClient':False,'complete':False,'pages':manifest['pages'],'skippedMapFrames':skipped,
        'stats':{'quests':len(supplement['quests']),'recipes':len(supplement['recipes']),
                 'recipeSources':sum(len(r['sources']) for r in supplement['recipes'].values()),
                 'questPositions':sum(len(r['starts'])+len(r['ends'])+sum(len(o['points']) for o in r['objectives']) for r in supplement['quests'].values())}}
    output=('-- Generated by tools/import_wowhead_supplement.py. Exact Forever IDs and factual relationships only.\n'
        '-- No website code, guides, comments or pictures are distributed. See ThirdParty/Notices/NOTICE-Wowhead.md.\n'
        'local _,PC=...\nPC.Data=PC.Data or {}\nPC.Data.WowheadCatalog='+lua_value(catalog)+'\n'
        'PC.Data.WowheadSupplement='+lua_value(supplement)+'\n'+APPLY)
    return output,catalog


if __name__=='__main__':
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--source',type=Path)
    parser.add_argument('--check',action='store_true')
    args=parser.parse_args();output,catalog=build(args.source)
    if args.check:
        if OUTPUT.read_text()!=output:raise SystemExit('Generated Wowhead supplement is stale')
    else:OUTPUT.write_text(output,encoding='utf-8')
    print(json.dumps(catalog['stats'],sort_keys=True))
