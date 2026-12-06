-- Public outdoor geometry, presentation units, and lifecycle tests in Lua 5.1.
local assertions,scenarios=0,0
local SECRET={}
local function check(value,message)
    assertions=assertions+1
    if not value then error(message or "assertion failed",2) end
end
local function equal(actual,expected,message)
    check(actual==expected,(message or "mismatch")..": "..tostring(actual).." ~= "..tostring(expected))
end
local function near(actual,expected,message)
    check(type(actual)=="number" and math.abs(actual-expected)<.000001,
        (message or "not near")..": "..tostring(actual).." ~= "..tostring(expected))
end

local function setup(locale)
    local s={mapID=37,x=.5,y=.5,facing=0,combat=false,inside=false,
        positions=0,worldReads=0,facingReads=0,nextCalls=0,activeReads=0,events={},callbacks={}}
    local Methods={}
    function Methods:SetScript(event,callback) self.scripts[event]=callback end
    function Methods:SetText(text) self.text=text end
    function Methods:SetSize(w,h) self.width,self.height=w,h end
    function Methods:SetPoint(...) self.point={...} end
    function Methods:GetPoint() return unpack(self.point) end
    function Methods:ClearAllPoints() self.point=nil end
    function Methods:SetScale(value) self.scale=value end
    function Methods:SetMovable(value) self.movable=value end
    function Methods:EnableMouse(value) self.mouse=value end
    function Methods:Show() self.shown=true end
    function Methods:Hide() self.shown=false end
    function Methods:SetShown(value) self.shown=value end
    function Methods:SetFrameStrata(value) self.strata=value end
    function Methods:SetFrameLevel(value) self.level=value end
    function Methods:SetRotation(value) self.rotation=value end
    function Methods:SetAtlas(value,useAtlasSize)self.atlas=value;self.useAtlasSize=useAtlasSize end
    function Methods:SetTexture(value,hWrap,vWrap,filter)self.texture=value;self.wrapH=hWrap;self.wrapV=vWrap;self.filter=filter end
    function Methods:SetTexCoord(...)self.coords={...}end
    function Methods:SetVertexColor(...)self.tint={...}end
    function Methods:SetBlendMode(value)self.blend=value end
    function Methods:StartMoving() self.moving=true end
    function Methods:StopMovingOrSizing() self.moving=false end
    local function make() return setmetatable({scripts={},shown=true},{__index=Methods}) end
    function Methods:CreateTexture() return make() end
    function Methods:CreateFontString() return make() end
    for _,name in ipairs({"SetClampedToScreen","SetBackdrop","SetBackdropColor","RegisterForDrag",
        "SetWidth","SetJustifyH","SetWordWrap"}) do Methods[name]=function() end end
    UIParent=make()
    CreateFrame=function() return make() end
    GetLocale=function() return locale or "enUS" end
    local function vector(x,y) return {GetXY=function() return x,y end} end
    CreateVector2D=function(x,y)
        if s.vectorError then error("vector unavailable") end
        return vector(x,y)
    end
    GetPlayerFacing=function() s.facingReads=s.facingReads+1;return s.facing end
    C_Map={GetWorldPosFromMapPos=function(mapID,point)
        s.worldReads=s.worldReads+1
        if s.worldError then error("map unavailable") end
        local x,y=point:GetXY()
        if s.secretPosition then return 1,SECRET end
        if s.badVector then return 1,{GetXY=function() error("invalid vector") end} end
        if s.secretContinent then return SECRET,vector(0,0) end
        -- Known compass fixture: .1 normalized map step is 100 yards. Map 47
        -- lies 2,000 yards north of map 37 on this fixture's same continent.
        local continent=(mapID==99) and 2 or 1
        return continent,vector((.5-y)*1000+(mapID==47 and 2000 or 0),(.5-x)*1000)
    end}
    UnitPosition=function() error("no raw unit world coordinates") end
    C_Navigation={GetDistance=function() error("no hidden distance inference") end}
    C_Texture=nil
    GetQuestUiMapID,GetTime=nil,nil
    Enum=nil
    C_SuperTrack,C_QuestLog=nil,nil
    C_CVar,SetCVar,hooksecurefunc=nil,nil,nil
    SuperTrackedFrame,InGameNavigationFrame,WUIWaypointFrame,WUIPinpointFrame,WUINavigatorFrame=nil,nil,nil,nil,nil
    s.textureMethods=Methods
    local PC={db={showNavigation=true,navigationScale=1,navigationLocked=true,quietView=false,autoAdvance=false},Util={}}
    PC.Util.IsPublic=function(value) return value~=SECRET end
    PC.Util.IsNumber=function(value)
        return value~=SECRET and type(value)=="number" and value==value and value~=math.huge and value~=-math.huge
    end
    PC.Util.IsInteger=function(value) return PC.Util.IsNumber(value) and value%1==0 end
    PC.Util.Clamp=function(value,low,high) return math.max(low,math.min(high,value)) end
    function PC:RegisterModule(name,module) self[name]=module end
    function PC:RegisterEvent(name,callback) s.events[name]=callback end
    function PC:RegisterCallback(name,callback) s.callbacks[name]=callback end
    function PC:IsCombat() return s.combat end
    function PC:IsInInstance() return s.inside end
    function PC:GetPlayerPosition() s.positions=s.positions+1;return s.mapID,s.x,s.y end
    function PC:GetMapName(mapID) return "Map "..mapID end
    PC.Waypoints={GetActive=function() s.activeReads=s.activeReads+1;return s.active end,
        Next=function() s.nextCalls=s.nextCalls+1;if s.onNext then s.onNext() end;return true end}
    assert(loadfile("PahnsCodex/Navigation/Navigation.lua"))("PahnsCodex",PC)
    return PC.Navigation,PC,s
end

local function nativeNavigation(s)
    s.nativeReads,s.nativeWrites=0,0
    s.validScreen,s.nativeDistance,s.navState,s.clamped=true,120,2,false
    s.navFrame={
        IsForbidden=function()return s.forbidden==true end,
        IsProtected=function()return s.protected==true end,
        GetCenter=function()error("never extract engine screen coordinates")end,
        SetPoint=function()s.nativeWrites=s.nativeWrites+1;error("never mutate native navigation frame")end,
        Hide=function()s.nativeWrites=s.nativeWrites+1;error("never hide native navigation frame")end,
    }
    Enum={NavigationState={Invalid=0,Occluded=1,InRange=2,Disabled=3}}
    C_Navigation={
        HasValidScreenPosition=function()s.nativeReads=s.nativeReads+1;return s.validScreen end,
        GetFrame=function()s.nativeReads=s.nativeReads+1;return s.secretFrame and SECRET or s.navFrame end,
        GetTargetState=function()s.nativeReads=s.nativeReads+1;return s.navState end,
        WasClampedToScreen=function()s.nativeReads=s.nativeReads+1;return s.clamped end,
        GetDistance=function()s.nativeReads=s.nativeReads+1;return s.nativeDistance end,
    }
end

do
    local N,PC,s=setup()
    local targets={
        {x=.5,y=.4,angle=0,name="north"},
        {x=.4,y=.5,angle=math.pi/2,name="west"},
        {x=.6,y=.5,angle=-math.pi/2,name="east"},
        {x=.5,y=.6,angle=-math.pi,name="south"},
    }
    for _,target in ipairs(targets) do
        local distance,angle=N:Measure({mapID=37,x=target.x,y=target.y})
        near(distance,100,"100-yard "..target.name.." distance")
        near(angle,target.angle,"north-facing arrow to "..target.name)
    end
    s.facing=math.pi/2 -- The player faces west.
    local distance,angle=N:Measure({mapID=37,x=.4,y=.5})
    near(distance,100,"facing does not alter distance")
    near(angle,0,"destination directly ahead while facing west")
    distance,angle=N:Measure({mapID=37,x=.5,y=.4})
    near(angle,-math.pi/2,"north is to the right while facing west")
    s.facing=math.pi*5/2 -- The same heading after a full rotation.
    distance,angle=N:Measure({mapID=37,x=.4,y=.5})
    near(angle,0,"angle normalized after full heading rotation")
    distance,angle=N:Measure({mapID=47,x=.5,y=.5})
    near(distance,2000,"same-continent cross-zone world coordinates work")
    equal(N:Measure({mapID=99,x=.5,y=.5}),nil,"cross-continent distance withheld")
    distance,angle=N:Measure({mapID=37,x=.5,y=.5})
    near(distance,0,"arrived target has zero distance")
    equal(angle,nil,"arrived target has no invented compass heading")
    scenarios=scenarios+1
end

do
    local N,PC,s=setup()
    local target={mapID=37,x=.4,y=.5}
    s.combat=true
    equal(N:Measure(target),nil,"combat measurement disabled")
    s.combat=false;s.inside=true
    equal(N:Measure(target),nil,"instance measurement disabled")
    equal(s.positions,0,"blocked contexts never query player map coordinates")
    equal(s.worldReads,0,"blocked contexts never query world conversion")
    equal(s.facingReads,0,"blocked contexts never query facing")
    s.inside=false
    equal(N:Measure(SECRET),nil,"secret destination rejected")
    equal(N:Measure({mapID=SECRET,x=.4,y=.5}),nil,"secret map rejected")
    equal(N:Measure({mapID=37,x=SECRET,y=.5}),nil,"secret coordinate rejected")
    equal(N:Measure({mapID=37,x=0/0,y=.5}),nil,"NaN coordinate rejected")
    equal(N:Measure({mapID=37,x=1.1,y=.5}),nil,"outside map rejected")
    equal(s.positions,0,"invalid target never triggers player position reads")
    s.x=SECRET
    equal(N:Measure(target),nil,"secret player coordinate rejected")
    equal(s.worldReads,0,"secret player coordinate never passed to native API")
    scenarios=scenarios+1
end

do
    local N,PC,s=setup()
    local target={mapID=37,x=.4,y=.5}
    s.vectorError=true;equal(N:Measure(target),nil,"vector creation failure handled")
    equal(s.worldReads,0,"bad vector never sent to world API")
    s.vectorError=false;s.worldError=true;equal(N:Measure(target),nil,"world conversion error handled")
    s.worldError=false;s.secretPosition=true;equal(N:Measure(target),nil,"secret world vector rejected")
    s.secretPosition=false;s.badVector=true;equal(N:Measure(target),nil,"bad world vector method handled")
    s.badVector=false;s.secretContinent=true;equal(N:Measure(target),nil,"secret continent rejected")
    s.secretContinent=false;s.facing=SECRET
    local distance,angle=N:Measure(target)
    near(distance,100,"public distance remains available without public facing")
    equal(angle,nil,"secret facing does not produce rotation")
    C_Map=nil
    equal(N:Measure(target),nil,"absent native API degrades without throwing")
    scenarios=scenarios+1
end

do
    local N=setup("enUS")
    equal(N:FormatDistance(100),"100 yd","English shows native yards")
    equal(N:FormatDistance(1000),"1000 yd","a thousand yards is not labelled a kilometre")
    equal(N:FormatDistance(100.6),"101 yd","English distance rounds")
    equal(N:FormatDistance(SECRET),"","secret distance not formatted")
    local DE=setup("deDE")
    equal(DE:FormatDistance(100),"100 yd","addon units stay English on a German client")
    equal(DE:FormatDistance(1000),"1000 yd","English native units retain a thousand yards")
    equal(DE:FormatDistance(1100),"1100 yd","English units do not introduce a locale-specific conversion")
    equal(DE:FormatDistance(2000),"2000 yd","English units remain consistent for larger distances")
    equal(DE:FormatDistance(-1),"","negative distances not displayed")
    scenarios=scenarios+1
