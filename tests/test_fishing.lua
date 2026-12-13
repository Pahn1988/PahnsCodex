local SECRET = {}
local scenarios, assertions = 0, 0
local function check(value, message)
    assertions = assertions + 1
    if not value then error(message or "fishing assertion failed", 2) end
end
local function equal(actual, expected, message)
    check(actual == expected, (message or "value mismatch") .. ": " .. tostring(actual) .. " ~= " .. tostring(expected))
end
local function setup()
    local state = { locale="deDE", currentMap=1429, subzone="", apiCalls=0 }
    local events, callbacks = {}, {}
    local PC = { Util={}, db={showFishing=true} }
    PC.Util.IsPublic = function(value) return value ~= SECRET end
    PC.Util.IsNumber = function(value)
        return value ~= SECRET and type(value) == "number" and value == value and value ~= math.huge and value ~= -math.huge
    end
    PC.Util.CleanLabel = function(value, fallback)
        if value == SECRET or type(value) ~= "string" or value == "" then return fallback or "" end
        return value:gsub("|", ""):gsub("[%c]", " ")
    end
    function PC:RegisterModule(name, module) self[name] = module end
    function PC:RegisterEvent(event, callback) events[event] = callback end
    function PC:RegisterCallback(event, callback) callbacks[event] = callback end
    function PC:Fire(event) state.lastEvent = event end
    GetLocale = function() return state.locale end
    GetSubZoneText = function() state.apiCalls=state.apiCalls+1; return state.subzone end
    C_Map = {
        GetBestMapForUnit = function(unit)
            equal(unit,"player","only player's public map ID requested")
            state.apiCalls=state.apiCalls+1
            return state.currentMap
        end,
        GetAreaInfo = function(areaID)
            state.apiCalls=state.apiCalls+1
            return ({[12]="Wald von Elwynn", [16]="Azshara", [1227]="Bucht der Stürme",
                [1222]="Hetaeras Gelege", [3140]="Schuppenbarts Höhle", [357]="Feralas", [1112]="Jademirsee",
                [17]="Brachland",[16593]="Zephrasinsel",[16591]="Flussauen",[16728]="Ostwindküste"})[areaID]
        end,
    }
    C_SkillInfo = {
        GetSkillLineInfoByID = function(skillID)
            equal(skillID,356,"fishing matched by native numeric skill ID")
            state.apiCalls=state.apiCalls+1
            return state.skill
        end,
        ExpandSkillHeader = function() error("must not change skill headers") end,
        CollapseSkillHeader = function() error("must not change skill headers") end,
        SetSelectedSkill = function() error("must not select skills") end,
    }
    GetProfessions, GetProfessionInfo = nil, nil
    ExpandSkillHeader = function() error("must not expand legacy skill headers") end
    SetTradeSkillSubClassFilter = function() error("must not alter profession filters") end
    assert(loadfile("PahnsCodex/Data/Fishing.lua"))("PahnsCodex", PC)
    assert(loadfile("PahnsCodex/Data/FishingVerified.lua"))("PahnsCodex", PC)
    PC.Data.Areas = {
        [12]={uiMapID=1429}, [14]={uiMapID=1411}, [16]={uiMapID=1447}, [357]={uiMapID=1444},
        [1417]={uiMapID=2570}, [1477]={uiMapID=2570}, [16591]={uiMapID=2548},
        [17]={uiMapID=1413},[16593]={uiMapID=2521},[16728]={parentAreaID=16591,uiMapID=2548},
        [16544]={instanceMapID=2959},
    }
    assert(loadfile("PahnsCodex/Map/Fishing.lua"))("PahnsCodex", PC)
    equal(state.apiCalls,0,"loading data and module makes no game-state queries")
    PC.Fishing:Initialize()
    equal(state.apiCalls,0,"initialization only builds a static crosswalk")
    return PC,state,events,callbacks
end

