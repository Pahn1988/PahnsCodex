-- Exercise the complete manifest and real flight points with an independent
-- synthetic camera. No WoW installation or MapUtils runtime is used.
local file=assert(io.open("tests/test_integration.lua"))
local src=file:read("*a");file:close()
local first=assert(src:find("\ndo\n",1,true))
local k=assert(src:find("    state.gpsTime,state.gpsMode",1,true))
local start=assert(src:sub(1,k):match(".*()\ndo\n"))
local finish=assert(src:find('    -- End of the marker fixture.',k,true))
local make=assert(loadstring(src:sub(1,first-1)..src:sub(start,finish-1)
    ..'return PC,state,event,flush,step,anchors,SECRET,check,equal end'))
local PC,s,event,flush,step,anchors,secret,check,eq=make()
GetBuildInfo=function()return "1.60.1","71309","",16001 end
local L,D=PC.DungeonLocator,PC.Dungeons
GetCameraZoom=function()return 11 end
GetPlayerFacing=function()return nil end
local yaw,pitch=3.3,-.23
local function project()
    local a=(s.gpsType==0 and s.landmarks or anchors)[s.gpsNode]
    local cy,sy,cp,sp=math.cos(yaw),math.sin(yaw),math.cos(pitch),math.sin(pitch)
    local n,w,z=a.north-s.survey.north,a.west-s.survey.west,a.z-s.survey.z
    -- Relative to the player. Moving the camera backwards along its view
    -- changes only depth, making this independent of the inverse transform.
    local depth=cy*cp*n+sy*cp*w+sp*z+GetCameraZoom()
    local x=960+920*(n*sy-w*cy)/depth
    local y=540+920*(z*cp-sp*(n*cy+w*sy))/depth
    return x,y,depth<0 or x<0 or x>1920 or y<0 or y>1080
end
WorldFrame={IsForbidden=function()return false end,GetCenter=function()return 960,540 end,GetWidth=function()return 1920 end,
    GetHeight=function()return 1080 end,GetEffectiveScale=function()return 1 end}
local marker={IsForbidden=function()return false end,IsProtected=function()return s.protected==true end,
    GetEffectiveScale=function()return .8 end,
    GetCenter=function()
        if s.secret then return secret,secret end
        local x,y=project();return x/.8,y/.8
    end,
    SetAlpha=function()s.wroteFrame=true;error("must not modify any Blizzard frame")end}
C_Navigation.GetFrame=function()return marker end
C_Navigation.WasClampedToScreen=function()
    return s.blind or (s.no3D and s.gpsType~=0 and s.gpsNode~=800) or select(3,project())
end
PC:SetSetting("dungeonDistancePosition",true)
D:FocusPlayer();step(60)
eq(s.gpsReads+s.gpsWrites,0,"restricted build makes no distance request or taxi selection")
eq(PC.db.dungeonDistancePosition,nil)
eq(PC.db.dungeonMarkerPosition,false,"separate opt-in is off by default")
-- The fixture counts and rejects any accidental distance reads.
PC:SetSetting("dungeonMarkerPosition",true);step(60)
eq(s.gpsWrites,0,"opt-in checkbox alone never touches supertracking")
D:FocusPlayer();step(180)
local record=assert(D.positionRecord,D:GetPlayerStatus())
eq(record.source,"navigation-markers","explicitly selected test estimator")
check(math.abs(record.x-.4)<.00001 and math.abs(record.y-.45)<.00001,"correct on actual RFD map")
check(D.playerFrame.Dot:IsShown(),"unavailable facing at rest uses a dot")
check(D.mapPositionNote:IsShown(),"status is visible on the embedded map")
for i=1,100 do
    s.survey.north=s.survey.north+7/60
    step(1)