end

do
    local N,PC,s=setup()
    N:Initialize()
    equal(N.frame.shown,false,"no arrow on initialization without chosen target")
    equal(s.positions,0,"initialization does not inspect player location without target")
    s.active={id=0,mapID=37,x=.5,y=.4,label="Chosen quest"}
    s.callbacks.WAYPOINTS_CHANGED()
    equal(N.frame.shown,true,"explicit transient destination shows own navigation")
    equal(N.title.text,"Chosen quest","transient target name displayed")
    equal(N.detail.text,"100 yd","measured units displayed correctly")
    equal(N.arrow.shown,true,"public heading shows arrow")
    near(N.arrow.rotation,0,"north target points straight ahead")
    PC.db.quietView=true;s.callbacks.SETTINGS_CHANGED()
    equal(N.frame.shown,false,"quiet view hides navigation")
    equal(s.active.label,"Chosen quest","quiet view preserves chosen target")
    PC.db.quietView=false;PC.db.showNavigation=false;s.callbacks.SETTINGS_CHANGED()
    equal(N.frame.shown,false,"independent navigation switch hides frame")
    PC.db.showNavigation=true;s.inside=true
    local reads=s.positions;N:Update()
    equal(s.positions,reads,"instance display never queries player coordinates")
    equal(N.arrow.shown,false,"instance has no inferred arrow")
    equal(N.detail.text,"","unmeasurable target explains the missing direction")
    s.inside=false;s.combat=true;s.events.PLAYER_REGEN_DISABLED()
    equal(N.frame.shown,false,"combat event hides frame immediately")
    s.combat=false;s.events.PLAYER_REGEN_ENABLED()
    equal(N.frame.shown,true,"combat end restores deliberate target")
    scenarios=scenarios+1
end

do
    local N,PC,s=setup()
    N:Initialize();PC.db.autoAdvance=true
    s.active={id=0,mapID=37,x=.5,y=.495,label="Quest nearby"}
    N:Update()
    equal(s.nextCalls,0,"transient quest/source arrival never advances saved route")
    s.active.id=3;PC.db.autoAdvance=false;N:Update()
    equal(s.nextCalls,0,"saved arrival does not advance without explicit option")
    PC.db.autoAdvance=true
    s.onNext=function() N:Update() end -- Native callbacks can synchronously update the frame.
    N:Update()
    equal(s.nextCalls,1,"opt-in saved route advances once during reentrant callbacks")
    equal(N.advancing,nil,"advance recursion guard released")
    s.active.y=.4;N:Update()
    equal(s.nextCalls,1,"far target never auto advances")
    scenarios=scenarios+1
end

do
    local N,PC,s=setup()
    PC.db.navigationScale=0/0
    PC.db.navigationPosition={point="NOT_ANCHOR",relativePoint="TOP",x=1,y=2}
    N:Initialize()
    equal(N.frame.scale,1,"corrupt scale defaults safely")
    equal(N.frame.point[1],"TOP","invalid saved anchor preserves default frame anchor")
    equal(N.frame.mouse,false,"locked navigation does not intercept input")
    PC.db.navigationLocked=false;PC.db.navigationScale=9
    PC.db.navigationPosition={point="CENTER",relativePoint="CENTER",x=120,y=-80}
    N:ApplySettings()
    equal(N.frame.scale,1.5,"scale bounded to UI range")
    equal(N.frame.mouse,true,"unlocked frame enables deliberate drag")
    equal(N.frame.point[4],120,"saved horizontal anchor restored")
    N.frame.scripts.OnDragStart(N.frame)
    equal(N.frame.moving,true,"unlocked drag starts")
    N.frame.scripts.OnDragStop(N.frame)
    equal(PC.db.navigationPosition.y,-80,"drag stores user chosen position")
    s.combat=true;N.frame.scripts.OnDragStart(N.frame)
    equal(N.frame.moving,false,"combat prevents starting drag")
    N:ApplySettings()
    equal(N.pending,true,"combat defers frame changes")
    s.combat=false;s.events.PLAYER_REGEN_ENABLED()
    equal(N.pending,nil,"combat-end settings apply pending state")
    scenarios=scenarios+1
end

do
    local N,PC,s=setup()
    N:Initialize();s.active={id=0,mapID=37,x=.5,y=.4,label="Target"};N:Update()
    local reads=s.activeReads
    PC.db.enableWaypoints=false;N:Update()
    equal(N.frame.shown,false,"disabled waypoints hide navigation")
    equal(s.activeReads,reads,"disabled navigation never verifies native target")
    PC.db.enableWaypoints=true;PC.db.enabled=false;N:Update()
    equal(N.frame.shown,false,"master-off hides navigation")
    equal(s.activeReads,reads,"master-off never verifies native target")
    PC.db.enabled=true
    PC.IsFeatureEnabled=function(_,key) equal(key,"showNavigation","navigation display feature key");return false end
    N:Update()
    equal(N.frame.shown,false,"explicit core feature result respected")
    equal(s.activeReads,reads,"core feature-off performs no tracking reads")
    scenarios=scenarios+1
end

do
    local N,PC,s=setup()
    nativeNavigation(s)
    N:Initialize()
    equal(N.worldMarker.shown,false,"no world marker before deliberate navigation")
    equal(s.nativeReads,0,"idle navigation never queries native engine state")
    s.active={id=0,mapID=37,x=.5,y=.4,label="World destination"}
    s.callbacks.WAYPOINTS_CHANGED()
    check(N.worldMarker.shown,"owned native destination draws a world marker")
    equal(N.worldMarker.point[2],s.navFrame,"world marker anchors directly to engine ScriptRegion")
    equal(N.worldIcon.atlas,"Navigation-Tracked-Icon","marker uses verified native navigation artwork")
    equal(N.worldTitle.text,"World destination","world marker identifies selected destination")
    check(not N.worldDistance.shown,"diamond distance label remains hidden")
    check(N.frame.shown,"enabled compass remains independently visible beside world marker")
    equal(s.nativeWrites,0,"world presentation changes no native frame")
    s.nativeDistance=240;N.driver.scripts.OnUpdate(N.driver,.16)
    check(not N.worldDistance.shown,"diamond distance label remains hidden")
    s.clamped=true;N:Update()
    check(N.frame.shown and N.worldMarker.shown,"screen edge retains fixed public compass as well as marker")
    check(N.arrow.shown,"screen-edge compass still has public outdoor heading")
    s.validScreen=false;s.events.SUPER_TRACKING_PATH_UPDATED()
    equal(N.worldMarker.shown,false,"invalid native screen position hides stale world marker")
    check(N.frame.shown,"missing native renderer falls back to existing public compass")
    s.active=nil;s.events.SUPER_TRACKING_CHANGED()
    check(not N.worldMarker.shown and not N.frame.shown,"ownership loss hides every own navigation display")
    scenarios=scenarios+1
end

do
    local N,PC,s=setup()
    nativeNavigation(s)
    PC.db.enableWaypoints=false
    PC.Quests={GetNavigationTarget=function()s.questReads=(s.questReads or 0)+1;return s.quest end}
    N:Initialize()
    s.quest={id=101,title="Owned quest"};s.callbacks.NAVIGATION_CHANGED()
    check(N.worldMarker.shown,"owned native quest appears independently of saved waypoint module")
    equal(N.worldTitle.text,"Owned quest","native quest title reaches world marker")
    equal(s.activeReads,0,"saved waypoint module remains inactive for native quest")
    equal(s.positions,0,"native quest marker requires no public player coordinate getter")
    s.inside=true;s.nativeDistance=35;N.driver.scripts.OnUpdate(N.driver,.16)
    check(not N.worldDistance.shown,"diamond distance label remains hidden")
    equal(s.positions,0,"instance marker never requests public map coordinates")
    PC.db.enableQuests=false
    local nativeReads,questReads=s.nativeReads,s.questReads
    N:Update()
    check(not N.worldMarker.shown and not N.frame.shown,"quest module switch hides native quest display")
    equal(s.questReads,questReads,"disabled quest display does not verify native quest")
    equal(s.nativeReads,nativeReads,"disabled quest display makes no engine queries")
    PC.db.enableQuests=true;s.quest=nil;s.callbacks.NAVIGATION_CHANGED()
    check(not N.worldMarker.shown,"foreign or stopped native quest is never adopted")
    scenarios=scenarios+1
end

do
    local N,PC,s=setup()
    nativeNavigation(s)
    s.active={id=1,mapID=37,x=.5,y=.4,label="Selected"};N:Initialize()
    for _,field in ipairs({"validScreen","navState","nativeDistance"})do
        local original=s[field];s[field]=SECRET;N:Update()
        if field~="nativeDistance"then check(not N.worldMarker.shown,"secret engine validity never positions a marker")
        else check(not N.worldDistance.shown,"diamond distance label remains hidden")end
        s[field]=original
    end
    for _,field in ipairs({"forbidden","secretFrame"})do
        s[field]=true;N:Update();check(not N.worldMarker.shown,"unsafe native anchor rejected: "..field);s[field]=false
    end
    s.protected=true;N:Update()
    check(N.worldMarker.shown,"anchoring own unprotected artwork does not modify a protected native anchor")
    s.protected=false
    s.navState=0;N:Update();check(N.worldMarker.shown,"Forever Invalid state may render verified public position and fresh distance")
    equal(N:GetWorldAnchor(false),nil,"Invalid state alone cannot prove an unverified goal")
    s.nativeDistance=SECRET;N:Update();check(not N.worldMarker.shown,"Invalid state without public distance is rejected")
    s.nativeDistance=120;s.validScreen=false;N:Update();check(not N.worldMarker.shown,"Invalid state without valid screen position is rejected")
    s.validScreen=true
    s.navState=3;N:Update();check(not N.worldMarker.shown,"disabled engine target rejected")
    s.navState=1;N:Update();check(N.worldMarker.shown,"normal public occluded target remains a valid marker")
    s.navFrame=nil;s.events.NAVIGATION_FRAME_DESTROYED()
    check(not N.worldMarker.shown,"destroyed native frame removes old anchor")
    equal(s.nativeWrites,0,"rejected engine states mutate no native frame")
    scenarios=scenarios+1
end

