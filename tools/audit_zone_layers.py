#!/usr/bin/env python3
"""Exercise actual addon modules for every zone in a separate Lua 5.1 fixture.
No WoW process, live player data, native pin modification or FPS claim.
"""
from pathlib import Path
import json,os
from lupa.lua51 import LuaRuntime
ROOT=Path(__file__).resolve().parents[1]

def plain(value):
    if hasattr(value,'items'):return {str(k):plain(v)for k,v in value.items()}
    return value

def audit():
    text=(ROOT/'tests/test_integration.lua').read_text()
    end=text.index('\ndo\n',text.index('return PC,state,event,flush'))
    lua=LuaRuntime(unpack_returned_tuples=True)
    old=Path.cwd();os.chdir(ROOT)
    try:
        setup=lua.execute(text[:end]+'\nreturn setup')
        pc,state,event,flush=setup()
        report=lua.eval('''function(PC,state,flush)
            local report={maps={},questEligibilityCases=0,professionZoneCases=0,levelMaps=0,fishingMaps=0,
                completeLearnedSourceChecks=0,entranceMaps=0}
            local all={}
            for id in pairs(PC.Data.QuestStarterIndex)do all[id]=true end
            for id in pairs(PC.Data.ZoneLevels)do all[id]=true end
            local maps={};for id in pairs(all)do maps[#maps+1]=id end;table.sort(maps)
            C_QuestLog.IsQuestFlaggedCompleted=function()return false end
            C_QuestLog.IsQuestTrivial=function()return false end
            GetQuestGreenRange=function()return 5 end
            Enum=Enum or {};Enum.MinimapTrackingFilter={TrivialQuests=7}
            C_Minimap=C_Minimap or {};C_Minimap.IsFilteredOut=function()return false end
            PC.db.showAvailableQuests=true;PC.db.showQuests=true;PC.db.showSources=true
            PC.db.recipeDisplayMode='missing';PC.db.questCurrentZoneOnly=false
            local faction,raceID='Alliance',1
            UnitRace=function()return 'Test race','TestRace',raceID end
            UnitFactionGroup=function()return faction end
            for _,mapID in ipairs(maps)do
                local row={questGivers=#(PC.Data.QuestStarterIndex[mapID]or{}),availableMax=0,recipeMarkersMax=0}
                report.maps[mapID]=row
                state.mapID=99999 -- Browsing is independent of the player's zone.
                for _,profile in ipairs({{'Alliance',1,9},{'Horde',6,11}})do
                    faction,raceID=profile[1],profile[2];state.classID=profile[3]
                    for _,level in ipairs({1,10,20,30,40,50,60})do
                        state.playerLevel=level;PC.Quests.availableCache=nil
                        local quests=PC.Quests:ListAvailable(mapID);local seen={}
                        for _,q in ipairs(quests)do
                            assert(not seen[q.id],'duplicate available quest');seen[q.id]=true
                            for _,point in ipairs(q.destinations)do
                                assert(point.mapID==mapID and point.confirmed==true,'wrong or unreviewed giver zone')
                                assert(point.x>=0 and point.x<=1 and point.y>=0 and point.y<=1,'bad giver coordinate')
                            end
                        end
                        row.availableMax=math.max(row.availableMax,#quests)
                        report.questEligibilityCases=report.questEligibilityCases+1
                    end
                end
                local professions={}
                for _,recipe in pairs(PC.ProfessionData.recipes)do
                    for _,id in ipairs(recipe.professionIDs or{recipe.professionID})do professions[id]=true end
                end
                for profession in pairs(professions)do
                    PC.Professions.own={[profession]=300}
                    for _,side in ipairs({'Alliance','Horde'})do
                        PC.Professions.faction=side
                        local entries=PC.Sources:GetEntries(mapID);local seen={}
                        for _,point in ipairs(entries)do
                            local key=(point.npcID or point.sourceID or point.id)..':'..point.kind
                            assert(not seen[key],'duplicate recipe source');seen[key]=true
                            assert(point.mapID==mapID and not point.reference,'wrong or unreviewed source zone')
                            assert(point.x>=0 and point.x<=1 and point.y>=0 and point.y<=1,'bad recipe source coordinate')
                        end
                        row.recipeMarkersMax=math.max(row.recipeMarkersMax,#entries)
                        report.professionZoneCases=report.professionZoneCases+1
                    end
                end
                state.mapID=mapID
                local current=PC.Map:GetFishingCaption(mapID)
                state.mapID=99999
                local remote=PC.Map:GetFishingCaption(mapID)
                assert(current==remote,'fishing caption disappears in current zone')
                row.fishing=current or false
                if current then report.fishingMaps=report.fishingMaps+1 end
                local levels=PC.Map:GetLevelText(mapID)
                row.levels=levels or false
                if PC.Data.ZoneLevels[mapID]then assert(levels,'missing level caption');report.levelMaps=report.levelMaps+1 end
                for _,pin in ipairs(PC.Dungeons:GetEntranceEntries(mapID))do
                    assert(pin.kind=='entrance' and pin.mapID==mapID and pin.confirmed==true,'bad entrance fallback')
                    local matched=false
                    for _,point in ipairs(PC.Dungeons:Get(pin.dungeonID).entrances)do
                        if point.mapID==mapID and point.x==pin.x and point.y==pin.y then matched=true end
                    end
                    assert(matched,'entrance coordinate was changed')
                end
                report.entranceMaps=report.entranceMaps+1
            end
            PC.Professions.own={}
            for _,recipe in pairs(PC.ProfessionData.recipes)do
                for _,id in ipairs(recipe.professionIDs or{recipe.professionID})do PC.Professions.own[id]=300 end
            end
            for spell,recipe in pairs(PC.ProfessionData.recipes)do
                PC.Professions:SetKnown(spell,true,PC.Professions:OwnProfession(recipe))
            end
            for _,mapID in ipairs(maps)do
                assert(#PC.Sources:GetEntries(mapID)==0,'known recipe sources remain visible')
                report.completeLearnedSourceChecks=report.completeLearnedSourceChecks+1
            end
            assert(state.calls==0,'passive audit starts navigation')
            assert(#state.errors==0,'runtime callback error')
            report.navigationWrites=state.calls;report.runtimeErrors=#state.errors;report.mapCount=#maps
            report.riverglades=report.maps[2548].fishing
            return report
        end''')(pc,state,flush)
        return {'date':'2026-12-06','version':pc.version,
                'method':'Actual addon modules and shipped data in separate Lua 5.1 VM with public-API/widget stubs; no live WoW, FPS or memory guarantee.',
                'result':plain(report)}
    finally:os.chdir(old)

if __name__=='__main__':
    result=audit();(ROOT/'tools/zone_layers_review.json').write_text(json.dumps(result,ensure_ascii=False,indent=2)+'\n')
    summary={k:v for k,v in result['result'].items()if k!='maps'}
    print(json.dumps(summary,ensure_ascii=False,indent=2))
