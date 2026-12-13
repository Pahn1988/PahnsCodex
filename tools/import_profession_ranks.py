#!/usr/bin/env python3
"""Build the profession-rank directory from reviewed Forever literal facts.

--check needs only the checked-in JSON. --review verifies pinned inert upstream
snapshots. No upstream Lua, website scripts, descriptions or guides are shipped.
"""
from pathlib import Path
import argparse,hashlib,json,re
from collections import defaultdict
from import_zone_sources import blocks,field,integer,mask_lua
from forever_tables import world_areas
from import_quest_data import lua,read_packed_table,parse_spawns,SEPARATOR
ROOT=Path(__file__).resolve().parents[1]
FACTS=ROOT/'tools/profession_rank_facts.json';MANIFEST=ROOT/'tools/profession_rank_manifest.json'
REV='8cdb0290d2e3604b20ea9a686392b4167c319eae'
PROFS={129:('FIRST_AID','first aid','First Aid','Erste Hilfe'),164:('BLACKSMITHING','blacksmithing','Blacksmithing','Schmiedekunst'),165:('LEATHERWORKING','leatherworking','Leatherworking','Lederverarbeitung'),171:('ALCHEMY','alchemy','Alchemy','Alchemie'),182:('HERBALISM','herbalism','Herbalism','Kräuterkunde'),185:('COOKING','cooking','Cooking','Kochkunst'),186:('MINING','mining','Mining','Bergbau'),197:('TAILORING','tailoring','Tailoring','Schneiderei'),202:('ENGINEERING','engineering','Engineering','Ingenieurskunst'),333:('ENCHANTING','enchanting','Enchanting','Verzauberkunst'),356:('FISHING','fishing','Fishing','Angeln'),393:('SKINNING','skinning','Skinning','Kürschnerei')}
RANKS=['APPRENTICE','JOURNEYMAN','EXPERT','ARTISAN']

def balanced(text,start):
    mask=mask_lua(text);depth=1;end=start+1
    while depth and end<len(mask):
        depth+=int(mask[end]=='{')-int(mask[end]=='}');end+=1
    if depth:raise ValueError('Unbalanced literal rank header')
    return text[start+1:end-1]


