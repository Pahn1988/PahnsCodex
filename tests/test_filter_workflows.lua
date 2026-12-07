-- Actual filter widgets, quest projection, preview lifecycle and common map host.
local source=assert(io.open("tests/test_integration.lua")):read("*a")
local marker=assert(source:find("return PC,state,event,flush",1,true))
local finish=assert(source:find("\ndo\n",marker,true))
local setup=assert(loadstring(source:sub(1,finish-1).."\nreturn setup"))()
local assertions,scenarios,cases=0,0,0
local function check(v,m)assertions=assertions+1;assert(v,m or "workflow assertion")end
local function eq(a,b,m)check(a==b,(m or "mismatch")..": "..tostring(a).." / "..tostring(b))end
local A,B,C,O,P=2000001,2000002,2000003,2000101,2000102
local function ids(rows,pins)
    local found={}
    for _,row in ipairs(rows)do
        for _,entry in ipairs(pins and row.members or {row})do
            local id=pins and entry.questID or entry.id
            if id then check(not found[id],"display contains no duplicate quest IDs");found[id]=true end
        end
    end
    return found
end
local function same(got,wanted,label)
    for id in pairs(got)do check(wanted[id],label.." has no extra quest "..id)end
    for id in pairs(wanted)do check(got[id],label.." contains expected quest "..id)end
end
local function attach(PC,state)
    OpenWorldMap(37)
    local native=CreateFrame("Frame","WorldMapFrame",UIParent)
    native:SetSize(1024,768);native.ScrollContainer=CreateFrame("Frame",nil,native);native.ScrollContainer:SetSize(900,600)
    function native:GetMapID()return state.mapCanvas.mapID end
    WorldMapFrame=native;native:Show();PC.MapFilters:TryAttach();PC.MapFilters:Open()
    return PC.MapFilters,native
end
local function click(F,key,value)
    local button=assert(F.checks[key],"missing filter widget: "..key)
    button:SetChecked(value);button.scripts.OnClick(button)
end