do
    local PC,state,events=setup()
    local info=PC.Fishing:GetInfo(1429)
    equal(info.min,1,"starter minimum")
    equal(info.full,25,"starter full threshold")
    equal(info.areaID,12,"factual numeric area mapping")
    equal(info.name,"Wald von Elwynn","native localized zone name")
    check(info.sourceVerified and not info.isReference and info.verifiedForever==false,"published Forever facts are separated from in-client testing")
    equal(info.skill.learned,nil,"missing player skill remains unknown")
    check(PC.Fishing:GetSummary(1429):find("1–25",1,true),"current published Forever fishing range is visible")
    state.locale="enUS"
    check(PC.Fishing:GetSummary(1429):find("1–25",1,true),"current published Forever fishing range is visible")
    local remote=PC.Fishing:GetInfo(2548);check(remote and remote.observation and remote.observation.scopeName,"remote coast observation keeps its explicit scope");equal(remote.min,126,"Riverglades minimum comes from the explicit published zone range")
    local calls=state.apiCalls
    equal(PC.Fishing:GetSummary(999999),nil,"unknown map is omitted")
    equal(PC.Fishing:GetInfo(SECRET),nil,"secret map ID rejected")
    equal(PC.Fishing:GetInfo(0/0),nil,"NaN map ID rejected")
    equal(state.apiCalls,calls,"unknown and unreadable maps do not query current game state")
    events.SKILL_LINES_CHANGED()
    equal(state.lastEvent,"FISHING_CHANGED","skill update refresh notification")
    scenarios=scenarios+1
end

do
    local PC,state=setup()
    state.skill={skillID=356,rank=125,maxRank=225,tempPoints=75,modifier=20,name="Angeln"}
    local skill=PC.Fishing:GetInfo(1429).skill
    check(skill.learned,"native learned skill recognized")
    equal(skill.rank,125,"base rank retained")
    equal(skill.maxRank,225,"current learned cap retained")
    equal(skill.effectiveRank,220,"public native temporary/modifier subtotal retained")
    equal(skill.bonusesComplete,false,"native fields do not establish every equipped bonus")
    check(PC.Fishing:GetSummary(1429):find("1–25",1,true),"current published Forever fishing range is visible")
    state.skill.modifier=SECRET
    skill=PC.Fishing:GetInfo(1429).skill
    equal(skill.rank,125,"public base rank survives unreadable modifier")
    equal(skill.effectiveRank,nil,"no arithmetic on unreadable bonus")
    check(PC.Fishing:GetSummary(1429):find("1–25",1,true),"published range remains visible independently of personal skill")
    state.skill.rank=SECRET
    equal(PC.Fishing:GetInfo(1429).skill.learned,nil,"unreadable rank not guessed learned")
    state.skill={skillID=356,rank=0,maxRank=0,tempPoints=0,modifier=0}
    equal(PC.Fishing:GetInfo(1429).skill.learned,false,"explicit native zero rank distinguished")
    check(PC.Fishing:GetSummary(1429):find("1–25",1,true),"published range remains visible independently of personal skill")
    scenarios=scenarios+1
end

do
    local PC,state=setup()
    state.currentMap=1413
    local info=PC.Fishing:GetInfo(1413)
    equal(info.min,1,"Barrens Classic minimum remains intact")
    equal(info.full,75,"Barrens Classic no-getaway reference remains intact")
    check(info.sourceVerified and info.verifiedForever==false,"source verification is not a claim of an in-client test")
    local seen=info.observation
    equal(seen.recommended,100,"Forever observation offers separate Barrens recommendation")
    equal(seen.reports,1,"latest atlas report count is not pooled with narrative reports")
    equal(seen.cleanCaught,11,"clean sample size at recommended skill bins retained")
    equal(seen.samples[1].skillMin,75,"lower sample bin retained")
    equal(seen.samples[1].skillMax,99,"25-point bin uncertainty preserved")
    equal(seen.samples[1].caught,39,"caught denominator is not confused with attempts")
    equal(seen.samples[1].escaped,9,"escape evidence retained")
    equal(seen.exactThresholdKnown,false,"samples do not establish an exact threshold")
    equal(seen.verifiedForever,false,"observation is not blanket client verification")
    equal(seen.min,nil,"no exact observed minimum fabricated")
    equal(seen.full,nil,"no guaranteed observed full threshold fabricated")
    check(seen.guideConflict,"Wowhead guide disagreement is explicit")
    equal(seen.guideFull,75,"independent guide value preserved with source")
    check(seen.guideURL:find("wowhead.com/forever",1,true),"guide provenance accessible")
    local summary=PC.Fishing:GetSummary(1413)
    check(summary:find("1–75",1,true),"published range remains separate from the retained catch observation")
    seen.samples[1].caught=999
    equal(PC.Fishing:GetInfo(1413).observation.samples[1].caught,39,"caller cannot mutate observation samples")
    state.currentMap=1429
    info=PC.Fishing:GetInfo(1413)
    check(info.observation and info.observation.recommended==100,"remote overview uses evidence belonging to the requested zone")
    check(PC.Fishing:GetSummary(1413):find("1–75",1,true),"published range is available on remote zone hover")
    scenarios=scenarios+1