end
check(D.playerFrame.Arrow:IsShown() and D.positionRecord.directionOfTravel,"motion supports an arrow")
check(math.abs(L.fix.north-s.survey.north)<4,"location keeps up with steady movement")
GetPlayerFacing=function()return 2 end
step(20)
eq(D.positionRecord.facing,2,"public player facing always wins over camera and travel")
yaw=yaw+math.pi;step(90)
if D.positionRecord and not D.positionRecord.stale then check(math.abs(L.fix.north-s.survey.north)<1,"turning never moves the estimated player")end
yaw=yaw-math.pi;step(180)
check(D.positionRecord and math.abs(L.fix.west-s.survey.west)<1,"recover after camera turn")
s.blind=true;step(30)
check(D.positionRecord.stale and not D.playerFrame.Arrow:IsShown() and D.playerFrame.Dot:IsShown(),"brief gap holds a dim point")
eq(D.playerFrame:GetAlpha(),.4)
step(155)
check(not D.positionRecord and (D.positionMessage:find("Floor") or D.positionMessage:find("Area")),"long gap shows area only")
s.blind=false;step(120)
check(D.positionRecord and not D.positionRecord.stale,"fresh fix after gap")
eq(D.playerFrame:GetAlpha(),1)
s.combat=true;local writes,clears=s.gpsWrites,s.gpsClears
event("PLAYER_REGEN_DISABLED");step(60)
eq(s.gpsWrites,writes,"no combat target switches")
eq(s.gpsClears,clears,"no combat clearing")
eq(D.positionRecord,nil,"combat drops stale estimate")
s.combat=false;event("PLAYER_REGEN_ENABLED");step(30)
eq(s.gpsClears,clears+1,"release only our pin after combat")
eq(s.gpsWrites,writes,"no automatic restart")
D:FocusPlayer();step(160)
check(D.positionRecord,"fresh manual resume")
C_SuperTrack.SetSuperTrackedQuestID(781)
step(60)
eq(D.positionRecord,nil,"player quest wins")
eq(s.selectedQuest,781)
C_SuperTrack.SetSuperTrackedQuestID(0)
for _,flag in ipairs({"secret","protected","blind"}) do
    s[flag]=true
    D:FocusPlayer();step(600)
    check(not L.active and not L.fix and not D.positionRecord,"stop on "..flag)
    eq(s.gpsMode,"idle","own marker released")
    s[flag]=false
end
D:FocusPlayer();step(120)
check(D.positionRecord,"resume after test restrictions")
s.worldPosition={north=s.survey.north,west=s.survey.west,z=0,instanceID=129}
step(40)
check(D.positionRecord and D.positionRecord.source=="UnitPosition","public coordinate preempts estimation")
eq(L.active,nil)
s.worldPosition=nil
-- Even with no visible 3D reference point, public map bearings may be enough.
-- The game only returns x and y. The synthetic camera alone knows the heights.
local known={}
s.landmarks={}
for i=1,10 do
    local depth=520+(i*619)%2400
    local side=depth*(-.65+i*.12)
    local a={north=s.survey.north+depth*math.cos(yaw)+side*math.sin(yaw),
        west=s.survey.west+depth*math.sin(yaw)-side*math.cos(yaw),
        z=(197*i)%290-60}
    known[i]=a
    if i==10 then anchors[800]=a else s.landmarks[i+1]=a end
end
local prev=C_Map.GetWorldPosFromMapPos
local function v(i)return CreateVector2D(i*.05,.5)end
C_Map.GetWorldPosFromMapPos=function(map,p)
    if map==1411 then
        local a=known[math.floor(select(1,p:GetXY())*20+.5)]
        return 1,CreateVector2D(a.north,a.west)
    end
    if prev then return prev(map,p) end
end
local calls=0
C_AreaPoiInfo={
    GetAreaPOIForMap=function(map)
        calls=calls+1
        if map==1411 then return {secret,321,322,2,3,4,5,6,7,8,9,10,2} end
    end,
    GetAreaPOIInfo=function(map,id)
        if id==321 then return secret end
        if id==322 then return {position=secret} end
        return {position=v(id-1)}
    end}
