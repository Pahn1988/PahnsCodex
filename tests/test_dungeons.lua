-- Static dungeon catalog, native art and engine-owned player rendering.
local scenarios, assertions = 0, 0
local SECRET = {}
local function check(value, message)
    assertions = assertions + 1
    if not value then error(message or "assertion failed", 2) end
end
local function equal(actual, expected, message)
    check(actual == expected, (message or "value mismatch") .. ": " .. tostring(actual) .. " ~= " .. tostring(expected))
end

local function setup(settings)
    local state = {combat=false, maps={[213]=true}, hidden={}, instanceID=389, currentMap=213,
        mapReads=0, queries=0, positionReads=0, worldReads=0, nativeMaps={}, nativeUnits={}, finalizeCalls=0, navigationCalls=0, textures=0, frameCalls=0}
    local Methods = {}
    function Methods:SetScript(name, callback) self.scripts[name] = callback end
    function Methods:GetScript(name) return self.scripts[name] end
    function Methods:HookScript(name,callback)
        local old=self.scripts[name]
        self.scripts[name]=function(...)if old then old(...)end;callback(...)end
    end
    function Methods:SetSize(width,height) self.width,self.height=width,height end
    function Methods:SetWidth(width) self.width=width end
    function Methods:SetHeight(height) self.height=height end
    function Methods:GetWidth() return self.width or 732 end
    function Methods:GetHeight() return self.height or 488 end
    function Methods:GetEffectiveScale()return state.effectiveScale or 1 end
    function Methods:GetSize() return self:GetWidth(),self:GetHeight()end
    function Methods:SetText(text) self.text=text end
    function Methods:SetEnabled(value) self.enabled=value end
    function Methods:Disable() self.enabled=false end
    function Methods:Show()local old=self.shown;self.shown=true;if not old and self.scripts.OnShow then self.scripts.OnShow(self)end end
    function Methods:Hide()local old=self.shown;self.shown=false;if old and self.scripts.OnHide then self.scripts.OnHide(self)end end
    function Methods:SetShown(value)if value then self:Show()else self:Hide()end end
    function Methods:IsShown() return self.shown end
    function Methods:SetPoint(...) self.point={...} end
    function Methods:GetPoint()return unpack(self.point or {"CENTER",UIParent,"CENTER",0,0})end
    function Methods:SetParent(parent)self.parent=parent end
    function Methods:GetParent()return self.parent end
    function Methods:SetRotation(angle)self.rotation=angle end
    function Methods:ClearAllPoints() self.point=nil end
    function Methods:SetTexture(fileID,hWrap,vWrap,filterMode) self.fileID=fileID;self.atlas=nil;self.hWrap,self.vWrap=hWrap,vWrap;self.filterMode=filterMode;state.textures=state.textures+1;return true end
    function Methods:SetSnapToPixelGrid(value)self.snapToPixelGrid=value end
    function Methods:SetTexelSnappingBias(value)self.texelSnappingBias=value end
    function Methods:SetAtlas(atlas,useAtlasSize)self.atlas=atlas;self.fileID=nil end
    function Methods:AddMaskTexture(mask)self.appliedMask=mask end
    function Methods:RemoveMaskTexture(mask)if self.appliedMask==mask then self.appliedMask=nil end end
    function Methods:SetScrollChild(frame) self.child=frame end
    function Methods:SetHorizontalScroll(value) self.horizontal=value end
    function Methods:SetVerticalScroll(value) self.vertical=value end
    function Methods:GetHorizontalScroll() return self.horizontal or 0 end
    function Methods:GetVerticalScroll() return self.vertical or 0 end
    function Methods:GetEffectiveScale() return 1 end
    function Methods:GetFrameLevel() return 10 end
    function Methods:SetUiMapID(mapID) state.nativeMaps[#state.nativeMaps+1]=mapID end
    function Methods:AddUnit(unit, asset, ...) state.nativeUnits[#state.nativeUnits+1]={unit=unit,asset=asset} end
    function Methods:FinalizeUnits() state.finalizeCalls=state.finalizeCalls+1 end
    function Methods:SetAllPoints(relative)self.allPoints=relative end
    function Methods:SetHitRectInsets(...)self.hitInsets={...}end
    function Methods:SetTexCoord(...)self.texcoord={...}end
    function Methods:SetColorTexture(...)self.color={...}end
    for _, name in ipairs({"EnableMouse","EnableMouseWheel","SetFrameLevel","ClearUnits",
        "SetClampedToScreen","SetFrameStrata","SetMovable","RegisterForDrag","StartMoving","StopMovingOrSizing",
        "SetFontObject","SetJustifyH","SetJustifyV","SetTextColor","SetDrawLayer",
        "SetThickness","SetStartPoint","SetEndPoint","SetVertexColor","SetClipsChildren"}) do Methods[name]=function() end end
    local function make()
        return setmetatable({scripts={},shown=true},{__index=Methods})
    end
    function Methods:CreateFontString() return make() end
    function Methods:CreateTexture() return make() end
    function Methods:CreateMaskTexture() return make() end
    function Methods:CreateLine() return make() end
    CreateFrame = function(kind, name, parent, template)
        state.frameCalls=state.frameCalls+1
        local frame=make();frame.kind=kind;frame.parent=parent;frame.template=template
        if template=="BasicFrameTemplateWithInset" then frame.TitleText=make() end
        return frame
    end
    UIParent=make()
    UISpecialFrames={}
    GetLocale=function() return "enUS" end
    GetInstanceInfo=function() state.queries=state.queries+1;return "Dungeon","party",1,"Normal",5,0,false,state.instanceID end
    IsInInstance=function()return state.inside~=false,"party"end
    GetCursorPosition=function() return 100,100 end
    GetPlayerFacing=function()return state.facing end
    GetSubZoneText=function()return state.subZone or ""end
    GetZoneText=function()return state.zone or ""end
    GetRealZoneText=function()return state.realZone or ""end
    GetTime,UnitFactionGroup,Enum,hooksecurefunc,C_SuperTrack=nil,nil,nil,nil,nil
    CreateVector2D=function(x,y)return {GetXY=function()return x,y end,x=x,y=y}end
    GameTooltip=nil
    C_Map={
        GetMapInfo=function(id)
            state.mapReads=state.mapReads+1
            state.queries=state.queries+1
            if state.maps[id]==SECRET then return SECRET end
            return state.maps[id] and {mapID=id,name="Client map"} or nil
        end,
        GetMapDisplayInfo=function(id)
            state.queries=state.queries+1
            if state.displayInfoMissing then return nil end
            return state.hidden[id] or false
        end,
        GetBestMapForUnit=function() state.queries=state.queries+1;return state.currentMap end,
        GetPlayerMapPosition=function(mapID)
            state.positionReads=state.positionReads+1
            local point=state.mapPosition
            if point==SECRET then return SECRET end
            if point and (not point.mapID or point.mapID==mapID) then return CreateVector2D(point.x,point.y)end
        end,
        GetWorldPosFromMapPos=function(mapID,point)
            state.queries=state.queries+1
            local floor=state.floorData and state.floorData[mapID]
            local bounds=state.nativeBounds and state.nativeBounds[mapID] or floor and floor.world
            if not bounds then return nil end
            local x,y=point:GetXY()
            return state.worldSpaceID or state.instanceID,CreateVector2D(bounds[3]-y*(bounds[3]-bounds[1]),bounds[4]-x*(bounds[4]-bounds[2]))
        end,
    }
    UnitPosition=function()
        state.worldReads=state.worldReads+1
        local point=state.worldPosition
        if point==SECRET then return SECRET,SECRET,SECRET,SECRET end
        if point then return point.north,point.west,point.z or 0,point.instanceID end
    end
    C_Navigation={GetDistance=function() error("no hidden distance inference") end}
    C_EncounterJournal, C_AddOns, EJ_GetEncounterInfo, EJ_GetEncounterInfoByIndex, EJ_GetCreatureInfo, EncounterJournal_OpenJournal = nil,nil,nil,nil,nil,nil
    EJ_SelectInstance=function() error("browsing must never change native journal selection") end
    EJ_SelectEncounter=function() error("browsing must never change native journal selection") end
    local events, callbacks = {}, {}
    local PC={Util={},db={enableDungeons=true,showDungeonBosses=true,showDungeonRoutes=true,showDungeonPlayer=true},char={}}
    for key,value in pairs(settings or {}) do PC.db[key]=value end
    assert(loadfile("tests/core_fixture.lua"))(PC)
    PC.Util.IsPublic=function(value) return value~=SECRET end
    PC.Util.IsNumber=function(value) return value~=SECRET and type(value)=="number" and value==value and value~=math.huge and value~=-math.huge end
    function PC:RegisterModule(name,module) self[name]=module end
    function PC:RegisterEvent(name,callback)
        local old=events[name];events[name]=function(...)if old then old(...)end;callback(...)end
    end
    function PC:RegisterCallback(name,callback)
        local old=callbacks[name];callbacks[name]=function(...)if old then old(...)end;callback(...)end
    end
    function PC:Fire(name,...)if callbacks[name]then callbacks[name](...)end end
    function PC:IsCombat() return state.combat end
    function PC:IsFeatureEnabled(key) return self.db[key] ~= false end
    function PC:GetPlayerPosition() error("no addon position reads") end
    OpenWorldMap=function(mapID)state.openedMap=mapID end
    PC.Waypoints={PeekActive=function()return state.waypointActive end,NavigatePoint=function(_,mapID,x,y,label,metadata)
        state.navigationCalls=state.navigationCalls+1
        state.target={mapID=mapID,x=x,y=y,label=label,metadata=metadata}
        if state.navigationFailure then return nil,state.navigationFailure end
        return true
    end}
    assert(loadfile("PahnsCodex/Data/Dungeons.lua"))("PahnsCodex",PC)
    assert(loadfile("PahnsCodex/Data/NavigationAnchors.lua"))("PahnsCodex",PC)
    assert(loadfile("PahnsCodex/Dungeons/DungeonLocator.lua"))("PahnsCodex",PC)
    state.floorData=PC.DungeonData.floors
    local positionFile=io.open("PahnsCodex/Dungeons/DungeonPosition.lua","r")
    if positionFile then positionFile:close();assert(loadfile("PahnsCodex/Dungeons/DungeonPosition.lua"))("PahnsCodex",PC)end
    assert(loadfile("PahnsCodex/Core/Portraits.lua"))("PahnsCodex",PC)
    assert(loadfile("PahnsCodex/Dungeons/Dungeons.lua"))("PahnsCodex",PC)
    equal(state.mapReads+state.frameCalls,0,"module file load reads no game state or creates frames")
    PC.DungeonLocator:Initialize()
    if PC.DungeonPosition and PC.DungeonPosition.Initialize then PC.DungeonPosition:Initialize()end
    PC.Dungeons:Initialize()
    -- Renderer unit tests supply a host facade; public Open never owns a window.
    PC.DungeonMap={OpenDungeon=function(_,id)
        local current,floor=PC.Dungeons:GetCurrent()
        return PC.Dungeons:Show(id,current==id and floor or 1)
    end}
    equal(state.mapReads+state.frameCalls,0,"initialization keeps journal lazy")
    return PC,state,events,callbacks
end

do
    local PC=setup()
    equal(#PC.Dungeons:List(),43,"all upstream dungeons and raids retained")
    local floorCount, tileCount, missingCount = 0,0,0
    for id,floor in pairs(PC.DungeonData.floors) do
        floorCount=floorCount+1
        equal(floor.id,id,"stable static floor key")
        if floor.world then
            equal(#floor.world,4,"static world bounds contain four numeric reference edges")
            for _,value in ipairs(floor.world)do check(type(value)=="number","static reference edges are ordinary numeric metadata")end
        end
        if floor.affine then
            equal(#floor.affine,6,"rotated artwork retains six static affine coefficients")
            for _,value in ipairs(floor.affine)do check(type(value)=="number","affine metadata contains no gameplay accessors")end
        end
        if #floor.tiles == 0 then
            missingCount=missingCount+1
            equal(floor.artKind,"missing","unavailable artwork explicitly marked")
        end
        if id>=1000000 then equal(floor.nativeMapID,nil,"synthetic floor never masquerades as native map") end
        for _,tile in ipairs(floor.tiles) do
            tileCount=tileCount+1
            equal(#tile,14,"tile has numeric placement, UV and layer")
            check(type(tile[1])=="number" and tile[1]>0,"only original installed-client art is referenced by fileID")
        end
    end
    equal(floorCount,90,"all floors retained")
    equal(tileCount,1956,"original minimap and classic parchment resources only")
    equal(missingCount,0,"every floor references original client resources without distributed artwork")
    for _,dungeon in ipairs(PC.Dungeons:List()) do
        check(PC.Dungeons:Get(dungeon.id)==dungeon,"catalog lookup")
        check(#dungeon.floorIDs>0 and #dungeon.routes>0,"each dungeon has floors and route data")
        for _,route in ipairs(dungeon.routes) do
            for _,stop in ipairs(route.stops) do
                check(PC.DungeonData.floors[stop.floorID],"boss point has known floor")
                check(stop.x>=0 and stop.x<=1 and stop.y>=0 and stop.y<=1,"static boss point normalized")
            end
            for _,link in ipairs(route.links) do check(PC.DungeonData.floors[link.toFloorID],"floor transition destination exists") end
        end
    end
    equal(PC.Dungeons:GetSummary(),"34 dungeons · 9 raids","catalog summary")
    scenarios=scenarios+1
end

do
    local PC,state=setup()
    local hall=PC.Dungeons:Get("hallofthanes").entrances[1]
    equal(hall.mapID,1455,"Hall of Thanes uses Ironforge's actual Forever map")
    equal(hall.x,.2763,"source's below-Ironforge walk-in point retained")
    equal(hall.y,.4783,"the outside High Seat approach is not substituted for the source's entrance")
    equal(hall.sourceKey,"DonData","community capture provenance retained")
    check(hall.reference and hall.isApproximate,"author's older client check is not claimed as our live capture")
    local ruins=PC.Dungeons:Get("ruinsoflordaeron").entrances
    equal(#ruins,2,"same entrance can be found on Tirisfal and Undercity maps")
    equal(ruins[1].mapID,1420,"Lordaeron exterior map kept separate from the city map")
    equal(ruins[2].mapID,1458,"Undercity city-map variant retained")
    local withEntrance=0
    for _,dungeon in ipairs(PC.Dungeons:List())do
        if #dungeon.entrances>0 then withEntrance=withEntrance+1 end
    end
    equal(withEntrance,43,"all nine previously missing dungeon access references now exist")
    local krol=PC.Dungeons:Get("kroldok").entrances[1]
    equal(krol.mapID,2548,"Riverglades source area is joined to its actual Forever map")
    equal(krol.x,.375,"published Riverglades entry waypoint retained")
    equal(krol.y,.375,"dedicated guide's coarser point does not replace the explicit zone waypoint")
    equal(krol.sourceKey,"Wowhead","guide provenance is available on the map pin")
    local alcaz=PC.Dungeons:Get("alcazprison").entrances[1]
    equal(alcaz.mapID,1445,"Alcaz island belongs to Dustwallow, not the dungeon's own map")
    equal(alcaz.locationType,"approach","keep approach is not presented as the basement portal")
    local blackmaw=PC.Dungeons:Get("blackmawhold").entrances[1]
    equal(blackmaw.mapID,1447,"Blackmaw uses Azshara despite a copied introductory label in the guide")
    equal(blackmaw.locationType,"approach","tunnel access is not presented as an exact portal")
    check(PC.Dungeons:NavigateEntrance("blackmawhold"),"published tunnel access can be explicitly navigated without claiming it is the portal")
    state.navigationCalls=0
    local drowned=PC.Dungeons:Get("drownedcity").entrances[1]
    equal(drowned.mapID,1434,"Drowned City access uses Forever Stranglethorn")
    equal(drowned.locationType,"approach","cavern access is not described as an exact instance portal")
    local pin
    for _,entry in ipairs(PC.Dungeons:GetEntries(1434))do if entry.dungeonID=="drownedcity"then pin=entry;break end end
    equal(pin,nil,"published access metadata never creates an extra outdoor entrance pin")
    equal(state.navigationCalls,0,"loading researched data never starts navigation")
    local function entranceFor(id)
        local dungeon=PC.Dungeons:Get(id)
        for _,entry in ipairs(PC.Dungeons:GetEntries(dungeon.entrances[1].mapID))do
            if entry.kind=="entrance" and entry.dungeonID==id then return entry end
        end
    end
    equal(entranceFor("moltencore"),nil,"no replacement raid entrance pin")
    equal(entranceFor("ragefire"),nil,"no replacement dungeon entrance pin")
    check(PC.Dungeons:Show("dalaran",2),"Underbelly uses its original Blizzard parchment")
    local floor=PC.DungeonData.floors[1029592]
    equal(floor.nativeMapID,nil,"original artwork does not invent a registered Forever native map")
    equal(#floor.tiles,12,"original Underbelly parchment references all twelve native client tiles")
    equal(floor.tiles[1][1],237732,"released Blizzard floor-two texture family is used")
    equal(#PC.Dungeons.textures,12,"native images are drawn on the shared map canvas")
    check(floor.referenceCalibration and not floor.referenceCalibration.verifiedInClient,"registration remains an explicit first-client-test reference")
    check(PC.Dungeons.renderNote:find("confirm in game",1,true),"map displays the registration verification note")
    scenarios=scenarios+1
end

do
    local PC,state=setup()
    local capability=PC.Dungeons:GetLocationCapability(213)
    equal(capability.mapID,213,"real public map can use native renderer")
    check(not capability.verified,"capability is not a claim of tested live positions")
    state.hidden[213]=true
    check(PC.Dungeons:GetLocationCapability(213).defaultIconsHidden,"stock icon visibility remains a display preference on the opt-in map")
    state.hidden[213]=SECRET
    equal(PC.Dungeons:GetLocationCapability(213),nil,"secret display flags omitted")
    state.hidden[213]=nil
    state.maps[213]=SECRET
    equal(PC.Dungeons:GetLocationCapability(213),nil,"secret map info omitted")
    local reads=state.mapReads
    equal(PC.Dungeons:GetLocationCapability(1030651),nil,"custom static floor has no invented native position support")
    equal(state.mapReads,reads,"synthetic map ID never queried against client")
    scenarios=scenarios+1
end

do
    local PC,state=setup()
    PC.Dungeons.canvas=CreateFrame("Frame")
    check(PC.Dungeons:ConfigurePlayerOverlay(213),"native overlay configured")
    equal(#state.nativeMaps,1,"native map assigned once")
    equal(state.nativeMaps[1],213,"engine receives actual UiMapID")
    equal(#state.nativeUnits,1,"only own player registered")
    equal(state.nativeUnits[1].unit,"player","fixed unit token passed to engine")
    equal(state.nativeUnits[1].asset,"UI-WorldMapArrow","native player arrow asset")
    equal(state.finalizeCalls,1,"native engine owns future movement without polling")
    PC.Dungeons:ConfigurePlayerOverlay(1030651)
    check(not PC.Dungeons.unitFrame:IsShown(),"unsupported floor hides stale native overlay")
    equal(#state.nativeMaps,1,"unsupported floor never changes native unit map")
    scenarios=scenarios+1
end

do
    local PC,state=setup()
    local points=PC.Dungeons:GetEntries(1454)
    equal(#points,0,"native entrances have no addon fallback")
    local bossPins=PC.Dungeons:GetEntries(213)
    equal(#bossPins,0,"unconfirmed static boss positions are excluded")
    equal(#PC.Dungeons:GetEntries(1030651),0,"synthetic floor never injected into native world map")
    check(PC.Dungeons:NavigateEntrance("ragefire"),"entrance navigates explicitly")
    equal(state.openedMap,1454,"entrance action opens the original zone map")
    equal(state.navigationCalls,0,"entrance action creates no navigation")
    equal(#PC.Dungeons:GetEntries(1423),0,"both native dungeon and raid entrances remain Blizzard-owned")
    local stop=PC.Dungeons:GetEncounters("ragefire")[1]
    equal(PC.Dungeons:NavigateStop("ragefire",stop),nil,"unconfirmed boss position cannot navigate")
    stop.positionConfirmed=true
    check(PC.Dungeons:NavigateStop("ragefire",stop),"native mapped boss destination can be requested")
    equal(state.target.mapID,213,"native mapped boss target retains native ID")
    local synthetic=PC.Dungeons:GetEncounters("hallofthanes")[1]
    equal(PC.Dungeons:NavigateStop("hallofthanes",synthetic),nil,"synthetic floor cannot be native navigation target")
    equal(state.navigationCalls,1,"only the explicit boss navigation has an action")
    equal(PC.Dungeons:NavigateStop("ragefire",synthetic),nil,"cross-dungeon target rejected")
    state.navigationFailure="Unsupported native map"
    local ok,reason=PC.Dungeons:NavigateEntrance("ragefire")
    check(ok,"entrance viewing does not depend on waypoint support")
    equal(reason,nil,"entrance viewing has no waypoint error")
    scenarios=scenarios+1
end

do
    local PC,state=setup()
    local stop=PC.Dungeons:GetEncounters("ragefire")[1]
    local loads, opened = 0,nil
    C_AddOns={LoadAddOn=function() loads=loads+1 end}
    C_EncounterJournal={
        GetInstanceForGameMap=function(instance) equal(instance,389,"native instance mapping uses game map ID");return 1000 end,
        GetSectionInfo=function(id)
            if id==10 then return {title="An ability",description="Client ability description",filteredByDifficulty=false,firstChildSectionID=11} end
            if id==11 then return {title="Public title",description=SECRET,filteredByDifficulty=false,siblingSectionID=10} end
        end,
    }
    EJ_GetEncounterInfoByIndex=function(index,instance)
        equal(instance,1000,"readonly query supplies instance explicitly")
        if index==1 then return "Client boss","Client summary",500,10 end
    end
    EJ_GetEncounterInfo=function(id)
        equal(id,500,"journal encounter ID is used in journal API")
        return "Client boss","Client encounter description",500,10,nil,1000,2732,213
    end
    local details=PC.Dungeons:GetEncounterDetails("ragefire",stop)
    equal(details.name,"Client boss","client localized encounter name")
    equal(details.journalEncounterID,500,"native journal ID distinct from static dungeon encounter ID")
    equal(details.description,"Client encounter description","native encounter description retained")
    equal(#details.abilities,0,"loot-only Guide does not collect removed ability content")
    equal(loads,0,"readonly journal inspection never loads or opens native UI")
    EncounterJournal_OpenJournal=function(_,instance,encounter) opened={instance,encounter} end
    check(PC.Dungeons:OpenNativeJournal("ragefire",stop),"explicit native journal action succeeds")
    equal(opened[1],1000,"explicit native open passes correct journal instance ID")
    equal(opened[2],500,"explicit native open passes correct journal encounter ID")
    EJ_GetEncounterInfo=function() return "Unrelated boss","Wrong encounter",500,10,nil,1000,999,213 end
    equal(PC.Dungeons:GetEncounterDetails("ragefire",stop).journalEncounterID,nil,"unrelated native ID never matched just by title or order")
    equal(state.navigationCalls,0,"journal browsing never alters native navigation")
    scenarios=scenarios+1
end

do
    local PC,state=setup()
    local id,floor=PC.Dungeons:GetCurrent()
    equal(id,"ragefire","current instance public ID selects dungeon")
    equal(floor,1,"current public native floor")
    state.instanceID=189;state.currentMap=1
    equal(PC.Dungeons:GetCurrent(),nil,"ambiguous Scarlet wings are never guessed")
    state.currentMap=303
    equal(PC.Dungeons:GetCurrent(),"sm_library","public native map can disambiguate wing")
    state.currentMap=SECRET
    equal(PC.Dungeons:GetCurrent(),nil,"secret floor never used to infer wing")
    scenarios=scenarios+1
end

do
    local PC,state,events=setup()
    state.combat=true
    equal(PC.Dungeons:Open(),nil,"opening waits for combat to end")
    equal(PC.Dungeons:NavigateEntrance("ragefire"),nil,"no navigation in combat")
    equal(state.frameCalls+state.navigationCalls,0,"no frames or native actions in combat")
    state.combat=false
    check(PC.Dungeons:Open("hallofthanes"),"full static map opens for Forever-only dungeon")
    check(PC.Dungeons.frame:IsShown(),"own journal visible")
    equal(PC.Dungeons.selectedID,"hallofthanes","explicit dungeon selection retained")
    check(state.textures>=34,"native static minimap art assigned")
    equal(#state.nativeMaps,0,"synthetic map opening never fabricates native position")
    PC.db.showDungeonRoutes=true
    PC.Dungeons:Render()
    equal(#PC.Dungeons.lines,0,"unconfirmed static route geometry is excluded")
    PC.Dungeons:SelectEncounter(PC.Dungeons:GetEncounters("hallofthanes")[1])
    PC.Dungeons:ShowEncounterDetails()
    check(PC.Dungeons.journalFrame:IsShown(),"static boss notes available in own encounter detail view")
    check(PC.Dungeons.journalBody.text:find("Faldrim",1,true),"encounter details correspond to selected static boss")
    local zoom=PC.Dungeons.zoom
    PC.Dungeons:SetZoom(2)
    equal(PC.Dungeons.zoom,2,"own full map supports user zoom")
    state.combat=true
    PC.Dungeons:SetZoom(3)
    equal(PC.Dungeons.zoom,2,"zoom mutations deferred in combat")
    events.PLAYER_REGEN_DISABLED()
    equal(state.navigationCalls,0,"viewing static maps never starts gameplay navigation")
    scenarios=scenarios+1
end

do
    local PC,state,_,callbacks=setup({enableDungeons=false})
    local stop=PC.Dungeons:GetEncounters("ragefire")[1]
    local function disabledQuery() error("disabled feature queried native journal") end
    C_EncounterJournal={GetInstanceForGameMap=disabledQuery}
    C_AddOns={LoadAddOn=disabledQuery}
    EJ_GetEncounterInfoByIndex=disabledQuery
    equal(#PC.Dungeons:GetEntries(1454),0,"disabled module has no entrance pins")
    equal(#PC.Dungeons:GetEntries(213),0,"disabled module has no boss pins")
    equal(PC.Dungeons:GetLocationCapability(213),nil,"disabled module does not query native map capability")
    equal(PC.Dungeons:ConfigurePlayerOverlay(213),nil,"disabled module creates no engine overlay")
    equal(PC.Dungeons:GetEncounterDetails("ragefire",stop),nil,"disabled journal does not inspect encounters")
    equal(PC.Dungeons:OpenNativeJournal("ragefire",stop),nil,"disabled journal does not load or open native UI")
    equal(PC.Dungeons:GetCurrent(),nil,"disabled module does not inspect current instance")
    equal(PC.Dungeons:NavigateEntrance("ragefire"),nil,"disabled module does not navigate")
    equal(PC.Dungeons:Open("ragefire"),nil,"disabled module does not open its window")
    equal(PC.Dungeons:Show("ragefire",1),nil,"disabled explicit show is inert")
    PC.Dungeons:Render()
    callbacks.SETTINGS_CHANGED()
    equal(state.queries+state.frameCalls+state.navigationCalls,0,"disabled module makes no client queries, frames or gameplay calls")
    equal(#PC.Dungeons:List(),43,"disabled module preserves static catalog")
    scenarios=scenarios+1
end

do
    local PC,state,_,callbacks=setup({showDungeonBosses=false,showDungeonRoutes=false,showDungeonPlayer=false})
    check(PC.Dungeons:Show("naxxramas",2),"static map remains available with optional overlays disabled")
    local transitions=0
    for _,marker in ipairs(PC.Dungeons.markers) do
        if marker:IsShown() then
            equal(marker.category,"transition","floor navigation remains when boss overlay disabled")
            transitions=transitions+1
        end
    end
    check(transitions>0,"clickable floor transitions preserved")
    equal(#PC.Dungeons.lines,0,"route toggle suppresses route line creation")
    equal(#state.nativeMaps+#state.nativeUnits,0,"player toggle suppresses native unit frame setup")
    equal(PC.Dungeons.unitFrame,nil,"player toggle creates no UnitPositionFrame")
    equal(state.queries,0,"static browse with optional overlays off requires no native queries")
    equal(#PC.Dungeons:GetEntries(213),0,"boss toggle also removes native world-map boss entries")
    equal(#PC.Dungeons:GetEntries(1454),0,"boss toggle cannot create replacement entrance markers")
    PC.db.showDungeonRoutes=true
    callbacks.SETTINGS_CHANGED()
    equal(#PC.Dungeons.lines,0,"enabling routes cannot reveal unconfirmed geometry")
    PC.db.showDungeonRoutes=false
    callbacks.SETTINGS_CHANGED()
    for _,line in ipairs(PC.Dungeons.lines) do check(not line:IsShown(),"route toggle hides all own lines") end
    equal(state.queries,0,"route toggles never require native location queries")
    scenarios=scenarios+1
end

do
    local PC,state,_,callbacks=setup()
    check(PC.Dungeons:Open("ragefire"),"enabled journal opens normally")
    check(PC.Dungeons.unitFrame and PC.Dungeons.unitFrame:IsShown(),"enabled player overlay shown")
    PC.Dungeons:SelectEncounter(PC.Dungeons:GetEncounters("ragefire")[1])
    PC.Dungeons:ShowEncounterDetails()
    local selectedID,selectedStop=PC.Dungeons.selectedID,PC.Dungeons.selectedStop
    local queries=state.queries
    PC.db.showDungeonPlayer=false
    callbacks.SETTINGS_CHANGED()
    check(not PC.Dungeons.unitFrame:IsShown(),"player toggle hides existing own engine display")
    -- The selected boss still checks its ordinary native-navigation capability;
    -- disabling the whole module must perform no further native queries.
    queries=state.queries
    PC.db.enableDungeons=false
    callbacks.SETTINGS_CHANGED()
    check(not PC.Dungeons.frame:IsShown() and not PC.Dungeons.journalFrame:IsShown(),"disabling dungeons closes both own windows")
    check(not PC.Dungeons.unitFrame:IsShown(),"disabling dungeons hides own player overlay")
    equal(PC.Dungeons.selectedID,selectedID,"disabling dungeons preserves dungeon selection")
    check(PC.Dungeons.selectedStop==selectedStop,"disabling dungeons preserves encounter selection")
    equal(#PC.Dungeons:GetEntries(1454),0,"disabling dungeons suppresses map contribution")
    PC.Dungeons:Render()
    equal(state.queries,queries,"disabled dungeon rendering makes no native queries")
    PC.db.enableDungeons=true
    callbacks.SETTINGS_CHANGED()
    check(not PC.Dungeons.frame:IsShown(),"re-enabling feature never automatically pops up journal")
    equal(state.queries,queries,"re-enabling a closed journal performs no native queries")
    scenarios=scenarios+1
end

local function publicWorldPoint(PC,state,floorID,x,y)
    local floor=assert(PC.DungeonData.floors[floorID])
    local bounds=assert(floor.world)
    state.worldPosition={north=bounds[3]-y*(bounds[3]-bounds[1]),west=bounds[4]-x*(bounds[4]-bounds[2]),z=0,instanceID=state.instanceID}
end

local function close(actual,expected,message)
    check(type(actual)=="number"and math.abs(actual-expected)<.000001,(message or"close mismatch")..": "..tostring(actual).." ~= "..tostring(expected))
end


do
    local PC,state=setup()
    state.facing=0
    publicWorldPoint(PC,state,213,.3,.4)
    check(PC.Dungeons:Show("ragefire",1),"dungeon opens with ordinary public instance position")
    local dungeon=PC.Dungeons
    check(dungeon.positionRecord~=nil,"regular public UnitPosition is accepted inside the verified instance")
    equal(dungeon.positionRecord.floorID,213,"moving player belongs to confirmed displayed floor")
    close(dungeon.positionRecord.x,.3,"world position projects onto actual artwork")
    close(dungeon.positionRecord.y,.4,"world position projects onto actual artwork vertically")
    check(dungeon.playerFrame and dungeon.playerFrame:IsShown(),"own moving player symbol is visible")
    check(dungeon.playerFrame.parent==dungeon.canvas,"player and boss symbols share the same canvas")
    local bosses=0
    for _,marker in ipairs(dungeon.markers)do
        if marker:IsShown()and marker.category=="boss"then
            bosses=bosses+1;check(marker.parent==dungeon.canvas,"boss marker shares player map geometry")
        end
    end
    equal(bosses,4,"all four sourced Ragefire positions remain visible without native encounter APIs")
    local render=dungeon.Render
    local rendered=0
    dungeon.Render=function(self,...)rendered=rendered+1;return render(self,...)end
    local frameCount,textureCount=state.frameCalls,state.textures
    local worldReads=state.worldReads
    publicWorldPoint(PC,state,213,.65,.2)
    dungeon:UpdatePlayer(.05)
    equal(state.worldReads,worldReads,"movement sampler does not poll faster than its display cadence")
    dungeon:UpdatePlayer(.06)
    equal(state.worldReads,worldReads+1,"one movement tick takes a single shared public location sample")
    close(dungeon.positionRecord.x,.65,"player moves when public coordinate changes")
    close(dungeon.positionRecord.y,.2,"player moves on same full dungeon floor")
    equal(rendered,0,"movement updates do not rebuild dungeon textures and boss pool")
    equal(state.frameCalls,frameCount,"movement reuses player frame")
    equal(state.textures,textureCount,"movement does not reset floor artwork")
    state.combat=true
    local nativeAssignments=#state.nativeMaps
    publicWorldPoint(PC,state,213,.7,.25)
    dungeon:UpdatePlayer(.11)
    close(dungeon.positionRecord.x,.7,"public own unprotected player symbol can continue moving in combat")
    equal(#state.nativeMaps,nativeAssignments,"combat movement does not mutate native unit-map configuration")
    state.combat=false
    dungeon.frame:Hide()
    local reads=state.worldReads+state.positionReads
    dungeon:UpdatePlayer(.5,true)
    equal(state.worldReads+state.positionReads,reads,"closed dungeon display does not poll live positions")
    scenarios=scenarios+1
end

do
    local PC,state=setup()
    state.mapPosition={mapID=213,x=.2,y=.6}
    state.facing=nil
    check(PC.Dungeons:Show("ragefire",1),"ordinary native-map position can support the dungeon view")
    local record=PC.Dungeons.positionRecord
    check(record~=nil,"public native map vector is accepted when UnitPosition is unavailable")
    equal(record.source,"C_Map.GetPlayerMapPosition","position records its normal native vector source")
    close(record.x,.2,"native position projected into the boss-artwork space")
    close(record.y,.6,"native position retains actual vertical location")
    check(PC.Dungeons.playerFrame.Dot:IsShown(),"unknown facing keeps an accurate position dot")
    check(not PC.Dungeons.playerFrame.Arrow:IsShown(),"unknown facing does not invent a direction")
    state.mapPosition={mapID=213,x=0/0,y=.5}
    PC.Dungeons:UpdatePlayer(.11)
    equal(PC.Dungeons.positionRecord,nil,"non-finite native vector never becomes an arrow")
    check(not PC.Dungeons.playerFrame:IsShown(),"invalid native vector clears previous location")
    scenarios=scenarios+1
end

do
    local PC,state=setup()
    publicWorldPoint(PC,state,213,.3,.4)
    PC.Dungeons:Show("ragefire",1)
    check(PC.Dungeons.positionRecord~=nil,"initial verified position shown")
    state.worldPosition=SECRET;state.mapPosition=SECRET
    PC.Dungeons:UpdatePlayer(.11)
    equal(PC.Dungeons.positionRecord,nil,"secret positions clear previous public position")
    check(not PC.Dungeons.playerFrame:IsShown(),"secret position never leaves a stale player symbol")
    state.worldPosition=nil;state.mapPosition=nil
    PC.Dungeons:UpdatePlayer(.11)
    equal(PC.Dungeons.positionRecord,nil,"missing coordinate never becomes map centre")
    publicWorldPoint(PC,state,213,.5,.5)
    state.worldPosition.instanceID=1
    PC.Dungeons:UpdatePlayer(.11)
    equal(PC.Dungeons.positionRecord,nil,"outdoor coordinates cannot masquerade as a dungeon position")
    state.worldPosition.instanceID=state.instanceID
    PC.Dungeons:UpdatePlayer(.11)
    check(PC.Dungeons.positionRecord~=nil,"public verified position can recover after missing data")
    scenarios=scenarios+1
end

do
    local PC,state=setup()
    state.instanceID=36;state.currentMap=291
    state.maps[291],state.maps[292]=true,true
    publicWorldPoint(PC,state,291,.25,.3)
    PC.Dungeons:Show("deadmines",1,false)
    PC.Dungeons:FocusPlayer()
    equal(PC.Dungeons.floorIndex,1,"focus starts at public Deadmines floor")
    state.currentMap=292
    publicWorldPoint(PC,state,292,.4,.5)
    PC.Dungeons:UpdatePlayer(.11)
    equal(PC.Dungeons.floorIndex,2,"public native floor transition follows correct dungeon floor")
    equal(PC.Dungeons.positionRecord.floorID,292,"player symbol uses new confirmed floor")
    PC.Dungeons:ChangeFloor(-1)
    equal(PC.Dungeons.floorIndex,1,"manual floor selection remains available")
    PC.Dungeons:UpdatePlayer(.5)
    equal(PC.Dungeons.floorIndex,1,"manual floor view is not immediately overridden by automatic following")
    equal(PC.Dungeons.positionRecord,nil,"player is not drawn on manually viewed wrong floor")
    PC.Dungeons:FocusPlayer()
    equal(PC.Dungeons.floorIndex,2,"explicit focus resumes confirmed floor following")
    PC.db.dungeonFollowPlayer=false
    state.currentMap=291
    publicWorldPoint(PC,state,291,.25,.3)
    PC.Dungeons:UpdatePlayer(.11)
    equal(PC.Dungeons.floorIndex,2,"floor following can be independently disabled")
    scenarios=scenarios+1
end

do
    local PC,state=setup()
    state.displayInfoMissing=true
    local capability=PC.Dungeons:GetLocationCapability(213)
    check(capability~=nil,"optional missing display flag follows Blizzard native attempt semantics")
    local bounds=PC.DungeonData.floors[213].world
    local northSpan,westSpan=bounds[3]-bounds[1],bounds[4]-bounds[2]
    state.nativeBounds={[213]={bounds[1]-100,bounds[2]-200,bounds[3]+100,bounds[4]+200}}
    -- A fresh module instance avoids assuming an internal cache field name.
    assert(loadfile("PahnsCodex/Dungeons/DungeonPosition.lua"))("PahnsCodex",PC)
    if PC.DungeonPosition.Initialize then PC.DungeonPosition:Initialize()end
    PC.Dungeons.canvas=CreateFrame("Frame");PC.Dungeons.canvas:SetSize(732,488)
    check(PC.Dungeons:ConfigurePlayerOverlay(213),"native engine overlay accepts validated static artwork placement")
    local frame=PC.Dungeons.unitFrame
    close(frame.width,(1+400/westSpan)*732,"native unit map width accounts for different artwork/world bounds")
    close(frame.height,(1+200/northSpan)*488,"native unit map height accounts for different artwork/world bounds")
    local point=frame.point
    close(point[4],-200/westSpan*732,"native unit map horizontal origin aligns with artwork")
    close(point[5],100/northSpan*488,"native unit map vertical origin aligns with artwork")
    state.displayInfoMissing=false
    state.hidden[213]=true
    check(PC.Dungeons:ConfigurePlayerOverlay(213),"stock map icon preference does not forbid own opted-in native renderer")
    check(PC.Dungeons:GetLocationCapability(213).defaultIconsHidden,"stock icon preference remains known without being treated as position proof")
    state.hidden[213]=SECRET
    check(not PC.Dungeons:ConfigurePlayerOverlay(213),"secret display flag is never interpreted")
    check(not frame:IsShown(),"unusable metadata hides previous native overlay")
    scenarios=scenarios+1
end

do
    local PC,state=setup({showDungeonPlayer=false,showDungeonRoutes=false})
    local dungeon=PC.Dungeons
    check(dungeon:Show("maraudon",1),"all-boss map opens without requiring an active route")
    local expected={ ["Lord Vyletongue"]=true,Noxxion=true,Razorlash=true,["Meshlok the Harvester"]=true }
    for routeIndex=1,#dungeon:Get("maraudon").routes do
        dungeon.routeIndex=routeIndex
        dungeon:Render()
        local bosses=dungeon:GetBosses("maraudon",280)
        equal(#bosses,4,"route choice retains the three bosses and rare first-floor encounter")
        local names={}
        for _,boss in ipairs(bosses)do
            check(expected[boss.name],"boss catalogue contains a known boss from any route")
            check(not names[boss.name],"same boss repeated by route variants has one marker")
            names[boss.name]=true
        end
        local visible=0
        for _,marker in ipairs(dungeon.markers)do if marker:IsShown()and marker.category=="boss"then visible=visible+1 end end
        equal(visible,4,"the four artwork-relative boss positions survive every route choice")
    end
    equal(state.navigationCalls,0,"route browsing never navigates to a boss automatically")
    scenarios=scenarios+1
end

do
    local PC,state=setup({showDungeonPlayer=false})
    local bounds=PC.DungeonData.floors[213].world
    local northSpan,westSpan=bounds[3]-bounds[1],bounds[4]-bounds[2]
    state.nativeBounds={[213]={bounds[3]-.8*northSpan,bounds[4]-.9*westSpan,bounds[3]-.2*northSpan,bounds[4]-.1*westSpan}}
    local queried={}
    C_EncounterJournal={
        GetInstanceForGameMap=function(id)equal(id,389,"journal instance lookup uses game instance ID");return 1000 end,
        GetEncountersOnMap=function(id)
            equal(id,213,"native boss positions queried for validated native floor")
            return {
                {encounterID=500,mapX=.6,mapY=.4},
                {encounterID=501,mapX=.2,mapY=.3},
                {encounterID=502,mapX=.3,mapY=.4},
                {encounterID=SECRET,mapX=.4,mapY=.5},
                {encounterID=504,mapX=.5,mapY=.5},
            }
        end,
        IsEncounterComplete=function(id)return id==500 end,
    }
    EJ_GetEncounterInfo=function(id)
        queried[id]=true
        check(id~=2732 and id~=9001,"dungeon encounter IDs never passed to journal-ID API")
        if id==500 then return "Native Oggleflint","Native details",500,10,nil,1000,2732 end
        if id==501 then return "Native extra boss","Native details",501,10,nil,1000,9001 end
        if id==502 then return "Wrong-instance boss","Unrelated",502,10,nil,2000,9002 end
        if id==504 then return "Wrong-ID boss","Unrelated",999,10,nil,1000,9004 end
    end
    EJ_GetCreatureInfo=function(index,id)equal(index,1,"portrait uses first creature of the native journal encounter");return 77,"Native creature","Details",9876 end
    local original=PC.Dungeons:GetEncounters("ragefire")[1]
    local originalX,originalY=original.x,original.y
    local bosses=PC.Dungeons:GetBosses("ragefire",213)
    equal(#bosses,5,"matching native boss updates reference while new native boss is added once")
    local nativeBoss,extra
    for _,boss in ipairs(bosses)do
        if boss.journalEncounterID==500 then nativeBoss=boss end
        if boss.journalEncounterID==501 then extra=boss end
        check(boss.name~="Wrong-instance boss"and boss.name~="Wrong-ID boss","unrelated native encounters never enter this map")
    end
    check(nativeBoss and extra,"both valid native journal records are retained")
    equal(nativeBoss.name,"Native Oggleflint","native localized name updates matching dungeon encounter")
    equal(nativeBoss.encounterIDs[1],2732,"native journal ID does not overwrite static dungeon encounter identity")
    close(nativeBoss.x,.58,"native boss x transformed into custom artwork coordinates")
    close(nativeBoss.y,.44,"native boss y transformed into custom artwork coordinates")
    check(nativeBoss.defeated,"public native defeated state retained")
    equal(nativeBoss.displayInfo,9876,"native creature portrait retained")
    equal(nativeBoss.journalCreatureID,77,"native journal creature-row identity stays in its own namespace")
    equal(nativeBoss.creatureID,nil,"journal creature row never becomes an NPC template identity")
    close(extra.x,.26,"new native boss uses same nontrivial artwork offset and scale")
    close(extra.y,.38,"new native boss vertical placement uses same artwork geometry")
    equal(original.x,originalX,"native positions do not mutate bundled reference boss x")
    equal(original.y,originalY,"native positions do not mutate bundled reference boss y")
    equal(state.navigationCalls,0,"reading native boss positions does not start navigation")
    local pins=PC.Dungeons:GetEntries(213)
    local pin
    for _,entry in ipairs(pins)do if entry.label=="Native Oggleflint"then pin=entry end end
    check(pin~=nil,"native world-map provider receives native boss marker")
    close(pin.x,.6,"world-map pin converts artwork x back to actual native map coordinate")
    close(pin.y,.4,"world-map pin converts artwork y back to actual native map coordinate")
    check(PC.Dungeons:NavigateStop("ragefire",nativeBoss),"explicit native boss navigation succeeds")
    equal(state.target.mapID,213,"boss navigation targets real native floor")
    close(state.target.x,.6,"navigation uses native x rather than artwork x")
    close(state.target.y,.4,"navigation uses native y rather than artwork y")
    equal(state.navigationCalls,1,"only explicit navigate action changes navigation")
    state.worldSpaceID=1
    PC.DungeonPosition:InvalidateGeometry()
    local fallback=PC.Dungeons:GetBosses("ragefire",213)
    equal(#fallback,4,"wrong-world native coordinates keep only static reference bosses")
    for _,boss in ipairs(fallback)do check(boss.journalEncounterID==nil,"mismatched native world space never produces a confident native boss")end
    equal(#PC.Dungeons:GetEntries(213),0,"invalid world alignment never injects artwork coordinates into native map")
    C_EncounterJournal=nil;EJ_GetEncounterInfo=nil;EJ_GetCreatureInfo=nil
    fallback=PC.Dungeons:GetBosses("ragefire",213)
    equal(#fallback,4,"missing native journal APIs preserve all static reference bosses")
    check(queried[500]and queried[501],"native lookup used the supplied journal encounter IDs")
    scenarios=scenarios+1
end

do
    local PC,state=setup()
    state.instanceID=2959
    state.subZone="The Underbelly"
    -- World coordinates of the existing route's ritual-circle reference,
    -- independently inverted from its former static image projection.
    local a,b,c,d,e,f=-.00155975827,-.000635708301,1.14295272,-.00131670934,.00209506188,.135627296
    local x,y=.5371-c,.5124-f
    local determinant=a*e-b*d
    state.worldPosition={north=(e*x-b*y)/determinant,west=(-d*x+a*y)/determinant,z=0,instanceID=2959}
    check(PC.Dungeons:Show("dalaran",2),"original Underbelly opens with actual public world position")
    local position=PC.Dungeons.positionRecord
    check(position and PC.Dungeons.playerFrame:IsShown(),"player can share the original parchment when public coordinates are available")
    check(math.abs(position.x-481/1002)<.002 and math.abs(position.y-307/668)<.002,"player projection reaches the original ritual-circle landmark")
    local boss
    for _,marker in ipairs(PC.Dungeons.markers)do
        if marker:IsShown() and marker.record and marker.record.encounterIDs and marker.record.encounterIDs[1]==3311 then boss=marker.record end
    end
    check(boss~=nil,"existing Atrexis artwork-relative map position survives reprojection")
    equal(PC.Dungeons:ToNativePoint(1029592,position.x,position.y),nil,"original artwork does not turn the synthetic floor into UiMap126")
    for _,mapID in ipairs(state.nativeMaps)do check(mapID~=126,"WotLK map126 is never assigned to Forever map2959")end
    scenarios=scenarios+1
end

do
    local PC,state,_,callbacks=setup({showDungeonBosses=false})
    state.instanceID=PC.Dungeons:Get("stockade").instanceID
    state.maps[225]=true
    check(PC.Dungeons:Show("stockade",1),"route points are available independently of boss markers")
    PC.Dungeons:GetRoute("stockade",1).confirmed=true
    PC.Dungeons:GetRoute("stockade",1).stops[3].kind="point"
    PC.Dungeons:Render()
    local point,count
    count=0
    for _,marker in ipairs(PC.Dungeons.markers)do
        if marker:IsShown() then
            check(marker.category~="boss","boss visibility is not reenabled by route points")
            if marker.category=="route" then point=marker;count=count+1 end
        end
    end
    equal(count,1,"nonboss route stop appears exactly once")
    equal(point.record.name,"Bruegal Ironknuckle","explicit nonboss point is retained independently of boss visibility")
    point.scripts.OnClick(point)
    check(PC.Dungeons.selectedStop==point.record,"route marker selects its own details")
    check(PC.Dungeons.details.text:find("Bruegal Ironknuckle",1,true),"selected route point has readable information")
    check(PC.Dungeons:NavigateStop("stockade",point.record),"route point can navigate when the client validates its actual map")
    equal(state.target.mapID,225,"route navigation uses actual native map")
    PC.Dungeons:ShowEncounterDetails()
    check(PC.Dungeons.journalFrame:IsShown(),"nonboss details open only on request")
    check(not PC.Dungeons.journalNativeButton:IsShown(),"nonboss detail has no misleading encounter-journal action")
    PC.db.showDungeonRoutes=false;callbacks.SETTINGS_CHANGED()
    for _,marker in ipairs(PC.Dungeons.markers)do check(not marker:IsShown(),"turning routes off removes their point markers")end
    check(not PC.Dungeons.journalFrame:IsShown(),"turning routes off closes its optional point details")
    PC.db.showDungeonRoutes=true;PC.db.quietView=true;callbacks.SETTINGS_CHANGED()
    for _,marker in ipairs(PC.Dungeons.markers)do check(not marker:IsShown(),"quiet view also hides route-point annotations")end
    scenarios=scenarios+1
end

do
    local PC,state,_,callbacks=setup()
    PC.Dungeons:Open("ragefire")
    local chosen=PC.Dungeons:GetBosses("ragefire",213)[1]
    local opened,closed=0,0
    PC.DungeonGuide={Open=function(_,id,stop)
        opened=opened+1;equal(id,"ragefire","map selection opens the same dungeon journal")
        equal(stop.id,chosen.id,"map selection preserves exact boss identity");return true
    end,Close=function()closed=closed+1 end}
    PC.Dungeons:SelectEncounter(chosen)
    equal(opened,1,"boss click directly opens the linked book")
    check(PC.Dungeons.journalFrame==nil,"new book does not also create legacy encounter popup")
    PC.db.showDungeonJournal=false
    PC.Dungeons:SelectEncounter(chosen)
    PC.Dungeons:ShowEncounterDetails()
    equal(opened,1,"disabled journal receives no popup request")
    check(PC.Dungeons.journalFrame==nil,"disabled journal does not fall back to old boss popup")
    check(not PC.Dungeons.journalButton.enabled,"disabled boss-journal button reflects its actual availability")
    PC.db.enableDungeons=false;callbacks.SETTINGS_CHANGED()
    check(closed>0,"dungeon shutdown releases the linked own book")
    equal(state.navigationCalls,0,"journal/map selection is separate from navigation")
    scenarios=scenarios+1
end

do
    local PC=setup()
    for _,route in ipairs(PC.Dungeons:Get("ragefire").routes) do for _,stop in ipairs(route.stops) do stop.positionConfirmed=true end end
    PC.Dungeons:Open("ragefire")
    local frame=PC.Dungeons.frame
    frame.TitleBg=CreateFrame("Frame",nil,frame)
    frame.TitleBg:SetPoint("TOPLEFT",frame,"TOPLEFT",0,0)
    frame.Inset=CreateFrame("Frame",nil,frame)
    frame.Inset:SetPoint("TOPLEFT",frame,"TOPLEFT",0,-20)
    check(PC.Dungeons:SetEmbeddedLayout(true),"own map can enter chrome-free embedded layout")
    check(not frame.TitleBg:IsShown() and not frame.Inset:IsShown(),"embedded view removes only its own redundant frame chrome")
    check(PC.Dungeons:SetEmbeddedLayout(false),"own map can return to standalone view")
    check(frame.TitleBg:IsShown() and frame.Inset:IsShown(),"standalone view restores prior owned chrome visibility")
    local bossMarker
    for _,marker in ipairs(PC.Dungeons.markers)do if marker.category=="boss"then bossMarker=marker;break end end
    check(bossMarker and bossMarker.Border:IsShown(),"boss marker uses the native circular journal border")
    equal(bossMarker:GetWidth(),32,"boss portrait has the native-style visual size")
    equal(bossMarker.Icon:GetWidth(),23,"portrait fits inside its circular border")
    equal(PC.Dungeons.textures[1].filterMode,"TRILINEAR","native dungeon art uses supported high-quality texture filtering")
    scenarios=scenarios+1
end


-- The hosted map uses available native space, original pixels and one affine.
do
    local PC,state=setup()
    local D=PC.Dungeons
    D:Open("ragefire")
    equal(D.frame.template,nil,"owned root has no inherited window borders to leak into the native map")
    check(D.windowChrome and D.windowChrome:IsShown(),"standalone browser retains its separate native window chrome")
    local oldPoint,headingLeft=D.heading.SetPoint
    D.heading.SetPoint=function(self,point,...)
        if point=="TOPLEFT" then headingLeft=select(3,...)end
        oldPoint(self,point,...)
    end
    D:SetEmbeddedLayout(true)
    equal(headingLeft,48,"selected map title clears the top-left map control like the selector")
    check(D:SetEmbeddedViewport(900,600),"host supplies actual native viewport dimensions")
    check(not D.windowChrome:IsShown(),"whole standalone chrome child is hidden while hosted")
    equal(D.frame:GetWidth(),900,"owned host fills native width")
    equal(D.frame:GetHeight(),600,"owned host fills native height")
    equal(D.viewport:GetWidth(),900,"map body has no horizontal inner gutters")
    equal(D.viewport:GetHeight(),564,"map body reserves only the native filter band")
    equal(D.frame.hitInsets[3],0,"owned host covers its full header rather than exposing unrelated map art")
    equal(D.viewport.point[4],0,"map starts at native left edge")
    equal(D.viewport.point[5],-36,"map starts immediately beneath native filter band")
    equal(D.mapBackground.fileID,"Interface\\EncounterJournal\\UI-EJ-JournalBG","backdrop uses an existing original client resource")
    equal(D.mapBackground.color,nil,"addon no longer paints the dungeon canvas black")
    check(not D.mapBackground:IsShown(),"host uses one continuous outer backdrop without an independently stretched inner strip")
    for _,key in ipairs({"routeButton","playerButton","status","details","dungeonList"})do
        check(not D[key]:IsShown(),"hosted view omits standalone control/footer chrome: "..key)
    end
    check(D.zoomInButton:IsShown()and D.zoomOutButton:IsShown(),"hosted dungeon maps expose their existing zoom controls")
    D.zoomInButton.scripts.OnClick();close(D.zoom,1.25,"visible plus button enlarges the actual dungeon artwork")
    D.zoomOutButton.scripts.OnClick();close(D.zoom,1,"visible minus button returns to the fitted overview")
    check(not D.floorPrevious:IsShown()and not D.floorNext:IsShown()and not D.floorLabel:IsShown(),"single-floor map has no redundant floor row")
    local floor=PC.DungeonData.floors[213]
    local source=floor.tiles[1]
    local first=D.textures[1]
    local overlap=floor.artKind=="minimap" and 1/(state.effectiveScale or 1) or 0
    local sx,sy=(first:GetWidth()-2*overlap)/source[4],(first:GetHeight()-2*overlap)/source[5]
    local x0,y0=first.point[4]+overlap-source[2]*sx,-first.point[5]+overlap-source[3]*sy
    close(sx,sy,"original tile geometry is fitted uniformly")
    check(sx>732/1002,"factual outer padding is removed so actual dungeon artwork is larger")
    for index,tile in ipairs(floor.tiles)do
        local image=D.textures[index]
        equal(image.fileID,tile[1],"host never substitutes original dungeon pixels")
        for n=1,8 do equal(image.texcoord[n],tile[n+5],"host preserves source tile UVs")end
        check(image.point[4]>=-.001 and -image.point[5]>=-.001,"entire source tile starts inside fitted map")
        check(image.point[4]+image:GetWidth()<=900.001 and -image.point[5]+image:GetHeight()<=564.001,"entire source tile remains visible")
    end
    for _,marker in ipairs(D.markers)do
        if marker:IsShown()and marker.category=="boss"then
            close(marker.point[4],x0+marker.record.x*1002*sx,"boss hit area follows the artwork affine")
            close(marker.point[5],-(y0+marker.record.y*668*sy),"boss hit area shares artwork vertical origin")
            equal(marker:GetWidth(),32,"boss hit areas retain their readable native visual size")
        end
    end
    check(D.unitFrame and D.unitFrame:IsShown(),"ordinary native unit renderer remains supported in the fitted view")
    close(D.unitFrame.point[4],x0,"native unit renderer shares source map horizontal origin")
    close(D.unitFrame.point[5],-y0,"native unit renderer shares source map vertical origin")
    close(D.unitFrame:GetWidth(),1002*sx,"native unit renderer receives matching fitted width")
    close(D.unitFrame:GetHeight(),668*sy,"native unit renderer receives matching fitted height")
    local previous=first:GetWidth()
    D:SetEmbeddedViewport(1200,850)
    check(first:GetWidth()>previous,"native maximize enlarges actual artwork")
    equal(D.viewport:GetHeight(),814,"resized body still preserves native filter band")
    D:SetEmbeddedLayout(false)
    equal(D.frame:GetWidth(),1000,"return restores standalone width")
    equal(D.viewport:GetWidth(),732,"return restores standalone map width")
    equal(D.viewport:GetHeight(),488,"return restores standalone map height")
    check(D.windowChrome:IsShown(),"return restores complete standalone native chrome")
    equal(D.frame.hitInsets[3],0,"standalone window regains its full drag area")
    D:Render()
    close(D.textures[1]:GetWidth()-2*overlap,source[4]/1002*732,"standalone keeps its source geometry beneath the tile overlap")
    scenarios=scenarios+1
end

-- Floor navigation, moving player and zoom still use the hosted map geometry.
do
    local PC,state=setup()
    local D=PC.Dungeons
    publicWorldPoint(PC,state,213,.3,.4)
    D:Open("ragefire");D:SetEmbeddedLayout(true);D:SetEmbeddedViewport(900,600)
    local floor=PC.DungeonData.floors[213];local tile=floor.tiles[1];local image=D.textures[1]
    local overlap=floor.artKind=="minimap" and 1/(state.effectiveScale or 1) or 0
    local sx,sy=(image:GetWidth()-2*overlap)/tile[4],(image:GetHeight()-2*overlap)/tile[5]
    local x0,y0=image.point[4]+overlap-tile[2]*sx,-image.point[5]+overlap-tile[3]*sy
    close(D.playerFrame.point[4],x0+.3*1002*sx,"public player shares fitted source origin")
    close(D.playerFrame.point[5],-(y0+.4*668*sy),"public player shares fitted source vertical scale")
    D:SetZoom(2)
    close(D.playerFrame.point[4],2*(x0+.3*1002*sx),"wheel zoom moves player and source art together")
    equal(D.canvas:GetWidth(),1800,"zoom preserves the full hosted scrollable canvas")
    D.viewport:SetHorizontalScroll(900);D.viewport:SetVerticalScroll(564)
    D:SetZoom(1)
    equal(D.viewport:GetHorizontalScroll(),0,"zooming out cannot leave the map scrolled outside the fitted source")
    equal(D.viewport:GetVerticalScroll(),0,"zooming out restores a valid vertical viewport")
    D:Show("deadmines",2)
    check(D.floorPrevious:IsShown()and D.floorNext:IsShown()and D.floorLabel:IsShown(),"multi-floor navigation remains visible in native header")
    D:ChangeFloor(-1)
    equal(D.floorIndex,1,"compact floor controls keep selecting actual floors")
    state.combat=true
    equal(D:SetEmbeddedViewport(1200,850),false,"combat cannot resize owned hosted hierarchy")
    equal(D.viewport:GetWidth(),900,"combat retains the last valid viewport geometry")
    scenarios=scenarios+1
end


-- Every catalog floor keeps source geometry in the responsive hosted renderer.
do
    local PC,state=setup({showDungeonPlayer=false})
    local D=PC.Dungeons
    D:Open("ragefire");D:SetEmbeddedLayout(true);D:SetEmbeddedViewport(900,600)
    local floors=0
    for _,dungeon in ipairs(D:List())do
        for index,floorID in ipairs(dungeon.floorIDs)do
            check(D:Show(dungeon.id,index),"catalog floor opens in responsive native host")
            local width,height=D:GetMapSize()
            close(width/1002,height/668,"every floor preserves the actual source aspect ratio")
            if PC.DungeonData.floors[floorID].artKind=="worldmap"then
                local x,y=D:CanvasPoint(0,0);local right,bottom=D:CanvasPoint(1,1)
                check(x>=-.001 and y>=-.001 and right<=900.001 and bottom<=564.001,"original parchment map is shown whole, including its labels")
            end
            for _,marker in ipairs(D.markers)do
                if marker:IsShown()and marker.category=="boss"then
                    check(marker.point[4]>=-.001 and marker.point[4]<=900.001 and marker.point[5]<=.001 and marker.point[5]>=-564.001,"factual boss hit areas remain visible after source fitting")
                end
            end
            floors=floors+1
        end
    end
    check(floors>60,"responsive renderer covers the full multi-floor catalog")
    equal(state.positionReads,0,"fitting artwork never needs live player coordinates")
    scenarios=scenarios+1
end

do
    local PC,state=setup()
    local dungeon=PC.Dungeons
    local boss=dungeon:GetBosses("ragefire",213)[1]
    local getter=dungeon.GetBosses
    dungeon.GetBosses=function(self,...)local rows=getter(self,...);for _,row in ipairs(rows)do row.positionConfirmed=true end;return rows end
    PC.Data={GuideBosses={ragefire={[boss.id]={creatureID=90001}}},
        GuideArt={bosses={[90001]={displayID=90002,confirmed=true}}}}
    local rendered
    SetPortraitTextureFromCreatureDisplayID=function(texture,displayID)
        rendered=displayID;texture.portrait=displayID
    end
    check(dungeon:Open("ragefire"),"map opens with exact static boss portrait references")
    local marker
    for _,candidate in ipairs(dungeon.markers)do if candidate.record.id==boss.id then marker=candidate end end
    check(marker~=nil,"actual boss keeps its existing map marker")
    equal(rendered,90002,"map passes actual display identity instead of the NPC ID")
    equal(marker.Icon.portrait,90002,"correct creature portrait renders in the boss marker")
    local x,y=marker.point[4],marker.point[5]
    PC.Data.GuideArt.bosses[90001]={confirmed=true,texture="NativeExactBoss",texCoord={.1,.9,.2,.8}}
    dungeon:Render()
    equal(marker.Icon.fileID,"NativeExactBoss","verified native portrait texture is an alternative")
    equal(marker.Icon.texcoord[1],.1,"portrait texture retains its factual crop")
    equal(marker.point[4],x,"portrait change does not alter boss map X")
    equal(marker.point[5],y,"portrait change does not alter boss map Y")
    PC.Data.GuideArt.bosses={};dungeon:Render()
    equal(marker.Icon.texcoord[1],0,"recycled marker clears previous portrait crop")
    equal(marker.Icon.texcoord[2],1,"fallback marker restores full texture width")
    equal(dungeon:GetBossPortrait("ragefire",{id=boss.id,displayInfo=70001}).displayID,70001,"matching native display has priority")
    PC.Data.GuideArt.bosses[90001]={displayID=SECRET,texture=SECRET,texCoord=SECRET}
    equal(dungeon:GetBossPortrait("ragefire",boss),nil,"restricted artwork is not read as a display identity")
    equal(dungeon:GetBossPortrait("ragefire",{id=SECRET}),nil,"restricted reference keys never enter the art catalogue")
    equal(state.navigationCalls,0,"portrait rendering performs no navigation")
    SetPortraitTextureFromCreatureDisplayID=nil
    scenarios=scenarios+1
end

do
    local PC,state=setup()
    local dungeon=PC.Dungeons
    local boss=dungeon:GetBosses("ragefire",213)[1]
    local getter=dungeon.GetBosses
    dungeon.GetBosses=function(self,...)local rows=getter(self,...);for _,row in ipairs(rows)do row.positionConfirmed=true end;return rows end
    PC.Data={GuideBosses={},GuideArt={bosses={[501]={displayID=601,confirmed=true}},
        routeBosses={ragefire={[boss.id]={creatureID=501,displayID=601,name=boss.name,confirmed=true,reference=false}}}}}
    equal(dungeon:GetBossPortrait("ragefire",boss).displayID,601,"art identity does not require a loot reference")
    equal(dungeon:GetBossPortrait("ragefire",{creatureID=501}).displayID,601,"an explicit public NPC can address verified artwork directly")
    equal(dungeon:GetBossPortrait("ragefire",{id=boss.id,creatureID=502}),nil,"route art cannot override an explicitly different NPC")
    equal(dungeon:GetBossPortrait("ragefire",{id=boss.id,journalCreatureID=501}).displayID,601,"journal creature row IDs are not used as NPC lookup keys")
    PC.Data.GuideArt.routeBosses={}
    equal(dungeon:GetBossPortrait("ragefire",{id=boss.id,journalCreatureID=501}),nil,"journal row ID alone cannot establish a boss portrait")
    PC.Data.GuideNPCs={[501]={creatureID=501,displayID=703,confirmed=true}}
    equal(dungeon:GetBossPortrait("ragefire",{creatureID=501}).displayID,703,"map markers prefer the exact Forever model reference")
    equal(dungeon:GetBossPortrait("ragefire",{creatureID=502}),nil,"map markers never borrow another NPC model")
    PC.Data.GuideArt=nil
    equal(dungeon:GetBossPortrait("ragefire",{creatureID=501}).displayID,703,"Forever portrait facts do not depend on historical artwork tables")
    local portrait=dungeon:GetBossPortrait("ragefire",{iconImage=700})
    equal(portrait.texCoord[1],.25,"native illustration uses a centred square crop")
    equal(portrait.texCoord[2],.75,"native illustration avoids stretching its 2:1 artwork")
    local sections=0
    C_EncounterJournal={GetInstanceForGameMap=function()return 1000 end,
        GetSectionInfo=function()sections=sections+1;return {title="Unused ability",description="Unused"}end}
    EJ_GetEncounterInfoByIndex=function(i,id)
        if i==1 then return boss.name,"Boss description",500,10 end
    end
    EJ_GetEncounterInfo=function(id)return boss.name,"Boss description",500,10,nil,1000,boss.encounterIDs[1]end
    EJ_GetCreatureInfo=function()return 501,boss.name,"",800,900 end
    local detail=dungeon:GetEncounterDetails("ragefire",boss)
    equal(detail.journalCreatureID,501,"detail keeps addressed journal creature-row identity")
    equal(detail.creatureID,nil,"detail does not mislabel journal row as NPC")
    equal(detail.displayInfo,800,"actual native display remains usable")
    equal(sections,0,"loot-only Guide does not query hidden ability trees")
    equal(state.navigationCalls,0,"presentation lookup never changes navigation")
    scenarios=scenarios+1
end

do
    local PC,state=setup()
    local nativeCalls=0
    C_EncounterJournal={GetDungeonEntrancesForMap=function()nativeCalls=nativeCalls+1;return {{areaPoiID=1234}} end}
    PC.Map={ShowPoint=function()error("entrances must never create addon pins")end}
    SetCVar=function()error("entrance visibility belongs to Blizzard")end
    local instances,bindings=0,0
    for _,dungeon in ipairs(PC.Dungeons:List()) do
        instances=instances+1
        for _,original in ipairs(dungeon.entrances) do
            local x,y=original.x,original.y
            local found=false
            for _,pin in ipairs(PC.Dungeons:GetEntranceEntries(original.mapID))do
                if pin.dungeonID==dungeon.id and pin.x==original.x and pin.y==original.y then
                    found=true
                    equal(pin.isRaid,dungeon.raid==true,"raid icon matches the existing catalog")
                    local low,high=unpack(dungeon.levels)
                    local range=low==high and tostring(low) or low.."–"..high
                    equal(#pin.details,1,"the entrance has one additional tooltip line")
                    equal(pin.details[1],"Level "..range,"the entrance shows the guide's level range")
                end
            end
            check(found,"every published entrance has display artwork when the client does not supply its marker")
            check(PC.Dungeons:ActivateEntrance(dungeon.id),"guide action can open every instance's original zone map")
            equal(state.openedMap,dungeon.entrances[1].mapID,"only the native zone map is opened")
            equal(original.x,x,"stored access x untouched");equal(original.y,y,"stored access y untouched")
            bindings=bindings+1
        end
    end
    equal(instances,43,"all dungeons and raids checked")
    equal(bindings,44,"all recorded native-map bindings checked")
    equal(nativeCalls,0,"addon neither reads nor reinterprets native entrance pins")
    equal(state.navigationCalls,0,"entrances never start navigation")
    state.combat=true
    equal(PC.Dungeons:ActivateEntrance("ragefire"),nil,"combat blocks stale guide actions")
    scenarios=scenarios+1
end

-- Every existing floor link keeps its destination when the visual is replaced.
do
    local PC,state=setup({showDungeonPlayer=false})
    local D=PC.Dungeons
    local links=0
    for _,dungeon in ipairs(D:List())do
        for _,route in ipairs(dungeon.routes)do
            for _,link in ipairs(route.links)do
                local origin,target
                for index,id in ipairs(dungeon.floorIDs)do
                    if id==link.floorID then origin=index end
                    if id==link.toFloorID then target=index end
                end
                check(D:Show(dungeon.id,origin),"source floor remains available")
                local transition
                local expected="To "..D.data.floors[link.toFloorID].name
                for _,marker in ipairs(D.markers)do
                    if marker:IsShown()and marker.category=="transition"and marker.record.x==link.x and marker.record.y==link.y and marker.record.name==expected then transition=marker;break end
                end
                check(transition,"existing floor link retains its actual position and destination")
                equal(transition.Icon.atlas,"poi-door","floor link uses the client transition art")
                equal(transition.Text.text,"","floor link has no P or map-label overlay")
                equal(transition.Icon.appliedMask,nil,"transition art is not clipped to a boss portrait")
                transition.scripts.OnClick(transition)
                equal(D.floorIndex,target,"click opens the actual linked floor")
                links=links+1
            end
        end
    end
    equal(links,69,"all published dungeon and raid floor links checked")
    equal(state.navigationCalls,0,"floor changes do not create waypoints")
    -- Reusing that surface as a boss restores its circular portrait rendering.
    D:Show("ragefire",1)
    local boss=D.markers[1]
    equal(boss.category,"boss","boss can reuse a previous transition surface")
    check(boss.Icon.appliedMask==boss.Mask,"boss portrait mask is restored on reuse")
    equal(boss.Icon.atlas,nil,"transition atlas is cleared for boss portraits")
    equal(boss:GetWidth(),32,"boss portrait keeps its previous size")
    scenarios=scenarios+1
end

-- Unconfirmed route data cannot leave empty switches in any map layout.
do
    local PC,state=setup()
    local D=PC.Dungeons
    equal(D:GetConfirmedRouteCount(),0,"shipping catalog contains no confirmed routes")
    for _,dungeon in ipairs(D:List())do
        check(D:Show(dungeon.id,1),"existing instance map still opens")
        equal(D:GetConfirmedRouteCount(dungeon.id),0,"reference-only variants do not become route options")
        check(not D.routeButton:IsShown(),"unavailable route toggle is absent for every instance")
        check(not D.routeChoice:IsShown(),"unavailable route choice is absent for every instance")
        local selected=D.routeIndex
        D.routeButton.scripts.OnClick(D.routeButton)
        D.routeChoice.scripts.OnClick(D.routeChoice)
        equal(PC.db.showDungeonRoutes,true,"stale hidden toggle does not change saved preferences")
        equal(D.routeIndex,selected,"stale hidden route choice does not select unconfirmed data")
    end
    D:SetEmbeddedLayout(true);D:Show("ruinsoflordaeron",1);D:SetEmbeddedLayout(false)
    check(not D.routeButton:IsShown()and not D.routeChoice:IsShown(),"layout restoration does not resurrect empty route controls")
    equal(state.navigationCalls,0,"route-control cleanup starts no navigation")
    scenarios=scenarios+1
end

do
    local PC,state=setup({showDungeonRoutes=false})
    local D=PC.Dungeons
    local dungeon=D:Get("ragefire")
    local first=dungeon.routes[1]
    first.confirmed=true
    dungeon.routes[2]={stops={},paths={},links={},referenceOnly=true}
    dungeon.routes[3]={stops={},paths={},links={},confirmed=true}
    D:Show("ragefire",1)
    check(D.routeButton:IsShown()and D.routeChoice:IsShown(),"confirmed route fixtures retain their usable controls")
    D.routeButton.scripts.OnClick(D.routeButton)
    equal(PC.db.showDungeonRoutes,true,"usable route control enables actual route rendering")
    check(#D.lines>0 and D.lines[1]:IsShown(),"enabled confirmed route paints its existing geometry")
    D.routeChoice.scripts.OnClick(D.routeChoice)
    equal(D.routeIndex,3,"route selection skips the unconfirmed variant")
    D.routeChoice.scripts.OnClick(D.routeChoice)
    equal(D.routeIndex,1,"confirmed route selection wraps correctly")
    state.combat=true
    D.routeButton.scripts.OnClick(D.routeButton);D.routeChoice.scripts.OnClick(D.routeChoice)
    equal(D.routeIndex,1,"combat prevents a stale route change")
    equal(PC.db.showDungeonRoutes,true,"combat prevents a stale route toggle")
    equal(state.navigationCalls,0,"route display toggles never navigate")
    scenarios=scenarios+1
end

do
    local PC,state=setup()
    PC.DungeonMap=nil
    equal(PC.Dungeons:Open("ragefire"),nil,"missing shared host never opens a separate map")
    equal(state.frameCalls,0,"missing shared host allocates no renderer window")
    local requested
    PC.DungeonMap={OpenDungeon=function(_,id)requested=id;return nil,"Map disabled"end}
    equal(PC.Dungeons:Open("deadmines"),nil,"disabled common host has no separate fallback")
    equal(requested,"deadmines","public entry forwards the selected dungeon")
    equal(state.frameCalls,0,"failed common action still creates no frames")
    scenarios=scenarios+1
end

do
    local PC,state=setup()
    local D=PC.Dungeons
    local floors,rotated=0,0
    for _,dungeon in ipairs(D:List())do
        for index,floorID in ipairs(dungeon.floorIDs)do
            D:Show(dungeon.id,index)
            floors=floors+1
            local floor=PC.DungeonData.floors[floorID]
            for i,tile in ipairs(floor.tiles)do
                local outside=false
                for j=6,13 do if tile[j]<0 or tile[j]>1 then outside=true;break end end
                local image=D.textures[i]
                if outside then
                    rotated=rotated+1
                    equal(image.hWrap,"CLAMPTOBLACKADDITIVE","rotated tile overflow stays transparent horizontally")
                    equal(image.vWrap,"CLAMPTOBLACKADDITIVE","rotated tile overflow stays transparent vertically")
                elseif floor.artKind=="worldmap"then
                    equal(image.hWrap,nil,"reused parchment tiles retain native edge sampling")
                    equal(image.vWrap,nil,"parchment rendering resets the previous minimap wrap")
                end
            end
        end
    end
    equal(floors,90,"edge sampling is checked on every supported floor")
    check(rotated>0,"the render check includes actual rotated and cropped client tiles")
    scenarios=scenarios+1
end

print("Dungeons: " .. scenarios .. " scenarios, " .. assertions .. " assertions passed")
