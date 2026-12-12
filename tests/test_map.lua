-- Run from the project root. The fake canvas records only OUR provider calls.
local tests, assertions = 0, 0
local SECRET = {}

local function check(value, message)
    assertions = assertions + 1
    if not value then error(message or "assertion failed", 2) end
end

local function equal(actual, expected, message)
    check(actual == expected, (message or "value mismatch") .. ": " .. tostring(actual) .. " ~= " .. tostring(expected))
end

local function setup()
    local state = { combat = false, sourceReads = 0, questReads = 0, positionReads = 0,
        levelReads = 0, mapID = 37, activateCalls = 0, addCalls = 0, questNavigateCalls = 0, questSelectCalls = 0 }
    local events, callbacks = {}, {}
    local PC = { Util = {}, db = { showPins = true, showSources = true, showQuests = true,
        showCoordinates = true, showLevels = true }, char = {} }
    assert(loadfile("tests/core_fixture.lua"))(PC)
    PC.Util.IsPublic = function(value) return value ~= SECRET end
    PC.Util.IsNumber = function(value)
        return value ~= SECRET and type(value) == "number" and value == value
            and value ~= math.huge and value ~= -math.huge
    end
    function PC:RegisterModule(_, module) self.module = module end
    function PC:RegisterEvent(event, callback) events[event] = callback end
    function PC:RegisterCallback(topic, callback) callbacks[topic] = callback end
    function PC:IsCombat() return state.combat end
    function PC:GetMapName(mapID) return "Map " .. tostring(mapID) end
    function PC:ReportError(context, message) error(context .. ": " .. message) end
    function PC:GetPlayerPosition()
        state.positionReads = state.positionReads + 1
        return state.playerMapID or 37, state.playerX or .25, state.playerY or .5
    end
    local entries = {
        saved = { {id = "saved", mapID = 37, x = .2, y = .4, label = "Home", kind = "waypoint"} },
        sources = { {mapID = 37, x = .3, y = .5, label = "Teacher", kind = "trainer", details = {"Offer", SECRET, "Learned"}} },
        quests = { {mapID = 37, x = .4, y = .6, label = "Selected quest", kind = "quest", questID = 100, isSelected = true} },
    }
    PC.Waypoints = {
        List = function() return entries.saved end,
        Activate = function(_, id) state.activateCalls = state.activateCalls + 1; state.activeID = id; return true end,
        Add = function(_, mapID, x, y, label, metadata)
            state.addCalls = state.addCalls + 1
            state.added = {mapID = mapID, x = x, y = y, label = label, metadata = metadata}
            return { id = "new" }
        end,
    }
    PC.Sources = { GetEntries = function(_, mapID)
        state.sourceReads = state.sourceReads + 1
        state.sourceMapID = mapID
        return entries.sources
    end }
    PC.Quests = {
        GetEntries = function(_, mapID)
            state.questReads = state.questReads + 1
            state.questMapID = mapID
            return entries.quests
        end,
        Select = function(_,id)state.questSelectCalls=state.questSelectCalls+1;state.questSelected=id;return true end,
        Navigate = function(_, id, destination)
            state.questNavigateCalls = state.questNavigateCalls + 1
            state.questTarget = id
            state.questDestination = destination
            return true
        end,
    }
    GetLocale = function() return "enUS" end
    OpenWorldMap = nil
    GameTooltip = nil
    WorldMapFrame = nil
    MapCanvasPinMixin = nil
    MapCanvasDataProviderMixin = {
        OnAdded = function(self, canvas) self.owningMap = canvas end,
        GetMap = function(self) return self.owningMap end,
    }
    CreateFromMixins = function(...)
        local result = {}
        for index = 1, select("#", ...) do
            for key, value in pairs(select(index, ...)) do result[key] = value end
        end
        return result
    end
    C_Map = { GetMapLevels = function()
        state.levelReads = state.levelReads + 1
        return state.minLevel or 1, state.maxLevel or 10
    end }
    Enum={UIMapType={Continent=2,Zone=3,Dungeon=4,Micro=5}}
    C_Map.GetMapInfo=function(id)return {mapID=id,mapType=state.viewMapType or 2,name="Viewed map"}end
    C_Texture = nil
    IsControlKeyDown = nil
    GetTime=nil
    UnitLevel=nil;UnitEffectiveLevel=nil;GetQuestDifficultyColor=nil
    InputUtil=nil
    hooksecurefunc=nil
    MAP_AREA_LABEL_TYPE=nil
    assert(loadfile("PahnsCodex/Map/Map.lua"))("PahnsCodex", PC)
    equal(state.positionReads + state.levelReads, 0, "no game data read at file load")
    PC.module:Initialize()
    equal(PC.Map.frame, nil, "native map is not force loaded")
    local canvas = { acquisitions = {}, removals = 0,ScrollContainer={} }
    function canvas.ScrollContainer:HasZoomLevels()return state.nativeReady~=false end
    function canvas.ScrollContainer:GetScaleForMinZoom()
        if state.zoomReadError then error("zoomLevels nil")end
        return state.minimumScale or 1
    end
    function canvas:GetCanvasZoomPercent()return state.zoomPercent or 0 end
    function canvas:GetMapID() return state.mapID end
    function canvas:AcquirePin() error("no shared pool acquisition") end
    function canvas:RemoveAllPinsByTemplate() error("no shared pool removal") end
    function PC.Map:ReleasePins()
        canvas.removals=canvas.removals+1
        canvas.acquisitions={}
    end
    function PC.Map:RenderPins(map,records)
        equal(map,canvas,"own overlay targets the requested canvas")
        canvas.acquisitions=records
    end
    PC.Map.provider = PC.Map:CreateProvider()
    PC.Map.provider:OnAdded(canvas)
    return PC, state, entries, canvas, events, callbacks
end

