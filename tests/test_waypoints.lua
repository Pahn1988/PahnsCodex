-- Runtime transaction and ownership tests. Run from the project root in Lua 5.1.
local assertions, scenarios = 0, 0
local SECRET = {}
local function check(value, message)
    assertions = assertions + 1
    if not value then error(message or "assertion failed", 2) end
end
local function equal(actual, expected, message)
    check(actual == expected, (message or "mismatch") .. ": " .. tostring(actual) .. " ~= " .. tostring(expected))
end

local function setup(saved)
    local s = {combat=false,events={},callbacks={},writes=0,trackingWrites=0,clears=0,tracking=false,fires=0,reads=0}
    local function vector(x,y) return {GetXY=function() return x,y end} end
    s.vector = vector
    local function event(name) if s.events[name] then s.events[name](name) end end
    CreateVector2D = function(x,y)
        if s.vectorFailure then error("vector unavailable") end
        return vector(x,y)
    end
    GetLocale = function() return "enUS" end
    hooksecurefunc=nil
    C_Map = {
        GetMapInfo=function(id) return id>0 and {} or nil end,
        CanSetUserWaypointOnMap=function() return s.allowed ~= false end,
        GetUserWaypoint=function()
            s.reads=s.reads+1
            if s.readFailure then error("unavailable native state") end
            return s.point
        end,
        SetUserWaypoint=function(point)
            s.writes=s.writes+1
            if s.setBehavior then return s.setBehavior(point,event) end
            s.point=point;event("USER_WAYPOINT_UPDATED")
        end,
        ClearUserWaypoint=function()
            s.clears=s.clears+1
            if s.clearBehavior then return s.clearBehavior(event) end
            s.point=nil;s.tracking=false;event("USER_WAYPOINT_UPDATED")
        end,
    }
    C_SuperTrack = {
        IsSuperTrackingUserWaypoint=function() return s.tracking end,
        SetSuperTrackedUserWaypoint=function(value)
            s.trackingWrites=s.trackingWrites+1
            if s.trackBehavior then return s.trackBehavior(value,event) end
            s.tracking=value;event("SUPER_TRACKING_CHANGED")
        end,
    }
    local PC={char={waypoints=saved or {},nextWaypointID=1},Util={}}
    PC.Util.IsPublic=function(value) return value~=SECRET end
    PC.Util.IsNumber=function(value)
        return value~=SECRET and type(value)=="number" and value==value and value~=math.huge and value~=-math.huge
    end
    PC.Util.IsInteger=function(value) return PC.Util.IsNumber(value) and value%1==0 end
    PC.Util.Text=function(value,fallback) return value~=SECRET and type(value)=="string" and value or fallback or "" end
    PC.Util.CleanLabel=function(value,fallback)
        value=PC.Util.Text(value):gsub("|",""):gsub("[%c]"," ")
        value=value:match("^%s*(.-)%s*$")
        return value~="" and value or fallback
    end
    PC.Util.Clamp=function(value,low,high) return math.max(low,math.min(high,value)) end
    function PC:RegisterModule(name,module) self[name]=module end
    function PC:RegisterEvent(name,callback) s.events[name]=callback end
    function PC:RegisterCallback(name,callback) s.callbacks[name]=callback end
    function PC:IsCombat() return s.combat end
    function PC:Fire(topic) equal(topic,"WAYPOINTS_CHANGED","only own waypoint update");s.fires=s.fires+1 end
    assert(loadfile("PahnsCodex/Navigation/Waypoints.lua"))("PahnsCodex",PC)
    PC.Waypoints:Initialize()
    return PC.Waypoints,PC,s,event
end