def review(research, client_tables):
    from bs4 import BeautifulSoup # extraction only, not a build/runtime dependency
    previous=research.parent/'beta25'
    tree={x['path']:x for x in json.loads((previous/'att-tree.json').read_text())['tree']}
    inputs={}
    def att(path):
        p=research/'att'/path
        if not p.exists():p=previous/'att'/path
        b=p.read_bytes();assert hashlib.sha1(b'blob '+str(len(b)).encode()+b'\0'+b).hexdigest()==tree[path]['sha'],path
        inputs[path]=hashlib.sha256(b).hexdigest();return b.decode('utf-8-sig')
    requirementPath='.contrib/.db/forever/.config/exports/Skill Level Requirements.lua'
    requirements={int(k):int(v)for k,v in re.findall(r'^\s*\[(\d+)\]\s*=\s*(\d+),',att(requirementPath),re.M)}
    itemdb=att('.contrib/.db/forever/.config/exports/ItemDB.lua')
    maps={k:int(v)for k,v in re.findall(r'^\s*([A-Z][A-Z_0-9]+)\s*=\s*(\d+);',att('.contrib/.db/forever/.config/constants/maps.lua'),re.M)}
    # Exact current zone constants, not Era IDs or guessed map rectangles.
    def coords(value):
        m=value and re.fullmatch(r'\{\s*(\d+(?:\.\d+)?)\s*,\s*(\d+(?:\.\d+)?)\s*,\s*MAP\.([A-Z_0-9]+)\s*,?\s*\}',value)
        if m and m[3]in maps and 0<=float(m[1])<=100 and 0<=float(m[2])<=100:return {'mapID':maps[m[3]],'x':float(m[1])/100,'y':float(m[2])/100}
    professions={};selector={};teacherEvidence={}
    for prof,(token,filename,en,de)in PROFS.items():
        path=f'.contrib/.db/forever/professions/{filename}.lua';text=att(path);ranks={}
        db=att(f'.contrib/.db/forever/profession db/{filename}.lua')
        for h in re.finditer(r'header\(HEADERS\.SpellWithRank,\s*(\d+)\s*,\s*\{',mask_lua(text)):
            spell=int(h[1]);body=balanced(text,h.end()-1);key=field(body,'symselector')
            m=key and re.fullmatch(r'SymSelector\.('+token+r'_('+'|'.join(RANKS)+r'))',key)
            if not m:continue
            tier=RANKS.index(m[2])+1;rank={'tier':tier,'spellID':spell,'cap':tier*75,'method':'trainer','requiredSkill':requirements[spell],'sourceRefs':[]}
            # A selector for high-skill recipes is NOT evidence that the NPC
            # teaches the rank itself. Require the exact rank-spell row inside.
            taught=False
            for rid,record,_,_ in blocks(body,'r'):
                if rid==spell and integer(field(record,'rank'))==tier:
                    taught=True;level=integer(field(record,'lvl'))
                    if level:rank['requiredLevel']=level
            if taught:selector[m[1]]=(prof,tier);teacherEvidence[(prof,tier)]={'file':path,'spellID':spell}
            ranks[tier]=rank
        # Native teaching-item mappings establish the three Expert rank books.
        if prof in (129,185,356):
            expected={129:16084,185:16072,356:16083}[prof]
            match=re.search(r'^i\('+str(expected)+r',\s*(\d+)\);',db,re.M);assert match
            spell=int(match[1]);record=re.search(r'\['+str(expected)+r'\]=(\{[^\n]*\})',itemdb);assert record
            requireSkill=re.search(r'\brequireSkill=(\d+)',record[1]);assert requireSkill and int(requireSkill[1])==prof
            name=re.search(r'\bname="([^"\n]+)"',record[1]);assert name
            rank=ranks.setdefault(3,{'tier':3,'spellID':spell,'cap':225,'sourceRefs':[]})
            assert rank['spellID']==spell
            rank.update(method='book',itemID=expected,itemName=name[1],requiredSkill=requirements[spell])
            level=re.search(r'\blvl=(\d+)',record[1])
            if level:rank['requiredLevel']=int(level[1])
            else:rank.pop('requiredLevel',None) # no fabricated book level
            # Secondary artisan is a reward quest at 225, not the spell's
            # internal 200-skill ability boundary.
            rank=ranks.setdefault(4,{'tier':4,'cap':300,'sourceRefs':[]})
            rank.update(method='quest',requiredSkill=225,requiredLevel=35)
        assert set(ranks)=={1,2,3,4},(prof,ranks)
        for rank in ranks.values():rank['id']=f"rank:{prof}:{rank['tier']}"
        professions[prof]={'id':prof,'names':{'enUS':en,'deDE':de},'ranks':[ranks[t]for t in range(1,5)]}
    sources={};bindings=defaultdict(set)
    files=[x['path']for x in json.loads((previous/'att-zone-inputs.json').read_text())]
    files+=['.contrib/.db/forever/dungeons & raids/uldaman.lua']
    for path in files:
        text=att(path)
        for npc,body,_,_ in blocks(text,'n'):
            sym=field(body,'sym') or ''
            keys=re.findall(r'SymSelector\.select\("([A-Z_]+)"\)',sym)
            relevant=[k for k in keys if k in selector]
            if not relevant:continue
            if field(body,'u') or 'REMOVED' in (field(body,'timeline')or''):continue
            point=coords(field(body,'coord'))
            # Annora has a proven dungeon location but no reviewed NPC point.
            # Keep the location as a map-browse target, never an entrance pin.
            dungeon='uldaman' if npc==11073 and 'uldaman' in path else None
            if not point and not dungeon:continue
            first=re.match(r'\s*--\s*([^\r\n]+)',body)
            name=first[1].split(' <')[0].strip()if first else 'NPC '+str(npc)
            race=field(body,'races');faction=race.removesuffix('_ONLY').title()if race in('ALLIANCE_ONLY','HORDE_ONLY')else None
            source={'npcID':npc,'name':name,'kind':'trainer','faction':faction,'sourceFile':path}
            if point:source.update(point)
            if dungeon:source.update(dungeonID=dungeon,mapID=230,zoneName='Uldaman',note='annora')
            if npc in sources:
                assert sources[npc].get('mapID')==source.get('mapID'),('multiple maps need explicit review',npc)
            else:sources[npc]=source
            for key in relevant:bindings[selector[key]].add(npc)
    # The guide is used only for the explicit secondary book/quest methods and
    # the exceptional Annora gate. No trainer-title/rank inference is imported.
    guideInputs=json.loads((research/'guide-inputs.json').read_text());pages={};guideManifest=[]
    for row in guideInputs:
        raw=(research/f"guide-{row['professionID']}.html").read_bytes();assert hashlib.sha256(raw).hexdigest()==row['sha256']
        pages[row['professionID']]=BeautifulSoup(raw,'html.parser')
        guideManifest.append({k:row[k]for k in('professionID','url','sha256')})
    qroot=previous/'questdb/QuestDB';areas=world_areas(client_tables);core=qroot/'Data/Forever/_core'
    spawns=read_packed_table(core/'NPCSpawns.lua','LoadNPCSpawns');spawns.update(read_packed_table(core/'HarvestNPCs.lua','LoadNPCSpawns'))
    def special(prof,tier,npc,faction,quest=None):
        soup=pages[prof];links=[a for a in soup.select('a[href]')if re.search(r'/npc='+str(npc)+r'\b',a['href'])];assert links,(prof,npc)
        name=links[0].get_text(' ',strip=True)
        points,_=parse_spawns(spawns.get(npc,''),areas) if spawns.get(npc) else ([],0)
        assert points,(prof,npc,'no actual map point')
        mapID,x,y=points[0];sources[npc]={'npcID':npc,'name':name,'kind':'vendor'if tier==3 else 'trainer','faction':faction,'mapID':mapID,'x':x/10000,'y':y/10000,'sourceGuide':prof}
        rank=professions[prof]['ranks'][tier-1]
        ref={'npcID':npc}
        if quest:
            qlinks=[a for a in soup.select('a[href]')if re.search(r'/quest='+str(quest)+r'\b',a['href'])];assert qlinks,(prof,quest)
            ref.update(questID=quest,questName=qlinks[0].get_text(' ',strip=True))
        rank['sourceRefs'].append(ref)
    for (prof,tier),npcs in sorted(bindings.items()):
        rank=professions[prof]['ranks'][tier-1]
        if rank['method']=='trainer':rank['sourceRefs']=[{'npcID':n,'selector':PROFS[prof][0]+'_'+RANKS[tier-1]}for n in sorted(npcs)]
    special(129,3,2805,'Alliance');special(129,3,13476,'Horde')
    special(185,3,3955,'Alliance');special(185,3,12033,'Horde')
    special(356,3,2626,None)
    special(129,4,12939,'Alliance',6624);special(129,4,12920,'Horde',6622)
    special(185,4,8125,None,6610);special(356,4,12919,None,6607)
    # Current Forever written guide explicitly gives 225 for Annora, whereas
    # the skill-line ability export has 200. Preserve both facts; do not treat
    # the ability boundary as the NPC's documented training prerequisite.
    annoraText=pages[333].get_text(' ',strip=True)
    assert 'Annora' in annoraText and 'Artisan' in annoraText
    rank=professions[333]['ranks'][3];rank['abilitySkillBoundary']=rank['requiredSkill'];rank['requiredSkill']=225
    rank['requirementSource']='ForeverEnchantingGuide'
    facts={'kind':'reviewed-forever-profession-ranks','date':'2026-12-12','revision':REV,
        'attInputSHA256':dict(sorted(inputs.items())),'guides':guideManifest,
        'professions':professions,'sources':sources,'teacherGroups':{PROFS[p][0]+'_'+RANKS[t-1]:e for (p,t),e in teacherEvidence.items()},
        'rules':['Exact rank spell inside the selected trainer group required; recipe group title alone is insufficient.',
                 'No generic inheritance of lower ranks, Classic NPC titles or cross-profession skills.',
                 'Expert secondary books and Artisan reward quests are separate learning methods.',
                 'Annora is a known dungeon location without fabricated NPC coordinates.']}
    FACTS.write_text(json.dumps(facts,ensure_ascii=False,indent=2)+'\n')
    refs=sum(len(r['sourceRefs'])for p in professions.values()for r in p['ranks'])
    missing=[r['id']for p in professions.values()for r in p['ranks']if not r['sourceRefs']];assert not missing,missing
    manifest={'factsSHA256':hashlib.sha256(FACTS.read_bytes()).hexdigest(),'professions':len(professions),'ranks':48,'sources':len(sources),'rankSourceRelations':refs}
    MANIFEST.write_text(json.dumps(manifest,indent=2)+'\n');print(manifest)