C_TaxiMap={GetTaxiNodesForMap=function(map)
    if map==1411 then return {{nodeID=800,position=v(10)}} end
end}
step(20);eq(calls,0,"no map scan while inactive")
s.no3D=true
D:FocusPlayer();step(190)
check(D.positionRecord and not D.positionRecord.stale,D:GetPlayerStatus())
eq(#L.anchors-L.fixedCount,10,"distinct additional taxi and POI references only")
check(math.abs(L.fix.north-s.survey.north)<.05 and math.abs(L.fix.west-s.survey.west)<.05,"height-free solution")
eq(L.fix.z,nil,"no invented elevation")
local initial=calls
step(150);eq(calls,initial,"no new data lookups while tracking")
s.blind=true;step(14)
check(D.positionRecord and D.positionRecord.stale,"partial outage")
local oldName=GetSubZoneText
GetSubZoneText=function()return "New room"end
step(12)
check(not D.positionRecord,"old location doesn't cross room boundaries")
GetSubZoneText=oldName
s.blind=nil;s.no3D=nil
C_AreaPoiInfo,C_TaxiMap=nil,nil;C_Map.GetWorldPosFromMapPos=prev
C_SuperTrack.SetSuperTrackedUserWaypoint(true)
step(12)
check(not L.active and not L.ownedPin,"foreign waypoint wins")
local before=s.gpsWrites
D:FocusPlayer();step(20)
eq(s.gpsWrites,before,"no takeover of native user waypoint")
C_SuperTrack.SetSuperTrackedUserWaypoint(false)
D:FocusPlayer();step(90)
D.frame:Hide();step(60)
eq(s.gpsMode,"idle","close restores idle navigation")
check(not s.wroteFrame,"no navigation frame mutations")
check(D:Open(),"reopen host")
step(20)
eq(L.active,nil,"reopening does not restart the estimator")
D:FocusPlayer();step(150)
check(L.active,"restart after reopening")
-- An external choice of the same pin wins, even if ownership is ambiguous.
local pinType,pinID=C_SuperTrack.GetSuperTrackedMapPin()
C_SuperTrack.SetSuperTrackedMapPin(pinType,pinID)
step(12)
eq(L.active,nil);eq(s.gpsNode,pinID)
C_SuperTrack.ClearSuperTrackedMapPin()
-- A silently rejected first flight node may be skipped safely.
s.missingPin=L:SelectAnchors()[1].nodeID
D:FocusPlayer();step(160)
check(D.positionRecord and L.skips==1,"skip rejected measurement")
s.missingPin=nil
-- Protected data ends sampling without speculative map output.
s.worldPosition={north=secret,west=10,z=5,instanceID=129}
step(24)
check(not L.active and not D.positionRecord,"restricted player position stops the estimate")
s.worldPosition=nil
step(24);eq(L.active,nil)
D:FocusPlayer();step(160)
check(D.positionRecord)
-- A player choice while cleanup waits for combat must survive.
s.combat=true;event("PLAYER_REGEN_DISABLED")
C_SuperTrack.SetSuperTrackedQuestID(8551)
clears=s.gpsClears
s.combat=false;event("PLAYER_REGEN_ENABLED");step(15)
eq(s.gpsClears,clears);eq(s.selectedQuest,8551)
C_SuperTrack.SetSuperTrackedQuestID(0)
D:FocusPlayer();step(160)
check(D.positionRecord)
event("ADDON_ACTION_FORBIDDEN","OtherAddon","other")
check(not L.blocked,"unrelated action is ignored")
event("ADDON_ACTION_BLOCKED","PahnsCodex","mock")
writes=s.gpsWrites
step(60)
eq(s.gpsMode,"idle","release only the test pin")
eq(L:Resume(),nil,"no second blocked attempt in this session")
eq(s.gpsWrites,writes,"blocked session cannot rescan")
eq(s.gpsReads,0);eq(s.forbiddenCalls,0);eq(#s.errors,0)
print("Screen markers: passive defaults, blocked distance, moving RFD, combat, hidden states, foreign target and cleanup passed")
