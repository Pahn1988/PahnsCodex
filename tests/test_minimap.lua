-- Run from the project root with Lua 5.1 or a compatible runtime.
local SECRET = {}
local assertions, scenarios = 0, 0
local function check(value, message)
    assertions=assertions+1
    if not value then error(message or "assertion failed",2) end
end
local function equal(actual,expected,message)
    check(actual==expected,(message or "mismatch")..": "..tostring(actual).." ~= "..tostring(expected))
end
local function near(actual,expected,message)
    check(type(actual)=="number" and math.abs(actual-expected)<0.00001,(message or "not near")..": "..tostring(actual).." ~= "..tostring(expected))
end

local function setup()
    local s={combat=false,inside=false,mapID=37,x=0.5,y=0.5,radius=100,zoneWidth=1000,zoneHeight=1000,
        width=200,height=200,rotate=false,facing=0,ignored=false,shape="ROUND",frames={},events={},callbacks={},timers={},
        sourceReads=0,questReads=0,dungeonReads=0,waypointReads=0,positionReads=0,instanceReads=0,radiusReads=0,worldSizeReads=0,navCalls=0,questSelectCalls=0,saved={},quests={},sources={},dungeons={}}
    local methods={}
    function methods:IsForbidden() return self.forbidden or false end
    function methods:Hide() self.shown=false end
    function methods:Show() self.shown=true end
    function methods:SetShown(value) self.shown=value end
    function methods:IsShown() return self.shown end
    function methods:IsVisible() return self.shown end
    function methods:SetSize(w,h) self.width,self.height=w,h end
    function methods:ClearAllPoints() self.anchor=nil end
    function methods:SetPoint(...) self.anchor={...} end
    function methods:EnableMouse(value) self.mouse=value end
    function methods:RegisterForClicks(...) self.clicks={...} end
    function methods:SetScript(script,callback) self.scripts[script]=callback end
    function methods:HookScript(script,callback) self.scripts[script]=callback end
    function methods:CreateTexture()
        local texture={shown=true}
        function texture:SetAllPoints() end
        function texture:SetSize(w,h) self.width,self.height=w,h end
        function texture:SetPoint(...) self.anchor={...} end
        function texture:SetTexture(path) self.path=path end
        function texture:SetTexCoord(...) self.coords={...} end
        function texture:SetVertexColor(...) self.tint={...} end
        function texture:Show() self.shown=true end
        function texture:Hide() self.shown=false end
        function texture:SetShown(value) self.shown=value end
        return texture
    end
    local function frame(parent)
        local f=setmetatable({shown=true,parent=parent,scripts={}}, {__index=methods})
        s.frames[#s.frames+1]=f
        return f
    end
    Minimap=frame()
    function Minimap:GetWidth() return s.width end
    function Minimap:GetHeight() return s.height end
    CreateFrame=function(_,_,parent) return frame(parent) end
    GetLocale=function() return "enUS" end
    GetMinimapShape=function() return s.shape end
    GetPlayerFacing=function() return s.facing end
    GetCVarBool=function() return s.rotate end
    GetCVar=nil
    C_CVar=nil
    SetCVar=function() error("no CVar writes") end
    C_Map={GetMapWorldSize=function() s.worldSizeReads=s.worldSizeReads+1;return s.zoneWidth,s.zoneHeight end}
    C_Minimap={
        GetViewRadius=function() s.radiusReads=s.radiusReads+1;return s.radius end,
        IsRotateMinimapIgnored=function() return s.ignored end,
    }
    C_Navigation={GetDistance=function() error("no navigation-distance inference") end}
    UnitPosition=function() error("no raw world-unit positions") end
    IsInInstance=function() return s.inside end
    C_Timer={After=function(_,callback) s.timers[#s.timers+1]=callback end}
    GameTooltip=nil
    local PC={db={showMinimapPins=true,showPins=true,showQuests=true,showSources=true,quietView=false},Util={}}
    assert(loadfile("tests/core_fixture.lua"))(PC)
    PC.Util.IsPublic=function(value) return value~=SECRET end
    PC.Util.IsNumber=function(value) return value~=SECRET and type(value)=="number" and value==value and value~=math.huge and value~=-math.huge end
    function PC:RegisterModule(name,module) self[name]=module end
    function PC:RegisterEvent(event,callback) s.events[event]=callback end
    function PC:RegisterCallback(topic,callback) s.callbacks[topic]=callback end
    function PC:IsCombat() return s.combat end
    function PC:IsInInstance() s.instanceReads=s.instanceReads+1;return s.inside end
    function PC:GetPlayerPosition() s.positionReads=s.positionReads+1;return s.mapID,s.x,s.y end
    PC.Waypoints={
        List=function() s.waypointReads=s.waypointReads+1;return s.saved end,
        GetActive=function() return s.active end,
        Activate=function(_,id) s.navCalls=s.navCalls+1;s.lastNav={savedID=id};return true end,
        NavigatePoint=function(_,mapID,x,y,label,metadata) s.navCalls=s.navCalls+1;s.lastNav={mapID=mapID,x=x,y=y,label=label,metadata=metadata};return true end,
    }
    PC.Quests={
        Select=function(_,id)s.questSelectCalls=s.questSelectCalls+1;s.questSelected=id;return true end,
        GetEntries=function() s.questReads=s.questReads+1;return s.quests end,
        Navigate=function(_,questID,point) s.navCalls=s.navCalls+1;s.lastNav={questID=questID,point=point};return true end,
    }
    PC.Sources={GetEntries=function() s.sourceReads=s.sourceReads+1;return s.sources end}
    PC.Dungeons={GetEntries=function() s.dungeonReads=s.dungeonReads+1;return s.dungeons end}
    PC.UI={ChooseDestination=function(_,title,points) s.chooser={title=title,points=points};return true end,
        SetStatus=function(_,message) s.status=message end}
    assert(loadfile("PahnsCodex/Map/Minimap.lua"))("PahnsCodex",PC)
    equal(s.positionReads,0,"no load-time player reads")
    equal(s.sourceReads,0,"no load-time catalog reads")
    local function flush()
        local steps=0
        while #s.timers>0 do
            steps=steps+1;if steps>20 then error("unbounded timer loop") end
            table.remove(s.timers,1)()
        end
    end
    local function fire(event,...) s.events[event](event,...) end
    local function visible()
        local result={}
        for _,button in ipairs(PC.Minimap.buttons) do if button.shown then result[#result+1]=button end end
        return result
    end
    return PC,s,flush,fire,visible
end

do
    local PC,s,flush,_,visible=setup()
    s.saved={{id=1,mapID=37,x=.525,y=.5,label="East",kind="custom"}}
    PC.Minimap:Initialize();flush()
    local buttons=visible()
    equal(#buttons,1,"current-zone waypoint shown")
    near(buttons[1].anchor[4],25,"zone yards project east accurately")
    near(buttons[1].anchor[5],0,"east has no north offset")
    equal(buttons[1].parent,Minimap,"marker belongs only to minimap")
    equal(s.navCalls,0,"drawing never navigates automatically")
    buttons[1].scripts.OnClick(buttons[1])
    equal(s.lastNav.savedID,1,"saved destination selected deliberately")
    s.radius=50
    PC.Minimap:Update()
    near(visible()[1].anchor[4],50,"native radius accounts for zoom")
    equal(s.worldSizeReads,1,"zone dimensions cached")
    s.active=s.saved[1];s.callbacks.WAYPOINTS_CHANGED();flush()
    check(visible()[1].Selected.shown,"active saved destination receives selection highlight")
    scenarios=scenarios+1
end

do
    local PC,s,flush,_,visible=setup()
    s.saved={{id=1,mapID=37,x=.5,y=.475,label="North"}}
    s.rotate=true;s.facing=math.pi/2
    PC.Minimap:Initialize();flush()
    near(visible()[1].anchor[4],25,"north appears right while facing west")
    near(visible()[1].anchor[5],0,"rotation correct")
    s.ignored=true
    PC.Minimap:Update()
    near(visible()[1].anchor[4],0,"native rotation-ignored flag respected")
    near(visible()[1].anchor[5],25,"north remains up when native ignores rotation")
    s.ignored=false;s.facing=SECRET
    PC.Minimap:Update()
    equal(#visible(),0,"secret facing never compared or used")
    scenarios=scenarios+1
end

do
    local PC,s,flush,_,visible=setup()
    s.saved={{id=1,mapID=37,x=.57,y=.43,label="Corner"},{id=2,mapID=37,x=.7,y=.5,label="Offscreen"}}
    PC.Minimap:Initialize();flush()
    equal(#visible(),0,"round mask clips diagonals and offscreen points without edge clamping")
    s.shape="SQUARE";PC.Minimap:Update()
    equal(#visible(),1,"square mask allows visible diagonal")
    near(visible()[1].anchor[4],70,"square exact x preserved")
    near(visible()[1].anchor[5],70,"square exact y preserved")
    s.shape="UNKNOWN-CUSTOM";PC.Minimap:Update()
    equal(#visible(),0,"unknown shape uses conservative circular clipping")
    scenarios=scenarios+1
end

do
    local PC,s,flush,fire,visible=setup()
    s.saved={{id=1,mapID=37,x=.52,y=.5,label="Saved"},{id=2,mapID=48,x=.5,y=.5,label="Other zone"}}
    s.quests={{id="q1",questID=9,mapID=37,x=.51,y=.5,label="Quest",kind="quest",isSelected=true}}
    s.sources={{id="v1",npcID=42,mapID=37,x=.53,y=.5,label="Vendor",kind="vendor"},
        {questID=9,mapID=37,x=.54,y=.5,label="Quest reward",kind="quest"}}
    s.active=s.quests[1]
    PC.Minimap:Initialize();flush()
    equal(#visible(),2,"only saved destinations and profession sources join the minimap")
    equal(s.questReads,0,"own quest spawn provider is never requested")
    for _,button in ipairs(visible()) do check(not button.point.questID,"no tiny quest fragments, including active and reward records") end
    PC.Minimap:Click(s.quests[1])
    equal(s.navCalls+s.questSelectCalls,0,"stale own quest buttons have no action")
    PC.db.showPins=false;s.callbacks.SETTINGS_CHANGED();flush()
    equal(#visible(),1,"saved switch preserves recipe sources")
    PC.db.showSources=false;s.callbacks.SETTINGS_CHANGED();flush()
    equal(#visible(),0,"source switch is independent")
    PC.db.showPins=true;PC.db.showQuests=true;s.callbacks.SETTINGS_CHANGED();flush()
    equal(#visible(),1,"quest settings cannot restore split minimap dots")
    PC.db.quietView=true;s.callbacks.SETTINGS_CHANGED();flush()
    equal(#visible(),0,"quiet view hides own minimap markers")
    equal(PC.Minimap.driver.shown,false,"quiet view stops geometry ticker")
    PC.db.quietView=false;PC.db.showSources=true
    s.mapID=48;fire("ZONE_CHANGED_NEW_AREA");flush()
    equal(#visible(),1,"zone transition rebuilds only actual new-zone entries")
    equal(visible()[1].point.label,"Other zone","displayed world map not used")
    scenarios=scenarios+1
end

do
    local PC,s,flush,fire,visible=setup()
    s.saved={{id=1,mapID=37,x=.52,y=.5,label="Saved"}}
    PC.Minimap:Initialize();flush()
    local reads=s.positionReads
    s.combat=true;fire("PLAYER_REGEN_DISABLED")
    equal(#visible(),0,"combat hides own markers")
    s.callbacks.WAYPOINTS_CHANGED();PC.Minimap:Update();flush()
    equal(s.positionReads,reads,"no player-coordinate reads in combat")
    s.combat=false;s.inside=true;fire("PLAYER_ENTERING_WORLD");PC.Minimap:Update();flush()
    equal(s.positionReads,reads,"no player-coordinate reads inside instances")
    s.inside=false;fire("PLAYER_ENTERING_WORLD");flush()
    equal(#visible(),1,"public outdoor display resumes")
    scenarios=scenarios+1
end

do
    local PC,s,flush,_,visible=setup()
    s.saved={{id=1,mapID=37,x=.52,y=.5,label="Saved"}}
    PC.Minimap:Initialize();flush()
    local reads=s.waypointReads+s.questReads+s.sourceReads
    for index=1,10 do s.x=.5+index*.0001;PC.Minimap.driver.scripts.OnUpdate(nil,.2) end
    equal(s.waypointReads+s.questReads+s.sourceReads,reads,"movement ticker never rescans database/providers")
    equal(#visible(),1,"geometry-only updates preserve pin")
    s.radius=SECRET;PC.Minimap:Update()
    equal(#visible(),0,"secret view radius hides display")
    check(PC.Minimap.driver.shown,"candidate geometry can recover after transient API unavailability")
    s.radius=100;PC.Minimap:Update()
    equal(#visible(),1,"public geometry resumes without catalogue event")
    scenarios=scenarios+1
end

do
    local PC,s,flush,_,visible=setup()
    for index=1,100 do
        s.saved[#s.saved+1]={id=index,mapID=37,x=.5+index*.0005,y=.5,label=string.format("Pin %03d",index)}
    end
    PC.Minimap:Initialize();flush()
    equal(#visible(),40,"visible markers capped")
    equal(visible()[1].point.waypointID,1,"nearest marker retained")
    equal(visible()[40].point.waypointID,40,"farthest of nearest capped set correct")
    equal(s.navCalls,0,"ordinary quest click creates no map pin")
    equal(#PC.Minimap.buttons,40,"pool is bounded")
    scenarios=scenarios+1
end

do
    local PC,s,flush,_,visible=setup()
    s.sources={{id="v",mapID=37,x=.51,y=.5,label="Vendor",kind="vendor",npcID=42,confirmed=true,reference=false,
        details={"Reference location"},destinationID="v:42",objectiveID=10,objectiveType="vendor",stage="source"}}
    PC.Minimap:Initialize();flush()
    local point=visible()[1].point
    check(not point.reference,"confirmed sources have no reference marker")
    equal(point.objectiveID,10,"objective metadata retained")
    visible()[1].scripts.OnClick(visible()[1])
    equal(s.lastNav.metadata.destinationID,"v:42","click forwards destination identity")
    equal(#s.saved,0,"source navigation does not silently create saved point")
    point.points={{mapID=37,x=.51,y=.5},{mapID=37,x=.52,y=.5}}
    PC.Minimap:Click(point)
    equal(#s.chooser.points,2,"multiple destinations use user chooser")
    equal(s.navCalls,1,"chooser does not navigate before selection")
    scenarios=scenarios+1
end

do
    local PC,s,flush,_,visible=setup()
    s.saved={{id=1,mapID=37,x=SECRET,y=.5,label="Secret"},{id=2,mapID=SECRET,x=.5,y=.5,label="Secret map"},
        {id=3,mapID=37,x=0/0,y=.5,label="NaN"},{id=4,mapID=37,x=.5,y=1.2,label="Invalid"}}
    PC.Minimap:Initialize();flush()
    equal(#visible(),0,"secret and malformed record coordinates rejected")
    equal(PC.Minimap.driver.shown,false,"no candidate markers leaves ticker off")
    equal(s.radiusReads,0,"empty display never polls geometry")
    scenarios=scenarios+1
end

do
    local PC,s,flush,_,visible=setup()
    for index=1,2500 do
        s.sources[#s.sources+1]={npcID=index,mapID=37,x=.56+index*.000001,y=.5,
            label=string.format("Spawn %04d",index),kind="vendor",destinationID="spawn:"..index}
    end
    s.sources[#s.sources+1]={npcID=3000,mapID=37,x=.501,y=.5,label="Nearest listed last",kind="vendor"}
    s.sources[#s.sources+1]={npcID=3001,mapID=37,x=.53,y=.5,label="Selected listed last",kind="vendor",isSelected=true}
    s.sources[#s.sources+1]={npcID=3002,mapID=37,x=.901,y=.5,label="Other part of zone",kind="vendor"}
    PC.Minimap:Initialize();flush()
    equal(#visible(),40,"large spawn list keeps bounded visible pool")
    equal(visible()[1].point.npcID,3001,"late selected record retains priority")
    equal(visible()[2].point.npcID,3000,"late nearest record survives more than 2,000 earlier spawns")
    equal(#PC.Minimap.candidates,40,"selection heap stays bounded")
    local reads=s.questReads+s.sourceReads+s.waypointReads+s.dungeonReads
    s.x=.9;PC.Minimap:Update()
    equal(#visible(),1,"movement into other spatial cell reveals its markers")
    equal(visible()[1].point.npcID,3002,"movement never depends on initial nearest subset")
    equal(s.questReads+s.sourceReads+s.waypointReads+s.dungeonReads,reads,"cell movement uses cached records without provider rescan")
    scenarios=scenarios+1
end

do
    local PC,s,flush,_,visible=setup()
    for index=1,5000 do
        s.sources[index]={npcID=index,mapID=37,x=.9,y=.9,label="Distant "..index,kind="vendor"}
    end
    s.sources[#s.sources+1]={npcID=6000,mapID=37,x=.501,y=.5,label="Near",kind="vendor"}
    local projections=0
    local project=PC.Minimap.Project
    PC.Minimap.Project=function(self,...) projections=projections+1;return project(self,...) end
    PC.Minimap:Initialize();flush()
    equal(projections,1,"geometry tick examines only nearby spatial cells")
    equal(#visible(),1,"near point after distant catalogue survives")
    projections=0;PC.Minimap:Update()
    equal(projections,1,"steady-state geometry does not scan 5,000 distant spawns")
    scenarios=scenarios+1
end

do
    local PC,s,flush,_,visible=setup()
    local entrance={mapID=37,x=.51,y=.5,label="Dungeon entrance",kind="entrance",dungeonID="test-dungeon"}
    s.dungeons={entrance};s.saved={entrance};s.sources={entrance};s.active=entrance
    PC.Minimap:Initialize();flush()
    equal(#visible(),0,"no replacement entrance through any minimap layer")
    equal(s.dungeonReads,0,"native entrance provider is not requested")
    PC.Minimap:Click(entrance)
    equal(s.navCalls,0,"stale entrance click creates no waypoint")
    PC.db.showDungeonPins=true;s.callbacks.SETTINGS_CHANGED();flush()
    equal(#visible(),0,"legacy entrance setting cannot re-enable replacements")
    scenarios=scenarios+1
end

do
    local PC,s,flush,_,visible=setup()
    s.saved={{id=1,mapID=37,x=.51,y=.5,label="Saved"}}
    s.quests={{questID=10,mapID=37,x=.52,y=.5,label="Quest",kind="quest"}}
    s.sources={{npcID=20,mapID=37,x=.53,y=.5,label="Vendor",kind="vendor"}}
    s.dungeons={{mapID=37,x=.54,y=.5,label="Entrance",kind="entrance"}}
    PC.Minimap:Initialize();flush()
    equal(#visible(),2,"saved and profession layers visible")
    local oldQuest=s.quests[1]
    PC.db.enableQuests=false
    local calls=s.navCalls;PC.Minimap:Click(oldQuest)
    equal(s.navCalls,calls,"disabled feature blocks even a pending stale pin click")
    s.callbacks.SETTINGS_CHANGED();flush()
    equal(#visible(),2,"quest switch leaves native-only quest display untouched")
    PC.db.enableWaypoints=false;s.callbacks.SETTINGS_CHANGED();flush()
    equal(#visible(),1,"waypoint feature switch preserves profession layer")
    PC.db.enableProfessions=false;s.callbacks.SETTINGS_CHANGED();flush()
    equal(#visible(),0,"profession feature switch hides source pins")
    local reads=s.positionReads
    PC.db.showMinimapPins=false;s.callbacks.SETTINGS_CHANGED();flush();PC.Minimap:Update()
    equal(#visible(),0,"disabling minimap pins hides all overlays")
    equal(s.positionReads,reads,"disabled minimap overlay does not read coordinates")
    equal(PC.Minimap.driver.shown,false,"disabled minimap overlay stops geometry updates")
    PC.db.showMinimapPins=true
    PC.IsFeatureEnabled=function() return false end
    s.callbacks.SETTINGS_CHANGED();flush()
    equal(#visible(),0,"core feature helper false does not fall back to enabled flags")
    scenarios=scenarios+1
end

do
    local PC,s,flush,fire,visible=setup()
    for _,key in ipairs({"enableWaypoints","enableQuests","enableProfessions","enableDungeons"}) do PC.db[key]=false end
    PC.Minimap:Initialize();flush();fire("ZONE_CHANGED");flush()
    equal(s.positionReads,0,"no active minimap layers means no coordinate polling")
    equal(s.instanceReads,0,"inactive minimap checks no instance state")
    equal(s.sourceReads+s.questReads+s.dungeonReads+s.waypointReads,0,"inactive minimap reads no providers")
    equal(PC.Minimap.driver.shown,false,"inactive minimap ticker is stopped")
    PC.db.enableQuests=true;s.quests={{questID=1,mapID=37,x=.52,y=.5,label="Quest"}}
    s.callbacks.SETTINGS_CHANGED("enableQuests");flush()
    equal(#visible(),0,"enabling quests alone never starts own minimap polling")
    equal(s.positionReads,0,"native-only quest display needs no own coordinates")
    PC.db.enableProfessions=true;s.sources={{npcID=12,mapID=37,x=.52,y=.5,label="Vendor",kind="vendor"}}
    s.callbacks.SETTINGS_CHANGED("enableProfessions");flush()
    equal(#visible(),1,"enabling a supported source layer restores its display")
    local positions,providers=s.positionReads,s.questReads
    s.callbacks.SETTINGS_CHANGED("mapScale");s.callbacks.SETTINGS_CHANGED("navigationLocked");flush()
    equal(s.positionReads,positions,"unrelated settings do not query minimap position")
    equal(s.questReads,providers,"unrelated settings do not rebuild minimap providers")
    scenarios=scenarios+1
end
do
    local PC,s,flush,fire,visible=setup()
    s.saved={{id=1,mapID=37,x=.52,y=.5,label="Saved"}}
    PC.Minimap:Initialize();flush()
    local positions,instances,providers=s.positionReads,s.instanceReads,s.sourceReads
    Minimap:Hide();Minimap.scripts.OnHide()
    s.callbacks.SOURCES_CHANGED();PC.Minimap:Update();flush()
    equal(s.positionReads,positions,"hidden native minimap queries no coordinates")
    equal(s.instanceReads,instances,"hidden native minimap queries no instance state")
    equal(s.sourceReads,providers,"hidden native minimap does not rebuild catalog layers")
    equal(PC.Minimap.driver.shown,false,"hidden minimap stops its own update driver")
    Minimap:Show();Minimap.scripts.OnShow();flush()
    equal(#visible(),1,"show resumes the dirty minimap layers")
    local reads=s.waypointReads+s.questReads+s.sourceReads+s.dungeonReads
    fire("MINIMAP_UPDATE_ZOOM");fire("CVAR_UPDATE","rotateMinimap")
    equal(s.waypointReads+s.questReads+s.sourceReads+s.dungeonReads,reads,"zoom and rotation update geometry without catalog rebuilds")
    s.combat=true;fire("PLAYER_REGEN_DISABLED");s.combat=false;fire("PLAYER_REGEN_ENABLED");flush()
    equal(s.waypointReads+s.questReads+s.sourceReads+s.dungeonReads,reads,"clean combat resume reuses source candidates")
    PC.db.showMinimapPins=false
    local contextReads=s.instanceReads
    s.callbacks.SETTINGS_CHANGED("showMinimapPins");fire("ZONE_CHANGED");PC.Minimap:Update();flush()
    equal(s.instanceReads,contextReads,"disabled minimap returns before native context queries")
    scenarios=scenarios+1
end

do
    local PC,s,flush,_,visible=setup()
    s.saved={{id=1,mapID=37,x=.52,y=.5,label="My point",kind="custom"}}
    s.active=s.saved[1]
    s.dungeons={{id="raid",mapID=37,x=.53,y=.5,label="Raid entrance",kind="entrance",isRaid=true}}
    local renders=0
    PC.Map={SetPinIcon=function(_,texture,record)
        renders=renders+1
        texture:SetTexture(record.isRaid and "NativeRaid" or record.isActive and "NativeTracked" or "NativeUntracked")
    end}
    PC.Minimap:Initialize();flush()
    local entrance,active
    for _,button in ipairs(visible()) do
        if button.point.kind=="entrance" then entrance=button else active=button end
    end
    equal(entrance,nil,"no duplicate raid entrance is rendered")
    equal(s.dungeonReads,0,"raid entrances remain entirely Blizzard-owned")
    check(active and active.point.isActive,"active user waypoint retains shared active metadata")
    equal(active.point.kind,"waypoint","custom saved point shares waypoint styling")
    equal(active.Icon.path,"NativeTracked","active user point uses shared tracked art")
    local initial=renders
    for _=1,10 do PC.Minimap:Update() end
    equal(renders,initial,"movement updates do not re-query or reassign unchanged icon artwork")
    s.active=nil;s.callbacks.WAYPOINTS_CHANGED();flush()
    equal(visible()[1].Icon.path,"NativeUntracked","active-state change refreshes shared waypoint art")
    scenarios=scenarios+1
end

do
    local PC,s,flush,_,visible=setup()
    local passed,renders
    renders=0
    PC.Map={SetPinIcon=function(_,texture,record)
        renders=renders+1;passed=record
        texture:SetTexture(record.classID==11 and "NativeDruid" or "NativeProfession")
    end}
    s.sources={{mapID=37,x=.51,y=.5,label="Druid trainer",kind="trainer",npcID=42,classID=11,
        classToken="DRUID",serviceType="class-training",serviceLabel="Class trainer: Druid"}}
    PC.Minimap:Initialize();flush()
    local first=visible()[1]
    equal(first.Icon.path,"NativeDruid","shared renderer receives class symbol identity")
    equal(passed.classID,11,"normalized class identity retained")
    equal(passed.classToken,"DRUID","normalized native class token retained")
    equal(passed.serviceType,"class-training","class teaching retained")
    s.sources={{mapID=37,x=.51,y=.5,label="Other trainer",kind="trainer",npcID=43,professionID=171,
        professionIDs={197,171,SECRET,171},serviceType="profession-training",serviceLabel="Profession trainer: Alchemy"}}
    s.callbacks.SOURCES_CHANGED();flush()
    equal(visible()[1],first,"source changes reuse own pooled button")
    equal(first.Icon.path,"NativeProfession","same-kind pooled button cannot retain previous class icon")
    equal(passed.professionID,171,"singular profession identity retained")
    equal(#passed.professionIDs,2,"normalized profession identities reject secrets and duplicates")
    equal(passed.professionIDs[1],171,"normalized profession identities have stable order")
    equal(passed.professionIDs[2],197,"second own profession retained")
    local calls=renders
    local reads=s.sourceReads
    for _=1,10 do PC.Minimap:Update() end
    equal(renders,calls,"movement does not repeatedly render profession symbols")
    equal(s.sourceReads,reads,"movement does not rescan source catalogue")
    local lines={}
    GameTooltip={SetOwner=function()end,AddLine=function(_,line)lines[#lines+1]=line end,Show=function()end}
    first.scripts.OnEnter(first)
    equal(lines[2],"Profession trainer: Alchemy","minimap tooltip distinguishes teaching from recipe purchase")
    scenarios=scenarios+1
end

do
    local PC,s,flush,_,visible=setup()
    local getter=PC.Sources.GetEntries
    assert(loadfile("PahnsCodex/Professions/Sources.lua"))("PahnsCodex",PC)
    PC.Sources.GetEntries=getter
    PC.Professions={professionNames={[171]="Alchemy"},professionIcons={[171]=136240}}
    s.sources={{mapID=37,x=.51,y=.5,label="Druid trainer",kind="trainer",classID=11,serviceType="class-training"}}
    PC.Minimap:Initialize();flush()
    local button=visible()[1]
    equal(button.Icon.path,"Interface\\TargetingFrame\\UI-Classes-Circles","source renderer works before world-map attachment")
    near(button.Icon.coords[1],.7421875,"native class crop retained in minimap fallback")
    equal(button.point.serviceLabel,"Class trainer: Druid","pure fallback supplies readable service meaning")
    s.sources={{mapID=37,x=.51,y=.5,label="Recipe seller",kind="vendor",professionID=171,serviceType="recipe-vendor"}}
    s.callbacks.SOURCES_CHANGED();flush()
    equal(visible()[1],button,"class and profession fallback share own reusable button")
    equal(button.Icon.path,136240,"native profession symbol replaces class symbol")
    equal(button.width,14,"seller icon shares the world map visible size")
    check(not button.VendorCoin,"no seller coin")
    equal(button.Icon.coords[1],0,"pooled profession icon clears previous class crop")
    equal(button.Icon.coords[2],1,"pooled profession icon restores full width")
    equal(button.point.serviceLabel,"Recipes: Alchemy","recipe-purchase meaning retained")
    PC.Sources.GetMapPresentation=nil
    s.sources={{mapID=37,x=.51,y=.5,label="General teacher",kind="trainer",classID=SECRET,professionIDs=SECRET,serviceType=SECRET}}
    s.callbacks.SOURCES_CHANGED();flush()
    equal(button.Icon.path,"Interface\\GossipFrame\\TrainerGossipIcon","last fallback uses native teacher service icon")
    check(not button.VendorCoin and button.width==14,"reused trainer button has the same size and no seller coin")
    equal(button.point.classID,nil,"secret class identity rejected")
    equal(button.point.professionIDs,nil,"secret profession array rejected")
    equal(button.point.serviceType,nil,"secret service identity rejected")
    scenarios=scenarios+1
end

do
    local PC,s,flush,fire,visible=setup()
    C_Map.GetBestMapForUnit=function()return s.mapID end
    s.sources={{kind="vendor",mapID=37,x=.55,y=.5,label="Recipe vendor"}}
    PC.Minimap:Initialize();flush()
    local reads=s.sourceReads+s.questReads+s.waypointReads+s.dungeonReads
    s.radius=200
    for i=1,20 do fire("ZONE_CHANGED_INDOORS");fire("ZONE_CHANGED")end
    flush()
    equal(s.sourceReads+s.questReads+s.waypointReads+s.dungeonReads,reads,"doorway events preserve same-zone candidate indices")
    equal(#visible(),1,"marker stays visible after indoor geometry changes")
    near(visible()[1].lastX,25,"indoor radius changes still update marker projection")
    s.mapID=47;fire("ZONE_CHANGED_INDOORS");flush()
    check(s.sourceReads+s.questReads+s.waypointReads+s.dungeonReads>reads,"a different real map reloads minimap destinations")
    scenarios=scenarios+1
end
do
    local PC,s,flush,fire=setup()
    PC.db.hideSquareQuestAreas=true
    PC.db.showMinimapPins=false
    local calls,values={},{}
    local parts={"RingAlpha","RingScalar","InsideAlpha","OutsideAlpha"}
    for _,part in ipairs(parts) do
        Minimap["SetQuestBlob"..part]=function(frame,value)
            equal(frame,Minimap);equal(value,0)
            calls[part]=(calls[part] or 0)+1
            values[part]=value
        end
    end
    PC.Minimap:Initialize();fire("PLAYER_ENTERING_WORLD")
    check(not next(calls),"round minimap retains all native layers")
    s.shape=SECRET;fire("PLAYER_ENTERING_WORLD");check(not next(calls),"unknown shape is untouched")
    s.shape="SQUARE";s.combat=true;fire("PLAYER_ENTERING_WORLD");check(not next(calls),"combat defers layer change")
    s.combat=false;PC.db.hideSquareQuestAreas=false;fire("PLAYER_REGEN_ENABLED");check(not next(calls),"opt-out leaves native values intact")
    PC.db.hideSquareQuestAreas=true;Minimap.forbidden=true;fire("PLAYER_ENTERING_WORLD")
    check(not next(calls),"forbidden minimap is untouched")
    Minimap.forbidden=false;fire("PLAYER_ENTERING_WORLD");flush()
    for _,part in ipairs(parts) do equal(values[part],0,"all native quest layers suppressed without extra pins")end
    local events={"QUEST_LOG_UPDATE","QUEST_POI_UPDATE","SUPER_TRACKING_CHANGED","MINIMAP_UPDATE_ZOOM",
        "ZONE_CHANGED_NEW_AREA","ZONE_CHANGED","ZONE_CHANGED_INDOORS"}
    for _,event in ipairs(events)do
        for _,part in ipairs(parts)do values[part]=.8 end
        fire(event);flush()
        for _,part in ipairs(parts)do equal(values[part],0,event.." clears quest layers restored after the first apply")end
    end
    values.RingAlpha=.8;s.combat=true
    fire("QUEST_LOG_UPDATE");fire("QUEST_POI_UPDATE");fire("MINIMAP_UPDATE_ZOOM")
    equal(values.RingAlpha,.8,"quest changes do not write to the minimap during combat")
    s.combat=false;fire("PLAYER_REGEN_ENABLED")
    equal(values.RingAlpha,0,"pending shading is reapplied after combat")
    local inside=Minimap.SetQuestBlobInsideAlpha
    Minimap.SetQuestBlobInsideAlpha=nil;values.InsideAlpha=.8
    fire("QUEST_POI_UPDATE")
    equal(values.InsideAlpha,.8,"missing native setter is skipped")
    Minimap.SetQuestBlobInsideAlpha=inside;fire("QUEST_POI_UPDATE")
    equal(values.InsideAlpha,0,"a missing setter is retried when it becomes available")
    for _,mode in ipairs({"round","disabled","quests-off"})do
        s.shape=mode=="round" and "ROUND" or "SQUARE"
        PC.db.hideSquareQuestAreas=mode~="disabled";PC.db.enableQuests=mode~="quests-off"
        values.RingAlpha=.8;fire("QUEST_POI_UPDATE")
        equal(values.RingAlpha,.8,mode.." keeps native quest layers intact")
    end
    equal(s.sourceReads+s.questReads+s.waypointReads+s.dungeonReads+s.positionReads,0,
        "shading updates do not rebuild catalogues or read player coordinates")
    PC.Minimap:GetButton(1).scripts.OnLeave(PC.Minimap.buttons[1])
    equal(s.navCalls,0,"no navigation or world map mutation")
    scenarios=scenarios+1
end

print(string.format("Minimap: %d scenarios, %d assertions passed",scenarios,assertions))