do
    local N,PC,s=setup()
    nativeNavigation(s)
    s.active={id=7,mapID=37,x=.5,y=.4,label="Saved"};N:Initialize()
    for _,key in ipairs({"quietView","showNavigation","enabled"})do
        PC.db[key]=key=="quietView"and true or false
        local reads=s.nativeReads;N:Update()
        check(not N.worldMarker.shown and not N.frame.shown,"optional display state hides both presentations: "..key)
        equal(s.nativeReads,reads,"hidden display reads no engine state: "..key)
        if key=="quietView"then PC.db[key]=false else PC.db[key]=true end
    end
    s.combat=true;local positionReads=s.positions;s.events.PLAYER_REGEN_DISABLED();N:Update()
    check(N.worldMarker.shown,"combat may retain an unprotected engine marker with ordinary public validity")
    equal(s.positions,positionReads,"combat pauses outdoor coordinate/compass measurement")
    check(not N.frame.shown,"combat does not show unmeasured compass")
    s.validScreen=SECRET;N:Update()
    check(not N.worldMarker.shown,"secret combat navigation validity hides own marker safely")
    s.validScreen=true
    s.combat=false;s.events.PLAYER_REGEN_ENABLED()
    check(N.worldMarker.shown,"combat end may display still-owned target")
    PC.db.autoAdvance=true;s.inside=true;s.nativeDistance=2;N:Update()
    equal(s.nextCalls,0,"native intermediate waypoint distance cannot auto-advance saved route")
    scenarios=scenarios+1
end

do
    local N,PC,s=setup()
    C_Texture={GetAtlasInfo=function(atlas)if atlas=="Waypoint-MapPin-Tracked"then return{}end end}
    N:Initialize()
    equal(N.worldIcon.atlas,"Waypoint-MapPin-Tracked","missing native navigation atlas uses verified map waypoint artwork")
    local source={id=0,mapID=37,x=.5,y=.4,label="Source",kind="vendor"}
    PC.db.enableWaypoints=false
    PC.Waypoints.PeekActive=function()return source end
    PC.Waypoints.IsEntryEnabled=function()return PC.db.enableProfessions~=false end
    s.active=source;N:Update()
    check(N.frame.shown,"source navigation remains available with saved destinations off")
    PC.db.enableProfessions=false;local reads=s.activeReads;N:Update()
    check(not N.frame.shown,"source display follows source module")
    equal(s.activeReads,reads,"disabled source module makes no native ownership reads")
    scenarios=scenarios+1
end

do
    local N,PC,s=setup()
    nativeNavigation(s)
    Enum.SuperTrackingType={Quest=0,UserWaypoint=1,MapPin=2}
    s.trackingKind,s.questID=0,314
    C_SuperTrack={
        GetHighestPrioritySuperTrackingType=function()return s.trackingKind end,
        GetSuperTrackedQuestID=function()return s.questID end,
        GetSuperTrackedItemName=function()return s.nativeName end,
        SetSuperTrackedQuestID=function()error("read-only display cannot select quest")end,
        SetSuperTrackedUserWaypoint=function()error("read-only display cannot start tracking")end,
    }
    C_QuestLog={GetTitleForQuestID=function(id)return "Native quest "..id end,
        AddQuestWatch=function()error("display cannot change quest watch list")end}
    N:Initialize()
    check(N.worldMarker.shown,"normal native quest tracking displays an in-world marker")
    equal(N.worldTitle.text,"Native quest 314","display follows actual selected native quest among watched quests")
    equal(N:GetTarget().readOnly,true,"foreign native goal remains a read-only display record")
    equal(s.active,nil,"native quest is not adopted as an owned waypoint")
    equal(s.positions,0,"native goal display extracts no player coordinates")
    s.questID=315;s.events.QUEST_WATCH_LIST_CHANGED()
    equal(N.worldTitle.text,"Native quest 315","watch update reflects native selected goal without choosing one")
    s.trackingKind=1;s.nativeName="Placed native waypoint";s.events.SUPER_TRACKING_CHANGED()
    equal(N.worldTitle.text,"Placed native waypoint","normal native map pin receives world display")
    equal(N:GetTarget().nativeKind,"waypoint","native user waypoint distinguished from quest")
    s.trackingKind=2;s.events.SUPER_TRACKING_CHANGED()
    check(not N.worldMarker.shown,"unrelated taxi/POI tracking is not adopted as user waypoint")
    s.trackingKind=SECRET;s.events.SUPER_TRACKING_CHANGED()
    check(not N.worldMarker.shown,"secret highest-priority native type is not compared")
    s.trackingKind=0;s.questID=SECRET;s.events.SUPER_TRACKING_CHANGED()
    check(not N.worldMarker.shown,"secret native quest ID is not read or formatted")
    s.questID=314;PC.db.enableQuests=false;s.events.SUPER_TRACKING_CHANGED()
    check(not N.worldMarker.shown,"normal native quest display follows optional quest module gate")
    equal(s.nativeWrites,0,"native user tracking presentation never mutates engine frame")
    scenarios=scenarios+1
end

do
    local N,PC,s=setup()
    nativeNavigation(s)
    s.active={id=0,mapID=37,x=.5,y=.4,label="Selected"}
    local art={shown=true,alpha=1,IsVisible=function(self)return self.shown end,
        GetEffectiveAlpha=function(self)return self.alpha end,GetTexture=function()return 1234 end}
    local stock={Icon=art,shown=true,alpha=1,IsForbidden=function()return false end,
        IsVisible=function(self)return self.shown end,GetEffectiveAlpha=function(self)return self.alpha end,
        Hide=function()error("own addon must not hide stock navigation")end,
        SetAlpha=function()error("own addon must not change stock navigation alpha")end}
    SuperTrackedFrame=stock
    N:Initialize()
    check(not N.worldMarker.shown and N.frame.shown,"visible stock world HUD leaves the separately enabled compass available")
    equal(s.nativeReads,0,"yielding to stock needs no engine positioning queries")
    check(N.driver.shown,"read-only visibility polling continues while own marker yields")
    stock.shown=false;N.driver.scripts.OnUpdate(N.driver,.16)
    check(N.worldMarker.shown,"hidden stock HUD permits engine-anchored fallback")
    stock.shown=true;N.driver.scripts.OnUpdate(N.driver,.16)
    check(not N.worldMarker.shown,"stock returning removes duplicate own marker")
    art.shown=false;N:Update()
    check(N.worldMarker.shown,"shown stock parent with hidden icon is not a visible marker")
    art.shown=true;art.alpha=0;N:Update()
    check(N.worldMarker.shown,"transparent stock artwork does not suppress useful fallback")
    art.alpha=1
    stock.alpha=0;N.driver.scripts.OnUpdate(N.driver,.16)
    check(N.worldMarker.shown,"fully transparent stock HUD permits own fallback")
    stock.shown=false
    InGameNavigationFrame=s.navFrame
    s.navFrame.IsVisible=function()return true end
    N:Update()
    check(N.worldMarker.shown,"engine anchor alone is not mistaken for a visible visual HUD")
    s.navFrame.Icon=art;N:Update()
    check(not N.worldMarker.shown,"alternate native HUD with visible artwork receives priority")
    InGameNavigationFrame=nil
    for _,name in ipairs({"WUIWaypointFrame","WUIPinpointFrame","WUINavigatorFrame"})do
        local frame={IsVisible=function()return true end,IsForbidden=function()return false end}
        _G[name]=frame;N:Update()
        check(N.worldMarker.shown,"empty shown external parent is not mistaken for artwork: "..name)
        if name=="WUIWaypointFrame"then frame.ContextIcon={ImageTexture=art}
        elseif name=="WUIPinpointFrame"then frame.Background={ContextIcon={ImageTexture=art}}
        else frame.ArrowTexture=art end
        N:Update();check(not N.worldMarker.shown,"visible Waypoint UI artwork is not covered: "..name)
        _G[name]=nil
    end
    s.active.id=3;s.active.y=.495;PC.db.autoAdvance=true;stock.shown=true;stock.alpha=1;N:Update()
    equal(s.nextCalls,1,"preferring stock HUD preserves deliberate opt-in saved route progression")
    equal(s.nativeWrites,0,"stock and external HUDs were never altered")
    scenarios=scenarios+1
end