end

do
    local PC,state=setup()
    state.currentMap=2521
    local info=PC.Fishing:GetInfo(2521)
    equal(info.areaID,16593,"new Forever area uses existing native map crosswalk")
    equal(info.name,"Zephrasinsel","new zone name uses public localized API")
    equal(info.min,1,"new starter minimum is directly listed in the Forever guide")
    equal(info.full,25,"published new starter range remains separate from observed samples")
    equal(info.isReference,false,"no Classic record fabricated for a new zone")
    equal(info.observation.recommended,25,"Zephras observed recommendation")
    equal(info.observation.reports,3,"Zephras report scope retained")
    equal(info.observation.cleanCaught,324,"only clean sample bins at or above recommendation counted")
    equal(info.observation.samples[1].caught,70,"low-skill successes remain evidence rather than guessed minimum")
    equal(info.observation.samples[1].escaped,9,"low-skill failures preserved")
    equal(info.observation.guideMin,1,"Wowhead minimum remains independent guide evidence")
    equal(info.observation.guideFull,25,"Wowhead full value remains independent guide evidence")
    equal(info.observation.guideConflict,false,"agreement is not confused with conflicting guide")
    state.locale="enUS"
    check(PC.Fishing:GetSummary(2521):find("1–25",1,true),"published new zone recommendation is visible")
    state.currentMap=1429
    equal(PC.Fishing:GetInfo(2521).min,1,"explicit remote new-zone guide facts remain available")
    scenarios=scenarios+1
end

do
    local PC,state=setup()
    state.currentMap,state.subzone=2548,"Ostwindküste"
    local info=PC.Fishing:GetInfo(2548)
    equal(info.zoneAreaID,16591,"coast evidence belongs to Riverglades")
    equal(info.observation.scopeAreaID,16728,"coast uses reviewed Forever subzone ID, not Wrath name alias")
    equal(info.observation.scopeName,"Ostwindküste","public localized scope matched")
    equal(info.observation.recommended,225,"coast recommendation retained")
    equal(info.observation.cleanCaught,17,"named coast sample not replaced with later zone-wide aggregate")
    equal(info.observation.samples[1].caught,nil,"unpublished catches below recommendation remain unknown")
    equal(info.observation.samples[1].escaped,3,"three reported escapes retain their skill bin")
    equal(info.min,126,"minimum is the published Riverglades figure, not computed from catches")
    equal(info.full,225,"upper figure is the published Riverglades range")
    equal(PC.Fishing:GetSummary(2548),"Fishing 126–225","Riverglades summary contains the complete zone range without an added coast")
    state.subzone="Anderer See"
    local inland=PC.Fishing:GetInfo(2548)
    equal(inland.observation,nil,"coast sample does not claim every lake")
    equal(inland.min,126,"published zone range remains available outside the observed coast")
    equal(inland.sourceURL,"https://www.warcrafttavern.com/forever/guides/fishing-leveling/","supplemental zone facts retain their own origin")
    state.subzone=SECRET
    check(PC.Fishing:GetInfo(2548).observation.scopeName,"the displayed source scope is independent of unreadable player subzone")
    state.currentMap,state.subzone=SECRET,"Ostwindküste"
    check(PC.Fishing:GetInfo(2548).observation.scopeName,"explicit map facts do not require a readable player position")
    state.currentMap,state.subzone=1429,"Ostwindküste"
    check(PC.Fishing:GetInfo(2548).observation.scopeName,"remote source facts retain their own scope rather than inferring a player location")
    equal(PC.Fishing.byMap[2959],nil,"Dalaran instance ID is never treated as a uiMapID")
    equal(PC.Data.Fishing.observations.zones[16544].recommended,225,"unmapped Dalaran evidence retained without invented map")
    scenarios=scenarios+1
end