do
    local W,PC,s=setup({
        {id=4,mapID=37,x=.2,y=.3,label="Saved"},
        {id=4,mapID=37,x=.3,y=.4,label="Duplicate"},
        {id=1e300,mapID=37,x=.4,y=.5,label="Huge id"},
        {id=10,mapID=37,x=math.huge,y=.5},
        {id=11,mapID=37,x=SECRET,y=.5},
        {id=12,mapID=0,x=.3,y=.5},
    })
    equal(#W:List(),3,"only usable saved positions survive")
    check(W:List()[1].id~=W:List()[2].id,"duplicate saved IDs repaired")
    check(W:List()[3].id<2147483648,"corrupt huge ID replaced")
    equal(W:GetActive(),nil,"reload never activates saved destination")
    equal(s.writes+s.trackingWrites,0,"initialization makes no native target changes")
    local a=assert(W:Add(37,.5,.6,"  Label\nname  "))
    equal(a.label,"Label name","labels normalized")
    equal(W:GetActive(),nil,"saving does not navigate")
    equal(s.writes,0,"saved-only action does not set native point")
    W.transient={id=0};W:Initialize()
    equal(W:Find(0),nil,"repeat initialization drops stale transient runtime state")
    scenarios=scenarios+1
end

do
    local W,PC,s=setup()
    local a=assert(W:Add(37,.2,.3,"First"))
    check(W:Activate(a.id),"activate saved point")
    equal(W:GetActive(),a,"synchronous native events do not break commit")
    equal(s.tracking,true,"chosen target is native tracked")
    check(W:NavigatePoint(47,.4,.5,"Quest",{kind="quest",questID=12,destinationID="q:12:o:2",objectiveID=2,stage="objective"}),"navigate transient")
    equal(#W:List(),1,"transient never enters saved route")
    equal(W:GetActive().id,0,"zero is valid active runtime ID")
    equal(W:GetActive().destinationID,"q:12:o:2","quest target identity retained")
    equal(W:GetActive().questID,12,"quest ownership metadata retained")
    check(W:Activate(a.id),"switch back to saved")
    equal(W:Find(0),nil,"saved activation clears old transient identity")
    equal(W:GetActive(),a,"saved target survives synchronous events")
    scenarios=scenarios+1
end

do
    local W,PC,s=setup()
    assert(W:NavigatePoint(37,.2,.3,"Original",{questID=11}))
    local original=W:GetActive()
    s.allowed=false
    check(not W:NavigatePoint(47,.8,.9,"Unsupported"),"unsupported switch fails")
    equal(W:GetActive(),original,"unsupported transient cannot relabel current target")
    equal(W:GetActive().label,"Original","old arrow keeps old destination name")
    s.allowed=true
    s.setBehavior=function() error("native set failed") end
    check(not W:NavigatePoint(47,.8,.9,"Failed"),"throwing native switch fails")
    equal(W:GetActive(),original,"failed native set preserves previous valid ownership")
    equal(W:GetActive().questID,11,"failed switch preserves original quest identity")
    s.setBehavior=nil
    s.vectorFailure=true
    local before=s.writes
    check(not W:NavigatePoint(47,.8,.9,"No vector"),"vector errors are handled")
    equal(s.writes,before,"vector failure does not mutate native destination")
    equal(W:GetActive(),original,"early vector failure keeps active target")
    scenarios=scenarios+1
end

do
    local W,PC,s=setup()
    assert(W:NavigatePoint(37,.2,.3,"Original"))
    local original=W:GetActive()
    s.trackBehavior=function() error("native tracking failed") end
    check(not W:NavigatePoint(47,.8,.9,"Failed"),"tracking setter failure rejected")
    equal(W:GetActive(),original,"rollback restores existing owned destination")
    equal(s.point.uiMapID,37,"rollback restores native map")
    local x,y=s.point.position:GetXY()
    equal(x,.2,"rollback restores native x");equal(y,.3,"rollback restores native y")
    equal(W.settingPoint,nil,"failed transaction releases event guard")
    s.trackBehavior=nil
    check(W:NavigatePoint(47,.8,.9,"Retry"),"navigation remains usable after rollback")
    scenarios=scenarios+1
end

do
    local W,PC,s=setup()
    s.trackBehavior=function(value,event)
        s.tracking=value;event("SUPER_TRACKING_CHANGED")
        if value then error("setter failed after side effect") end
    end
    check(not W:NavigatePoint(37,.2,.3,"Failed"),"tracking exception with side effect rejected")
    equal(W:GetActive(),nil,"failed first transient has no phantom active state")
    equal(W:Find(0),nil,"failed first transient not retained")
    equal(s.point,nil,"failed first transient removes own leftover map pin")
    equal(s.tracking,false,"failed activation does not leave native tracking enabled")
    equal(W.settingPoint,nil,"failure releases guard")
    scenarios=scenarios+1
end

do
    local W,PC,s=setup()
    local foreign={uiMapID=47,position=s.vector(.7,.8)}
    s.point={uiMapID=37,position=s.vector(.1,.2)}
    s.trackBehavior=function(value,event)
        s.point=foreign;s.tracking=true;event("USER_WAYPOINT_UPDATED");event("SUPER_TRACKING_CHANGED")
    end
    check(not W:NavigatePoint(37,.2,.3,"Interrupted"),"foreign replacement during activation rejected")
    equal(s.point,foreign,"failed activation never rolls back a foreign replacement")
    equal(s.tracking,true,"foreign tracking is preserved")
    equal(W:GetActive(),nil,"foreign destination is never claimed")
    equal(s.clears,0,"foreign native destination never cleared")
    scenarios=scenarios+1
end

do
    local W,PC,s,event=setup()
    local a=assert(W:Add(37,.2,.3,"Saved"))
    assert(W:Activate(a.id))
    s.tracking=false;event("SUPER_TRACKING_CHANGED")
    equal(W:GetActive(),nil,"native quest selection relinquishes own arrow")
    local before=s.writes+s.trackingWrites+s.clears
    check(W:ClearActive(),"local clear succeeds after ownership loss")
    equal(s.writes+s.trackingWrites+s.clears,before,"clear does not touch another tracking target")
    assert(W:Activate(a.id))
    local foreign={uiMapID=47,position=s.vector(.4,.5)}
    s.point=foreign -- Simulate an unobserved or coalesced native event.
    equal(W:GetActive(),nil,"getter notices ownership loss even before event")
    check(W:Remove(a.id),"remove saved row after ownership loss")
    equal(s.point,foreign,"removing stale row does not delete foreign native marker")
    scenarios=scenarios+1
end

do
    local W,PC,s=setup()
    local a=assert(W:Add(37,.2,.3,"Keep"))
    assert(W:Activate(a.id))
    s.clearBehavior=function() error("native clear failed") end
    check(not W:ClearActive(),"native clear failure reported")
    equal(W:GetActive(),a,"failed clear retains coherent active state")
    check(not W:Remove(a.id),"failed clear prevents deleting active row")
    equal(#W:List(),1,"failed clear retains saved row")
    s.clearBehavior=function(event) s.point=nil;s.tracking=false;event("USER_WAYPOINT_UPDATED");error("post-clear exception") end
    check(W:ClearActive(),"effective native clear releases state even after error")
    equal(W:GetActive(),nil,"no phantom target after clear side effect")
    scenarios=scenarios+1
end

do
    local W,PC,s=setup()
    local a=assert(W:Add(37,.2,.3,"One"));local b=assert(W:Add(37,.4,.5,"Two"))
    assert(W:NavigatePoint(47,.7,.8,"Temporary"))
    check(W:Next(),"deliberate Next begins saved route after transient")
    equal(W:GetActive(),a,"Next chooses first saved row")
    check(W:Next(),"saved route advances")
    equal(W:GetActive(),b,"next saved row active")
    check(W:Next(),"end of saved route stops")
    equal(W:GetActive(),nil,"route does not silently loop")
    assert(W:Activate(a.id));s.combat=true
    local before=s.writes+s.trackingWrites+s.clears
    check(not W:NavigatePoint(47,.8,.9,"Blocked"),"combat blocks transient changes")
    check(not W:ClearActive(),"combat blocks clear")
    check(not W:Remove(a.id),"combat blocks removal")
    check(not W:Next(),"combat blocks route advance")
    equal(s.writes+s.trackingWrites+s.clears,before,"combat operations make no native writes")
    equal(W:GetActive(),a,"combat guards retain valid existing target")
    scenarios=scenarios+1
end

do
    local W,PC,s=setup()
    s.point=SECRET
    check(not W:NavigatePoint(37,.2,.3,"Unknown state"),"secret native state is not replaced")
    equal(s.writes,0,"no native write when rollback state unavailable")
    s.point=nil
    check(not W:NavigatePoint(SECRET,.2,.3,"Secret map"),"secret map rejected")
    check(not W:NavigatePoint(37,0/0,.3,"NaN"),"NaN coordinate rejected")
    check(not W:NavigatePoint(37,1.1,.3,"Outside"),"outside normalized map rejected")
    check(W:NavigatePoint(37,.2,.3,"Safe",{questID=SECRET,destinationID=SECRET,objectiveID=SECRET,stage=SECRET}),"secret metadata safely omitted")
    equal(W:GetActive().questID,nil,"secret quest id not retained")
    equal(W:GetActive().destinationID,nil,"secret destination id not retained")
    equal(W:GetActive().objectiveID,nil,"secret objective id not retained")
    equal(W:GetActive().stage,"","secret stage not retained")
    scenarios=scenarios+1
end

do
    local W,PC,s=setup()
    PC.db={enabled=true,enableWaypoints=true}
    local a=assert(W:Add(37,.2,.3,"Saved"))
    assert(W:Activate(a.id))
    local reads=s.reads
    equal(W:PeekActive(),a,"peek returns active record")
    equal(s.reads,reads,"peek never reads native state")
    PC.db.enableWaypoints=false;s.callbacks.SETTINGS_CHANGED()
    equal(W:PeekActive(),nil,"turning waypoints off stops own navigation")
    equal(s.point,nil,"disabling clears only its owned native target")
    equal(#W:List(),1,"disabled feature preserves saved data")
    local writes=s.writes+s.trackingWrites+s.clears
    check(not W:Add(37,.3,.4,"Blocked"),"disabled blocks add")
    check(not W:NavigatePoint(37,.3,.4,"Blocked"),"disabled blocks temporary navigation")
    check(not W:Activate(a.id),"disabled blocks activation")
    check(not W:Move(a.id,1),"disabled blocks reordering")
    check(not W:Remove(a.id),"disabled blocks deletion")
    check(not W:Next(),"disabled blocks route advance")
    equal(s.writes+s.trackingWrites+s.clears,writes,"disabled actions never mutate native state")
    check(W:ClearActive(),"explicit cleanup remains available while disabled")
    PC.db.enableWaypoints=true;s.callbacks.SETTINGS_CHANGED()
    equal(W:PeekActive(),nil,"re-enabling never resumes old navigation")
    assert(W:Activate(a.id))
    local foreign={uiMapID=47,position=s.vector(.4,.5)};s.point=foreign
    PC.db.enabled=false;s.callbacks.SETTINGS_CHANGED()
    equal(s.point,foreign,"master-off preserves foreign native target")
    PC.db.enabled=true;assert(W:Activate(a.id))
    s.combat=true;PC.db.enableWaypoints=false;s.callbacks.SETTINGS_CHANGED()
    equal(W.pendingDisable,true,"combat defers native cleanup")
    s.combat=false;s.events.PLAYER_REGEN_ENABLED()
    equal(W:PeekActive(),nil,"combat-end performs deferred own cleanup")
    equal(W.pendingDisable,nil,"deferred disable clears pending flag")
    scenarios=scenarios+1
end

do
    local W,PC,s=setup()
    PC.db={enabled=true,enableWaypoints=false,enableQuests=true,enableProfessions=true,enableDungeons=true}
    local quest={kind="quest",questID=101,destinationID="quest:101:objective:1",stage="objective"}
    check(W:NavigatePoint(37,.2,.3,"Quest",quest),"accepted quest transient works with saved route module off")
    equal(W:GetActive().questID,101,"accepted quest identity retained independently")
    s.callbacks.SETTINGS_CHANGED()
    equal(W:GetActive().label,"Quest","unrelated saved route setting does not stop quest target")
    PC.db.enableQuests=false;s.callbacks.SETTINGS_CHANGED()
    equal(W:PeekActive(),nil,"quest module disable clears only own quest transient")
    check(W:NavigatePoint(37,.3,.4,"Recipe quest giver",{kind="quest"}),"recipe acquisition quest uses profession module")
    equal(W:GetActive().label,"Recipe quest giver","acquisition source remains independent of accepted quest module")
    PC.db.enableProfessions=false;s.callbacks.SETTINGS_CHANGED()
    equal(W:PeekActive(),nil,"profession module disable clears own source transient")
    check(W:NavigatePoint(37,.4,.5,"Dungeon entrance",{kind="entrance"}),"dungeon navigation remains independent of saved routes")
    PC.db.enableDungeons=false;s.callbacks.SETTINGS_CHANGED()
    equal(W:PeekActive(),nil,"dungeon module disable clears own entrance transient")
    check(not W:NavigatePoint(37,.5,.6,"Custom"),"saved/custom waypoint module still gates custom targets")
    check(not W:Add(37,.5,.6,"Save source",{kind="vendor"}),"saving remains an explicit saved-waypoints module action")
    equal(#W:List(),0,"independent transient sources never fill saved route")
    scenarios=scenarios+1
end

for _,failure in ipairs({"false","secret"})do
    local W,PC,s=setup()
    assert(W:NavigatePoint(37,.2,.3,"Original"))
    local original=W:GetActive()
    s.setBehavior=function(point,event)
        s.point=point;event("USER_WAYPOINT_UPDATED")
        if failure=="false"then return false end
        return SECRET
    end
    check(not W:NavigatePoint(47,.7,.8,"Rejected"),"explicit unsuccessful SetUserWaypoint result rejected: "..failure)
    equal(W:GetActive(),original,"unsuccessful map setter restores previous valid target")
    equal(s.point.uiMapID,37,"unsuccessful map setter restores native point")
    equal(W:GetActive().label,"Original","rejected new point cannot relabel navigation display")
    scenarios=scenarios+1
end

local function installHooks(s)
    hooksecurefunc=function(api,name,callback)
        s.hookCalls=(s.hookCalls or 0)+1
        local original=api[name]
        api[name]=function(...)
            local result=original(...)
            callback(...)
            return result
        end
    end
end

do
    local W,PC,s=setup()
    installHooks(s)
    assert(W:NavigatePoint(37,.2,.3,"Owned"))
    equal(s.hookCalls,3,"identity observers installed only when explicit native navigation starts")
    local same={uiMapID=37,position=s.vector(.2,.3)}
    C_Map.SetUserWaypoint(same)
    equal(W:GetActive(),nil,"explicit external same-coordinate point is not retained as owned")
    local clears=s.clears
    check(W:ClearActive(),"Stop after ownership loss is harmless")
    equal(s.point,same,"Stop preserves same-coordinate external choice")
    equal(s.clears,clears,"Stop never clears same-coordinate foreign target")
    assert(W:NavigatePoint(37,.2,.3,"Owned again"))
    equal(s.hookCalls,3,"secure observers are not duplicated")
    C_SuperTrack.SetSuperTrackedUserWaypoint(true)
    equal(W:GetActive(),nil,"external same tracked-flag intent releases ownership")
    equal(s.point.uiMapID,37,"ownership release changes no native point")
    scenarios=scenarios+1
end

do
    local W,PC,s=setup()
    installHooks(s)
    assert(W:NavigatePoint(37,.2,.3,"Original"))
    local originalSet=C_Map.SetUserWaypoint
    local replacement={uiMapID=47,position=s.vector(.7,.8)}
    s.trackBehavior=function(value,event)
        s.tracking=value;event("SUPER_TRACKING_CHANGED")
        if value then C_Map.SetUserWaypoint(replacement)end
    end
    check(not W:NavigatePoint(47,.7,.8,"Interrupted"),"same-coordinate foreign setter during transaction prevents commit")
    equal(s.point,replacement,"failed transaction preserves exact foreign replacement")
    equal(W:GetActive(),nil,"interrupted target is not falsely owned")
    equal(s.clears,0,"foreign same-coordinate intent is never rolled back")
    scenarios=scenarios+1
end

do
    local W,PC,s,event=setup()
    PC.db={enabled=true,enableWaypoints=true}
    assert(W:NavigatePoint(37,.2,.3,"Owned"))
    s.combat=true;PC.db.enableWaypoints=false;s.callbacks.SETTINGS_CHANGED()
    local reads=s.reads
    equal(W:GetActive(),nil,"disabled display omits deferred native target")
    event("SUPER_TRACKING_CHANGED");event("USER_WAYPOINT_UPDATED")
    equal(s.reads,reads,"disabled pending cleanup makes no steady native ownership queries")
    s.combat=false;s.events.PLAYER_REGEN_ENABLED()
    equal(s.point,nil,"deferred cleanup still verifies and clears own target")
    scenarios=scenarios+1
end

do
    local W,PC,s=setup()
    assert(W:NavigatePoint(37,.2,.3,"Keep origin"))
    local active,point=W:GetActive(),s.point
    for _,kind in ipairs({"point","tracking","error"})do
        if kind=="point"then s.point=SECRET elseif kind=="tracking"then s.tracking=SECRET else s.readFailure=true end
        equal(W:GetActive(),nil,"unavailable native state is hidden: "..kind)
        equal(W:PeekActive(),active,"temporary unavailable state retains proven local origin: "..kind)
        local clears=s.clears
        check(not W:ClearActive(),"unknown native state cannot authorize Stop: "..kind)
        equal(s.clears,clears,"unknown state never clears native target: "..kind)
        s.point,s.tracking,s.readFailure=point,true,false
        equal(W:GetActive(),active,"same still-current target recovers after restriction: "..kind)
    end
    scenarios=scenarios+1
end

print(string.format("Waypoints: %d scenarios, %d assertions passed",scenarios,assertions))