def build():
    raw=FACTS.read_bytes();manifest=json.loads(MANIFEST.read_text());assert hashlib.sha256(raw).hexdigest()==manifest['factsSHA256']
    facts=json.loads(raw);assert facts['kind']=='reviewed-forever-profession-ranks'
    profs={int(k):v for k,v in facts['professions'].items()};sources={int(k):v for k,v in facts['sources'].items()}
    for p in profs.values():
        assert len(p['ranks'])==4
        for i,r in enumerate(p['ranks'],1):
            assert r['tier']==i and r['cap']==75*i and r['method']in('trainer','book','quest') and r['sourceRefs']
            assert all(ref['npcID']in sources for ref in r['sourceRefs'])
            for ref in r['sourceRefs']:ref.pop('selector',None)
    # Provenance remains in the source snapshot; runtime keeps only small facts.
    for s in sources.values():
        s.pop('sourceFile',None);s.pop('sourceGuide',None)
        if 'x'in s:assert 0<=s['x']<=1 and 0<=s['y']<=1 and s['mapID']>0
    return ('-- Generated by tools/import_profession_ranks.py; literal Forever rank/teacher facts.\n'
        '-- MIT AllTheThings and factual guide identities; see ThirdParty/Notices/NOTICE-ProfessionRanks.md.\n'
        'local _,PC=...\nPC.Data=PC.Data or {}\nPC.Data.ProfessionRanks={catalog='+lua({k:v for k,v in manifest.items()if k!='factsSHA256'})+',professions='+lua(profs)+',sources='+lua(sources)+'}\n')

if __name__=='__main__':
    p=argparse.ArgumentParser(description=__doc__);p.add_argument('--review',type=Path);p.add_argument('--check',action='store_true')
    p.add_argument('--client-tables', type=Path, help='Forever CSV directory for --review')
    args = p.parse_args()
    if args.review:
        if not args.client_tables:
            p.error('--review requires --client-tables')
        review(args.review, args.client_tables)
    result=build();target=ROOT/'PahnsCodex/Data/ProfessionRanks.lua'
    if args.check:
        if target.read_text()!=result:raise SystemExit('Profession ranks are stale')
    else:target.write_text(result)
    print('Profession ranks verified.')