do
    local PC=setup()
    local observations=PC.Data.Fishing.observations
    equal(observations.sourceRevision,"7b5c1342ad56ce3cda41e5473277556495185884","observation source pinned")
    equal(observations.version,"1.2.6","source version pinned")
    equal(observations.license,"MIT","author-selected source license recorded")
    local count=0
    for areaID,record in pairs(observations.zones) do
        count=count+1
        check(type(areaID)=="number" and areaID>0,"observation area IDs remain numeric facts")
        equal(record.min,nil,"observation record never defines exact minimum")
        equal(record.full,nil,"observation record never defines guaranteed full skill")
        equal(record.clientBuild,nil,"unpublished sampled client builds stay unknown")
        check(#observations.sourceHashes[record.sourceFile]==64,"individual source-file hash retained")
        for _,sample in ipairs(record.samples) do
            check(sample.skillMin>=0 and (not sample.skillMax or sample.skillMax>=sample.skillMin),"observed skill bounds ordered")
            check(sample.caught==nil or sample.caught>=0,"optional observed catches nonnegative")
            check(sample.escaped>=0,"observed escape count nonnegative")
        end
    end
    equal(count,4,"focused independent observation records")
    PC.Data.Areas[16593].uiMapID=1413
    PC.Fishing:BuildLookup()
    equal(PC.Fishing:GetInfo(1413),nil,"ambiguous new-area map crosswalk cannot select convenient observation")
    scenarios=scenarios+1
end

do
    local PC,state=setup()
    state.currentMap,state.subzone=1447,"Bucht der Stürme"
    local info=PC.Fishing:GetInfo(1447)
    equal(info.zoneAreaID,16,"parent zone remains Azshara")
    equal(info.areaID,1227,"actual localized subzone exception selected")
    equal(info.min,330,"exception minimum")
    equal(info.full,425,"exception full threshold")
    equal(info.name,"Bucht der Stürme","localized exception name")
    check(info.isSubzone,"exception explicitly identified")
    equal(#info.exceptions,3,"all documented Azshara water exceptions retained")
    state.currentMap=1429
    info=PC.Fishing:GetInfo(1447)
    equal(info.min,205,"browsing another map does not borrow current subzone")
    equal(info.full,300,"normal zone threshold for remote browsing")
    state.currentMap,state.subzone=1447,SECRET
    equal(PC.Fishing:GetInfo(1447).min,205,"secret subzone is never compared")
    state.currentMap,state.subzone=SECRET,"Bucht der Stürme"
    equal(PC.Fishing:GetInfo(1447).min,205,"secret current map prevents subzone inference")
    state.currentMap,state.subzone=1444,"Jademirsee"
    equal(PC.Fishing:GetInfo(1444).areaID,1112,"Feralas water exception uses real area ID")
    equal(PC.Fishing:GetInfo(1444).full,425,"Feralas exception threshold")
    scenarios=scenarios+1
end

do
    local PC,state=setup()
    C_SkillInfo.GetSkillLineInfoByID=function() error("API not ready") end
    GetProfessions=function() return 1,2,nil,4,nil,nil end
    GetProfessionInfo=function(index)
        equal(index,4,"only explicit fishing profession slot used")
        return "Angeln",nil,80,150,nil,nil,356
    end
    local skill=PC.Fishing:GetSkill()
    check(skill.learned,"legacy native fishing identity and rank recognized")
    equal(skill.rank,80,"legacy base rank")
    equal(skill.effectiveRank,nil,"legacy rank never pretends to establish all bonuses")
    GetProfessionInfo=function() return "Cooking",nil,300,300,nil,nil,185 end
    equal(PC.Fishing:GetSkill().learned,nil,"wrong native skill identity rejected")
    GetProfessions=function() return nil,nil,nil,SECRET end
    equal(PC.Fishing:GetSkill().learned,nil,"secret legacy profession slot ignored")
    GetProfessions=function() error("unavailable") end
    equal(PC.Fishing:GetSkill().learned,nil,"unavailable APIs safely return unknown")
    scenarios=scenarios+1
end

do
    local PC=setup()
    -- If a source ever maps conflicting requirements onto one native map,
    -- omit the ambiguous result rather than choosing a convenient threshold.
    PC.Data.Areas[14].uiMapID=1429
    PC.Data.Fishing.zones[14].min=55
    PC.Fishing:BuildLookup()
    equal(PC.Fishing:GetInfo(1429),nil,"conflicting native-map matches are omitted")
    equal(PC.Fishing:GetInfo(2570).full,300,"agreeing instance aliases remain usable")
    PC.Data.Fishing.zones[14].min=1
    local count,subzones=0,0
    for areaID,record in pairs(PC.Data.Fishing.zones) do
        local verified=PC.Data.FishingGuideZones[areaID]
        equal(record.min,verified.min,"minimum matches reviewed guide")
        equal(record.full,verified.full,"full skill matches reviewed guide")
        count=count+1
        check(type(areaID)=="number" and areaID>0,"factual numeric area IDs")
        check(record.min>=1 and record.full>=record.min,"reference thresholds ordered")
    end
    for areaID,record in pairs(PC.Data.Fishing.subzones) do
        local verified=PC.Data.FishingGuideZones[areaID]
        equal(record.min,verified.min,"minimum matches reviewed guide")
        equal(record.full,verified.full,"full skill matches reviewed guide")
        subzones=subzones+1
        check(PC.Data.Fishing.zones[record.parentAreaID],"exception belongs to a documented parent zone")
    end
    equal(count,53,"all source zone records included")
    equal(subzones,5,"all source exceptions included")
    scenarios=scenarios+1
end

do
    local PC,state,events,callbacks=setup()
    local data,lookup=PC.Data.Fishing,PC.Fishing.byMap
    PC.db.showFishing=false
    local calls=state.apiCalls
    callbacks.SETTINGS_CHANGED()
    equal(PC.Fishing:GetSkill(),nil,"disabled fishing omits native skill reads")
    equal(PC.Fishing:GetInfo(1429),nil,"disabled fishing omits map details")
    equal(PC.Fishing:GetSummary(1429),nil,"disabled fishing omits summary")
    PC.Fishing:BuildLookup()
    events.SKILL_LINES_CHANGED()
    events.ZONE_CHANGED()
    equal(state.apiCalls,calls,"disabled fishing makes no native API queries")
    check(PC.Data.Fishing==data and PC.Fishing.byMap==lookup,"fishing toggle retains reference data and lookup")
    PC.db.showFishing=true
    callbacks.SETTINGS_CHANGED()
    equal(PC.Fishing:GetInfo(1429).min,1,"reenabling fishing restores existing reference")
    PC.db.showFishing=false
    calls=state.apiCalls
    equal(PC.Fishing:GetSkill(),nil,"individual toggle also gates skill reads")
    equal(PC.Fishing:GetInfo(1429),nil,"individual toggle hides details")
    equal(PC.Fishing:GetSummary(1429),nil,"individual toggle hides summary")
    equal(state.apiCalls,calls,"individual disabled makes no native API queries")
    PC.db.showFishing=true
    equal(PC.Fishing:GetInfo(1429).full,25,"individual re-enable restores data")
    scenarios=scenarios+1
end

do
    local PC,state,_,callbacks=setup()
    local allow=false
    function PC:IsFeatureEnabled(key)
        equal(key,"showFishing","central feature gate receives fishing key")
        return allow
    end
    local calls=state.apiCalls
    callbacks.SETTINGS_CHANGED()
    equal(PC.Fishing:GetSummary(1429),nil,"central fishing setting honored even with enabled local settings")
    equal(PC.Fishing:GetSkill(),nil,"central policy gates direct skill reader")
    equal(state.apiCalls,calls,"central-disabled fishing performs no native queries")
    allow=true
    callbacks.SETTINGS_CHANGED()
    check(PC.Fishing:GetSummary(1429):find("1–25",1,true),"re-enable restores the reviewed fishing range")
    scenarios=scenarios+1
end

do
    local PC,state=setup()
    assert(loadfile("PahnsCodex/Data/Quests.lua"))("PahnsCodex",PC)
    PC.Fishing.byMap=nil;PC.Fishing:BuildLookup()
    local maps=0
    for mapID,areaID in pairs(PC.Fishing.byMap) do
        local published=PC.Data.FishingGuideZones[areaID]
        local observation=PC.Data.Fishing.observations.zones[areaID]
        if published or observation then
            state.currentMap=99999;state.subzone="Unrelated subzone"
            local remote=PC.Fishing:GetInfo(mapID,true)
            state.currentMap=mapID
            local current=PC.Fishing:GetInfo(mapID,true)
            check(remote and current,"every supported zone has a continent-hover fishing caption")
            equal(current.min,remote.min,"current zone does not change the published minimum")
            equal(current.full,remote.full,"current zone does not change the published range")
            if observation then
                check(current.observation and current.observation.recommended==remote.observation.recommended,"local subzone cannot hide the zone-overview observation")
                equal(current.observation.scopeName,remote.observation.scopeName,"scoped coast is never relabeled as the entire zone")
            end
            maps=maps+1
        end
    end
    check(maps>35,"fishing regression covers the complete supported zone crosswalk")
    state.currentMap=2548;state.subzone="Farholde Keep"
    local river=PC.Fishing:GetInfo(2548,true)
    check(river.observation and river.observation.scopeName=="Ostwindküste","Riverglades overview retains the sourced coast even away from it")
    equal(river.observation.recommended,225,"Riverglades recommendation is retained without inventing a zone-wide range")
    scenarios=scenarios+1
end
print(string.format("fishing: %d scenarios, %d assertions passed",scenarios,assertions))