do
    local PC, state, entries, canvas = setup()
    table.insert(entries.saved, { id = "other-map", mapID = 47, x = .2, y = .3 })
    table.insert(entries.saved, { id = "outside-map", mapID = 37, x = 2, y = .3 })
    table.insert(entries.saved, { id = "secret-coordinate", mapID = 37, x = SECRET, y = .3 })
    table.insert(entries.saved, { id = "secret-map", mapID = SECRET, x = .2, y = .3 })
    table.insert(entries.saved, SECRET)
    PC.Map:RefreshPins()
    equal(#canvas.acquisitions, 3, "only public valid entries on displayed map pinned")
    equal(canvas.acquisitions[1].waypointID, "saved", "existing saved ID retained")
    equal(canvas.acquisitions[2].kind, "trainer", "source kind retained")
    equal(#canvas.acquisitions[2].details, 2, "secret tooltip details omitted")
    equal(canvas.acquisitions[3].questID, 100, "explicit public quest identity retained")
    check(canvas.acquisitions[3].isSelected, "explicit quest selection retained")
    equal(state.activateCalls + state.addCalls + state.questNavigateCalls, 0, "drawing pins never activates navigation")
    entries.quests[1].isSelected = SECRET
    PC.Map:RefreshPins()
    check(not canvas.acquisitions[3].isSelected, "secret selection metadata omitted")
    tests = tests + 1
end

do
    local PC, state, _, canvas, _, callbacks = setup()
    PC.db.showSources = false
    PC.db.showQuests = false
    PC.db.showAvailableQuests = false
    PC.Map:RefreshPins()
    equal(#canvas.acquisitions, 1, "independent source and quest filters")
    equal(state.sourceReads + state.questReads, 0, "disabled layers not queried")
    PC.db.showPins = false
    PC.Map:RefreshPins()
    equal(#canvas.acquisitions, 0, "saved destination switch hides only its layer")
    PC.db.showSources = true
    PC.db.showQuests = true
    PC.Map:RefreshPins()
    equal(#canvas.acquisitions, 2, "quests and sources remain visible without saved destinations")
    PC.db.quietView = true
    callbacks.SETTINGS_CHANGED()
    -- No native frame is present; provider is also independently safe to call.
    PC.Map:RefreshPins()
    equal(#canvas.acquisitions, 0, "quiet browsing removes all own extra pins")
    check(not PC.db.showPins and PC.db.showSources and PC.db.showQuests, "quiet browsing preserves layer choices")
    PC.db.quietView = false
    PC.Map:RefreshPins()
    equal(#canvas.acquisitions, 2, "turning quiet mode off restores previous layers")
    tests = tests + 1
end

do
    local PC, state, entries, canvas, events = setup()
    PC.Map:RefreshPins()
    local hidden = 0
    local ownPin = { Hide = function() hidden = hidden + 1 end }
    PC.Map.pins[ownPin] = true
    state.combat = true
    local removals = canvas.removals
    PC.Map:RefreshPins()
    equal(canvas.removals, removals, "combat never mutates native pin pools")
    equal(hidden, 1, "only own unprotected stale marker hidden")
    check(PC.Map.refreshPending, "combat refresh deferred")
    PahnsCodexMapPinMixin.OnMouseClickAction({record = canvas.acquisitions[1]}, "LeftButton")
    equal(state.activateCalls + state.addCalls + state.questNavigateCalls, 0, "no click navigation during combat")
    state.combat = false
    entries.quests = {}
    events.ZONE_CHANGED("ZONE_CHANGED")
    equal(#canvas.acquisitions, 2, "zone transition refreshes quest display")
    check(not PC.Map.refreshPending, "successful refresh clears deferral")
    tests = tests + 1
end

do
    local PC, state, _, canvas = setup()
    PC.Map:RefreshPins()
    PahnsCodexMapPinMixin.OnMouseClickAction({record = canvas.acquisitions[1]}, "RightButton")
    equal(state.activateCalls, 0, "right click left for native map behavior")
    PahnsCodexMapPinMixin.OnMouseClickAction({record = canvas.acquisitions[1]}, "LeftButton")
    equal(state.activeID, "saved", "saved pin click activates existing destination")
    equal(state.addCalls, 0, "saved pin is not duplicated")
    PahnsCodexMapPinMixin.OnMouseClickAction({record = canvas.acquisitions[3]}, "LeftButton")
    equal(state.questSelected, 100, "quest click selects the actual quest")
    equal(state.questNavigateCalls, 0, "ordinary quest click never invokes coordinate navigation")
    equal(state.addCalls, 0, "quest pin never creates a duplicate saved user point")
    equal(state.activateCalls, 1, "quest pin does not overwrite navigation with a static user point")
    PahnsCodexMapPinMixin.OnMouseClickAction({record = canvas.acquisitions[2]}, "LeftButton")
    equal(state.activeID, "new", "source destination explicitly added and activated")
    equal(state.added.metadata.kind, "trainer", "source metadata retained")
    tests = tests + 1
end

do
    local PC, _, _, canvas = setup()
    PC.Map:RefreshPins()
    local selected, texture
    local pin = {
        Icon = {SetTexture = function(_, value) texture = value end},
        Selected = {SetShown = function(_, value) selected = value end},
        SetDataProvider = function() end,
        SetPosition = function() end,
    }
    PahnsCodexMapPinMixin.OnAcquired(pin, canvas.acquisitions[3], PC.Map.provider)
    check(not selected, "local quest selection alone is never a navigation highlight")
    check(type(texture) == "string", "selected quest still has its regular icon")
    PahnsCodexMapPinMixin.OnAcquired(pin, canvas.acquisitions[2], PC.Map.provider)
    check(not selected, "reused pin removes previous quest selection border")
    tests = tests + 1
end

do
    local PC, state, _, canvas = setup()
    PC.Map:RefreshPins()
    local status, failed, tooltipOwner, tooltipLine, tooltipShown
    PC.UI = {frame = {}, SetStatus = function(_, message, isFailure) status, failed = message, isFailure end}
    GameTooltip = {
        SetOwner = function(_, owner) tooltipOwner = owner end,
        SetText = function() end,
        AddLine = function(_, message) tooltipLine = message end,
        Show = function() tooltipShown = true end,
    }
    PC.Quests.Select = function() return nil, "Quest unavailable" end
    local pin = {record = canvas.acquisitions[3]}
    PahnsCodexMapPinMixin.OnMouseClickAction(pin, "LeftButton")
    equal(status, "Quest unavailable", "expected failure goes to existing control window")
    check(failed, "failure status styled as failure")
    check(tooltipOwner == pin and tooltipShown, "failure tooltip owned by clicked pin")
    equal(tooltipLine, status, "failure reason visible in map tooltip")
    -- ReportError intentionally throws in this harness: expected failures must
    -- never reach the global error handler or another addon's bug collector.
    PC.UI = nil
    PC.Waypoints.Add = function() return nil, "Saved destination limit reached" end
    PahnsCodexMapPinMixin.OnMouseClickAction({record = canvas.acquisitions[2]}, "LeftButton")
    equal(tooltipLine, "Saved destination limit reached", "save limit remains local tooltip feedback")
    equal(state.activateCalls, 0, "failed addition never activates another point")
    PC.Waypoints.Activate = function() return nil, "Waypoints unavailable on this map" end
    PahnsCodexMapPinMixin.OnMouseClickAction({record = canvas.acquisitions[1]}, "LeftButton")
    equal(tooltipLine, "Waypoints unavailable on this map", "unsupported native waypoint uses local feedback")
    tests = tests + 1
end

do
    local PC, _, entries, canvas, _, callbacks = setup()
    local reads = 0
    PC.Quests.GetEntries = function()
        reads = reads + 1
        -- Models Quests:List refreshing a dirty cache while queried for pins.
        callbacks.QUESTS_CHANGED()
        return entries.quests
    end
    PC.Map:RefreshPins()
    equal(reads, 1, "reentrant quest change does not start nested provider build")
    equal(canvas.removals, 1, "reentrant callback does not clear partially built pool")
    equal(#canvas.acquisitions, 3, "reentrant quest change never duplicates quest pins")
    PC.Quests.GetEntries = function() error("unexpected getter failure") end
    check(not pcall(PC.Map.RefreshPins, PC.Map), "unexpected programming failure remains reportable")
    check(not PC.Map.provider.refreshing, "refresh guard released after programming failure")
    PC.Quests.GetEntries = function() return entries.quests end
    PC.Map:RefreshPins()
    equal(#canvas.acquisitions, 3, "subsequent refresh can recover")
    tests = tests + 1
end

do
    local PC, state = setup()
    local text
    PC.Map.frame = { IsShown = function() return true end, GetMapID = function() return state.mapID end }
    PC.Map.toolbar = { IsShown = function() return true end }
    PC.Map.coordinates = { SetText = function(_, value) text = value end }
    PC.Map:UpdateInfo()
    equal(text,"25.0, 50.0","small public coordinates need no footer panel")
    equal(state.levelReads,0,"coordinate fallback never duplicates header queries")
    state.playerX = SECRET
    state.minLevel = SECRET
    PC.Map.levelMapID = nil
    PC.Map:UpdateInfo()
    equal(text,"","unavailable position creates no placeholder footer")
    state.combat = true
    local reads = state.positionReads + state.levelReads
    PC.Map:UpdateInfo()
    equal(state.positionReads + state.levelReads, reads, "no coordinate reads in combat")
    tests = tests + 1
end

do
    local PC, state, entries, canvas = setup()
    entries.saved, entries.sources = {}, {}
    entries.quests = {
        {mapID=37,x=.10,y=.10,label="First",kind="quest",questID=100,destinationID="objective:1",stage="objectives",objectiveType="monster",objectiveID=42},
        {mapID=37,x=.12,y=.10,label="Second",kind="quest",questID=100,destinationID="objective:2",stage="objectives",objectiveType="monster",objectiveID=42},
    }
    local zoom = 1
    function canvas:GetCanvasScale() return zoom end
    function canvas:GetWidth() return 1000 end
    PC.Map:RefreshPins()
    equal(#canvas.acquisitions,1,"nearby same-objective spawns grouped at normal zoom")
    local cluster=canvas.acquisitions[1]
    equal(#cluster.members,2,"cluster retains every actual destination")
    equal(cluster.x,.10,"representative is a real point, never an invented average")
    local choices
    PC.UI={ChooseDestination=function(_,_,points)choices=points end}
    PahnsCodexMapPinMixin.OnMouseClickAction({record=cluster},"LeftButton")
    equal(choices,nil,"same-objective source area avoids a redundant duplicate-name picker")
    equal(state.questSelectCalls,1,"an area click selects the quest once")
    equal(state.questNavigateCalls,0,"area click never chooses a source waypoint")
    zoom=4
    PC.Map.provider:OnCanvasScaleChanged()
    equal(#canvas.acquisitions,1,"zooming never turns one quest objective back into a spawn-point cloud")
    PahnsCodexMapPinMixin.OnMouseClickAction({record=canvas.acquisitions[1]},"LeftButton")
    equal(state.questSelected,100,"zoomed area click still selects the same quest")
    equal(canvas.acquisitions[1].objectiveID,42,"objective identity survives map provider")
    tests=tests+1
end

do
    local PC,_,entries,canvas=setup()
    entries.saved,entries.sources,entries.quests={},{},{}
    PC.db.maxPins=30
    for i=1,1000 do
        entries.saved[i]={id=i,mapID=37,x=i/1001,y=((i*37)%997)/997,label="Point "..i,kind="waypoint"}
    end
    PC.Map:RefreshPins()
    check(#canvas.acquisitions<=30,"map obeys configured marker cap by grouping")
    local count,ids=0,{}
    for _,pin in ipairs(canvas.acquisitions)do
        for _,member in ipairs(pin.members or{pin})do
            count=count+1;check(not ids[member.waypointID],"no saved destination is duplicated")
            ids[member.waypointID]=true
        end
    end
    equal(count,1000,"marker cap never discards a saved destination")
    for i=1,1000 do check(ids[i],"every destination remains selectable")end
    tests=tests+1
end

do
    local PC,_,entries,canvas=setup()
    entries.saved,entries.sources={},{}
    entries.quests={
        {mapID=37,x=.2,y=.2,label="Selected",kind="quest",questID=100,isSelected=true},
        {mapID=37,x=.2,y=.2,label="Other",kind="quest",questID=101},
    }
    PC.Map:RefreshPins()
    equal(#canvas.acquisitions,1,"identical coordinates share a local marker")
    equal(canvas.acquisitions[1].questCount,2,"both actions remain available")
    check(canvas.acquisitions[1].isSelected and canvas.acquisitions[1].offsetX==0,"selected colocated quest remains in place")
    PC.db.showFishing=true
    PC.Fishing={GetSummary=function(_,id)equal(id,37,"fishing follows displayed map");return "Fishing 1–75"end}
    local label
    PC.Map.frame={IsShown=function()return true end,GetMapID=function()return 37 end}
    PC.Map.toolbar={IsShown=function()return true end}
    PC.Map.info={SetText=function(_,value)label=value end}
    PC.Map:UpdateInfo()
    equal(PC.Map:GetFishingCaption(37),"Fishing 1–75","fishing summary uses a clean native caption, without toolbar")
    tests=tests+1
end

do
    local PC,state,_,canvas=setup()
    PC.db.enableQuests=false;PC.db.enableProfessions=false;PC.db.enableWaypoints=false
    PC.Map:RefreshPins()
    equal(#canvas.acquisitions,0,"individual feature switches bypass their map layers")
    equal(state.sourceReads+state.questReads,0,"disabled feature catalogs are not read")
    PC.db.enableWaypoints=true
    PC.Map:RefreshPins()
    equal(#canvas.acquisitions,1,"enabling saved destinations keeps other feature switches off")
    tests=tests+1
end

do
    local PC=setup()
    local nativePoint={"CENTER",UIParent,"CENTER",0,0}
    local frame={scale=1,movable=false,point=nativePoint}
    function frame:GetScale()return self.scale end
    function frame:SetScale(scale)self.scale=scale end
    function frame:SetMovable(value)self.movable=value end
    function frame:GetPoint()return unpack(self.point)end
    function frame:ClearAllPoints()self.point={}end
    function frame:SetPoint(...)self.point={...}end
    function frame:IsShown()return true end
    function frame:GetMapID()return 37 end
    PC.Map.frame=frame;PC.Map.originalScale=1;PC.Map.originalMovable=false;PC.Map.originalPoints={nativePoint}
    PC.Map.toolbar={SetShown=function()end,IsShown=function()return true end}
    PC.Map.drag={SetShown=function()end}
    PC.Map.info={SetText=function()end}
    PC.db.mapScale=1.25;PC.db.mapUnlocked=true
    PC.db.mapPosition={point="TOP",relativePoint="TOP",x=10,y=-20}
    PC.Map:ApplySettings()
    equal(frame.scale,1.25,"explicit map customization applies")
    equal(frame.point[1],"TOP","explicit map position applies")
    check(frame.movable,"map can be moved only after opt-in")
    frame.scale=1.25000001 -- Native frame scale can be rounded to float precision.
    PC.db.enableMapTools=false
    PC.Map:ApplySettings()
    equal(frame.scale,1,"disabling map tools restores native scale")
    equal(frame.point[1],"CENTER","disabling map tools restores owned native layout")
    check(not frame.movable,"disabling map tools restores native movement state")
    PC.db.enableMapTools=true;PC.Map:ApplySettings()
    frame.scale=1.1;frame.point={"BOTTOM",UIParent,"BOTTOM",0,10}
    PC.db.enableMapTools=false;PC.Map:ApplySettings()
    equal(frame.scale,1.1,"map tools cleanup preserves a subsequent external map scale")
    equal(frame.point[1],"BOTTOM","map tools cleanup preserves a subsequent external map placement")
    tests=tests+1
end

do
    local PC,state,entries,canvas,_,callbacks=setup()
    PC.db.showSources=false;PC.db.showQuests=false;PC.db.showPins=false;PC.db.quietView=true
    OpenWorldMap=function(id)state.mapID=id;state.mapOpens=(state.mapOpens or 0)+1 end
    local point={mapID=37,x=.31,y=.57,name="Chosen trainer",kind="trainer",confirmed=true,reference=false,details={"Observed trainer"}}
    check(PC.Map:ShowPoint(point),"explicit source preview opens without automatic source pins")
    equal(#canvas.acquisitions,1,"quiet map displays only the one deliberate selection")
    local pin=canvas.acquisitions[1]
    check(pin.isSelected and pin.isPreview,"selected destination has its own highlight")
    equal(pin.label,"Chosen trainer","source names survive the preview adapter")
    equal(pin.x,.31,"preview preserves exact chosen coordinate")
    equal(pin.y,.57,"preview never substitutes a zone centre")
    check(not pin.reference,"confirmed preview has no unconfirmed source marker")
    equal(state.activateCalls+state.addCalls+state.questNavigateCalls,0,"viewing creates no navigation or saved target")
    equal(state.sourceReads+state.questReads,0,"one chosen point does not enable automatic layers")
    check(not PC.db.showSources and PC.db.quietView,"explicit preview preserves saved display preferences")
    state.mapID=47;PC.Map.provider:OnMapChanged()
    equal(PC.Map.preview,nil,"browsing another map clears the transient marker")
    equal(#canvas.acquisitions,0,"the old destination does not leak to another map")
    state.mapID=37;PC.Map:RefreshPins()
    equal(#canvas.acquisitions,0,"returning to the zone does not resurrect an old preview")
    check(PC.Map:ShowPoint(point),"selection may be deliberately shown again")
    PC.db.enableProfessions=false;PC.Map:RefreshPins()
    equal(PC.Map.preview,nil,"disabling its parent feature discards the selection")
    equal(#canvas.acquisitions,0,"disabled source feature has no lingering selected pin")
    tests=tests+1
end

do
    local PC,state,_,canvas=setup()
    OpenWorldMap=function(id)state.mapID=id;state.mapOpens=(state.mapOpens or 0)+1 end
    local point={mapID=37,x=.31,y=.57,label="Chosen vendor",kind="vendor"}
    check(PC.Map:ShowPoint(point),"initial public destination is accepted")
    local previous=PC.Map.preview
    check(not PC.Map:ShowPoint({mapID=37,x=SECRET,y=.1}),"secret coordinates never reach map mutations")
    equal(PC.Map.preview,previous,"invalid input does not discard the preceding valid selection")
    equal(state.mapOpens,1,"invalid input never opens a native map")
    state.combat=true
    check(not PC.Map:ShowPoint(point),"combat cannot start a map-view mutation")
    equal(state.mapOpens,1,"combat preview attempt is side effect free")
    state.combat=false;C_Map.GetMapInfo=function()return nil end
    check(not PC.Map:ShowPoint(point),"an unavailable native map is not fabricated")
    equal(state.mapOpens,1,"missing map metadata produces no map mutation")
    tests=tests+1
end

do
    local PC,state,entries,canvas=setup()
    entries.saved,entries.sources,entries.quests={},{},{}
    PC.Dungeons={GetEntries=function()return {
        {mapID=37,x=.5,y=.5,label="Existing entrance",kind="entrance"},
        {mapID=37,x=.8,y=.8,label="Missing entrance",kind="entrance",isRaid=true},
    }end}
    local shown=true
    local native={pinTemplate="DungeonEntrancePinTemplate",IsShown=function()return shown end,
        GetPosition=function()return .5,.5 end}
    local hidden={pinTemplate="OtherAddon",IsShown=function()return false end,GetPosition=function()return .8,.8 end}
    local secret={IsShown=function()return true end,GetPosition=function()return SECRET,.8 end}
    local inset={IsShown=function()return true end,GetPosition=function()return .8,.8,1 end}
    function canvas:ExecuteOnAllPins(fn)for _,pin in ipairs({native,hidden,secret,inset})do fn(pin)end end
    function canvas:GetWidth()return 1000 end
    function canvas:GetHeight()return 668 end
    PC.Map:RefreshPins()
    equal(#canvas.acquisitions,1,"a visible entrance is not covered by another addon marker")
    equal(canvas.acquisitions[1].label,"Missing entrance","missing entrance remains available")
    check(canvas.acquisitions[1].isRaid,"raid metadata survives provider")
    native.pinTemplate="OtherAddonEntrance"
    PC.Map:RefreshPins()
    equal(#canvas.acquisitions,1,"third-party marker receives the same visual respect")
    shown=false;PC.Map:RefreshPins()
    equal(#canvas.acquisitions,2,"hidden markers do not suppress missing entrance information")
    shown=true;OpenWorldMap=function(id)state.mapID=id end
    check(PC.Map:ShowPoint({mapID=37,x=.5,y=.5,label="Existing entrance",kind="entrance"}),"existing entrance can be deliberately viewed")
    equal(#canvas.acquisitions,1,"explicit viewing also avoids a second marker on the entrance")
    tests=tests+1
end

do
    local PC,_,entries,canvas=setup()
    entries.saved,entries.sources,entries.quests={},{},{}
    PC.db.enableWaypoints=false
    PC.Waypoints.PeekActive=function()return {id=0,mapID=37,x=.4,y=.6,label="Chosen source",kind="vendor"}end
    PC.Waypoints.IsEntryEnabled=function()return true end
    PC.Map:RefreshPins()
    equal(#canvas.acquisitions,1,"transient source target is visible independently of saved-route module")
    check(canvas.acquisitions[1].isActive,"current target is styled as tracked")
    entries.sources={{mapID=37,x=.4,y=.6,label="Canonical vendor",kind="vendor",details={"Confirmed offer"}}}
    PC.Map:RefreshPins()
    equal(#canvas.acquisitions,1,"active source and catalog source share one map marker")
    check(not canvas.acquisitions[1].members,"one real destination is not a two-member duplicate cluster")
    equal(canvas.acquisitions[1].details[1],"Confirmed offer","merged marker keeps canonical source detail")
    function canvas:ExecuteOnAllPins(fn)
        fn({pinTemplate="WaypointLocationPinTemplate",IsShown=function()return true end,GetPosition=function()return .4,.6 end})
    end
    PC.Map:RefreshPins()
    equal(#canvas.acquisitions,0,"a real visible native waypoint is not covered by our duplicate")
    entries.sources={}
    PC.Waypoints.IsEntryEnabled=function()return false end
    canvas.ExecuteOnAllPins=nil;PC.Map:RefreshPins()
    equal(#canvas.acquisitions,0,"disabled target feature leaves no transient marker")
    PC.Waypoints.IsEntryEnabled=function()return true end
    PC.Waypoints.PeekActive=function()return{id=0,mapID=37,x=.4,y=.6,label="Active quest",kind="quest",questID=100}end
    entries.quests={{mapID=37,x=.4,y=.6,label="Selected quest",kind="quest",questID=100,isSelected=true}}
    PC.Map:RefreshPins()
    equal(#canvas.acquisitions,1,"active quest and selected quest point also merge")
    check(canvas.acquisitions[1].isActive and canvas.acquisitions[1].isSelected,"quest selection and active tracking both survive merge")
    tests=tests+1
end

do
    local PC=setup()
    local atlas,texture,background
    local pin={Icon={SetAtlas=function(_,value)atlas=value end,SetTexture=function(_,value)texture=value end},
        Background={Hide=function()background=false end},SetDataProvider=function()end,SetPosition=function()end}
    PahnsCodexMapPinMixin.OnAcquired(pin,{kind="entrance",isRaid=true},PC.Map.provider)
    equal(atlas,"Raid","raids use the native raid map symbol")
    equal(background,false,"native symbols have no dark inventory-icon square")
    PahnsCodexMapPinMixin.OnAcquired(pin,{kind="entrance",isRaid=false},PC.Map.provider)
    equal(atlas,"Dungeon","reused entrance marker removes raid appearance")
    PahnsCodexMapPinMixin.OnAcquired(pin,{kind="waypoint",isActive=true},PC.Map.provider)
    equal(atlas,"Waypoint-MapPin-Tracked","tracked destination uses native waypoint atlas")
    C_Texture={GetAtlasInfo=function()return nil end}
    PahnsCodexMapPinMixin.OnAcquired(pin,{kind="entrance"},PC.Map.provider)
    check(texture and not texture:find("INV_Misc_Map",1,true),"missing atlas never falls back to inventory map art")
    tests=tests+1
end

do
    local PC,state,_,canvas=setup()
    local control=false
    IsControlKeyDown=function()return control end
    local addonCalls,nativeCalls,shareCalls=0,0,0
    PC.Waypoints.NavigatePoint=function()addonCalls=addonCalls+1;return true end
    local originalNativeHandler=function(_,button,x,y)
        if control and button=="LeftButton" then
            nativeCalls=nativeCalls+1;state.nativePoint={mapID=37,x=x,y=y};return true
        end
        return false
    end
    local handlers={{priority=90,fn=originalNativeHandler}}
    function canvas:AddCanvasClickHandler(handler,priority)handlers[#handlers+1]={priority=priority,fn=handler}end
    function canvas:AddDataProvider(provider)provider:OnAdded(self)end
    function canvas:GetScale()return 1 end
    function canvas:IsMovable()return false end
    function canvas:GetPoint()return "CENTER",nil,"CENTER",0,0 end
    function canvas:GetNumPoints()return 1 end
    function canvas:HookScript()end
    function canvas.ScrollContainer:HookScript()end
    MapCanvasPinMixin={}
    WorldMapFrame=canvas
    PC.Map.CreateMapControls=function()end
    PC.Map.ApplySettings=function()end
    local nativePin={OnMouseClickAction=function()shareCalls=shareCalls+1 end}
    local originalSharing=nativePin.OnMouseClickAction
    PC.Map:TryAttach()
    equal(#handlers,1,"PahnsCodex registers no higher-priority canvas placement interceptor")
    check(handlers[1].fn==originalNativeHandler,"original native Ctrl-click handler remains untouched")
    control=true
    check(handlers[1].fn(canvas,"LeftButton",.2,.3),"native Ctrl-click still places the actual user waypoint")
    equal(nativeCalls,1,"native waypoint placement handles the user's gesture")
    equal(addonCalls,0,"native placement never calls an addon waypoint setter")
    equal(state.nativePoint.x,.2,"native coordinate remains exact")
    check(nativePin.OnMouseClickAction==originalSharing,"native sharing callback is not replaced or wrapped")
    nativePin:OnMouseClickAction("LeftButton")
    equal(shareCalls,1,"native pin sharing remains on its original callback path")
    equal(addonCalls,0,"pin sharing is never redirected into addon navigation")
    tests=tests+1
end

-- Keep native world-map input on both single- and multi-level maps.
for _,maximum in ipairs({.6956087215218,1.4886027370289}) do
    local PC,state,_,canvas=setup()
    local base=.6956087215218
    local scroll=canvas.ScrollContainer
    scroll.GetScaleForMinZoom=function() return base end
    scroll.GetScaleForMaxZoom=function() return maximum end
    local zoom=base
    function canvas:GetCanvasScale()return zoom end
    local calls=0
    local function forbid()calls=calls+1;error("native scroll state written from addon")end
    for _,target in ipairs({scroll,canvas})do
        target.InstantPanAndZoom, target.ResetZoom, target.SetMouseWheelZoomMode=forbid,forbid,forbid
        target.SetZoomTarget, target.SetPanTarget=forbid,forbid
    end
    local function wheel(delta)
        zoom=delta>0 and maximum or base
        PC.Map.provider:OnCanvasScaleChanged()
    end
    scroll.OnMouseWheel=wheel
    PC.db.mapZoom=true -- An old profile must not revive the override.
    check(not PC.Map.CreateWheelSurface and not PC.Map.Zoom and not PC.Map.ReleaseZoom,"no script or cleanup controlling native zoom")
    PC.Map.provider:OnShow()
    for _,delta in ipairs({1,-1,1})do
        equal(scroll.OnMouseWheel,wheel,"client receives wheel directly")
        scroll.OnMouseWheel(delta)
        equal(PC.Map.provider.layoutScale,zoom,"own layout follows client magnification")
    end
    state.combat=true
    PC.Map.provider:OnMapChanged()
    PC.Map.provider:RefreshAllData()
    equal(calls,0,"no native zoom or pan setters called")
    tests=tests+1
end

do
    local PC,state,_,canvas=setup()
    function canvas:IsShown()return false end
    PC.Map.frame=canvas
    PC.Map:RefreshPins()
    equal(state.sourceReads+state.questReads,0,"hidden map events do not scan source catalogs")
    check(PC.Map.refreshPending,"hidden map retains cheap dirty state")
    local detached=false
    PC.DungeonMap={IsEmbedded=function()return not detached end,Detach=function()detached=true end}
    canvas.IsShown=function()return true end
    OpenWorldMap=function(id)state.mapID=id end
    check(PC.Map:ShowPoint({mapID=37,x=.4,y=.7,kind="vendor",label="Same-map source"}),"world selection opens in the same zone")
    check(detached,"same-map exterior selection removes the dungeon view in front of it")
    equal(#canvas.acquisitions,4,"exact selected point is visible with ordinary layers")
    tests=tests+1
end

do
    local PC,_,_,canvas=setup()
    local function widget()
        local value={points={},shown=true}
        function value:SetPoint(...)self.points[#self.points+1]={...}end
        function value:SetSize(w,h)self.width,self.height=w,h end
        function value:SetShown(shown)self.shown=shown end
        function value:Hide()self.shown=false end
        function value:IsShown()return self.shown end
        function value:SetText(text)self.text=text end
        function value:SetScript(key,fn)self.scripts=self.scripts or {};self.scripts[key]=fn end
        function value:SetFrameLevel(level)self.level=level end
        function value:CreateTexture()return widget()end
        function value:CreateFontString()return widget()end
        for _,method in ipairs({"SetFrameStrata","SetAllPoints","SetColorTexture","RegisterForDrag","SetJustifyH","SetWordWrap","SetHeight","EnableMouse","EnableMouseWheel"})do
            value[method]=function()end
        end
        return value
    end
    CreateFrame=function()return widget()end
    canvas.ScrollContainer={}
    function canvas:CreateFontString()return widget()end
    function canvas:GetFrameStrata()return "MEDIUM"end
    function canvas:GetFrameLevel()return 10 end
    function canvas:IsShown()return true end
    function canvas:IsMaximized()return true end
    function canvas:GetScale()return 1 end
    function canvas:SetMovable()end
    PC.Map.frame=canvas;PC.Map.originalScale=1
    PC.Map:CreateMapControls()
    equal(PC.Map.toolbar,nil,"no opaque toolbar or text buttons are constructed")
    check(PC.Map.coordinates~=nil,"only a small optional coordinate font remains")
    PC.Map:ApplySettings()
    check(PC.Map.captionDriver.shown,"maximized map retains its lightweight caption updater")
    check(not PC.Map.drag.shown,"maximized map has no move hit target")
    PC.DungeonMap={IsEmbedded=function()return true end}
    PC.Map:ApplySettings()
    check(not PC.Map.captionDriver.shown,"embedded dungeon stops outdoor caption polling")
    tests=tests+1
end

do
    local PC=setup()
    local reads=0
    PC.Data={ZoneLevels={[1420]={{1,13},{53,60}}}}
    C_Map.GetMapLevels=function()reads=reads+1;return nil end
    local text=PC.Map:GetLevelText(1420)
    equal(text,nil,"unconfirmed zone ranges are not displayed")
    equal(PC.Map.levelSource,nil,"no source is claimed for missing native levels")
    PC.Map:GetLevelText(1420)
    equal(reads,1,"stable zone footer does not repeatedly query missing native levels")
    PC.Map.levelMapID=nil;C_Map.GetMapLevels=function()return 5,25 end
    equal(PC.Map:GetLevelText(1420),"Level 5–25","valid current client data takes precedence")
    PC.Map.levelMapID=nil;C_Map.GetMapLevels=function()error("unavailable")end
    equal(PC.Map:GetLevelText(1420),nil,"native failure does not activate unconfirmed fallback ranges")
    equal(PC.Map.levelSource,nil,"missing native levels remain absent")
    equal(PC.Map:GetLevelText(9999),nil,"unknown zones never receive an invented range")
    tests=tests+1
end

do
    local PC,state=setup()
    local over=true
    PC.Map.frame={IsShown=function()return true end,GetMapID=function()return 37 end,
        ScrollContainer={IsMouseOver=function()return over end},GetNormalizedCursorPosition=function()return .2,.3 end}
    local fishingMap
    PC.db.showFishing=true
    C_Map.GetMapInfoAtPosition=function(id,x,y)
        equal(id,37,"zone hover is queried on the viewed continent")
        return {mapID=47,name="Hovered zone",mapType=3}
    end
    C_Map.GetMapLevels=function(id)return id==47 and 30 or 1,id==47 and 40 or 10 end
    PC.Fishing={GetSummary=function(_,id)fishingMap=id;return "Fishing 130–225"end}
    local payload=PC.Map:CaptionPayload({},nil)
    equal(payload.name,"Hovered zone (30–40)","hovered zone levels belong in the native header")
    equal(payload.fishing,"Fishing 130–225","fishing belongs immediately below levels")
    equal(fishingMap,47,"fishing follows the hovered zone instead of parent continent")
    over=false
    equal(PC.Map:CaptionPayload({},nil),nil,"unfocused map shows no stale custom header")
    tests=tests+1
end

local function captionSetup()
    local PC,state,_,canvas=setup()
    state.now,state.hoverMap,state.hoverName=0,47,"Southern Barrens"
    state.captionReads,state.fishingReads=0,0
    state.focus,state.areaVisible,state.nativeAreaPresent=true,true,true
    state.fishingText="Fishing 130–225"
    GetTime=function()return state.now end
    InputUtil={IsGamepadUIEnabled=function()return state.gamepad==true end}
    MAP_AREA_LABEL_TYPE={AREA_NAME=3,POI=4}
    local function font()
        return {text="",GetText=function(self)return self.text end,SetText=function(self,text)self.text=text or ""end}
    end
    local area={name="Southern Barrens|cffffff00 (30-40)|r",description="Native description"}
    local label={Name=font(),Description=font(),labelInfoByType={[3]=area}}
    function label:IsShown()return state.areaVisible end
    function label:GetHighestPriorityLabelInfo()return state.poi or(state.nativeAreaPresent and area or nil)end
    function label:EvaluateLabels()
        local info=self:GetHighestPriorityLabelInfo()
        self.Name:SetText(info and info.name)
        self.Description:SetText(info and(type(info.description)=="function"and info.description()or info.description))
    end
    hooksecurefunc=function(owner,key,post)
        local original=owner[key]
        owner[key]=function(...)
            original(...)
            post(...)
        end
    end
    function canvas:IsShown()return not state.hidden end
    function canvas:IsCanvasMouseFocus()return state.focus end
    function canvas:GetNormalizedCursorPosition()return .3,.4 end
    canvas.ScrollContainer={IsMouseOver=function()return state.focus end}
    local provider={Label=label}
    canvas.dataProviders={[provider]=true}
    label.dataProvider=provider
    PC.Map.frame,PC.Map.captionAttachReady=canvas,true
    PC.Map.toolbar={IsShown=function()return true end}
    PC.Map.coordinates={SetText=function(_,value)state.footer=value end}
    PC.db.showFishing=true
    PC.Fishing={GetSummary=function(_,id)
        state.fishingReads=state.fishingReads+1
        equal(id,state.hoverMap,"fishing caption follows hovered child map")
        return state.fishingText
    end}
    C_Map.GetMapInfoAtPosition=function()
        state.captionReads=state.captionReads+1
        if state.secretInfo then return SECRET end
        return {mapID=state.hoverMap,name=state.hoverName,mapType=state.hoverType or 3}
    end
    C_Map.GetMapLevels=function(id)
        state.levelReads=state.levelReads+1
        return 10,30
    end
    label:EvaluateLabels()
    CreateFrame=function()error("native area header must not receive a second overlay")end
    check(PC.Map:RefreshCaptions(),"native AreaLabel provider is discovered")
    return PC,state,label,area,provider,canvas,font
end

do
    local PC,state,label,area=captionSetup()
    equal(label.Name.text,"Southern Barrens (10–30)","native zone name receives one plain level range")
    equal(label.Description.text,state.fishingText.."\nNative description","fishing is immediately below level and preserves native description")
    equal(area.name,"Southern Barrens|cffffff00 (30-40)|r","native label data is not rewritten")
    for _=1,100 do label:EvaluateLabels()end
    equal(state.captionReads,1,"native per-frame evaluation does not poll map metadata per frame")
    equal(state.fishingReads,1,"native per-frame evaluation reuses fishing summary")
    PC.Map:UpdateInfo()
    check(not state.footer:find("Fishing",1,true),"fishing is not duplicated in bottom toolbar")
    check(not state.footer:find("Level",1,true),"level range is not duplicated in bottom toolbar")
    state.now=.31;label:EvaluateLabels()
    equal(state.fishingReads,2,"visible caption can refresh a scoped observation after cache interval")
    C_Map.GetMapLevels=function()state.levelReads=state.levelReads+1;return 20,40 end
    area.name="Southern Barrens|cffffff00 (20-40)|r"
    label:EvaluateLabels()
    equal(label.Name.text,"Southern Barrens (20–40)","changed native area range invalidates old cached level data")
    PC.db.showLevels=false;label:EvaluateLabels()
    equal(label.Name.text,"Southern Barrens","levels can be disabled independently of fishing")
    check(label.Description.text:find("Fishing",1,true),"fishing remains enabled without level append")
    PC.db.showLevels=true;PC.db.showFishing=false;label:EvaluateLabels()
    equal(label.Name.text,"Southern Barrens (20–40)","level display remains enabled without fishing")
    equal(label.Description.text,"Native description","fishing off retains other native description")
    local reads=state.captionReads+state.fishingReads+state.levelReads
    PC.db.showLevels=false;label:EvaluateLabels()
    equal(label.Name.text,"Southern Barrens","both supplemental options off leave a plain area name")
    equal(state.captionReads+state.fishingReads+state.levelReads,reads,"both options off query no additional data")
    PC.db.enableMapTools=false;PC.Map:RefreshCaptions()
    equal(label.Name.text,area.name,"map comfort off restores actual native title")
    equal(label.Description.text,area.description,"map comfort off restores native description")
    tests=tests+1
end

do
    local PC,state,label,area=captionSetup()
    local reads=state.captionReads+state.fishingReads
    state.poi={name="A quest marker",description="POI instructions"}
    label:EvaluateLabels()
    equal(label.Name.text,"A quest marker","higher-priority POI name is untouched")
    equal(label.Description.text,"POI instructions","higher-priority POI description is untouched")
    equal(state.captionReads+state.fishingReads,reads,"POI priority skips zone/fishing queries")
    state.poi=nil;state.nativeAreaPresent=false
    label:EvaluateLabels()
    equal(label.Name.text,"","native clear does not resurrect a stale zone header")
    equal(label.Description.text,"","native clear does not retain fishing")
    state.nativeAreaPresent=true;state.hidden=true;label:EvaluateLabels()
    equal(state.captionReads+state.fishingReads,reads,"hidden map evaluates no supplementary data")
    equal(label.Name.text,area.name,"hidden map receives no forced caption")
    state.hidden=false;state.gamepad=true;label:EvaluateLabels()
    equal(state.captionReads+state.fishingReads,reads,"gamepad leaves native area presentation in charge")
    state.gamepad=false
    PC.DungeonMap={IsEmbedded=function()return true end}
    label:EvaluateLabels()
    equal(label.Name.text,area.name,"embedded dungeon never receives exterior area caption")
    equal(state.captionReads+state.fishingReads,reads,"embedded dungeon does not query outdoor fishing")
    tests=tests+1
end

do
    local PC,state,label,area=captionSetup()
    label.Name:SetText("Another addon's header")
    PC.Map:RestoreCaptions()
    equal(label.Name.text,"Another addon's header","cleanup preserves a later foreign title")
    equal(label.Description.text,area.description,"cleanup independently removes still-owned fishing")
    label:EvaluateLabels()
    label.Description:SetText("Another addon's description")
    PC.Map:RefreshCaptions()
    equal(label.Description.text,"Another addon's description","refresh does not fight another addon's description")
    equal(label.Name.text,area.name,"yielding description also cleans only our still-owned title")
    state.now=1;state.secretInfo=true
    label:EvaluateLabels()
    equal(label.Name.text,area.name,"unavailable public zone identity never produces an old override")
    equal(label.Description.text,area.description,"unavailable identity never leaves stale fishing")
    local reads=state.fishingReads
    for _=1,20 do label:EvaluateLabels()end
    equal(state.fishingReads,reads,"unavailable zone metadata is cached without private fallback reads")
    tests=tests+1
end

do
    local PC,state,label=captionSetup()
    PC.Fishing.GetInfo=function()
        state.fishingInfoReads=(state.fishingInfoReads or 0)+1
        return {observation={isObservation=true,recommended=225,scopeName="Eastwind Shore",guideConflict=true,guideFull=200}}
    end
    state.now=1;label:EvaluateLabels()
    equal(label.Description.text,"Native description","a catch observation alone does not become a complete fishing range")
    equal(state.fishingInfoReads,1,"compact header reads fishing info only once")
    equal(PC.Fishing:GetInfo().observation.guideFull,200,"full provenance remains in source data")
    equal(state.fishingReads,1,"compact header does not read full summary a second time")
    PC.Fishing.GetInfo=function()return {sourceVerified=true,min=126,full=225,observation={isObservation=true,recommended=225,scopeName="Eastwind Shore"}}end
    equal(PC.Map:GetFishingCaption(2548),"Fishing 126–225","published range wins without estimated wording or a coast name")
    tests=tests+1
end

do
    local PC,state,label,_,provider,canvas=captionSetup()
    PC.Map:RestoreCaptions()
    PC.Map.captionLabel,PC.Map.captionProvider=nil,nil
    canvas.dataProviders={};state.areaVisible=false
    local frames,fonts=0,{}
    local function widget()
        local w={shown=true,text=""}
        function w:SetText(text)self.text=text or ""end
        function w:GetText()return self.text end
        function w:Hide()self.shown=false end
        function w:SetShown(shown)self.shown=shown end
        for _,key in ipairs({"SetPoint","SetSize","SetScale","EnableMouse","SetFrameLevel","SetWidth","SetWordWrap"})do w[key]=function()end end
        function w:CreateFontString(_,_,inherit)fonts[#fonts+1]=inherit;return widget()end
        return w
    end
    CreateFrame=function()frames=frames+1;return widget()end
    WorldMapTextFont,SubZoneTextFont={},{}
    check(PC.Map:RefreshCaptions(),"missing native provider receives one owned header fallback")
    check(PC.Map.captionFallback.shown,"owned fallback is shown only for a valid hovered zone")
    equal(PC.Map.captionFallback.Name.text,"Southern Barrens (10–30)","owned fallback preserves zone and levels")
    equal(PC.Map.captionFallback.Description.text,state.fishingText,"owned fallback places fishing below levels")
    equal(fonts[1],"WorldMapTextFont","fallback uses native world-map heading font")
    equal(fonts[2],"SubZoneTextFont","fallback uses native subtitle font")
    equal(frames,1,"fallback creates one small frame")
    canvas.dataProviders[provider]=true;state.areaVisible=true
    check(PC.Map:BindCaptionProvider(provider),"late native provider is accepted")
    label:EvaluateLabels()
    check(not PC.Map.captionFallback.shown,"native provider immediately suppresses duplicate owned heading")
    equal(label.Name.text,"Southern Barrens (10–30)","late native label receives correct caption")
    PC.Map:RefreshCaptions()
    equal(frames,1,"native attachment does not create another header")
    WorldMapTextFont,SubZoneTextFont=nil,nil
    tests=tests+1
end

do
    local PC,state,_,_,events=setup()
    local player=38
    UnitEffectiveLevel=function()return player end
    GetQuestDifficultyColor=function(level)
        local delta=level-player
        if delta>=5 then return {r=1,g=.1,b=.1}
        elseif delta>=3 then return {r=1,g=.5,b=.25}
        elseif delta>=-4 then return {r=1,g=1,b=0}
        elseif delta>=-8 then return {r=.25,g=.75,b=.25}
        else return {r=.5,g=.5,b=.5}end
    end
    C_Map.GetMapLevels=function()state.levelReads=state.levelReads+1;return 40,60 end
    equal(PC.Map:GetLevelText(47),"Level |cffffff0040|r–|cffff1a1a60|r","each endpoint has its own native difficulty colour")
    local reads=state.levelReads
    player=60
    equal(PC.Map:GetLevelText(47),"Level |cff80808040|r–|cffffff0060|r","cached numeric range recolours for the current player")
    equal(state.levelReads,reads,"recolouring does not rescan map level metadata")
    PC.Map.captionStates={test={captionCache={}}};PC.Map.captionFallbackState={captionCache={}}
    events.PLAYER_LEVEL_UP("PLAYER_LEVEL_UP",61)
    equal(PC.Map.captionStates.test.captionCache,nil,"level-up immediately invalidates native caption cache")
    equal(PC.Map.captionFallbackState.captionCache,nil,"level-up also invalidates fallback caption cache")
    UnitEffectiveLevel=function()return SECRET end
    equal(PC.Map:GetLevelText(47),"Level 40–60","restricted player level leaves neutral numbers")
    UnitEffectiveLevel=function()return 38 end
    GetQuestDifficultyColor=function()return {r=SECRET,g=1,b=0}end
    equal(PC.Map:GetLevelText(47),"Level 40–60","restricted colours never reach formatting")
    GetQuestDifficultyColor=function()error("unavailable")end
    equal(PC.Map:GetLevelText(47),"Level 40–60","missing difficulty data is safely neutral")
    tests=tests+1
end

do
    local PC,state,entries,canvas=setup()
    entries.saved,entries.quests={},{}
    entries.sources={}
    for i=1,3 do entries.sources[i]={mapID=37,x=.5,y=.5,label="Druid trainer "..i,kind="trainer",npcID=100+i,
        classID=11,serviceType="class-training",serviceLabel="Druid trainer",details={}}end
    function canvas:GetWidth()return 1500 end
    function canvas:GetHeight()return 900 end
    function canvas:GetCanvas()return {GetWidth=function()return 1000 end,GetHeight=function()return 600 end}end
    function canvas:GetCanvasScale()return 1 end
    PC.Map:RefreshPins()
    equal(#canvas.acquisitions,1,"distant view keeps colocated trainers compact")
    equal(#canvas.acquisitions[1].members,3,"every trainer remains selectable in cluster")
    function canvas:GetCanvasScale()return 3 end
    PC.Map:RefreshPins()
    equal(#canvas.acquisitions,1,"identical trainer coordinates stay put even at full zoom")
    equal(#canvas.acquisitions[1].members,3,"every trainer remains listed")
    entries.sources[2].x=.504;entries.sources[3].x=.525
    PC.Map:RefreshPins()
    equal(#canvas.acquisitions,3,"individual icons reappear when their true positions have room")
    for i,p in ipairs(canvas.acquisitions)do
        equal(p.x,entries.sources[i].x,"original provider coordinate")
        check(not p.leaderX and not p.leaderY,"no guide line")
        check(p.offsetX^2+p.offsetY^2<=16.001,"total offset at most four pixels")
    end
    equal(canvas.acquisitions[3].compactSize,nil,"isolated trainer remains full size")
    PahnsCodexMapPinMixin.OnMouseClickAction({record=canvas.acquisitions[2]},"LeftButton")
    equal(state.added.x,.504,"trainer click uses original X")
    equal(state.added.y,.5,"trainer click uses original Y")
    tests=tests+1
end

do
    local PC,_,entries,canvas=setup()
    entries.sources[1].classID=11;entries.sources[1].serviceType="class-training"
    PC.Sources.GetMapPresentation=function(_,record)
        if record.classID==11 then return {texture="NativeClassAtlas",texCoord={.75,1,0,.25},badgeTexture="NativeTrainerBadge"}end
    end
    PC.Map:RefreshPins()
    local icon={SetTexture=function(self,value)self.texture=value end,SetTexCoord=function(self,...)self.coords={...}end}
    local badge={SetTexture=function(self,value)self.texture=value end,SetShown=function(self,value)self.shown=value end,Hide=function(self)self.shown=false end}
    local pin={Icon=icon,ServiceBadge=badge,SetDataProvider=function()end,SetPosition=function()end}
    PahnsCodexMapPinMixin.OnAcquired(pin,canvas.acquisitions[2],PC.Map.provider)
    equal(icon.texture,"NativeClassAtlas","class trainer uses meaningful class artwork")
    equal(icon.coords[1],.75,"native class icon is cropped correctly")
    check(not badge.shown,"each trainer has one class icon without an extra book badge")
    PahnsCodexMapPinMixin.OnAcquired(pin,canvas.acquisitions[1],PC.Map.provider)
    equal(icon.coords[1],0,"recycled non-class icon resets its texture crop")
    equal(icon.coords[2],1,"recycled icon restores full texture width")
    check(not badge.shown,"recycled destination removes previous trainer badge")
    tests=tests+1
end

do
    local PC,state=setup()
    local text
    PC.Map.frame={IsShown=function()return true end,GetMapID=function()return 37 end,
        overlayFrames={{CursorCoords={Label={}},PlayerCoords={Label={}}}}}
    PC.Map.coordinates={SetText=function(_,value)text=value end}
    PC.Map:UpdateInfo()
    equal(text,"","native coordinate panel suppresses duplicate coordinate text")
    equal(state.positionReads,0,"native coordinate panel avoids redundant position polling")
    PC.db.showCoordinates=false;PC.Map.frame.overlayFrames={}
    PC.Map:UpdateInfo()
    equal(text,"","coordinate fallback remains optional")
    equal(state.positionReads,0,"disabled coordinate fallback performs no position reads")
    tests=tests+1
end

do
    local PC=setup()
    PC.Fishing={GetSummary=function()return ""end}
    PC.Data={ZoneLevels={[37]={{1,10}}}}
    equal(PC.Map:GetFishingCaption(37),nil,"empty fishing summary stays safe and silent")
    PC.Fishing.GetSummary=function()return "\n\n"end
    equal(PC.Map:GetFishingCaption(37),nil,"blank fishing lines stay safe and silent")
    PC.Fishing.GetSummary=function()return "Fishing 1–75 (Classic reference)"end
    equal(PC.Map:GetFishingCaption(37),nil,"an unconfirmed Classic summary is not relabelled as verified")
    tests=tests+1
end

do
    local PC,state,_,canvas=setup()
    state.nativeReady=false
    local nativeMinimumReads=0
    local minimum=canvas.ScrollContainer.GetScaleForMinZoom
    canvas.ScrollContainer.GetScaleForMinZoom=function(...)
        nativeMinimumReads=nativeMinimumReads+1
        return minimum(...)
    end
    PC.Map:RefreshPins()
    check(PC.Map.refreshPending,"initial map refresh waits for native zoom setup")
    equal(#canvas.acquisitions,0,"no pins acquired before native zoom levels exist")
    equal(canvas.removals,0,"initial zoom setup does not mutate native pin pool")
    equal(state.sourceReads+state.questReads,0,"unready map does not query any catalogues")
    equal(nativeMinimumReads,0,"missing native zoom levels are detected before unsafe getter")
    state.nativeReady=true;state.zoomReadError=true
    check(pcall(PC.Map.RefreshPins,PC.Map),"empty or transitional zoom table is safely deferred")
    equal(state.sourceReads+state.questReads,0,"failing native scale read still avoids catalogue work")
    equal(canvas.ScrollContainer.zoomLevels,nil,"addon never fabricates a native zoom table")
    state.zoomReadError=false
    PC.Map.provider:OnMapChanged()
    equal(#canvas.acquisitions,3,"native map-ready lifecycle resumes all own markers")
    check(not PC.Map.refreshPending,"successful native initialization clears dirty state")
    tests=tests+1
end

do
    local PC,state,_,canvas=setup()
    state.nativeReady=false
    local queue={}
    C_Timer={After=function(delay,callback)equal(delay,0,"initialization retry yields one frame");queue[#queue+1]=callback end}
    function canvas:IsShown()return true end
    function canvas:GetScale()return 1 end
    function canvas:SetMovable()end
    PC.Map.frame=canvas;PC.Map.originalScale=1
    PC.Map:ApplySettings();PC.Map:ApplySettings()
    equal(#queue,1,"repeated minimize/settings callbacks coalesce the initialization retry")
    queue[1]()
    equal(#queue,1,"a still-unready map never starts a polling timer loop")
    equal(#canvas.acquisitions,0,"deferred retry never acquires pins on missing zoom state")
    state.nativeReady=true
    PC.Map.provider:OnShow()
    equal(#canvas.acquisitions,3,"native OnShow resumes rendering after deferred initialization")
    C_Timer=nil
    tests=tests+1
end

do
    local PC,state,_,canvas=setup()
    local hidden=0
    local pin={Hide=function()hidden=hidden+1 end}
    PC.Map.pins[pin]=true
    state.nativeReady=false
    PC.Map.provider:OnCanvasScaleChanged()
    equal(hidden,1,"own marker hides during map setup")
    equal(PahnsCodexMapPinMixin.CheckMouseButtonPassthrough,nil,"no inherited native pin processing")
    PC.Map.pins[pin]=nil
    state.nativeReady=true
    PC.Map.provider:OnCanvasScaleChanged()
    equal(#canvas.acquisitions,3,"own layout resumes after initialization")
    tests=tests+1
end

do
    local PC,state,label,area=captionSetup()
    local reads=state.fishingReads+state.levelReads
    state.viewMapType=3;state.now=1
    PC.Map.provider:OnMapChanged()
    label:EvaluateLabels()
    equal(label.Name.text,"Southern Barrens","inside a zone only the native place name remains")
    equal(label.Description.text,area.description,"zone view has no fishing subtitle")
    equal(state.fishingReads+state.levelReads,reads,"zone mouseovers perform no level or fishing lookups")
    state.viewMapType=2;state.hoverType=5;state.now=2
    PC.Map.provider:OnMapChanged();label:EvaluateLabels()
    equal(label.Name.text,"Southern Barrens","micro-map hover is not relabelled as a full zone")
    equal(label.Description.text,area.description,"micro-map hover adds no fishing subtitle")
    state.hoverType=3;state.now=3;label:EvaluateLabels()
    equal(label.Name.text,"Southern Barrens (10–30)","approved continent zone-level presentation is retained")
    equal(label.Description.text,state.fishingText.."\n"..area.description,"approved fishing line remains below levels in overview")
    tests=tests+1
end

do
    local PC,state,entries,canvas,events=setup()
    local queue={}
    C_Timer={After=function(delay,fn)queue[#queue+1]={delay=delay,fn=fn}end}
    function canvas:IsShown()return not state.hidden end
    PC.Map.frame=canvas
    equal(events.GROUP_ROSTER_UPDATE,nil,"moving unit markers do not redraw all sources")
    for i=1,1000 do events.QUEST_POI_UPDATE() end
    equal(#queue,1,"native quest bursts schedule one deduplication update")
    for i=1,100 do events.AREA_POIS_UPDATED() end
    equal(#queue,1,"entrance bursts coalesce into one update")
    equal(queue[1].delay,.1,"native overlap updates are gently batched")
    queue[1].fn()
    equal(state.questReads,1,"one relevant burst performs only one quest read")
    events.USER_WAYPOINT_UPDATED()
    state.hidden=true;queue[2].fn()
    equal(state.questReads,1,"closing the map cancels deferred catalogue work")
    C_Timer=nil;tests=tests+1
end

do
    local PC,state,entries,canvas=setup()
    entries.saved,entries.sources,entries.quests={},{},{}
    for i=1,2000 do entries.quests[i]={mapID=37,x=(i%100)/101,y=math.floor(i/100)/22,
        label="Quest "..i,kind="quest",questID=i} end
    local reads=0
    function canvas:GetWidth()reads=reads+1;return 1000 end
    function canvas:GetHeight()reads=reads+1;return 668 end
    function canvas:ExecuteOnAllPins(fn)
        fn({pinTemplate="WaypointLocationPinTemplate",IsShown=function()return true end,GetPosition=function()return 1,1 end})
    end
    PC.Map:RefreshPins()
    check(reads<=6,"large marker sets read canvas geometry per refresh rather than per source")
    check(#canvas.acquisitions<=100,"large sets keep the existing visible marker budget")
    local count=0
    for _,record in ipairs(canvas.acquisitions)do count=count+(record.members and #record.members or 1)end
    equal(count,2000,"clustering retains every original destination")
    tests=tests+1
end

do
    local PC,state,entries,canvas=setup()
    local timers,dirty={},false
    C_Timer={After=function(_,fn)timers[#timers+1]=fn end}
    state.canvasScale=1
    function canvas:GetCanvasScale()return state.canvasScale end
    local acquire,remove=canvas.AcquirePin,canvas.RemoveAllPinsByTemplate
    function canvas:AcquirePin(...)acquire(self,...);dirty=true end
    function canvas:RemoveAllPinsByTemplate(...)remove(self,...);dirty=true end
    -- Native pin changes mark the canvas dirty. Its next frame emits
    -- OnCanvasScaleChanged even when the numerical scale stays the same.
    local function frames(count)
        for frame=1,count do
            if dirty then dirty=false;PC.Map.provider:OnCanvasScaleChanged() end
            local batch=timers;timers={}
            for _,fn in ipairs(batch)do fn()end
        end
    end
    PC.Map:RefreshPins();frames(30)
    equal(canvas.removals,1,"native pin-dirty notifications must not create a self-sustaining rebuild loop")
    equal(state.sourceReads,1,"a stationary map reads source data only for the original build")
    state.canvasScale=2;PC.Map.provider:OnCanvasScaleChanged();frames(30)
    equal(canvas.removals,2,"a genuine zoom still refreshes the pin layout once")
    equal(#canvas.acquisitions,3,"breaking the redraw loop retains every destination")
    equal(#timers,0,"own newly acquired pins leave no recurring refresh timer")
    tests=tests+1
end
do
    local PC,state,entries,canvas,events=setup()
    C_Map.GetBestMapForUnit=function()return state.playerMapID or 37 end
    PC.Map:RefreshPins()
    local reads=state.sourceReads+state.questReads
    for index=1,20 do events.ZONE_CHANGED_INDOORS();events.ZONE_CHANGED()end
    equal(state.sourceReads+state.questReads,reads,"same-zone doorways do not rebuild world-map catalogues")
    state.playerMapID=47;events.ZONE_CHANGED_INDOORS()
    check(state.sourceReads+state.questReads>reads,"an actual player-map change still refreshes visible quest availability")
    equal(#canvas.acquisitions,3,"subzone optimization never drops existing visible destinations")
    tests=tests+1
end
do
    local PC,state,entries,canvas=setup()
    local levels={PIN_FRAME_LEVEL_DEFAULT=2000,PIN_FRAME_LEVEL_MAP_EXPLORATION=2002,
        PIN_FRAME_LEVEL_GOSSIP=2025,PIN_FRAME_LEVEL_QUEST_OFFER=2030,
        PIN_FRAME_LEVEL_ACTIVE_QUEST=2040,PIN_FRAME_LEVEL_SUPER_TRACKED_QUEST=2090,
        PIN_FRAME_LEVEL_TRACKED_CONTENT=2039,PIN_FRAME_LEVEL_DUNGEON_ENTRANCE=2010,PIN_FRAME_LEVEL_ENCOUNTER=2028}
    local pin={Icon={SetTexture=function()end,SetTexCoord=function()end}}
    function pin:SetDataProvider(provider)self.provider=provider end
    function pin:UseFrameLevelType(kind)self.levelType=kind end
    function pin:ApplyFrameLevel()self.level=levels[self.levelType or "PIN_FRAME_LEVEL_DEFAULT"]end
    function pin:SetPosition(x,y)self.x,self.y=x,y end
    function pin:SetSize(width,height)self.width,self.height=width,height end
    for _,case in ipairs({{kind="quest",stage="available",expected="PIN_FRAME_LEVEL_QUEST_OFFER"},
        {kind="quest",stage="objective",expected="PIN_FRAME_LEVEL_ACTIVE_QUEST"},
        {kind="quest",isTracked=true,expected="PIN_FRAME_LEVEL_SUPER_TRACKED_QUEST"},
        {kind="trainer",expected="PIN_FRAME_LEVEL_GOSSIP"},
        {kind="entrance",expected="PIN_FRAME_LEVEL_DUNGEON_ENTRANCE"}})do
        local record={kind=case.kind,stage=case.stage,isTracked=case.isTracked,x=.2,y=.4,details={}}
        PahnsCodexMapPinMixin.OnAcquired(pin,record,PC.Map.provider)
        equal(pin.width,case.kind=="quest" and (case.stage=="available" and 26 or 32) or case.kind=="entrance" and 32 or case.kind=="trainer" and 18 or 22,"quest goals and entrances retain their readable main marker sizes")
        equal(pin.levelType,case.expected,"pooled pins select the real semantic native level on every acquisition")
        check(levels[pin.levelType]>levels.PIN_FRAME_LEVEL_MAP_EXPLORATION,"discovered map textures cannot cover our marker")
        check(levels[pin.levelType]>levels.PIN_FRAME_LEVEL_MAP_EXPLORATION-1,"our revealed-area artwork cannot cover our marker")
        equal(pin.record.x,.2,"layer correction retains the genuine quest coordinate")
    end
    tests=tests+1
end
do
    local PC=setup()
    local counter={SetText=function(self,value)self.text=value end,SetShown=function(self,value)self.shown=value end}
    local pin={Icon={SetTexture=function()end},Count=counter,SetDataProvider=function()end,SetPosition=function()end}
    local group={kind="quest",questID=100,mapID=37,x=.3,y=.4,members={{},{}}}
    PahnsCodexMapPinMixin.OnAcquired(pin,group,PC.Map.provider)
    check(not counter.shown,"map groups omit permanent numbers by default")
    equal(counter.text,"","hidden map group counts leave no text behind")
    PC.db.showPinCounts=true
    PahnsCodexMapPinMixin.OnAcquired(pin,group,PC.Map.provider)
    check(counter.shown,"explicit count option shows group size")
    equal(counter.text,"2","enabled group count retains its real destination count")
    PC.db.showPinCounts=false
    PahnsCodexMapPinMixin.OnAcquired(pin,group,PC.Map.provider)
    check(not counter.shown,"disabling group counts removes an already displayed group label")
    equal(counter.text,"","disabled group label leaves no text in the pool")
    equal(#group.members,2,"hiding a group label retains both real destinations")
    PC.db.showPinCounts=true
    PahnsCodexMapPinMixin.OnAcquired(pin,{kind="waypoint",mapID=37,x=.4,y=.5},PC.Map.provider)
    check(not counter.shown,"pooled single marker clears the previous group's count")
    equal(counter.text,"","pooled single marker has no stale count text")
    tests=tests+1
end

do
    local PC,state,entries,canvas,_,callbacks=setup()
    entries.saved,entries.sources={},{}
    local quest=entries.quests[1]
    quest.id=0
    PC.Waypoints.PeekActive=function()return quest end
    PC.Waypoints.IsEntryEnabled=function()return true end
    local closed=0
    PC.UI={CloseMapChooser=function()closed=closed+1 end}
    PC.Map.ApplySettings=function(self)self:RefreshPins()end
    OpenWorldMap=function(id)state.mapID=id end
    check(PC.Map:ShowPoint(quest),"a quest point can be deliberately inspected")
    equal(#canvas.acquisitions,1,"preview and active quest refer to the same real point")
    PC.db.showQuests=false;callbacks.SETTINGS_CHANGED("showQuests")
    equal(#canvas.acquisitions,0,"quest filter hides the active and inspected quest point")
    equal(PC.Map.preview,nil,"disabling quest objectives dismisses the previous preview")
    PC.db.showQuests=true;callbacks.SETTINGS_CHANGED("showQuests")
    equal(#canvas.acquisitions,1,"reenabling quests restores their automatic layer")
    check(PC.Map:ShowPoint({kind="trainer",mapID=37,x=.2,y=.3,label="Inspected teacher"}),"another point can be inspected")
    check(PC.Map.preview~=nil,"trainer preview exists before quiet browsing")
    local before=closed
    PC.db.quietView=true;callbacks.SETTINGS_CHANGED("quietView")
    equal(#canvas.acquisitions,0,"enabling Browse map clears existing previews and automatic pins")
    equal(PC.Map.preview,nil,"quiet browsing dismisses the old inspected point")
    equal(closed,before+1,"quiet browsing closes the previous own destination chooser")
    PC.db.quietView=false;callbacks.SETTINGS_CHANGED("quietView")
    equal(#canvas.acquisitions,1,"leaving Browse map restores the previously enabled layer")
    equal(state.questNavigateCalls+state.activateCalls+state.addCalls,0,"display changes never modify navigation")
    tests=tests+1
end

do
    local PC,state,entries,canvas=setup()
    entries.saved,entries.sources={},{}
    local q=entries.quests[1]
    entries.quests={q,q}
    PC.Map:RefreshPins()
    equal(#canvas.acquisitions,1,"identical own quest targets do not create duplicate markers")
    local reads=0
    local native={pinTemplate="QuestPinTemplate",shown=true}
    function native:IsShown()return self.shown end
    function native:IsForbidden()return false end
    function native:GetPosition()reads=reads+1;return q.x,q.y end
    function canvas:ExecuteOnAllPins(callback)callback(native)end
    PC.Map:RefreshPins()
    equal(#canvas.acquisitions,0,"a visible native quest marker suppresses the identical additional marker")
    function native:GetPosition() reads=reads+1;return q.x+.009,q.y end
    PC.Map:RefreshPins()
    equal(#canvas.acquisitions,0,"an offset addon click target cannot cover the native quest centre")
    native.questID=q.questID
    function native:GetPosition() reads=reads+1;return 0,0 end
    PC.Map:RefreshPins()
    equal(#canvas.acquisitions,0,"a public ID alone also suppresses the matching addon marker")
    native.questID=q.questID+1
    function native:GetPosition() reads=reads+1;return q.x,q.y end
    PC.Map:RefreshPins()
    equal(#canvas.acquisitions,1,"a different native quest at the same position remains separate")
    check(math.abs(canvas.acquisitions[1].offsetX)<=4 and canvas.acquisitions[1].x==q.x,"own and native coordinates preserved")
    local before=reads;native.shown=false;PC.Map:RefreshPins()
    equal(reads,before,"hidden native pins are never read")
    equal(#canvas.acquisitions,1,"a hidden native marker does not suppress the confirmed own target")
    entries.quests={};entries.sources={{kind="trainer",mapID=37,x=.5,y=.6,reference=true,npcID=42}}
    PC.Map:RefreshPins()
    equal(#canvas.acquisitions,0,"unconfirmed source metadata creates no automatic marker")
    check(not PC.Map:ShowPoint(entries.sources[1]),"explicit preview cannot expose an unconfirmed source")
    equal(state.activateCalls+state.addCalls+state.questNavigateCalls,0,"filtering and deduplication never start navigation")
    tests=tests+1
end

do
    local PC,state,entries,canvas=setup()
    entries.saved,entries.sources,entries.quests={},{},{}
    for i=1,12 do
        entries.quests[i]={mapID=37,x=.5,y=.5,kind="quest",stage="objective",questID=i,label="Quest "..i,
            objectiveIndex=1,objectiveType="item",objectiveID=42}
    end
    entries.quests[13]={mapID=37,x=.5001,y=.5001,kind="quest",stage="objective",questID=1,label="Quest 1",
        objectiveIndex=1,objectiveType="item",objectiveID=42}
    PC.Map:RefreshPins()
    local choices,total
    total=0
    PC.UI={ChooseQuest=function(_,_,list)choices=list;return true end}
    for _,record in ipairs(canvas.acquisitions)do
        total=total+(record.questCount or 1)
        if record.questCount and record.questCount>1 then
            PahnsCodexMapPinMixin.OnMouseClickAction({record=record},"LeftButton")
            equal(#choices,record.questCount,"badge count agrees with the local chooser")
            equal(record.label,"Quests ("..#choices..")","a real mixed group counts distinct quests")
        end
    end
    check(choices and #choices>1,"a dense group still offers a choice")
    equal(total,12,"the extra spawn never adds a thirteenth quest")
    equal(state.questNavigateCalls+state.addCalls,0,"grouping does not navigate")
    tests=tests+1
end

do
    local PC=setup()
    C_Map.GetMapLevels=function()return nil end
    PC.Data={ZoneLevelCatalog={flavor="Forever",sourceVerified=true},ZoneLevels={[1420]={{1,13},{53,60}}}}
    equal(PC.Map:GetLevelText(1420),"Level 1–13, 53–60","reviewed Forever ranges survive an empty native response without filling the gap")
    equal(PC.Map.levelSource,"Forever-source","current-source facts are distinguished from a live API range")
    PC.Map.levelMapID=nil;C_Map.GetMapLevels=function()return 5,25 end
    equal(PC.Map:GetLevelText(1420),"Level 5–25","current native values retain priority over reviewed fallback")
    tests=tests+1
end


do
    local PC,state,entries,canvas=setup()
    entries.saved,entries.sources,entries.quests={},{},{}
    for i=1,160 do entries.quests[#entries.quests+1]={kind="quest",questID=100,mapID=37,
        x=(i%20)/22,y=math.floor(i/20)/12,label="One item task",stage="objective",objectiveType="item",objectiveID=90,objectiveIndex=1,npcID=i}end
    entries.quests[#entries.quests+1]={kind="quest",questID=100,mapID=37,x=.98,y=.98,label="A different task",stage="objective",objectiveType="monster",objectiveID=91,objectiveIndex=2}
    entries.quests[#entries.quests+1]={kind="quest",questID=101,mapID=37,x=.03,y=.04,label="Another quest",stage="objective",objectiveType="item",objectiveID=90,objectiveIndex=1}
    PC.Map:RefreshPins()
    equal(#canvas.acquisitions,3,"many spawns become one marker per real task and separate quests remain visible")
    local samples=0;for _,p in ipairs(canvas.acquisitions)do samples=samples+(p.members and #p.members or 1)end
    equal(samples,162,"objective summaries retain every original destination")
    entries.quests[#entries.quests+1]={kind="quest",questID=100,mapID=37,x=.44,y=.63,label="Main native quest target",stage="native",nativeMethod="GetQuestsOnMap"}
    PC.Map:RefreshPins()
    equal(#canvas.acquisitions,2,"native main quest target replaces source markers without hiding another quest")
    local native
    for _,p in ipairs(canvas.acquisitions)do if p.questID==100 then native=p end end
    equal(native.x,.44,"main marker retains the actual native x instead of a source average")
    equal(native.y,.63,"main marker retains the actual native y instead of a source average")
    check(not native.members,"native main marker is not a spawn-count group")
    equal(#entries.quests,163,"presentation never removes raw quest facts")
    local shown=true
    local pin={pinTemplate="QuestPinTemplate",IsShown=function()return shown end,
        GetPosition=function()return .8,.1 end,GetQuestID=function()return 100 end,
        Hide=function()error("native quest pins must remain untouched")end}
    function canvas:ExecuteOnAllPins(fn)fn(pin)end
    PC.Map:RefreshPins()
    equal(#canvas.acquisitions,1,"native quest identity suppresses all redundant source and main markers even at other coordinates")
    equal(canvas.acquisitions[1].questID,101,"a different accepted quest stays visible beside the native marker")
    shown=false;PC.Map:RefreshPins()
    equal(#canvas.acquisitions,2,"hidden native quest marker restores one own main target")
    shown=true;pin.IsVisible=function()return false end;PC.Map:RefreshPins()
    equal(#canvas.acquisitions,2,"a shown pin under a hidden native parent cannot suppress the visible quest marker")
    equal(state.questNavigateCalls+state.addCalls+state.activateCalls,0,"summaries and native deduplication do not navigate")
    tests=tests+1
end

do
    local PC,state,entries,canvas=setup()
    entries.saved,entries.sources,entries.quests={},{},{}
    local first={kind="entrance",mapID=37,x=.5,y=.5,label="First wing",dungeonID="a"}
    PC.Dungeons={GetEntries=function()return {first,first,
        {kind="entrance",mapID=37,x=.5,y=.5,label="Second wing",dungeonID="b"},
        {kind="entrance",mapID=37,x=.5,y=.5,label="Raid",dungeonID="c",isRaid=true}}end}
    function canvas:ExecuteOnAllPins(fn)
        fn({pinTemplate="QuestPinTemplate",IsShown=function()return true end,GetPosition=function()return .5,.5 end})
    end
    PC.Map:RefreshPins()
    equal(#canvas.acquisitions,1,"an unrelated quest pin cannot erase the entrance marker")
    local record=canvas.acquisitions[1]
    equal(#record.members,3,"shared physical entrance preserves all three distinct wings without duplicate samples")
    local ids={};for _,member in ipairs(record.members)do check(not ids[member.dungeonID],"each entrance destination appears once");ids[member.dungeonID]=true end
    function canvas:ExecuteOnAllPins(fn)
        fn({pinTemplate="DungeonEntrancePinTemplate",IsShown=function()return true end,GetPosition=function()return .5,.5 end,
            Hide=function()error("native entrance pins must remain untouched")end})
    end
    PC.Map:RefreshPins()
    equal(#canvas.acquisitions,0,"visible Blizzard entrance gets no duplicate for any wing sharing it")
    equal(state.questNavigateCalls+state.addCalls+state.activateCalls,0,"entrance display starts no navigation")
    tests=tests+1
end

do
    local PC,state=setup()
    local a={kind="quest",questID=1,stage="available",npcID=500,mapID=37,x=.2,y=.3,label="First quest"}
    local b={kind="quest",questID=2,stage="available",npcID=500,mapID=37,x=.2,y=.3,label="Second quest"}
    local rows=PC.Map:QuestObjectivePins({a,b})
    equal(#rows,1,"two available quests at one NPC share one world-map marker")
    equal(#rows[1].members,2,"both distinct quests remain selectable")
    check(not rows[1].questArea,"different available quests are not mislabeled as one objective area")
    equal(state.questNavigateCalls+state.addCalls+state.activateCalls,0,"grouping questgivers has no navigation action")
    tests=tests+1
end
do
    local PC,state,entries,canvas=setup()
    entries.saved,entries.quests={},{ }
    entries.sources={{kind="vendor",npcID=500,mapID=37,x=.201,y=.301,label="Same NPC's recipes"},
        {kind="trainer",npcID=501,mapID=37,x=.6,y=.6,label="Different teacher"}}
    PC.Map.preview={kind="trainer",npcID=500,mapID=37,x=.2,y=.3,label="Rank teacher",serviceType="profession-rank"}
    PC.Map.previewFeature="enableProfessions"
    PC.Map:RefreshPins()
    equal(#canvas.acquisitions,2,"rank preview replaces another service pin from the same NPC even with a second recorded coordinate")
    local count=0
    for _,record in ipairs(canvas.acquisitions)do if record.npcID==500 then count=count+1 end end
    equal(count,1,"rank teacher appears once while a different NPC remains visible")
    tests=tests+1
end
do
    local PC,state,entries,canvas=setup()
    function canvas:GetWidth()return 800 end
    function canvas:GetHeight()return 400 end
    for _,zoom in ipairs({1,2.4})do
        function canvas:GetCanvasScale()return zoom end
        local active={kind="quest",stage="objective",questID=200,mapID=37,x=.5,y=.5}
        local offer={kind="quest",stage="available",questID=201,mapID=37,x=.5,y=.5}
        local other={kind="quest",stage="available",questID=202,mapID=37,x=.505,y=.5}
        local pins=PC.Map:LayoutPins({active,offer,other},{},canvas)
        equal(pins[1].questID,200,"coincident offers never paint an exclamation over the active circle")
        local count=0
        for _,pin in ipairs(pins)do
            check(pin.offsetX^2+pin.offsetY^2<=16.001,"all visible offers stay close to the giver")
            count=count+(pin.questCount or 1)
        end
        equal(count,3,"all three quest actions remain available")
        equal(offer.x,.5,"first giver position")
        equal(other.x,.505,"other giver position")
    end
    tests=tests+1
end

do
    local PC,state,_,canvas=setup()
    local called=0
    OpenWorldMap=function()error("insecure global map opener must not be used when the native request exists")end
    C_Map.OpenWorldMap=function(id)called=called+1;state.requested=id end
    PC.Map.provider=nil;PC.Map.frame=nil
    local teacher={mapID=2548,x=.792,y=.546,kind="trainer",npcID=500,label="Selected teacher",confirmed=true,reference=false}
    check(PC.Map:ShowPoint(teacher),"async native request accepts the exact trainer before the map has loaded")
    equal(state.requested,2548,"native request receives the intended zone")
    check(PC.Map.pendingPreview~=nil,"trainer selection survives deferred map creation")
    state.mapID=2548
    PC.Map.provider=PC.Map:CreateProvider();PC.Map.provider:OnAdded(canvas)
    PC.Map.UpdateInfo=function()end
    PC.Map.provider:OnMapChanged()
    equal(PC.Map.pendingPreview,nil,"requested zone consumes the pending preview")
    equal(#canvas.acquisitions,1,"the selected trainer is visibly acquired after the map change")
    equal(canvas.acquisitions[1].npcID,500,"rendered preview retains the selected trainer identity")
    check(canvas.acquisitions[1].isPreview,"trainer is rendered as an explicit selection")
    state.combat=true
    check(not PC.Map:ShowPoint(teacher),"combat defers protected map requests")
    equal(called,1,"combat calls neither native nor legacy opener")
    tests=tests+1
end

do
    local PC,state,_,canvas=setup()
    PC.db.maxPins=30
    local points={}
    for i=1,80 do points[i]={kind="quest",stage=i<=40 and "objective" or "available",questID=i,mapID=37,x=.5,y=.5}end
    local pins=PC.Map:Cluster(points,canvas)
    equal(#pins,2,"dense maps retain separate offer and active-quest groups at the coarsest zoom")
    local count=0
    for _,pin in ipairs(pins)do
        for _,member in ipairs(pin.members or{pin})do
            equal(member.stage,pin.stage,"offer grouping never changes the active quest marker into an exclamation mark")
            count=count+1
        end
    end
    equal(count,80,"grouping retains every quest action")
    tests=tests+1
end
do
    local PC,state,entries,canvas=setup()
    entries.saved,entries.sources,entries.quests={},{},{}
    PC.db.quietView=true;PC.db.showDungeonBosses=false
    PC.Dungeons={GetEntranceEntries=function(_,id)
        equal(id,37,"static entrance appearance follows the viewed zone")
        return {{kind="entrance",mapID=37,x=.5,y=.5,label="Dungeon",dungeonID="a",confirmed=true,reference=false}}
    end,GetEntries=function()error("boss layer remains disabled")end}
    PC.Map:RefreshPins()
    equal(#canvas.acquisitions,1,"quiet browsing and the boss-position switch do not erase entrance artwork")
    function canvas:ExecuteOnAllPins(fn)
        fn({pinTemplate="AreaPOIPinTemplate",Texture={GetAtlas=function()return "Dungeon"end},
            IsShown=function()return true end,GetPosition=function()return .5,.5 end,
            Hide=function()error("native entrance artwork must not be changed")end})
    end
    PC.Map:RefreshPins()
    equal(#canvas.acquisitions,0,"native area-POI entrance artwork suppresses its fallback")
    for _,button in ipairs({"LeftButton","RightButton"})do
        PahnsCodexMapPinMixin.OnMouseClickAction({record={kind="entrance",dungeonID="a",mapID=37,x=.5,y=.5}},button)
    end
    equal(state.addCalls+state.activateCalls+state.questNavigateCalls,0,"entrance artwork never creates a waypoint on either mouse button")
    tests=tests+1
end

do
    local PC=setup()
    local pin={Icon={SetAtlas=function(self,atlas)self.atlas=atlas end,SetTexture=function()end,SetTexCoord=function()end}}
    function pin:SetDataProvider()end
    function pin:UseFrameLevelType()end
    function pin:ApplyFrameLevel()end
    function pin:SetPosition()end
    function pin:SetSize()end
    function pin:SetMouseClickEnabled(value)self.clickable=value end
    PahnsCodexMapPinMixin.OnAcquired(pin,{kind="entrance",x=.2,y=.3,details={}},PC.Map.provider)
    equal(pin.Icon.atlas,"Dungeon","fallback uses original dungeon atlas artwork")
    check(not pin.clickable,"display-only entrance lets manual map clicks pass through")
    PahnsCodexMapPinMixin.OnAcquired(pin,{kind="entrance",isRaid=true,x=.2,y=.3,details={}},PC.Map.provider)
    equal(pin.Icon.atlas,"Raid","raid uses the original raid atlas artwork")
    PahnsCodexMapPinMixin.OnAcquired(pin,{kind="trainer",x=.2,y=.3,details={}},PC.Map.provider)
    check(pin.clickable,"reused trainer pins retain their normal source action")
    tests=tests+1
end
-- Recycled pins distinguish quest offers from real quest objective circles.
do
    local PC,state=setup()
    C_Texture={GetAtlasInfo=function()return {}end}
    local function texture()
        return {SetTexture=function(self,value)self.texture=value;self.atlas=nil end,
            SetAtlas=function(self,value)self.atlas=value end,SetTexCoord=function()end,
            SetShown=function(self,value)self.shown=value and true or false end}
    end
    local pin={Icon=texture(),QuestBackground=texture(),Selected=texture()}
    function pin:SetDataProvider()end
    function pin:SetPosition(x,y)self.x,self.y=x,y end
    function pin:SetSize(w,h)self.width,self.height=w,h end
    local active={kind="quest",stage="objective",questID=400,mapID=37,x=.2,y=.3,details={}}
    PahnsCodexMapPinMixin.OnAcquired(pin,active,PC.Map.provider)
    check(pin.QuestBackground.shown,"active quest still has its recognizable objective circle")
    local offer={kind="quest",stage="available",isSelected=true,questID=401,mapID=37,x=.2,y=.3,details={}}
    PahnsCodexMapPinMixin.OnAcquired(pin,offer,PC.Map.provider)
    check(not pin.QuestBackground.shown and not pin.Selected.shown,"offer removes a recycled objective circle and selection ring")
    equal(pin.Icon.atlas,"QuestNormal","offer retains the plain exclamation icon")
    equal(pin.width,26,"quest offer uses a 26-pixel marker")
    PahnsCodexMapPinMixin.OnMouseClickAction(pin,"LeftButton")
    equal(state.questSelected,401,"circle removal does not break the available quest action")
    active.isSelected=true
    PahnsCodexMapPinMixin.OnAcquired(pin,active,PC.Map.provider)
    check(not pin.Selected.shown and pin.Icon.atlas=="Quest-In-Progress-Icon-yellow","local browsing does not mean tracking")
    active.isTracked,active.isActive=true,true
    PahnsCodexMapPinMixin.OnAcquired(pin,active,PC.Map.provider)
    equal(pin.Icon.atlas,"Quest-In-Progress-Icon-Brown","quest goal uses brown dots, never a waypoint arrow")
    active.stage="turnin"
    PahnsCodexMapPinMixin.OnAcquired(pin,active,PC.Map.provider)
    check(not pin.QuestBackground.shown and not pin.Selected.shown,"turn-in uses a plain question mark without the objective circle or glow")
    equal(pin.width,18,"quest turn-in uses a small marker like other map services")
    equal(pin.Icon.atlas,"QuestTurnin","quest turn-in matches the exclamation-mark artwork")
    PahnsCodexMapPinMixin.OnAcquired(pin,offer,PC.Map.provider)
    check(not pin.QuestBackground.shown and not pin.Selected.shown,"turn-in decorations cannot leak back into another offer")
    for _,scale in ipairs({1,1.5})do
        PC.db.pinScale=scale
        for _,kind in ipairs({"entrance","dungeon"})do
            PahnsCodexMapPinMixin.OnAcquired(pin,{kind=kind,x=.4,y=.5,details={}},PC.Map.provider)
            equal(pin.width,32*scale,"entrance artwork is larger and respects the existing size preference")
            check(not pin.QuestBackground.shown,"entrance reuses no quest background")
        end
    end
    equal(state.addCalls+state.activateCalls+state.questNavigateCalls,0,"new marker presentation writes no waypoint")
    tests=tests+1
end

do
    local PC,state,entries,canvas=setup()
    entries.saved,entries.quests={},{ }
    entries.sources={{kind="quest",sourceID=9000,professionID=171,mapID=37,x=.2,y=.3,label="Recipe quest source",confirmed=true}}
    PC.db.showQuests=false;PC.db.showSources=true
    PC.Map:RefreshPins()
    equal(#canvas.acquisitions,1,"quest-as-recipe-source layer is independent of accepted quest objectives")
    equal(canvas.acquisitions[1].sourceID,9000,"profession source retains its exact quest identity")
    PC.db.showSources=false;PC.Map:RefreshPins()
    equal(#canvas.acquisitions,0,"profession source switch still removes the quest recipe source")
    tests=tests+1
end

do
    local PC,state,_,canvas=setup()
    function canvas:GetWidth()return 800 end
    function canvas:GetHeight()return 400 end
    function canvas:GetCanvasScale()return 1 end
    for _,scale in ipairs({.65,1,1.75})do
        PC.db.pinScale=scale
        local active={kind='quest',stage='objective',questID=200,mapID=37,x=.5,y=.5}
        local offer={kind='quest',stage='available',questID=201,mapID=37,x=.5,y=.5}
        local inputs={active,offer}
        for k=0,3 do
            local angle=k*math.pi/2
            inputs[#inputs+1]={kind='vendor',npcID=500+k,mapID=37,x=.5+math.cos(angle)*28*scale/800,y=.5+math.sin(angle)*28*scale/400}
        end
        local pins=PC.Map:LayoutPins(inputs,{},canvas)
        local found
        for _,pin in ipairs(pins)do
            check(pin.offsetX^2+pin.offsetY^2<=16.001,"all marker sizes share one physical bound")
            for _,entry in ipairs(pin.members or {pin})do if entry.stage=='available'then found=entry end end
        end
        check(found,"offered quest stays reachable through the local marker")
        equal(found.x,.5,"crowding changes no source coordinates")
    end
    tests=tests+1
end

do
    local PC,state,_,canvas=setup()
    function canvas:GetWidth()return 800 end
    function canvas:GetHeight()return 400 end
    function canvas:GetCanvasScale()return 1 end
    local far={kind='quest',stage='available',questID=301,mapID=37,x=.1,y=.1}
    local crowded={kind='quest',stage='available',questID=302,mapID=37,x=.8,y=.8}
    local occupied={}
    for x=-2,2 do for y=-2,2 do occupied[#occupied+1]={x=.8+x*20/800,y=.8+y*20/400,template='QuestPinTemplate'}end end
    local pins=PC.Map:LayoutPins({far,crowded},occupied,canvas)
    equal(#pins,2,'separate areas remain independent even if native markers occupy one area')
    equal(pins[1].questID,301,'distant giver keeps its own quest identity')
    equal(pins[1].members,nil,'an unplaceable offer is not appended to the first giver elsewhere')
    equal(crowded.x,.8,'obstructed source remains unchanged in its underlying available-quest list')
    tests=tests+1
end

print("Map: " .. tests .. " scenarios, " .. assertions .. " assertions passed")