local function engineSetting(N,s,initial,options)
    options=options or{}
    s.cvarBase,s.tempValue=initial or"0",nil
    s.cvarReads,s.tempCalls,s.removeCalls,s.persistentCalls=0,0,0,0
    s.notifications={}
    local function current()return s.tempValue or s.cvarBase end
    local function notify()
        local value=current()
        if options.async then s.notifications[#s.notifications+1]=value
        elseif s.events.CVAR_UPDATE then s.events.CVAR_UPDATE("CVAR_UPDATE","showInGameNavigation",value)end
    end
    C_CVar={
        GetCVar=function(name)
            equal(name,"showInGameNavigation","only requested engine setting is read")
            s.cvarReads=s.cvarReads+1
            return s.secretCvar and SECRET or current()
        end,
        GetCVarInfo=function(name)
            equal(name,"showInGameNavigation","only requested CVar metadata read")
            s.cvarReads=s.cvarReads+1
            if options.missing then return nil end
            return current(),"0",false,false,options.locked or false,options.secure or false,options.readOnly or false
        end,
        SetTempCVar=function(name,value)
            equal(name,"showInGameNavigation","only public engine navigation is temporarily enabled")
            equal(value,"1","bootstrap never writes other engine values")
            s.tempCalls=s.tempCalls+1
            if options.reject then return false end
            s.tempValue=value;notify()
            if s.foreignDuring then local callback=s.foreignDuring;s.foreignDuring=nil;callback()end
            if s.events.NAVIGATION_FRAME_CREATED then s.events.NAVIGATION_FRAME_CREATED()end
            if options.rejectAfter then return false end
        end,
        RemoveTempCVar=function(...)
            equal(select("#",...),1,"documented temporary-removal API receives only the CVar name")
            equal((...),"showInGameNavigation","cleanup removes only own engine override")
            s.removeCalls=s.removeCalls+1;s.tempValue=nil;notify()
        end,
        SetCVar=function(name,value)
            equal(name,"showInGameNavigation","test external choice uses exact engine setting")
            s.persistentCalls=s.persistentCalls+1;s.cvarBase=tostring(value);notify();return true
        end,
        RegisterCVar=function()error("missing native setting must never be re-registered")end,
    }
    SetCVar=function(...)return C_CVar.SetCVar(...)end
    hooksecurefunc=function(api,name,callback)
        local original=api[name]
        api[name]=function(...)local result=original(...);callback(...);return result end
    end
    local originalValid,originalFrame=C_Navigation.HasValidScreenPosition,C_Navigation.GetFrame
    C_Navigation.HasValidScreenPosition=function()return current()=="1"and originalValid()end
    C_Navigation.GetFrame=function()if current()=="1"then return originalFrame()end end
    if options.stock then
        local artwork={IsVisible=function()return current()=="1"end,GetEffectiveAlpha=function()return 1 end,GetTexture=function()return 1234 end}
        SuperTrackedFrame={Icon=artwork,IsVisible=function()return current()=="1"end,GetEffectiveAlpha=function()return 1 end}
    end
    return current
end

do
    local N,PC,s=setup()
    nativeNavigation(s)
    local current=engineSetting(N,s,"0",{stock=true})
    N:Initialize()
    equal(s.cvarReads,0,"no applicable target means no engine-setting inspection")
    equal(s.tempCalls,0,"login without target never enables engine navigation")
    s.active={id=0,mapID=37,x=.5,y=.4,label="Selected"};s.callbacks.WAYPOINTS_CHANGED()
    equal(current(),"1","selected target can temporarily enable registered engine navigation")
    equal(s.cvarBase,"0","temporary bootstrap leaves saved value intact")
    equal(s.persistentCalls,0,"bootstrap never calls persistent SetCVar")
    equal(s.tempCalls,1,"bootstrap enables engine only once")
    check(N.engineOwned~=nil,"successful temporary override has session ownership")
    check(not N.worldMarker.shown and N.frame.shown,"newly visible stock world HUD receives priority while independent compass stays")
    for _=1,4 do N:Update()end
    equal(s.tempCalls,1,"ordinary updates do not rewrite engine setting")
    PC.db.showNavigation=false;s.callbacks.SETTINGS_CHANGED("showNavigation",false)
    equal(current(),"0","feature off removes only own temporary engine override")
    equal(s.removeCalls,1,"own override removed once")
    equal(s.cvarBase,"0","feature cleanup preserves original saved setting")
    equal(N.engineOwned,nil,"successful cleanup releases temporary ownership")
    scenarios=scenarios+1
end

do
    local N,PC,s=setup()
    nativeNavigation(s)
    local current=engineSetting(N,s,"1")
    s.active={id=0,mapID=37,x=.5,y=.4,label="Already active"};N:Initialize()
    equal(s.tempCalls,0,"existing engine-enabled preference is untouched")
    equal(N.engineOwned,nil,"already enabled native setting is never adopted")
    PC.db.showNavigation=false;s.callbacks.SETTINGS_CHANGED("showNavigation",false)
    equal(current(),"1","feature off preserves existing enabled native preference")
    equal(s.removeCalls,0,"unowned preference is never removed")
    equal(s.persistentCalls,0,"existing preference is never rewritten")
    scenarios=scenarios+1
end

do
    local N,PC,s=setup()
    nativeNavigation(s)
    local current=engineSetting(N,s,"0")
    s.active={id=0,mapID=37,x=.5,y=.4,label="Owned"};N:Initialize()
    C_CVar.SetCVar("showInGameNavigation","1")
    equal(current(),"1","same-value foreign normal choice remains enabled")
    equal(s.tempValue,nil,"foreign normal choice releases our temporary layer")
    equal(N.engineOwned,nil,"same-value foreign choice is not retained as ours")
    SetCVar("showInGameNavigation","0")
    equal(current(),"0","later external off is not masked by leaked own override")
    local writes=s.tempCalls
    for _=1,4 do N:Update()end
    equal(s.tempCalls,writes,"external manual off is never fought on update")
    check(not N.worldMarker.shown,"external manual off also suppresses own world artwork")
    s.events.PLAYER_LOGOUT()
    equal(current(),"0","logout does not overwrite foreign off")
    equal(s.persistentCalls,2,"only the two test external choices used persistent setter")
    scenarios=scenarios+1
end

do
    local N,PC,s=setup()
    nativeNavigation(s)
    local current=engineSetting(N,s,"0")
    s.active={id=0,mapID=37,x=.5,y=.4,label="Owned"};N:Initialize()
    C_CVar.SetTempCVar("showInGameNavigation","1")
    equal(N.engineOwned,nil,"same-value foreign temporary setter releases ownership")
    local removes=s.removeCalls
    PC.db.showNavigation=false;s.callbacks.SETTINGS_CHANGED("showNavigation",false)
    equal(s.removeCalls,removes,"feature off never removes a foreign temporary override")
    equal(current(),"1","foreign temporary choice remains intact")
    equal(s.cvarBase,"0","foreign temporary choice remains nonpersistent")
    scenarios=scenarios+1
end

do
    local N,PC,s=setup()
    nativeNavigation(s)
    local current=engineSetting(N,s,"0",{async=true})
    s.active={id=0,mapID=37,x=.5,y=.4,label="First"};N:Initialize()
    s.active=nil;N:Update()
    equal(current(),"0","target completion removes own override")
    for _,value in ipairs(s.notifications)do s.events.CVAR_UPDATE("CVAR_UPDATE","showInGameNavigation",value)end
    equal(N.engineOptedOut,nil,"delayed own notifications are not mistaken for external opt-out")
    s.active={id=0,mapID=37,x=.4,y=.5,label="Second"};N:Update()
    equal(current(),"1","later explicit target can reuse temporary engine bootstrap")
    s.events.PLAYER_LOGOUT()
    equal(current(),"0","logout removes still-owned temporary override")
    equal(s.cvarBase,"0","logout leaves saved preference unchanged")
    scenarios=scenarios+1
end

for _,flag in ipairs({"missing","locked","secure","readOnly","reject","rejectAfter"})do
    local N,PC,s=setup()
    nativeNavigation(s)
    local current=engineSetting(N,s,"0",{[flag]=true})
    s.active={id=0,mapID=37,x=.5,y=.4,label="Requested"};N:Initialize()
    local attempts=s.tempCalls
    for _=1,3 do N:Update()end
    equal(s.tempCalls,attempts,"unsupported/rejected bootstrap is not polled with writes: "..flag)
    equal(current(),"0","unsupported/rejected bootstrap preserves previous preference: "..flag)
    equal(s.cvarBase,"0","unsupported engine setting is never persisted: "..flag)
    equal(s.persistentCalls,0,"no persistent fallback for unsupported engine setting: "..flag)
    scenarios=scenarios+1
end

do
    local N,PC,s=setup()
    nativeNavigation(s)
    local current=engineSetting(N,s,"0")
    s.foreignDuring=function()C_CVar.SetCVar("showInGameNavigation","0")end
    s.active={id=0,mapID=37,x=.5,y=.4,label="Interrupted"};N:Initialize()
    equal(current(),"0","external off during bootstrap wins")
    equal(N.engineOwned,nil,"interrupted bootstrap never claims external setting")
    local writes=s.tempCalls;N:Update()
    equal(s.tempCalls,writes,"interrupted bootstrap is not resumed automatically")
    scenarios=scenarios+1
end

do
    local N,PC,s=setup()
    nativeNavigation(s)
    -- Build 71037 has no registered CVar but keeps public engine coordinates.
    C_CVar={GetCVarInfo=function()return nil end,GetCVar=function()return nil end,
        SetTempCVar=function()error("missing CVar cannot be forced")end,RemoveTempCVar=function()error("nothing owned")end,
        RegisterCVar=function()error("removed CVar cannot be resurrected")end}
    s.navState=0;s.active={id=0,mapID=37,x=.5,y=.4,label="Modern Forever"};N:Initialize()
    check(N.worldMarker.shown,"modern Forever Invalid state renders verified public native position without removed CVar")
    equal(N.engineOwned,nil,"removed CVar has no ownership")
    check(not N.worldDistance.shown,"diamond distance label remains hidden")
    s.validScreen=false;N:Update()
    check(not N.worldMarker.shown,"missing modern native position still hides stale world marker")
    scenarios=scenarios+1
end

do
    local N,PC,s=setup()
    nativeNavigation(s)
    PC.db.showWorldMarker,PC.db.showDirectionArrow=true,true
    s.active={id=0,mapID=37,x=.5,y=.4,label="Both displays"};N:Initialize()
    check(N.worldMarker.shown and N.frame.shown,"world diamond and compass may be shown together")
    check(N.arrow.shown,"independent compass has public outdoor direction")
    equal(N.detail.text,"100 yd","compass distance is to its public map destination")
    check(not N.worldDistance.shown,"diamond distance label remains hidden")
    local positionReads=s.positions
    PC.db.showDirectionArrow=false;N:ApplySettings()
    check(N.worldMarker.shown and not N.frame.shown,"world-only choice does not show compass fallback")
    equal(s.positions,positionReads,"world-only view does not query outdoor geometry")
    PC.db.showWorldMarker=false;PC.db.showDirectionArrow=true
    local nativeReads=s.nativeReads;N:ApplySettings()
    check(not N.worldMarker.shown and N.frame.shown,"arrow-only choice hides own world diamond")
    check(N.arrow.shown,"arrow-only direction remains useful without engine positioning")
    equal(s.nativeReads,nativeReads,"public map compass does not read unused engine positioning")
    PC.db.showDirectionArrow=false
    local activeReads=s.activeReads;positionReads=s.positions;nativeReads=s.nativeReads
    N:Update()
    check(not N.worldMarker.shown and not N.frame.shown and not N.driver.shown,"neither display means no polling driver")
    equal(s.activeReads,activeReads,"neither display does not inspect native target ownership")
    equal(s.positions,positionReads,"neither display reads no player coordinates")
    equal(s.nativeReads,nativeReads,"neither display reads no engine position")
    PC.db.showDirectionArrow=true;PC.db.showWorldMarker=true;N:ApplySettings()
    check(N.worldMarker.shown and N.frame.shown,"both independent choices restore without target changes")
    scenarios=scenarios+1
end

do
    local N,PC,s=setup()
    nativeNavigation(s)
    s.active={id=0,mapID=37,x=.4,y=.5,label="Legacy target"}
    PC.db.showWorldMarker=false;PC.db.showDirectionArrow=true
    local current=engineSetting(N,s,"0",{stock=true})
    N:Initialize()
    check(N.frame.shown and N.arrow.shown,"arrow-only works while native world navigation is disabled")
    equal(current(),"0","arrow-only leaves engine navigation preference untouched")
    equal(s.tempCalls,0,"arrow-only never bootstraps world-marker CVar")
    equal(s.cvarReads,0,"arrow-only needs no engine-setting inspection")
    PC.db.showWorldMarker=true;s.callbacks.SETTINGS_CHANGED("showWorldMarker",true)
    equal(current(),"1","world option may bootstrap its own needed engine setting")
    equal(s.tempCalls,1,"world option bootstraps once")
    check(N.frame.shown and not N.worldMarker.shown,"stock world diamond and own compass coexist")
    PC.db.showWorldMarker=false;s.callbacks.SETTINGS_CHANGED("showWorldMarker",false)
    equal(current(),"0","world off releases only its own temporary override")
    check(N.frame.shown and N.arrow.shown,"world cleanup does not turn compass off")
    equal(s.persistentCalls,0,"independent display choices use no persistent CVar writes")
    scenarios=scenarios+1
end

do
    local N,PC,s=setup()
    nativeNavigation(s)
    PC.db.showWorldMarker=false;PC.db.showDirectionArrow=true;PC.db.enableWaypoints=false
    Enum.SuperTrackingType={Quest=0,UserWaypoint=1,MapPin=2}
    s.questID=414
    C_SuperTrack={GetHighestPrioritySuperTrackingType=function()return 0 end,
        GetSuperTrackedQuestID=function()return s.questID end,
        SetSuperTrackedQuestID=function()error("read-only compass cannot select quests")end}
    C_QuestLog={GetTitleForQuestID=function(id)return "Native quest "..id end,
        GetNextWaypointForMap=function(questID,mapID)
            equal(questID,s.questID,"compass asks for the actual selected quest")
            equal(mapID,37,"quest next step is requested on actual outdoor player map")
            s.nextPointReads=(s.nextPointReads or 0)+1
            if questID==414 then return .5,.4 end
            return .4,.5
        end}
    C_Navigation.GetNextWaypointForMap=function()error("exact quest adapter must not fall back to an unrelated current waypoint")end
    N:Initialize()
    check(N.frame.shown and N.arrow.shown,"native tracked quest has an independently enabled compass")
    near(N.arrow.rotation,0,"quest next-step coordinate yields correct north direction")
    equal(N.detail.text,"100 yd","compass measures public next route handoff")
    equal(N:GetTarget().questID,414,"display record retains exact quest identity")
    equal(s.nativeReads,0,"quest compass needs no engine HUD frame or positioning state")
    equal(s.activeReads,0,"disabled saved destinations remain idle")
    s.questID=415;s.events.SUPER_TRACKING_CHANGED()
    near(N.arrow.rotation,math.pi/2,"quest selection change refreshes direction instead of retaining old heading")
    equal(N.title.text,"Native quest 415","compass follows currently selected quest without owning it")
    equal(s.active,nil,"foreign quest display never becomes saved navigation")
    scenarios=scenarios+1
end

do
    local N,PC,s=setup()
    nativeNavigation(s)
    PC.db.showWorldMarker=false;PC.db.showDirectionArrow=true
    Enum.SuperTrackingType={Quest=0,UserWaypoint=1,MapPin=2}
    C_SuperTrack={GetHighestPrioritySuperTrackingType=function()return 1 end,
        GetSuperTrackedItemName=function()return "Native map pin"end,
        SetSuperTrackedUserWaypoint=function()error("read-only compass cannot start tracking")end}
    C_Map.GetUserWaypoint=function()return{uiMapID=37,position={GetXY=function()return s.targetX or .6,.5 end}}end
    C_Map.SetUserWaypoint=function()error("read-only compass cannot set map pin")end
    C_Navigation.GetNextWaypointForMap=function()error("native user point is directly identified")end
    N:Initialize()
    check(N.frame.shown and N.arrow.shown,"external native map point gets a public compass")
    near(N.arrow.rotation,-math.pi/2,"foreign user-point geometry points east")
    equal(s.nativeReads,0,"public user point needs no engine screen coordinates")
    equal(s.active,nil,"external native map point has no acquired ownership")
    s.targetX=SECRET;N:Update()
    check(not N.arrow.shown,"secret native point cannot leave a stale compass heading")
    equal(N.detail.text,"120 yd","fresh public engine distance may remain without an invented direction")
    C_Map.GetUserWaypoint=function()error("unavailable")end
    s.nativeDistance=SECRET;N:Update()
    check(not N.arrow.shown,"failed native point lookup keeps arrow hidden")
    equal(N.detail.text,"","missing geometry and distance are explained")
    s.nativeDistance=120;s.navState=0;s.validScreen=false;N:Update()
    equal(N.detail.text,"","Invalid engine state without fresh screen validity cannot display a stale distance")
    s.validScreen=true;N:Update()
    equal(N.detail.text,"120 yd","verified modern Invalid state may retain public distance without direction")
    check(not N.arrow.shown,"distance-only Invalid fallback still invents no heading")
    s.navState=3;N:Update()
    equal(N.detail.text,"","disabled engine state never supplies compass distance")
    scenarios=scenarios+1
end

do
    local N,PC,s=setup()
    nativeNavigation(s)
    PC.db.showWorldMarker=false;PC.db.showDirectionArrow=true
    PC.Quests={GetNavigationTarget=function()return{id=101,title="Owned native quest"}end}
    C_QuestLog={GetNextWaypointForMap=function(id,mapID)
        s.questCoordinateReads=(s.questCoordinateReads or 0)+1
        equal(id,101,"owned quest adapter uses authoritative quest ID")
        return s.nextX,s.nextY
    end}
    s.nextX,s.nextY=.5,.4;N:Initialize()
    check(N.arrow.shown,"owned native quest can render public next-step direction")
    for _,point in ipairs({{SECRET,.4},{.2,SECRET},{1.1,.4},{.2,-.1},{0/0,.4},{.2,math.huge}})do
        s.nextX,s.nextY=point[1],point[2];N:Update()
        check(not N.arrow.shown,"invalid next step removes previous heading")
    end
    local positions,reads=s.positions,s.questCoordinateReads
    s.inside=true;N:Update()
    equal(s.positions,positions,"instance compass does not read outdoor player position")
    equal(s.questCoordinateReads,reads,"instance compass does not request inferred instance coordinates")
    check(not N.arrow.shown,"instance has no synthetic heading")
    s.inside=false;s.combat=true;N:Update()
    check(not N.frame.shown,"outdoor compass still pauses in combat")
    equal(s.questCoordinateReads,reads,"combat does not request quest coordinates")
    scenarios=scenarios+1
end

do
    local N,PC,s=setup()
    nativeNavigation(s)
    PC.db.showWorldMarker=true;PC.db.showDirectionArrow=false
    PC.Quests={GetNavigationTarget=function()return{id=101,title="World only"}end}
    C_QuestLog={GetNextWaypointForMap=function()error("world-only display must not request compass coordinates")end}
    N:Initialize()
    check(N.worldMarker.shown and not N.frame.shown,"world-only quest display follows chosen presentation")
    equal(s.positions,0,"world-only quest does not read player coordinates")
    equal(s.worldReads,0,"world-only quest performs no compass projection")
    check(not N.arrow.shown,"world-only choice disables separate direction artwork")
    s.navState=0;s.nativeDistance=SECRET;N:Update()
    check(not N.worldMarker.shown,"world-only Invalid case still needs fresh public distance")
    check(not N.frame.shown,"invalid world-only marker never forces a compass fallback")
    scenarios=scenarios+1
end

do
    local N,PC,s=setup()
    nativeNavigation(s)
    PC.db.showWorldMarker=false;PC.db.showDirectionArrow=true
    PC.Quests={GetNavigationTarget=function()return{id=101,title="Generic public route"}end}
    C_Navigation.GetNextWaypointForMap=function(mapID)
        equal(mapID,37,"generic route getter receives only actual public map")
        return .4,.5,"Route handoff"
    end
    N:Initialize()
    check(N.arrow.shown,"documented generic next-waypoint API supports quest compass when exact getter is absent")
    near(N.arrow.rotation,math.pi/2,"generic public route can point west")
    C_QuestLog={GetNextWaypointForMap=function()return SECRET,.5 end}
    C_Navigation.GetNextWaypointForMap=function()error("restricted exact quest result must not be replaced with generic guess")end
    N:Update()
    check(not N.arrow.shown,"secret exact quest result never falls back to generic route")
    scenarios=scenarios+1
end

do
    local N,PC,s=setup()
    nativeNavigation(s)
    local current=engineSetting(N,s,"0")
    s.active={id=0,mapID=37,x=.5,y=.4,label="Independent after manual world off"};N:Initialize()
    C_CVar.SetCVar("showInGameNavigation","0")
    N:Update()
    check(not N.worldMarker.shown,"external world opt-out remains respected")
    check(N.frame.shown and N.arrow.shown,"external world opt-out does not suppress an explicitly enabled public compass")
    equal(N.detail.text,"100 yd","independent compass still uses public outdoor geometry")
    equal(current(),"0","independent compass never fights external world preference")
    scenarios=scenarios+1
end

do
    local N,PC,s=setup()
    s.active={id=1,mapID=37,x=.5,y=.4,label="Visible native compass"}
    C_Texture={GetAtlasInfo=function(atlas)
        equal(atlas,"Navigation-Tracked-Arrow","compass asks for the native up-pointing arrow atlas")
        return{width=70,height=35}
    end}
    N:Initialize()
    check(N.arrow.shown and N.frame.shown,"public direction has visible two-dimensional arrow artwork")
    equal(N.arrow.atlas,"Navigation-Tracked-Arrow","compass uses native navigation arrow rather than a minimap model path")
    equal(N.arrow.texture,nil,"compass never assigns the invalid MinimapArrow texture path")
    near(N.arrow.width,42,"unsupported original artwork keeps the prior native fallback size")
    near(N.arrow.height,21,"fallback keeps the native atlas aspect ratio")
    equal(N.arrow.blend,"BLEND","native fallback retains alpha blending")
    equal(N.arrowOutlines,nil,"approved presentation has no newly designed outline")
    near(N.arrow.rotation,0,"native arrow points up for a north-facing player with target north")
    s.facing=math.pi/2;N:Update()
    near(N.arrow.rotation,-math.pi/2,"turning west moves a north target to the player's right")
    equal(N.detail.text,"100 yd","native arrow retains the matching distance")
    scenarios=scenarios+1
end

do
    local N,PC,s=setup()
    s.active={id=1,mapID=37,x=.5,y=.4,label="Missing native art"}
    C_Texture={GetAtlasInfo=function()return nil end}
    N:Initialize()
    check(not N.arrow.shown,"missing atlas does not pretend an empty texture is a visible arrow")
    equal(N.arrow.texture,nil,"missing atlas does not fall back to an unsupported model resource")
    equal(N.detail.text,"100 yd","missing client artwork does not discard public distance")
    scenarios=scenarios+1
end

do
    local N,PC,s=setup()
    nativeNavigation(s)
    PC.db.showWorldMarker=false;PC.db.showDirectionArrow=true
    PC.Quests={GetNavigationTarget=function()return{id=101,title="Quest in another zone"}end}
    C_QuestLog={GetNextWaypointForMap=function(id,mapID)
        equal(id,101,"city lookup retains selected quest identity")
        equal(mapID,37,"first route lookup uses player's current city map")
        return nil,nil
    end,GetNextWaypoint=function(id)
        equal(id,101,"cross-zone fallback asks for exactly the selected quest")
        s.globalQuestReads=(s.globalQuestReads or 0)+1
        return 47,.5,.5
    end}
    C_Navigation.GetNextWaypointForMap=function()error("exact-quest fallback never selects unrelated generic route")end
    N:Initialize()
    check(N.frame.shown and N.arrow.shown,"quest outside the city has both direction artwork and distance")
    near(N.arrow.rotation,0,"same-world cross-zone quest points north using public map geometry")
    equal(N.detail.text,"2000 yd","cross-zone compass uses the exact next waypoint's distance")
    equal(s.globalQuestReads,1,"global quest waypoint is read only when current-map route is absent")
    C_QuestLog.GetNextWaypointForMap=function()return .4,.5 end
    N:Update()
    equal(s.globalQuestReads,1,"a known local handoff wins over a distant quest waypoint")
    near(N.arrow.rotation,math.pi/2,"local handoff updates direction without an old cross-zone heading")
    C_QuestLog.GetNextWaypointForMap=function()return SECRET,.5 end
    N:Update()
    check(not N.arrow.shown,"restricted current-map route cannot be bypassed through global lookup")
    equal(s.globalQuestReads,1,"restricted result performs no alternative coordinate lookup")
    C_QuestLog.GetNextWaypointForMap=function()return nil,nil end
    C_QuestLog.GetNextWaypoint=function()return 99,.5,.5 end
    N:Update()
    check(not N.arrow.shown,"waypoint on another world cannot produce a false bearing")
    equal(N.detail.text,"","a known foreign-continent target suppresses native yard fallback")
    scenarios=scenarios+1
end

do
    local N,PC,s=setup()
    nativeNavigation(s)
    PC.db.showWorldMarker=false;PC.db.showDirectionArrow=true
    PC.Quests={GetNavigationTarget=function()return{id=101,title="Route on enclosing map"}end}
    C_Map.GetMapInfo=function(mapID)
        s.parentReads=(s.parentReads or 0)+1
        return{parentMapID=mapID==37 and 47 or 37}
    end
    C_QuestLog={GetNextWaypointForMap=function(id,mapID)
        equal(id,101,"parent map lookup retains exact quest identity")
        if mapID==47 then return .4,.5 end
    end,GetNextWaypoint=function()return nil,nil,nil end}
    N:Initialize()
    check(N.arrow.shown,"public quest route on an enclosing map has a visible compass")
    check(N.arrow.rotation>0 and N.arrow.rotation<math.pi/2,"parent-map coordinate is transformed before deriving direction")
    equal(s.parentReads,1,"parent route stops at the first valid exact-quest handoff")
    C_QuestLog.GetNextWaypointForMap=function()return nil,nil end
    local reads=s.parentReads;N:Update()
    equal(s.parentReads-reads,2,"cyclic public map hierarchy is bounded")
    check(not N.arrow.shown,"missing route on bounded parent chain removes previous heading")
    scenarios=scenarios+1
end

do
    local N,PC,s=setup()
    s.active={id=1,mapID=37,x=.5,y=.4,label="Plain native vectors"}
    C_Map.GetWorldPosFromMapPos=function(mapID,point)
        local x,y=point:GetXY()
        return 1,{x=(.5-y)*1000,y=(.5-x)*1000}
    end
    N:Initialize()
    check(N.arrow.shown,"documented plain vector2 world payload produces visible direction")
    near(N.arrow.rotation,0,"plain world vector points north")
    equal(N.detail.text,"100 yd","plain world vector preserves public distance")
    equal(N:GetDebugState().status,"ready","diagnostic confirms actual compass geometry")
    C_Map.GetWorldPosFromMapPos=function()return 1,{x=SECRET,y=0,GetXY=function()error("restricted field cannot be replaced")end}end
    N:Update()
    check(not N.arrow.shown,"restricted vector fields do not fall through to another accessor")
    equal(N:GetDebugState().geometry,"world-vector-unavailable","diagnostic explains rejected world vector")
    scenarios=scenarios+1
end

do
    local N,PC,s=setup()
    nativeNavigation(s)
    Enum.SuperTrackingType={Quest=0,UserWaypoint=1}
    C_SuperTrack={GetHighestPrioritySuperTrackingType=function()return 1 end,
        GetSuperTrackedItemName=function()return "Plain native waypoint"end}
    C_Map.GetUserWaypoint=function()return{uiMapID=37,position={x=.6,y=.5}}end
    N:Initialize()
    check(N.arrow.shown,"plain user-waypoint coordinate payload produces visible direction")
    near(N.arrow.rotation,-math.pi/2,"plain native waypoint correctly points east")
    equal(N:GetDebugState().point,"user-waypoint","diagnostic names direct public user-point source")
    scenarios=scenarios+1
end

do
    local N,PC,s=setup()
    nativeNavigation(s)
    PC.Quests={GetNavigationTarget=function()return{id=101,title="Objective with no route handoff"}end}
    C_QuestLog={GetNextWaypointForMap=function()return nil,nil end,GetNextWaypoint=function()return nil,nil,nil end,
        GetQuestsOnMap=function(mapID)
            equal(mapID,37,"ordinary quest POI queried on player's current map")
            return{{questID=999,x=.7,y=.5},{questID=101,x=.5,y=.4}}
        end}
    N:Initialize()
    check(N.worldMarker.shown and N.arrow.shown,"public native quest POI supplies arrow alongside confirmed live diamond")
    equal(N.detail.text,"100 yd","quest POI direction uses its public position")
    near(N.arrow.rotation,0,"exact tracked quest POI points north instead of first other quest")
    equal(N:GetDebugState().point,"quest-poi","diagnostic identifies actual quest POI fallback")
    C_QuestLog.GetQuestsOnMap=function()return{{questID=999,x=.5,y=.4}}end
    N:Update()
    check(not N.arrow.shown,"another quest's POI cannot keep stale direction")
    equal(N.detail.text,"120 yd","native distance can remain without an invented quest direction")
    C_QuestLog.GetQuestsOnMap=function()return{{questID=101,x=.5,y=.4},{questID=101,x=.7,y=.5}}end
    N:Update()
    check(not N.arrow.shown,"multiple distinct same-quest POIs are not arbitrarily selected")
    equal(N:GetDebugState().point,"quest-poi-ambiguous","diagnostic reports ambiguous target instead of guessing")
    scenarios=scenarios+1
end

do
    local N,PC,s=setup()
    nativeNavigation(s)
    local targetMap=47
    local candidateReads=0
    PC.Quests={GetNavigationTarget=function()return{id=101,title="Remote objective"}end,
        GetDestinations=function(_,questID)
            candidateReads=candidateReads+1
            equal(questID,101,"candidate map lookup uses exact tracked quest")
            return{{questID=101,mapID=99,x=.1,y=.1},{questID=999,mapID=123,x=.5,y=.5}}
        end}
    GetQuestUiMapID=function(id)equal(id,101,"native quest-map helper uses exact quest ID");return targetMap end
    C_QuestLog={GetNextWaypointForMap=function()return nil,nil end,GetNextWaypoint=function()return nil,nil,nil end,
        GetQuestsOnMap=function(mapID)
            if mapID==47 then return{{questID=101,x=.5,y=.5}}end
            return{}
        end}
    N:Initialize()
    check(N.arrow.shown,"native quest target map supplies remote objective direction without route waypoint")
    near(N.arrow.rotation,0,"remote objective uses same-world coordinate conversion")
    equal(N.detail.text,"2000 yd","remote native POI yields measured compass distance")
    equal(candidateReads,1,"stage-aware candidate maps inspected once")
    for i=1,10 do N:Update()end
    equal(candidateReads,1,"movement updates do not rescan quest database")
    GetQuestUiMapID=function()return SECRET end
    N:InvalidateDirectionCache();N:Update()
    check(not N.arrow.shown,"restricted quest-map helper cannot be replaced by reference candidates")
    equal(candidateReads,1,"restricted quest-map response blocks alternative catalogue lookup")
    equal(N:GetDebugState().point,"quest-map-unavailable","restricted quest-map reason stays a safe fixed string")
    scenarios=scenarios+1
end

do
    local N,PC,s=setup()
    nativeNavigation(s)
    local mapReads,poiReads=0,0
    s.clock=0
    GetTime=function()return s.clock end
    PC.Quests={GetNavigationTarget=function()return{id=101,title="Stage-aware map fallback"}end,
        GetDestinations=function()
            mapReads=mapReads+1
            return{{questID=101,mapID=47,x=.1,y=.1}}
        end}
    C_QuestLog={GetQuestsOnMap=function(mapID)
        poiReads=poiReads+1
        if mapID==47 then return{{questID=101,x=.5,y=.5}}end
        return{}
    end}
    N:Initialize()
    check(N.arrow.shown,"stage-aware exact quest map can discover its current native POI")
    equal(N.detail.text,"2000 yd","catalogue coordinates are not used as current quest coordinates")
    local reads=poiReads
    for i=1,10 do N:Update()end
    equal(poiReads,reads,"native quest POIs are not scanned every animation update")
    equal(mapReads,1,"candidate map database lookup stays cached")
    s.events.QUEST_POI_UPDATE()
    check(poiReads>reads,"native POI changes invalidate the short display cache")
    equal(mapReads,2,"POI changes refresh stage-aware map candidates")
    C_QuestLog.GetQuestsOnMap=function()return SECRET end
    s.clock=1;N:Update()
    check(not N.arrow.shown,"restricted native POI list does not fall back to static coordinates")
    equal(N:GetDebugState().status,"quest-poi-unavailable","missing direction remains diagnosable without secret output")
    scenarios=scenarios+1
end

do
    local N,PC,s=setup()
    local originalAtan2=math.atan2
    math.atan2=nil
    for _,fixture in ipairs({{x=.5,y=.4,angle=0},{x=.4,y=.5,angle=math.pi/2},
        {x=.6,y=.5,angle=-math.pi/2},{x=.5,y=.6,angle=-math.pi}})do
        local distance,angle=N:Measure({mapID=37,x=fixture.x,y=fixture.y})
        near(distance,100,"public vector distance survives missing atan2")
        near(angle,fixture.angle,"quadrant formula preserves actual public compass direction")
    end
    s.facing=math.pi/2
    local _,angle=N:Measure({mapID=37,x=.4,y=.5})
    near(angle,0,"quadrant fallback accounts for actual player facing")
    math.atan2=originalAtan2
    scenarios=scenarios+1
end

do
    local N,PC,s=setup()
    s.active={id=1,mapID=37,x=.5,y=.4,label="Sharp native arrow"}
    s.textureMethods.GetTextureFileID=function(self)
        return self.texture=="Interface\\Vehicles\\Arrow" and 12345 or 0
    end
    C_Texture={GetAtlasInfo=function(atlas)if atlas~="Navigation-Tracked-Arrow" then return{} end end}
    N:Initialize()
    check(N.arrow.shown,"verified high-resolution native arrow is visible")
    equal(N.arrowArtwork,"native-high-resolution","verified client resource remains a fallback when the alpha atlas is absent")
    equal(N.arrow.texture,"Interface\\Vehicles\\Arrow","arrow uses installed Blizzard resource only")
    equal(N.arrow.filter,"TRILINEAR","native art has smooth filtering")
    equal(N.arrow.wrapH,"CLAMPTOBLACKADDITIVE","outside native arrow sampling does not repeat the tip edge")
    equal(N.arrow.wrapV,"CLAMPTOBLACKADDITIVE","vertical padding uses black additive border")
    equal(N.arrow.blend,"ADD","opaque black source background is not painted on the game")
    near(N.arrow.width,64,"arrow has a square unrestricted rotation slot")
    near(N.arrow.height,64,"arrow rotation slot is square")
    check(math.sqrt(56*56+28*28)<N.arrow.width,"native 2:1 arrow fits the square at every rotation")
    check(N.arrow.tint[1]>N.arrow.tint[2] and N.arrow.tint[2]>N.arrow.tint[3],"compass has warm red artwork tint")
    local function sample(a,b)
        return (N.arrow.coords[a]+N.arrow.coords[b])/2,(N.arrow.coords[a+1]+N.arrow.coords[b+1])/2
    end
    local u,v=sample(1,5)
    check(u>1,"native right-pointing tip maps toward screen north for northern target")
    near(v,.5,"northern arrow keeps source vertical centre")
    s.active.x,s.active.y=.6,.5;N:Update()
    u,v=sample(5,7)
    check(u>1,"eastern target maps tip to right side")
    near(v,.5,"east-facing arrow keeps native source aspect")
    s.active.x,s.active.y=.4,.5;N:Update()
    u,v=sample(1,3)
    check(u>1,"western target maps tip to left side")
    near(v,.5,"west-facing arrow keeps native source aspect")
    s.active.x,s.active.y=.5,.6;N:Update()
    u,v=sample(3,7)
    check(u>1,"southern target maps tip to bottom side")
    near(v,.5,"south-facing arrow keeps native source aspect")
    s.facing=math.pi/2;s.active.x,s.active.y=.4,.5;N:Update()
    u,v=sample(1,5)
    check(u>1,"turning player toward western target restores arrow ahead")
    near(v,.5,"player-facing correction preserves source vertical centre")
    equal(N.detail.text,"100 yd","new arrow retains working measured distance")
    scenarios=scenarios+1
end

do
    local N,PC,s=setup()
    s.active={id=1,mapID=37,x=.5,y=.4,label="Unavailable high-resolution art"}
    s.textureMethods.GetTextureFileID=function()return 0 end
    N:Initialize()
    equal(N.arrow.atlas,"Navigation-Tracked-Arrow","missing native high-resolution resource retains working atlas")
    equal(N.arrow.blend,"BLEND","fallback does not inherit additive styling")
    near(N.arrow.tint[1],1,"fallback restores native colour")
    near(N.arrow.coords[1],0,"fallback restores unpadded atlas crop")
    check(N.arrow.shown,"fallback keeps confirmed direction usable")
    scenarios=scenarios+1
end

do
    local N,PC,s=setup()
    nativeNavigation(s)
    PC.db.showWorldMarker=false
    local questID=101
    PC.Quests={GetNavigationTarget=function()return{id=questID,title="Quest across continents"}end}
    C_Map.GetMapInfo=function(id)return{parentMapID=id==37 and 47 or 0}end
    C_QuestLog={GetNextWaypoint=function(id)equal(id,questID,"global route is for selected quest");return 99,.5,.5 end,
        GetNextWaypointForMap=function(id,mapID)
            equal(id,questID,"native handoff retains selected quest identity")
            if mapID==47 then return .4,.5 end
        end}
    N:Initialize()
    check(N.arrow.shown,"foreign global target no longer masks valid current-continent parent handoff")
    check(N.arrow.rotation>0 and N.arrow.rotation<math.pi/2,"arrow points to actual same-world handoff")
    equal(N:GetDebugState().point,"quest-route-parent","diagnostic identifies the native travel handoff")
    questID=102;s.events.SUPER_TRACKING_CHANGED()
    check(N.arrow.shown,"clicking another quest uses its own same-continent handoff")
    C_QuestLog.GetNextWaypointForMap=function()return nil,nil end
    N:Update()
    check(not N.arrow.shown,"no actual route across continents never produces an invented bearing")
    equal(N:GetDebugState().point,"different-continent-no-handoff","diagnostic explains missing native cross-continent handoff")
    equal(N:GetDebugState().geometry,"different-world","foreign geometry is still rejected")
    equal(N.detail.text,"","a foreign-continent quest cannot retain a misleading native yard number")
    s.nativeDistance=2;N:Update()
    equal(N.arrivedGoal,nil,"native handoff distance cannot mark the foreign endpoint as arrived")
    scenarios=scenarios+1
end

do
    local N,PC,s=setup()
    nativeNavigation(s)
    PC.Quests={GetNavigationTarget=function()return{id=101,title="Foreign next waypoint, local objective"}end}
    C_QuestLog={GetNextWaypoint=function()return 99,.5,.5 end,
        GetQuestsOnMap=function(id)if id==37 then return{{questID=101,x=.6,y=.5}}end;return{}end}
    N:Initialize()
    check(N.arrow.shown,"real current-continent exact quest POI remains available after foreign global waypoint")
    near(N.arrow.rotation,-math.pi/2,"local public objective supplies its own actual bearing")
    equal(N.detail.text,"100 yd","local quest POI supplies local measured distance")
    scenarios=scenarios+1
end

do
    local N,PC,s=setup()
    local selected,reads=101,0
    PC.Quests={GetNavigationTarget=function()return{id=selected,title="Known actual objective"}end,
        GetDestinations=function(_,id)
            reads=reads+1
            if id==101 then return{{questID=101,mapID=37,x=.5,y=.4,stage="objective"}} end
            if id==102 then return{{questID=102,mapID=99,x=.5,y=.5,stage="turnin"}} end
            return{{questID=101,mapID=37,x=.6,y=.5,stage="objective"},{questID=id,mapID=37,x=.4,y=.5,stage="available"}}
        end}
    N:Initialize()
    check(N.arrow.shown,"actual stage-aware objective can supply a missing public direction")
    near(N.arrow.rotation,0,"recorded objective points north using real outdoor coordinates")
    equal(N.detail.text,"100 yd","known coordinates provide the matching distance")
    equal(N:GetDebugState().point,"quest-catalogue","direction provenance remains diagnosable")
    local before=reads
    for i=1,10 do N:Update() end
    equal(reads,before,"movement does not reread the quest catalogue")
    selected=102;N:Update()
    check(not N.arrow.shown,"another continent without a real handoff produces no arrow")
    equal(N.detail.text,"","missing intercontinent route is explained")
    selected=103;N:Update()
    check(not N.arrow.shown,"another quest's position or unaccepted giver is never substituted")
    equal(N.detail.text,"","no coordinates produces no artificial target")
    check(not N.frame.shown,"unknown target hides the entire compass status instead of printing a warning")
    equal(s.active,nil,"read-only compass fallback never creates a waypoint")
    scenarios=scenarios+1
end

do
    local N,PC,s=setup()
    s.active={id=0,kind="quest",questID=100,mapID=37,x=.5,y=.4,label="Old quest"}
    local selected=101
    Enum={SuperTrackingType={Quest=1,UserWaypoint=2}}
    C_SuperTrack={GetHighestPrioritySuperTrackingType=function()return 1 end,
        GetSuperTrackedQuestID=function()return selected end}
    C_QuestLog={GetTitleForQuestID=function(id)return "Selected "..id end,
        GetNextWaypoint=function(id)if id==101 then return 37,.6,.5 end end}
    N:Initialize()
    equal(N:GetTarget().questID,101,"new Blizzard quest selection takes display priority over stale local quest")
    near(N.arrow.rotation,-math.pi/2,"compass follows the newly selected real objective")
    selected=102;N:Update()
    check(not N.arrow.shown,"switching to a quest without coordinates clears the previous arrow")
    equal(s.active.questID,100,"read-only selection does not mutate an owned waypoint")
    scenarios=scenarios+1
end

do
    local N,PC,s=setup()
    s.active={id=1,mapID=37,x=.5,y=.4,label="Approved native shape"}
    s.textureMethods.GetTextureFileID=function(self)return self.texture=="Interface\\Vehicles\\Arrow" and 12345 or 0 end
    s.textureMethods.SetAlpha=function(self,value)self.alpha=value end
    local writes=0
    s.textureMethods.SetVertexOffset=function(self,index,x,y)
        self.vertices=self.vertices or {};self.vertices[index]={x,y};writes=writes+1
    end
    N:Initialize()
    equal(N.arrowArtwork,"native-high-resolution","the previously approved client arrow is preferred again")
    check(not N.arrowSlices and not N.arrowOutlines,"one fallback texture")
    for i=1,20 do N:Update() end
    s.facing=math.pi/2;N:Update()
    equal(writes,0,"rotation does not manipulate vertices")
    s.mapID=99;N:Update()
    check(not N.arrow.shown,"unknown cross-continent direction")
    scenarios=scenarios+1
end

do
    local N,PC,s=setup()
    nativeNavigation(s)
    assert(loadfile("PahnsCodex/Data/NavigationArt.lua"))("PahnsCodex",PC)
    equal(PC.Data.NavigationArt.diamond,nil,"current art configuration no longer selects the generated diamond")
    -- An older configuration must not silently restore the rejected artwork.
    PC.Data.NavigationArt.diamond={texture="Interface\\AddOns\\PahnsCodex\\Media\\Navigation\\WaypointDiamond",width=56,height=56}
    C_Texture={GetAtlasInfo=function(atlas)
        if atlas=="Navigation-Tracked-Icon"then return{width=20,height=32}end
    end}
    s.active={id=1,mapID=37,x=.5,y=.4,label="New navigation artwork"}
    N:Initialize()
    equal(N.arrowArtwork,"pahnscodex-alpha","packaged transparent sprite is the normal arrow")
    equal(N.arrow.texture,PC.Data.NavigationArt.arrow.texture,"arrow binds the actual shipped asset")
    equal(N.arrow.width,56,"original PahnsCodex arrow uses the requested compact reference width")
    equal(N.arrow.height,42,"original PahnsCodex arrow uses the requested compact reference height")
    equal(N.arrow.blend,"BLEND","new sprite preserves its actual alpha")
    equal(N.arrowSlices,nil,"continuous graphic allocates no strip quads")
    equal(N.arrowOutlines,nil,"new sprite needs no extra outline textures")
    equal(N.worldIcon.atlas,"Navigation-Tracked-Icon","world marker uses Blizzard's original diamond")
    equal(N.worldIcon.texture,nil,"even an old configuration cannot bind the generated diamond")
    equal(N.worldIcon.useAtlasSize,true,"original client artwork supplies its own size")
    equal(N.worldIcon.width,20,"native diamond keeps its actual width rather than a square stretch")
    equal(N.worldIcon.height,32,"native diamond keeps its actual height")
    check(N.worldMarker.shown,"native diamond retains the actual public world anchor")
    equal(N.worldDistance.text,"","diamond has no distance text to render")
    check(not N.worldDistance.shown,"diamond distance remains hidden")
    equal(N.detail.text,"100 yd","distance remains under the directional arrow")
    s.facing=math.pi/2;N:Update()
    near(N.arrow.rotation,-math.pi/2,"full sprite follows the same proven bearing calculation")
    s.mapID=99;N:Update()
    check(not N.arrow.shown,"new artwork does not create a false cross-continent direction")
    scenarios=scenarios+1
end
do
    local N,PC,s=setup()
    nativeNavigation(s)
    local target={id=0,mapID=37,x=.5,y=.4,label="Manual destination"}
    s.active=target;N:Initialize()
    check(N.arrow.shown and N.worldMarker.shown,"manual destination initially shows both markers")
    s.y=.412;N:Update()
    check(N.arrow.shown and N.worldMarker.shown,"twelve yards remains outside the arrival radius")
    s.y=.408;N:Update()
    equal(N:GetDebugState().status,"arrived","nearby actual destination records arrival")
    check(not N.arrow.shown and not N.frame.shown and not N.worldMarker.shown,"arrival hides arrow, distance and world diamond together")
    equal(N.detail.text,"","arrival leaves no distance floating on screen")
    equal(s.active,target,"arrival retains the actual manual waypoint")
    equal(s.nativeWrites,0,"arrival never hides or rewrites native frames")
    s.y=.5;N:Update()
    check(not N.frame.shown and not N.worldMarker.shown,"walking away does not resurrect a reached destination")
    s.active={id=0,mapID=37,x=.6,y=.5,label="Next manual destination"};N:Update()
    check(N.arrow.shown and N.worldMarker.shown,"different coordinates with transient id zero restore navigation")
    equal(N.arrivedGoal,nil,"different destination releases the one arrival record")
    s.x=.6;N:Update()
    check(not N.frame.shown and not N.worldMarker.shown,"exactly zero distance also hides both markers")
    scenarios=scenarios+1
end

do
    local N,PC,s=setup()
    nativeNavigation(s)
    Enum.SuperTrackingType={Quest=0,UserWaypoint=1}
    C_SuperTrack={GetHighestPrioritySuperTrackingType=function()return 1 end,
        GetSuperTrackedItemName=function()return "Blizzard manual waypoint"end}
    local waypoint={uiMapID=37,position={x=.5,y=.4}}
    C_Map.GetUserWaypoint=function()return waypoint end
    C_Map.ClearUserWaypoint=function()error("arrival must not remove the player's native waypoint")end
    N:Initialize()
    check(N.arrow.shown and N.worldMarker.shown,"Blizzard's own waypoint is displayed read-only")
    s.y=.408;N:Update()
    check(not N.frame.shown and not N.worldMarker.shown,"Blizzard manual waypoint arrival hides PahnsCodex markers")
    equal(C_Map.GetUserWaypoint(),waypoint,"native manual waypoint is preserved")
    s.y=.5;N:Update()
    check(not N.frame.shown,"reached native waypoint stays dismissed")
    s.events.USER_WAYPOINT_UPDATED()
    check(N.arrow.shown and N.worldMarker.shown,"explicitly setting the same waypoint again starts a fresh trip")
    scenarios=scenarios+1
end

do
    local N,PC,s=setup()
    nativeNavigation(s)
    s.questID,s.objectiveY=101,.4
    PC.Quests={GetNavigationTarget=function()return{id=s.questID,title="Selected quest"}end}
    C_QuestLog={GetNextWaypointForMap=function(questID,mapID)
        equal(questID,s.questID,"arrival uses only the currently selected quest")
        equal(mapID,37,"arrival uses the actual route map")
        return .5,s.objectiveY
    end}
    N:Initialize()
    s.y=.408;s.nativeDistance=8;N:Update()
    check(not N.frame.shown and not N.worldMarker.shown,"reached quest step hides both markers")
    equal(s.questID,101,"arrival does not untrack or complete the quest")
    s.objectiveY=.3;N:Update()
    check(N.arrow.shown and N.worldMarker.shown,"new objective coordinates restore navigation for the same quest")
    s.y=.308;N:Update()
    check(not N.frame.shown,"second quest point can independently be reached")
    s.y=.5;s.questID=202;s.events.SUPER_TRACKING_CHANGED()
    check(N.arrow.shown and N.worldMarker.shown,"selecting a different quest restores navigation")
    equal(s.nextCalls,0,"quest arrival never advances saved custom routes")
    scenarios=scenarios+1
end

do
    local N,PC,s=setup()
    nativeNavigation(s)
    PC.db.showDirectionArrow=false
    PC.Quests={GetNavigationTarget=function()return{id=101,title="Diamond only"}end}
    N:Initialize()
    check(N.worldMarker.shown,"world-only navigation initially displays its diamond")
    s.nativeDistance=8;N:Update()
    check(not N.worldMarker.shown and not N.frame.shown,"public native arrival also dismisses diamond-only display")
    equal(s.positions,0,"world-only arrival adds no player-position polling")
    equal(s.worldReads,0,"world-only arrival adds no world-coordinate projections")
    s.nativeDistance=120;N:Update()
    check(not N.worldMarker.shown,"reached native step remains dismissed between path events")
    s.events.SUPER_TRACKING_PATH_UPDATED()
    check(N.worldMarker.shown,"actual native path update makes the new step eligible")
    scenarios=scenarios+1
end

do
    local N,PC,s=setup()
    nativeNavigation(s)
    s.active={id=1,mapID=37,x=.5,y=.4,label="Actual endpoint"}
    s.nativeDistance=0;N:Initialize()
    check(N.arrow.shown and N.worldMarker.shown,"near native handoff cannot replace a far measured endpoint")
    equal(N.arrivedGoal,nil,"far actual endpoint has not arrived")
    s.active.mapID=99;s.nativeDistance=2;N:Update()
    equal(N.arrivedGoal,nil,"cross-continent endpoint is not reached at a nearby native handoff")
    check(not N.arrow.shown,"arrival logic invents no direction between continents")
    s.active.mapID=37;s.secretPosition=true;N:Update()
    equal(N.arrivedGoal,nil,"unavailable endpoint geometry cannot be treated as measured arrival")
    scenarios=scenarios+1
end

do
    local N,PC,s=setup()
    nativeNavigation(s)
    s.questY=.495
    PC.Quests={GetNavigationTarget=function()return{id=101,title="Travel handoff"}end}
    C_QuestLog={GetNextWaypointForMap=function()return .5,s.questY end}
    N:Initialize()
    check(N.arrow.shown and N.worldMarker.shown,"near route step with a farther world goal remains visible")
    equal(N.arrivedGoal,nil,"intermediate route distance alone does not end the trip")
    s.nativeDistance=5;N:Update()
    check(not N.frame.shown and not N.worldMarker.shown,"matching public arrival distances dismiss the reached step")
    s.questY=.3;s.events.SUPER_TRACKING_PATH_UPDATED()
    check(N.arrow.shown and N.worldMarker.shown,"next route step becomes visible after handoff")
    scenarios=scenarios+1
end

do
    local N,PC,s=setup()
    PC.db.autoAdvance=true
    s.active={id=3,mapID=37,x=.5,y=.495,label="Saved route point"}
    N:Initialize()
    equal(s.nextCalls,1,"saved route arrival advances once when explicitly enabled")
    for _=1,10 do N:Update()end
    equal(s.nextCalls,1,"unchanged arrived point does not repeatedly invoke next waypoint")
    s.active=nil;N:Update()
    equal(N.arrivedGoal,nil,"stopping navigation releases the arrival record")
    s.y=.5;s.active={id=3,mapID=37,x=.5,y=.4,label="Fresh trip"};N:Update()
    check(N.arrow.shown,"a later trip can reuse the same saved waypoint id")
    scenarios=scenarios+1
end

do
    local N,PC,s=setup()
    nativeNavigation(s)
    local current=engineSetting(N,s,"0")
    s.active={id=0,mapID=37,x=.5,y=.4,label="No arrival churn"};N:Initialize()
    equal(s.tempCalls,1,"trip enables its own temporary native navigation only once")
    s.y=.408;N:Update()
    check(not N.frame.shown and not N.worldMarker.shown,"arrival dismisses both owned visuals")
    local reads=s.nativeReads
    for _=1,30 do N:Update()end
    equal(s.tempCalls,1,"reached destination does not repeatedly re-enable native navigation")
    equal(s.removeCalls,0,"arrival does not cycle the native engine off and on")
    equal(s.nativeReads,reads,"dismissed marker does not keep querying its native screen anchor")
    s.active=nil;s.events.SUPER_TRACKING_CHANGED()
    equal(current(),"0","ending the trip still restores the original native setting")
    equal(s.removeCalls,1,"normal trip cleanup releases its temporary setting once")
    scenarios=scenarios+1
end

do
    local N,PC,s=setup()
    nativeNavigation(s)
    PC.Quests={GetNavigationTarget=function()return{id=101,title="Foreign quest without public points"}end}
    C_QuestLog={GetNextWaypointForMap=function()return nil,nil end,GetQuestsOnMap=function()return{}end}
    C_Map.GetBestMapForUnit=function()return 37 end
    local mapReads=0
    C_Map.GetMapInfo=function(id)
        mapReads=mapReads+1
        if id==37 then return{mapType=3,parentMapID=13}end
        if id==99 then return{mapType=3,parentMapID=12}end
        if id==12 or id==13 then return{mapType=2,parentMapID=0}end
    end
    GetQuestUiMapID=function()return 99 end
    N:Initialize()
    equal(N.detail.text,"","known foreign quest continent hides yards even with no target coordinates")
    s.nativeDistance=2;N:Update()
    equal(N.arrivedGoal,nil,"a remote quest cannot arrive from an unrelated native distance")
    local reads=mapReads
    for _=1,20 do equal(N:IsQuestOnOtherContinent(101),true,"native map identities classify the remote quest")end
    equal(mapReads,reads,"unchanged continent pair does not repeat the map hierarchy reads")
    GetQuestUiMapID=function()return 37 end;s.nativeDistance=120;s.events.SUPER_TRACKING_PATH_UPDATED()
    equal(N.detail.text,"120 yd","same-map native distance remains available after actual path update")
    scenarios=scenarios+1
end

do
    local N,PC,s=setup()
    nativeNavigation(s)
    local done,zone,squared=false,true,199^2
    PC.Quests={GetNavigationTarget=function()return {id=101,title="Mana Mania"}end}
    C_QuestLog={
        IsComplete=function(id)equal(id,101);return done end,
        GetDistanceSqToQuest=function(id)equal(id,101);return squared,zone end,
        GetQuestsOnMap=function()return {{questID=101,x=.301,y=.5}} end,
    }
    s.clamped=true
    N:Initialize()
    check(N.arrow.shown and N.frame.shown and not N.worldMarker.shown,"off-screen quest diamond stays hidden")
    equal(N.detail.text,"199 yd","compass still has the map POI")
    s.clamped=false;N:Update();check(N.worldMarker.shown,"camera turns toward the target")
    local visible=true
    WorldMapFrame={IsVisible=function()return visible end,GetFrameStrata=function()return "MEDIUM" end}
    N:Update();check(N.worldMarker.shown and N.arrow.shown,"opening the map leaves both indicators active")
    equal(N.worldMarker.strata,"LOW","diamond is below the normal world map")
    equal(N.worldMarker.level,0,"diamond stays behind other windows even on the same layer")
    N:Update();check(N.worldMarker.shown and N.driver.shown,"navigation stays live beside a windowed map")
    visible=false;N:Update();check(N.worldMarker.shown,"closing the map leaves the diamond active")
    s.clamped=SECRET;N:Update();check(not N.worldMarker.shown,"restricted clipping state is not a valid projection")
    s.clamped=false;squared=0;N:Update()
    check(not N.frame.shown and not N.worldMarker.shown and N.driver.shown,"zero quest distance pauses both indicators")
    check(not N.arrivedGoal,"entering a search area must not latch waypoint arrival")
    squared=400;N:Update();check(N.frame.shown and N.worldMarker.shown,"leaving reported objective resumes navigation")
    squared=0;done=true;N:Update();check(N.worldMarker.shown,"turn-in uses its own target")
    done=false;zone=false;N:Update();check(N.worldMarker.shown,"different continent zero does not establish arrival")
    zone=true;squared=SECRET;N:Update();check(N.arrow.shown and N.worldMarker.shown,"ignore secret distance")
    PC.db.showDirectionArrow=false;s.clamped=true;N:Update()
    check(not N.worldMarker.shown and not N.frame.shown,"world-only option also respects screen clipping")
    s.clamped=false;N:Update();check(N.worldMarker.shown,"world-only icon can return")
    PC.Quests=nil;PC.db.showDirectionArrow=true;squared=0
    s.active={id=0,kind="quest",questID=101,mapID=37,x=.301,y=.5,label="Chosen location"}
    N:Update();check(N.arrow.shown and N.worldMarker.shown,"explicit location is independent of native quest distance")
    s.clamped=true;N:Update();check(not N.worldMarker.shown,"no edge diamond on explicit quest location")
    s.active={id=2,mapID=37,x=.301,y=.5,label="Saved"};N:Update()
    check(N.worldMarker.shown,"normal saved waypoint still uses its own native edge state")
    visible=true;N:Update();check(N.worldMarker.shown and N.worldMarker.strata=="LOW","saved waypoint also stays active under the map")
    WorldMapFrame=nil
    equal(s.nativeWrites,0,"camera and quest changes never write to Blizzard frame")
    scenarios=scenarios+1
end

print(string.format("Navigation: %d scenarios, %d assertions passed",scenarios,assertions))