do
    local PC,state,event,flush=setup()
    PC.Data.Quests={
        [O]={name="Available here",level=25,minLevel=1,coverage="observed",starts={{mapID=37,x=.15,y=.2,npcID=9090}}},
        [P]={name="Available elsewhere",level=25,minLevel=1,coverage="observed",starts={{mapID=47,x=.3,y=.4,npcID=9091}}},
    }
    PC.Data.QuestStarterIndex=nil
    PC.Quests.starterCatalog,PC.Quests.starterIndex,PC.Quests.availableCache=nil,nil,nil
    C_QuestLog.IsQuestFlaggedCompleted=function()return false end
    C_QuestLog.IsQuestTrivial=function()return false end
    local F=attach(PC,state)
    click(F,"showSources",false);click(F,"showPins",false);click(F,"showDungeonBosses",false)
    local before=state.calls
    for _,zone in ipairs({false,true})do
        click(F,"questCurrentZoneOnly",zone)
        for _,mode in ipairs({"active","watched","selected"})do
            F.modeButtons[mode].scripts.OnClick(F.modeButtons[mode])
            for _,selected in ipairs({0,B,O})do
                PC.Quests.explicitQuestID=selected>0 and selected or nil
                for _,goals in ipairs({false,true})do
                    click(F,"showQuests",goals)
                    for _,offers in ipairs({false,true})do
                        click(F,"showAvailableQuests",offers);flush()
                        local expectedList={}
                        if mode=="active"then expectedList[A]=true;expectedList[B]=true;expectedList[C]=true
                        elseif mode=="watched"then expectedList[A]=true
                        elseif selected==B then expectedList[B]=true end
                        if offers and (mode~="selected"or selected==O)then expectedList[O]=true end
                        same(ids(PC.Quests:ListForDisplay()),expectedList,"quest list")
                        for _,map in ipairs({37,47})do
                            state.mapCanvas.mapID=map
                            local expected={}
                            if not zone or map==37 then
                                if goals then
                                    if mode=="active"then
                                        if map==37 then expected[A]=true;expected[B]=true else expected[C]=true end
                                    elseif mode=="watched"and map==37 then expected[A]=true
                                    elseif mode=="selected"and selected==B and map==37 then expected[B]=true end
                                end
                                local offer=map==37 and O or P
                                if offers and(mode~="selected"or selected==offer)then expected[offer]=true end
                            end
                            same(ids(PC.Quests:GetEntries(map),true),expected,"quest layer")
                            PC.Map:RefreshPins()
                            same(ids(state.mapCanvas.acquisitions,true),expected,"rendered map")
                            cases=cases+1
                        end
                    end
                end
            end
        end
    end
    eq(state.calls,before,"all filter combinations leave native navigation unchanged")
    eq(#state.errors,0,"filter combinations generate no callback errors")
    scenarios=scenarios+1
end

do
    local PC,state,event,flush=setup()
    local F=attach(PC,state)
    click(F,"showSources",false);click(F,"showDungeonBosses",false)
    local point=PC.Quests:GetEntries(47)[1]
    check(PC.Quests:Navigate(C,point),"choose an actual remote quest destination")
    local calls=state.calls
    state.mapCanvas.mapID=47
    click(F,"questCurrentZoneOnly",true);PC.Map:RefreshPins();flush()
    eq(#state.mapCanvas.acquisitions,0,"retained active destination cannot bypass the zone filter")
    click(F,"questCurrentZoneOnly",false)
    F.modeButtons.watched.scripts.OnClick(F.modeButtons.watched);PC.Map:RefreshPins();flush()
    eq(#state.mapCanvas.acquisitions,0,"retained active destination cannot bypass watched-only mode")
    eq(PC.Waypoints:GetActive().questID,C,"display filtering retains intentional navigation ownership")
    eq(state.calls,calls,"display filtering starts or stops no native navigation")
    scenarios=scenarios+1
end

do
    local PC,state,event,flush=setup()
    local F=attach(PC,state)
    click(F,"showSources",false);click(F,"showQuests",false);click(F,"showAvailableQuests",false)
    local calls=state.calls
    local kinds={vendor="showVendorSources",trainer="showTrainerSources",drop="showDropSources",quest="showQuestSources",object="showObjectSources",container="showObjectSources"}
    for kind,key in pairs(kinds)do
        click(F,key,true)
        local point={mapID=37,x=.15,y=.2,label="Inspected source",kind=kind,confirmed=true}
        check(PC.Map:ShowPoint(point),"explicit source inspection remains available")
        check(PC.Map.preview~=nil,"source preview is rendered")
        click(F,key,false);flush()
        eq(PC.Map.preview,nil,"changing its source-type filter removes the existing preview")
        eq(PC.Map.pendingPreview,nil,"source-type filter clears a pending preview too")
    end
    click(F,"showQuests",true)
    check(PC.Quests:ShowOnMap(A),"explicit quest inspection opens a real point")
    click(F,"questCurrentZoneOnly",true);flush()
    eq(PC.Map.preview,nil,"zone filter removes an already inspected quest preview")
    check(PC.Quests:ShowOnMap(A),"a later explicit inspection remains possible")
    F.modeButtons.watched.scripts.OnClick(F.modeButtons.watched);flush()
    eq(PC.Map.preview,nil,"quest mode filter removes stale inspected quest artwork")
    check(PC.Map:ShowPoint({mapID=37,x=.1,y=.2,kind="waypoint",label="Saved point"}),"point can be deliberately inspected")
    click(F,"showPins",false);flush();eq(PC.Map.preview,nil,"saved-destination filter removes its preview")
    check(PC.Map:ShowPoint({mapID=37,x=.1,y=.2,kind="boss",label="Boss"}),"boss can be deliberately inspected")
    click(F,"showDungeonBosses",false);flush();eq(PC.Map.preview,nil,"boss filter removes its preview")
    check(PC.Map:ShowPoint({mapID=37,x=.1,y=.2,kind="waypoint",label="Point"}),"explicit point before browsing")
    click(F,"quietView",true);flush();eq(PC.Map.preview,nil,"Browse map dismisses existing explicit artwork")
    eq(state.calls,calls,"preview/filter workflows create no waypoint")
    scenarios=scenarios+1
end

do
    local PC,state,event,flush=setup()
    local calls=state.calls
    for _,dungeon in ipairs(PC.Dungeons:List())do
        check(PC.DungeonGuide:Open(dungeon.id),"each Guide entry opens")
        PC.DungeonGuide.mapButton.scripts.OnClick();flush()
        check(PC.DungeonMap:IsEmbedded(),"every Guide map uses the shared native world map")
        eq(PC.Dungeons.selectedID,dungeon.id,"Guide map selection is retained")
        check(PC.Dungeons.embeddedLayout,"only the ordinary embedded layout is visible")
        check(PC.Dungeons.frame:GetParent()==PC.DungeonMap.overlay,"no separate renderer window is shown")
        local boss=PC.DungeonGuide.stop.id
        check(PC.DungeonMap.backButton:IsShown(),"all Guide maps have a Back control")
        PC.DungeonMap.backButton.scripts.OnClick();flush()
        eq(PC.DungeonGuide.dungeonID,dungeon.id,"the Guide returns to this instance")
        eq(PC.DungeonGuide.stop.id,boss,"the boss selection survives Back")
        eq(PC.DungeonGuide.returnCatalogKind,dungeon.raid and "raids" or "dungeons","the next Back uses the original list")
        check(not WorldMapFrame:IsShown(),"the returning Guide does not leave the world map over the details")
        check(not PC.Dungeons.frame:IsShown(),"closing native map never reveals a standalone window")
    end
    eq(state.calls,calls,"all 41 map handoffs leave navigation unchanged")
    eq(#state.errors,0,"Guide/map handoffs generate no callback errors")
    scenarios=scenarios+1
end

do
    local PC,state,event,flush=setup()
    local F=attach(PC,state)
    local calls=state.calls
    C_Map.OpenWorldMap=function()end
    check(PC.Map:ShowPoint({mapID=47,x=.2,y=.3,kind="vendor",label="Delayed teacher",confirmed=true}),"delayed source map request accepted")
    check(PC.Map.pendingPreview~=nil,"source preview can wait for its actual map")
    click(F,"showVendorSources",false);flush()
    eq(PC.Map.pendingPreview,nil,"source filter cancels a real delayed preview")
    state.mapCanvas.mapID=47;PC.Map.provider:OnMapChanged();flush()
    eq(PC.Map.preview,nil,"a later map event cannot revive the filtered source")
    state.combat=true
    for key,widget in pairs(F.checks)do
        local before=PC.db[key]
        widget:SetChecked(not before);widget.scripts.OnClick(widget)
        eq(PC.db[key],before,"combat keeps each checkbox preference unchanged")
    end
    for _,mode in ipairs({"active","watched","selected"})do
        local before=PC.db.questDisplayMode
        F.modeButtons[mode].scripts.OnClick(F.modeButtons[mode])
        eq(PC.db.questDisplayMode,before,"combat keeps each quest mode unchanged")
    end
    for _,mode in ipairs({"all","missing"})do
        local before=PC.db.recipeDisplayMode
        F.recipeButtons[mode].scripts.OnClick(F.recipeButtons[mode])
        eq(PC.db.recipeDisplayMode,before,"combat keeps each recipe mode unchanged")
    end
    eq(state.calls,calls,"blocked filter responders never change navigation")
    scenarios=scenarios+1
end

do
    local PC,state,_,flush=setup({zoneLayersVersion=1,settings={showSources=false}},nil,"deDE")
    local F=attach(PC,state)
    eq(PC.db.showInns,true,"existing profiles start with inns on")
    eq(PC.db.showFlightPoints,true,"existing profiles start with flights on")
    eq(PC.db.showSources,false,"adding travel filters preserves existing settings")
    eq(F.checks.showInns.labelText,"Gasthäuser","German inn filter")
    eq(F.checks.showFlightPoints.labelText,"Flugpunkte","German flight point filter")
    click(F,"showQuests",false)
    click(F,"showAvailableQuests",false)
    PC:SetSetting("enableDungeons",false)
    local faction="Alliance"
    UnitFactionGroup=function() return faction,"localized faction" end
    C_Map.GetAreaInfo=function(id) if id==35 then return "Beutebucht" end end
    local function onMap(mapID)
        OpenWorldMap(mapID)
        flush()
        PC.Map:RefreshPins()
        local inns,flights={},{}
        for _,pin in ipairs(state.mapCanvas.acquisitions) do
            for _,point in ipairs(pin.members or {pin}) do
                if point.kind=="inn" then
                    check(not inns[point.label],"one marker per inn")
                    inns[point.label]=point
                elseif point.kind=="flight" then
                    check(point.nodeID and not flights[point.nodeID],"one marker per flight node")
                    flights[point.nodeID]=point
                end
            end
        end
        return inns,flights
    end
    local calls=state.calls
    check(F.checks.showInns:GetChecked() and F.checks.showFlightPoints:GetChecked(),"both filters are checked on first use")
    click(F,"showFlightPoints",false)
    local inns,flights=onMap(1434)
    check(inns.Beutebucht and not inns["Grom'gol Base Camp"] and not next(flights),"Alliance sees only the shared inn in Stranglethorn")
    click(F,"showFlightPoints",true)
    inns,flights=onMap(1434)
    check(inns.Beutebucht and flights[19] and not flights[18] and not flights[20],"Alliance Booty Bay flight master")
    faction="Horde"
    inns,flights=onMap(1434)
    check(inns.Beutebucht and inns["Grom'gol Base Camp"] and flights[18] and flights[20] and not flights[19],"Horde Booty Bay and Grom'gol")
    faction=nil
    inns,flights=onMap(1434)
    check(inns.Beutebucht and not inns["Grom'gol Base Camp"] and not next(flights),"unknown faction only sees shared locations")
    inns,flights=onMap(1413)
    check(inns.Ratchet and flights[80],"Ratchet shares the inn and the same flight master")
    faction="Horde"
    inns,flights=onMap(2548)
    check(inns["Rog'mar"] and inns["Powderfuse Port"] and not inns["Farholde Keep"],"Forever inns include neutral and faction-specific outposts")
    check(flights[3203] and not flights[3276] and not flights[3274],"Riverglades shows the active Horde route")
    state.classToken="DRUID"
    inns,flights=onMap(1450)
    check(flights[63] and flights[69] and not flights[62],"Horde druid can take the Nighthaven flight")
    state.classToken="MAGE"
    inns,flights=onMap(1450)
    check(not flights[63] and flights[69],"ordinary Horde flight remains available to other classes")
    faction="Alliance"
    click(F,"showInns",false)
    inns,flights=onMap(1436)
    local hill=flights[4]
    check(not next(inns) and hill,"flights work independently of inns")
    function state.mapCanvas:ExecuteOnAllPins(visit)
        visit({pinTemplate="FlightPointPinTemplate",poiInfo={nodeID=4},IsShown=function()return true end,
            GetPosition=function()return .6,.5 end})
    end
    _,flights=onMap(1436)
    check(not flights[4],"a visible native flight point suppresses the matching addon pin")
    state.mapCanvas.ExecuteOnAllPins=nil
    C_Map.GetMapRectOnMap=function(zone,continent)
        if zone==1436 and continent==1415 then return .1,.3,.2,.6 end
    end
    _,flights=onMap(1415)
    local continentPin=flights[4]
    check(continentPin and math.abs(continentPin.x-(.1+hill.x*.2))<.000001,"continent position is projected from the zone")
    eq(state.calls,calls,"display filters and browsing never change navigation")
    PahnsCodexMapPinMixin.OnMouseClickAction({record=continentPin},"LeftButton")
    eq(state.nativePoint.uiMapID,1436,"continent click navigates in Westfall")
    local x,y=state.nativePoint.position:GetXY()
    eq(x,hill.x,"waypoint uses the original zone x")
    eq(y,hill.y,"waypoint uses the original zone y")
    click(F,"showFlightPoints",false)
    inns,flights=onMap(1436)
    check(not next(inns) and not next(flights),"switching off a selected travel layer removes its addon icon")
    eq(PC.Waypoints:GetActive().mapID,1436,"the selected navigation stays active")
    click(F,"showInns",true)
    click(F,"quietView",true)
    inns,flights=onMap(1436)
    check(not next(inns) and not next(flights),"Browse map hides travel layers")
    click(F,"quietView",false)
    PC:SetSetting("enableMapTools",false)
    inns,flights=onMap(1436)
    check(not next(inns) and not next(flights),"disabling map tools hides travel layers")
    eq(#state.errors,0,"travel filters generate no callback errors")
    PC:InitializeDatabase()
    check(PC.db.showInns and not PC.db.showFlightPoints,"an explicit filter choice survives database initialization")
    local fresh=setup()
    check(fresh.db.showInns and fresh.db.showFlightPoints,"new installations start with both filters on")
    scenarios=scenarios+1
end

print("Filter workflows: "..scenarios.." scenarios, "..cases.." quest/map combinations, "..assertions.." assertions passed")
