-- Reproductions from the complete Beta 33 review. Reuse the actual module/UI
-- fixtures; assertions describe user-visible behavior and native API limits.
local checks,scenarios,changes=0,0,0
local function check(value,message)checks=checks+1;assert(value,message)end
local function eq(actual,expected,message)check(actual==expected,(message or "mismatch")..": "..tostring(actual).." / "..tostring(expected))end
local function fixture(path,exports)
    local file=assert(io.open(path));local source=file:read("*a");file:close()
    local finish=assert(source:find("\ndo\n",1,true))
    return assert(loadstring(source:sub(1,finish-1).."\nreturn "..(exports or "setup")))()
end

do
    local setup=fixture("tests/test_quests.lua")
    local PC,state,rows=setup(nil,{questDisplayMode="active",questCurrentZoneOnly=true,showQuests=true,showAvailableQuests=false})
    rows[#rows+1]={questID=103,title="Accepted without a known position",isHeader=false,isHidden=false}
    C_QuestLog.GetNextWaypoint=function(id)
        if id==100 then return 37,.25,.5 end
        if id==101 then return 47,.75,.5 end
    end
    PC.Quests:Refresh()
    eq(#PC.Quests:List(),3,"native accepted snapshot is complete")
    local visible=PC.Quests:ListForDisplay()
    eq(#visible,3,"current-zone MAP filter keeps every accepted quest in the active quest list")
    eq(visible[3].id,103,"unpositioned accepted quest remains inspectable")
    eq(#PC.Quests:GetEntries(37),1,"map still shows only actual current-zone positions")
    eq(#PC.Quests:GetEntries(47),0,"map still hides remote positions")
    state.playerMap=nil
    eq(#PC.Quests:ListForDisplay(),3,"temporarily unavailable map ID cannot erase the accepted quest list")
    eq(#PC.Quests:GetEntries(37),0,"unknown current zone does not guess map markers")
    PC.db.questDisplayMode="watched"
    eq(#PC.Quests:ListForDisplay(),1,"explicit watched-only selection still works")
    PC.db.questDisplayMode="selected";PC.Quests.explicitQuestID=101
    eq(PC.Quests:ListForDisplay()[1].id,101,"explicit selection remains inspectable with the current-zone map filter")
    scenarios=scenarios+1
end

do
    local setup=fixture("tests/test_map_filters.lua")
    local PC,state,native,events=setup(nil,{late=true})
    local create=CreateFrame
    local protectedCalls=0
    CreateFrame=function(...)
        local frame=create(...)
        function frame:SetPropagateMouseClicks(value)
            protectedCalls=protectedCalls+1
            assert(not state.combat,"protected mouse routing was changed during first map load in combat")
            self.propagateClicks=value
        end
        return frame
    end
    state.combat=true;WorldMapFrame=native
    events.ADDON_LOADED("ADDON_LOADED","Blizzard_WorldMap")
    eq(PC.MapFilters.button,nil,"first map load in combat defers creating map controls")
    eq(protectedCalls,0,"no protected mouse routing call in combat")
    native:Show()
    eq(PC.MapFilters.button,nil,"native combat OnShow also defers controls")
    state.combat=false;events.PLAYER_REGEN_ENABLED()
    check(PC.MapFilters.button and PC.MapFilters.button:IsShown(),"filter button attaches after combat")
    eq(protectedCalls,1,"mouse routing is set once outside combat")
    eq(state.nativeReads,0,"deferred filter setup changes no map IDs, filters, CVars or navigation")
    scenarios=scenarios+1
end

do
    local setup=fixture("tests/test_professions.lua")
    local PC,state=setup()
    local p=PC.Professions;p.tradeOpen=true
    state.recipeInfo[1]={recipeID=1,learned=true}
    C_TradeSkillUI.IsNPCCrafting=nil
    p:ScanKnowledge()
    eq(p:GetKnown(1),nil,"unknown crafting-window ownership is not proof of own recipe knowledge")
    C_TradeSkillUI.IsNPCCrafting=function()return false end
    IsTradeSkillLinked=function()return true end
    IsTradeSkillGuild=function()return true end
    p:ScanKnowledge()
    eq(p:GetKnown(1),true,"documented native false flags take precedence over obsolete legacy getters")
    IsTradeSkillLinked,IsTradeSkillGuild=nil,nil
    scenarios=scenarios+1
end

do
    local setup=fixture("tests/test_dungeons.lua")
    local PC,state=setup({showDungeonBosses=false})
    local boss=PC.Dungeons:GetBosses("ragefire",PC.Dungeons:Get("ragefire").floorIDs[1],true)[1]
    check(boss and boss.encounterIDs[1],"real guide encounter exists with map boss layer disabled")
    C_EncounterJournal={GetInstanceForGameMap=function()return 1000 end}
    EJ_GetEncounterInfoByIndex=function(index)if index==1 then return boss.name,"",500,10 end end
    EJ_GetEncounterInfo=function()return boss.name,"",500,10,nil,1000,boss.encounterIDs[1]end
    local opened=0
    EncounterJournal_OpenJournal=function(_,instance,encounter)
        eq(instance,1000,"native button uses the verified journal instance")
        eq(encounter,500,"native button uses the verified journal encounter")
        opened=opened+1
    end
    check(PC.Dungeons:OpenNativeJournal("ragefire",boss),"guide action remains usable independently of the map boss layer")
    eq(opened,1,"native Guide opens once on an explicit action")
    PC.db.showDungeonJournal=false
    eq(PC.Dungeons:OpenNativeJournal("ragefire",boss),nil,"disabling the Guide still blocks a stale native action")
    eq(opened,1,"disabled Guide does not open native UI")
    eq(state.navigationCalls,0,"native Guide action creates no navigation")
    scenarios=scenarios+1
end

do
    local setup=fixture("tests/test_professions.lua")
    local PC=setup()
    local p=PC.Professions
    p.data.recipes[2].sources[1].confirmed=true
    PC.Sources={GetEntries=function()return {{id="trainer:101",sourceID=101,npcID=101,mapID=12,x=.3,y=.4,
        label="Teacher",kind="trainer",confirmed=true,reference=false}}end}
    p:Changed()
    local trainers=p:ListTrainers()
    eq(#trainers,1,"a confirmed catalogue teacher and the same visited teacher appear only once")
    eq(trainers[1].sourceID or trainers[1].npcID,101,"deduplication keeps the actual teacher identity")
    scenarios=scenarios+1
end

do
    local setup=fixture("tests/test_integration.lua")
    local PC,state=setup()
    local P,S=PC.Professions,PC.Sources
    eq(P.own[171],75,"native own profession was positively read at login")
    S.store.knownRecipes[123]=true
    local reads=0
    C_SkillInfo.GetSkillLineInfoByID=function()reads=reads+1;return nil end
    P:RefreshProfessions();local before=reads
    S:RefreshProfessions()
    eq(S.professions[171],75,"source relevance shares the positive character snapshot during API gaps")
    eq(S.store.knownRecipes[123],true,"temporary API gaps do not erase positive recipe evidence")
    eq(reads,before,"source relevance does not repeat the complete own-skill API scan")
    S.professions[171]=50
    eq(P.own[171],75,"source copy cannot alter the canonical profession snapshot")
    C_SkillInfo.GetSkillLineInfoByID=function(id)if id==171 then return {skillID=id,rank=0}end end
    P:RefreshProfessions();S:RefreshProfessions()
    eq(S.professions[171],nil,"conclusively unlearned profession is removed from source relevance")
    eq(S.store.knownRecipes[123],nil,"actual profession loss clears the stale item evidence")
    scenarios=scenarios+1
end

do
    local setup=fixture("tests/test_integration.lua")
    local PC,state,event,flush=setup()
    local J=PC.DungeonGuide
    local total=0
    for _,instance in ipairs(PC.Dungeons:List())do
        local seen={}
        for _,boss in ipairs(J:GetBosses(instance.id))do
            local ref=J:GetReference(instance.id,boss)
            for _,npc in ipairs(ref and ref.memberCreatureIDs or{})do
                check(not seen[npc],"the same NPC has only one visible encounter in "..instance.id)
                seen[npc]=true
            end
            total=total+1
        end
    end
    check(total>300,"the duplicate audit includes the full runtime Guide catalog")
    local group,rare
    for _,boss in ipairs(J:GetBosses("drownedcity"))do
        if boss.id=="drownedcity:1:7"then group=boss end
        if boss.creatureID==264172 then rare=boss end
    end
    check(group and rare,"existing encounter and confirmed missing rare are both in the Guide")
    for _,case in ipairs({{boss=group,display=142245,items={271718,274606,274607,274614}},
        {boss=rare,display=144022,items={271718,286658,286662}}})do
        check(J:Open("drownedcity",case.boss),"corrected Drowned City selection opens")
        local _,display=J:GetBossArt(J.stop,J.details)
        eq(display,case.display,"current Forever model belongs to the actual selected creature")
        local items={};for _,item in ipairs(J.loot)do items[item.itemID]=true end
        eq(#J.loot,#case.items,"only confirmed specific/common drops are present")
        for _,item in ipairs(case.items)do check(items[item],"confirmed Drowned City drop is displayed")end
    end
    eq(rare.floorID,nil,"guide-only rare gets no invented floor")
    eq(rare.x,nil,"guide-only rare gets no invented position")
    eq(state.calls,0,"guide corrections create no navigation")
    eq(#state.errors,0,"guide identity audit is error-free")
    scenarios=scenarios+1
end

do
    local setup=fixture("tests/test_integration.lua")
    local PC,state,event,flush=setup()
    local create=CreateFrame;local buttons={}
    CreateFrame=function(kind,...)
        local frame=create(kind,...)
        if kind=="Button"then buttons[#buttons+1]=frame end
        return frame
    end
    PC:Open();flush()
    local requests=0
    C_Map.OpenWorldMap=function()
        check(not state.combat,"native public map opener is not called during combat")
        requests=requests+1
    end
    ToggleWorldMap=function()error("addon controls must use the native public map opener when available")end
    SlashCmdList.PAHNSCODEX("map")
    eq(requests,1,"map slash command uses the native public request")
    local button
    for _,candidate in ipairs(buttons)do
        if candidate.text=="Open map"or candidate.text=="Karte öffnen"then button=candidate;break end
    end
    check(button~=nil,"existing Open map button is present")
    button.scripts.OnClick(button)
    eq(requests,2,"existing Open map button uses the same native public request")
    state.combat=true;button.scripts.OnClick(button);SlashCmdList.PAHNSCODEX("map")
    eq(requests,2,"both existing map controls remain inert during combat")
    scenarios=scenarios+1
end

do
    local setup,attach,click=fixture("tests/test_filter_workflows.lua","setup,attach,click")
    local PC,state,event,flush=setup()
    local F=attach(PC,state)
    C_QuestLog.IsQuestFlaggedCompleted=function()return false end
    C_QuestLog.IsQuestTrivial=function()return false end
    state.playerLevel=60
    PC.Professions.own={}
    for _,recipe in pairs(PC.ProfessionData.recipes)do
        for _,id in ipairs(recipe.professionIDs or{recipe.professionID})do PC.Professions.own[id]=300 end
    end
    local maps={}
    for id in pairs(PC.Data.QuestStarterIndex)do maps[id]=true end
    for id in pairs(PC.Data.ZoneLevels)do maps[id]=true end
    local count,offers=0,0
    local keys={"showQuests","showAvailableQuests","showPins","showPinCounts","showSources","showDungeonBosses",
        "showMinimapPins","showLevels","showFishing","showBiomes","showBiomeItems","revealFog","quietView"}
    click(F,"quietView",false);click(F,"questCurrentZoneOnly",false)
    for id in pairs(maps)do
        count=count+1;state.mapID=id;state.mapCanvas.mapID=id;PC.Quests.availableCache=nil
        PC.Map:RefreshPins();offers=offers+#PC.Quests:ListAvailable(id)
        for _,key in ipairs(keys)do
            local off=key~="quietView"
            click(F,key,not off);flush();PC.Map:RefreshPins()
            eq(PC.db[key],not off,"filter widget updates its actual shared setting")
            for _,pin in ipairs(state.mapCanvas.acquisitions)do
                for _,p in ipairs(pin.members or{pin})do
                    check(p.mapID==id,"filter refresh retains the actual viewed zone")
                    if key=="showAvailableQuests"then check(not(p.questID and p.stage=="available"),"offer filter hides all own offers")end
                    if key=="showQuests"then check(not(p.questID and p.stage~="available"),"objective filter hides own accepted objectives")end
                    if key=="showSources"then check(not(p.kind=="trainer"or p.kind=="vendor"or p.kind=="drop"or p.kind=="container"or p.kind=="object"),"source filter hides own profession sources")end
                    if key=="showDungeonBosses"then check(p.kind~="boss","boss filter hides own boss positions")end
                    if key=="quietView"then check(p.kind=="entrance"or p.kind=="dungeon","Browse map retains only passive entrance supplements")end
                end
            end
            if key=="showMinimapPins"then check(not PC.Minimap:IsEnabled(),"minimap layer is disabled")end
            if key=="revealFog"then eq(PC.Fog.activeCount,0,"fog layer releases its displayed tiles")end
            click(F,key,off);flush();changes=changes+1
        end
    end
    eq(count,50,"all supported zones and cities are covered through the actual filter widgets")
    eq(changes,650,"all thirteen layer choices are switched off and restored in every zone")
    check(offers>0,"the sweep includes real eligible quest offers")
    eq(state.calls,0,"all zone/filter changes preserve native navigation")
    eq(#state.errors,0,"all zone/filter callbacks complete without errors")
    scenarios=scenarios+1
end

do
    local setup=fixture("tests/test_integration.lua")
    local PC,state,event,flush=setup()
    local floors,instances=0,0
    for _,dungeon in ipairs(PC.Dungeons:List())do
        check(PC.DungeonMap:OpenDungeon(dungeon.id),"each supported instance opens in the shared map")
        flush();instances=instances+1
        local D=PC.Dungeons
        eq(D.floorIndex,1,"outside-instance browse starts on its first floor")
        for index=1,#dungeon.floorIDs do
            if index>1 then D.floorNext.scripts.OnClick(D.floorNext);flush()end
            eq(D.floorIndex,index,"next-floor button visits each real floor")
            floors=floors+1
            check(not D.routeButton:IsShown() and not D.routeChoice:IsShown(),"unconfirmed route buttons remain hidden")
        end
        for index=#dungeon.floorIDs-1,1,-1 do
            D.floorPrevious.scripts.OnClick(D.floorPrevious);flush()
            eq(D.floorIndex,index,"previous-floor button returns through each floor")
        end
        D.entranceButton.scripts.OnClick(D.entranceButton);flush()
        local entrance=dungeon.entrances and dungeon.entrances[1]
        if entrance then eq(state.mapOpened,entrance.mapID,"Entrance opens the existing native zone map")end
        eq(state.calls,0,"floor and Entrance buttons create no waypoint")
    end
    eq(instances,43,"all supported dungeons and raids are exercised")
    eq(floors,90,"all supported dungeon and raid floors are exercised")
    eq(#state.errors,0,"complete instance-button sweep has no callback errors")
    scenarios=scenarios+1
end

do
    local setup=fixture("tests/test_integration.lua")
    local PC,state,event,flush=setup()
    PC.Professions.own[197]=300
    PC:Open();PC.UI:SetTab("recipes");flush()
    local recipe=PC.ProfessionData.recipes[22866]
    check(recipe~=nil,"the cache pattern exists in the actual catalog")
    PC.UI:ShowEntryTooltip({entry={id=recipe.id,name=PC.Professions:GetName(recipe)}})
    local text=table.concat(state.tooltipLines,"\n")
    check(text:find("Knot Thimblejack's Cache",1,true),"a named source remains inspectable without a map coordinate")
    check(text:find("Dire Maul",1,true),"the recipe tooltip identifies the cache dungeon")
    check(text:find("Free Knot!",1,true),"the recipe tooltip includes the unlock quest")
    eq(state.calls,0,"source inspection creates no navigation")
    eq(#state.errors,0,"unpositioned source inspection has no callback errors")
    scenarios=scenarios+1
end

do
    local setup=fixture("tests/test_integration.lua")
    local PC,state=setup()
    local guide=PC.DungeonGuide
    local raids=guide:GetCatalog("raids")
    local expected={barrowdeeps=9,hyjalsummit=13}
    local seen={}
    for _,raid in ipairs(raids)do
        check(not seen[raid.id],"raid catalog contains no duplicates")
        seen[raid.id]=true
    end
    for id,count in pairs(expected)do
        check(seen[id],"new raid is available in the existing Guide")
        check(guide:Open(id),"new raid's loot view opens")
        local art,crop,floorID=guide:GetInstanceArt(PC.Dungeons:Get(id))
        eq(art,id=="barrowdeeps" and 7963774 or 7963778,"new raid uses its exact original client loading screen")
        check(crop and floorID==PC.Dungeons:Get(id).floorIDs[1],"art and raid map match")
        eq(#guide.bosses,count,"only documented raid bosses are listed")
        local placed=0
        for _,boss in ipairs(guide.bosses)do
            check(guide:SelectBoss(boss),"each documented raid boss can be selected")
            local reference=guide:GetReference(id,boss)
            local _,display=guide:GetBossArt(boss)
            check(display and display==PC.Data.GuideNPCs[reference.portraitCreatureID].displayID,"every new raid boss has its exact current NPC portrait")
            eq(#guide.loot,#reference.itemIDs,"each boss shows its specific current loot")
            local items={}
            for _,item in ipairs(guide.loot)do
                check(not items[item.itemID],"raid loot is not duplicated")
                items[item.itemID]=true
            end
            if boss.approximate then
                check(guide.context:GetText():find(PC.Translate("Approximate location"),1,true),"estimated positions are labelled")
            end
            if boss.floorID then
                placed=placed+1
                check(boss.floorID==floorID and guide.mapButton:IsEnabled(),"raid encounter uses its mapped floor")
            else
                check((id=="hyjalsummit" or boss.id=="guide:e:3488") and not boss.x and not guide.mapButton:IsEnabled(),"unmapped raid bosses have no false map links")
                check(guide.context:GetText()~="","unmapped raid bosses describe their location or access")
            end
        end
        eq(placed,8,"boss positions on client tiles")
        guide:ToggleAll()
        eq(#guide.loot,id=="barrowdeeps" and 78 or 220,"all distinct raid drops are visible")
        eq(guide.context:GetText() or "","","all bosses clears the individual hint")
        check(PC.DungeonMap:OpenDungeon(id) and PC.Dungeons.selectedID==id,"the selected raid map opens")
        WorldMapFrame:Hide()
    end
    check(guide:Open("shapersterrace"),"Shaper's Terrace opens")
    eq(#guide.bosses,11,"all terrace encounters")
    for _,boss in ipairs(guide.bosses)do
        check(guide:SelectBoss(boss),"terrace encounter opens")
        local id=boss.encounterIDs[1]
        local real=id==3503 or id==3505 or id==3597 or id==3600
        local items={}
        for _,item in ipairs(guide.loot)do items[item.itemID]=true end
        eq(items[226404] or false,real,"only the four hotfixed encounters drop Reals")
        eq(items[274964] or false,real or id==3504,"King Op drops the mote but no Real")
    end
    check(guide:Open("onyxia"),"Onyxia's updated loot opens")
    eq(#guide.loot,23,"Onyxia shows its current specific loot")
    local items={}
    for _,item in ipairs(guide.loot)do items[item.itemID]=true end
    check(items[279031] and items[279032] and items[279033],"current corrupted helm tokens are present")
    check(not items[16908] and not items[16900] and not items[18705],"old Tier 2 helmets and inactive sinew are withheld")
    eq(state.calls,0,"browsing raid loot creates no waypoint")
    eq(#state.errors,0,"raid loot workflow has no callback errors")
    scenarios=scenarios+1
end

print(string.format("Full review: %d scenarios, %d zone/filter changes, 43 mapped instances / 90 floors, %d assertions passed",scenarios,changes,checks))
