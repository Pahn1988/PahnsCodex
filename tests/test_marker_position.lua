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
local function project(node,kind)
    local a=((kind or s.gpsType)==0 and s.landmarks or anchors)[node or s.gpsNode]
    local cy,sy,cp,sp=math.cos(yaw),math.sin(yaw),math.cos(pitch),math.sin(pitch)
    local n,w,z=a.north-s.survey.north,a.west-s.survey.west,a.z-s.survey.z
    -- Relative to the player. Moving the camera backwards along its view
    -- changes only depth, making this independent of the inverse transform.
    local depth=cy*cp*n+sy*cp*w+sp*z+GetCameraZoom()
    local x=960+920*(n*sy-w*cy)/depth
    local y=540+920*(z*cp-sp*(n*cy+w*sy))/depth
    return x,y,depth<0 or x<0 or x>1920 or y<0 or y>1080
end
local function drawnProjection()
    if s.renderDelay and s.drawnMarker then
        if s.pendingMarker and s.gpsTime>=s.pendingMarker.ready then
            s.drawnMarker,s.pendingMarker=s.pendingMarker,nil
        end
        return project(s.drawnMarker.node,s.drawnMarker.kind)
    end
    return project()
end
local selectPin=C_SuperTrack.SetSuperTrackedMapPin
C_SuperTrack.SetSuperTrackedMapPin=function(kind,node)
    selectPin(kind,node)
    if s.renderDelay and s.gpsMode=="taxi" and s.gpsNode==node then
        s.pendingMarker={kind=kind,node=node,ready=s.gpsTime+s.renderDelay}
        s.drawnMarker=s.drawnMarker or s.pendingMarker
    end
end
WorldFrame={IsForbidden=function()return false end,GetCenter=function()return 960,540 end,GetWidth=function()return 1920 end,
    GetHeight=function()return 1080 end,GetEffectiveScale=function()return 1 end}
local marker={IsForbidden=function()return false end,IsProtected=function()return s.protected==true end,
    GetEffectiveScale=function()return s.nativeScale or .8 end,
    GetWidth=function()return s.markerWidth or 16 end,
    GetCenter=function()
        if s.secret then return secret,secret end
        if s.edgeCase then
            local point=s.edgeCase.markers[s.gpsNode]
            return point[1]/s.nativeScale,point[2]/s.nativeScale
        end
        local x,y=drawnProjection();return x/.8,y/.8
    end,
    SetAlpha=function()s.wroteFrame=true;error("must not modify any Blizzard frame")end}
C_Navigation.GetFrame=function()return marker end
C_Navigation.WasClampedToScreen=function()
    if s.edgeCase then return s.edgeCase.markers[s.gpsNode][3] end
    return s.blind or (s.no3D and s.gpsType~=0 and s.gpsNode~=800) or select(3,drawnProjection())
end
PC:SetSetting("dungeonDistancePosition",true)
D:FocusPlayer();step(60)
eq(s.gpsReads+s.gpsWrites,0,"restricted build makes no distance request or taxi selection")
eq(PC.db.dungeonDistancePosition,nil)
eq(PC.db.dungeonMarkerPosition,false,"separate opt-in is off by default")
-- The fixture counts and rejects any accidental distance reads.
PC:SetSetting("dungeonMarkerPosition",true);step(180)
check(D.positionRecord and s.gpsWrites>0,"opt-in starts estimation on an already open dungeon map")
D:HidePlayerOverlay()
local delayedWrites=s.gpsWrites
s.renderDelay=.041
D:FocusPlayer();step(600)
check(D.positionRecord and not D.positionRecord.stale,"marker rendering delay must not be assigned to the next flight point: "..D:GetPlayerStatus())
check(math.abs(D.positionRecord.x-.4)<.00001 and math.abs(D.positionRecord.y-.45)<.00001,"delayed drawing preserves the measured location")
check(s.gpsWrites-delayedWrites<=201,"settled markers require at most twenty target changes per second")
D:HidePlayerOverlay()
D:FocusPlayer();step(110,1/20)
check(D.positionRecord and L.active,"measurement rounds remain usable at twenty frames per second: "..D:GetPlayerStatus())
local measuredAt=D.positionRecord.time
local fresh=false
for _=1,40 do
    step(1,1/20)
    check(D.positionRecord,"slow frames retain the last estimate between measurements")
    fresh=fresh or not D.positionRecord.stale
end
check(fresh and D.positionRecord.time>measuredAt,"slow frames continue producing fresh measurements")
check(math.abs(D.positionRecord.x-.4)<.00001 and math.abs(D.positionRecord.y-.45)<.00001,"slow frames do not move a stationary player")
D:HidePlayerOverlay()
s.renderDelay,s.drawnMarker,s.pendingMarker=nil,nil,nil
D:FocusPlayer();step(180)
local record=assert(D.positionRecord,D:GetPlayerStatus())
eq(record.source,"navigation-markers","explicitly selected test estimator")
check(math.abs(record.x-.4)<.00001 and math.abs(record.y-.45)<.00001,"correct on actual RFD map")
eq(L.view.seed.north,L.fix.north,"reacquisition starts at the last confirmed position")
eq(L.view.seed.west,L.fix.west)
check(D.playerFrame.Dot:IsShown(),"unavailable facing at rest uses a dot")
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
check(s.gpsWrites>writes,"open dungeon map resumes estimation automatically after combat")
step(160)
check(D.positionRecord,"fresh automatic resume")
C_SuperTrack.SetSuperTrackedQuestID(781)
step(60)
eq(D.positionRecord,nil,"player quest wins")
eq(s.selectedQuest,781)
C_SuperTrack.SetSuperTrackedQuestID(0)
for _,flag in ipairs({"secret","protected","blind"}) do
    s[flag]=true
    D:FocusPlayer();step(600)
    check(not L.active and not L.fix and not D.positionRecord,"stop on "..flag)
    if flag=="blind" then
        check(L.visibleCount==0 and L.anchorCount>0,"retain marker counts after the measurement timeout")
        check(D:GetPlayerStatus():find("markers %(0/%d+%)"),"failed scan reports its retained counts")
    end
    eq(s.gpsMode,"idle","own marker released")
    s[flag]=false
end
D:FocusPlayer();step(120)
check(D.positionRecord,"resume after test restrictions")
local survey,oldYaw=s.survey,yaw
local city=D:Get("drownedcity")
D:HidePlayerOverlay()
s.instanceID=2970
yaw=0
for i,room in ipairs({"Sunken Hollow","Ataal'Byzal"}) do
    s.subZone=room
    local bounds=PC.DungeonData.floors[city.floorIDs[i]].world
    s.survey={north=bounds[3]-.45*(bounds[3]-bounds[1]),west=bounds[4]-.4*(bounds[4]-bounds[2]),z=75}
    event("PLAYER_ENTERING_WORLD")
    check(D:Open("drownedcity"),"Drowned City map opens")
    if i == 1 then
        D.frame:Hide()
        C_SuperTrack.SetSuperTrackedQuestID(781)
        check(PC.Quests:InstallNavigationHooks())
        PC.Quests.nativeNavigation={id=781,title="Quest"}
        check(D:Open("drownedcity"))
        step(10)
        check(not PC.Quests:GetNavigationTarget() and PC.Quests.nativeNavigation,"suspend our active quest without dropping it")
        step(130)
        check(D.positionRecord and L.questID==781,"an already tracked quest allows a fix while the map is open")
        D.frame:Hide()
        eq(s.gpsMode,"quest","closing the dungeon map restores tracking")
        eq(C_SuperTrack.GetSuperTrackedQuestID(),781,"restore the same quest")
        eq(PC.Quests:GetNavigationTarget().id,781,"our own quest is still tracked after cleanup")
        local wasMoving=IsPlayerMoving
        IsPlayerMoving=function()return false end
        check(D:Open("drownedcity"));step(130)
        check(L.stationary and D.positionRecord,"keep the stationary fix")
        eq(C_SuperTrack.GetSuperTrackedQuestID(),781,"restore quest between measurements")
        IsPlayerMoving=wasMoving
        D.frame:Hide()
        check(D:Open("drownedcity"))
        step(10)
        eq(s.gpsMode,"taxi")
        C_SuperTrack.SetSuperTrackedQuestID(782)
        step(100)
        eq(C_SuperTrack.GetSuperTrackedQuestID(),782,"manual quest changes take priority while the map is open")
        check(not PC.Quests.nativeNavigation,"new selection releases our previous quest")
        D.frame:Hide()
        eq(C_SuperTrack.GetSuperTrackedQuestID(),782,"never revert a manual change on close")
        check(D:Open("drownedcity"));step(10)
        s.combat=true; event("PLAYER_REGEN_DISABLED")
        D.frame:Hide()
        eq(s.gpsMode,"taxi","no tracking write in combat")
        s.combat=false; event("PLAYER_REGEN_ENABLED")
        eq(C_SuperTrack.GetSuperTrackedQuestID(),782,"restore the saved quest after combat")
        check(D:Open("drownedcity"));step(10)
        event("QUEST_REMOVED",782)
        D.frame:Hide()
        eq(s.gpsMode,"idle","never reselect an abandoned quest")
        check(D:Open("drownedcity"))
        C_Map.ClearUserWaypoint=function()
            s.nativePoint,s.gpsMode,s.userTracking=nil,"idle",false
            event("SUPER_TRACKING_CHANGED")
            event("USER_WAYPOINT_UPDATED")
        end
        check(PC.Waypoints:NavigatePoint(37,.5,.5,"Waypoint"))
        local before=s.gpsWrites
        local started,reason=D:FocusPlayer()
        step(60)
        check(not started and reason:find("waypoint") and s.gpsWrites==before,"never replace a waypoint")
        check(D.roomAreas and #D.roomAreas==5 and not D.positionRecord,"Sunken Hollow remains visible while navigation is busy")
        SlashCmdList.PAHNSCODEX("clear")
        step(210)
        check(D.positionRecord and not D.roomAreas,"estimate resumes after the addon releases its own waypoint")
    end
    D:FocusPlayer();step(300)
    check(D.positionRecord and not D.positionRecord.stale,"Drowned City marker capture: "..D:GetPlayerStatus())
    eq(D.positionRecord.floorID,city.floorIDs[i],"room selects the measured floor")
    check(math.abs(L.fix.north-s.survey.north)<.05 and math.abs(L.fix.west-s.survey.west)<.05,"Drowned City estimate agrees with the independent camera")
    D:HidePlayerOverlay()
end
s.subZone="The Drowned City"
s.survey={north=-13412,west=2607,z=75}
event("PLAYER_ENTERING_WORLD")
check(D:Open("drownedcity"))
D:FocusPlayer();step(300)
check(D.positionRecord and D.positionRecord.floorID==city.floorIDs[1] and D.positionRecord.source=="navigation-markers"
    and not D.roomAreas,"the measured east walkway position survives overlapping floor maps")
D:HidePlayerOverlay()
s.instanceID,s.subZone,s.survey,yaw=129,nil,survey,oldYaw
event("PLAYER_ENTERING_WORLD")
check(D:Open("razorfendowns"))
D:FocusPlayer();step(180)
check(D.positionRecord,"resume in the previous dungeon")
s.worldPosition={north=s.survey.north,west=s.survey.west,z=0,instanceID=129}
step(40)
check(D.positionRecord and D.positionRecord.source=="UnitPosition","public coordinate preempts estimation")
eq(L.active,nil)
s.worldPosition=nil
-- Frozen observations from ForeverDungeonRoutes Projection.lua, commit
-- 10e1ba4c2b507617440a3b0a7f52ecd519f7766a. These are generated reference
-- inputs, not live captures. No reference renderer runs in this test.
local edgeCases={
    {width=1365.33337402,height=768,scale=0.63999998569489,fov=90,zoom=30,accept=true,markers={
        [10]={1357.3333740234,349.4464043956,true},
        [11]={1357.3333740234,311.6115377539,true},
        [13]={1357.3333740234,272.5122569706,true},
        [18]={716.7385304881,8.0000000000,true},
        [20]={1117.8346073739,8.0000000000,true},
        [21]={1357.3333740234,116.1402148815,true},
        [22]={1357.3333740234,293.9996471168,true},
        [29]={1357.3333740234,335.3577813492,true},
        [30]={1357.3333740234,139.4534889758,true},
        [38]={1357.3333740234,398.0524742151,true},
        [40]={1357.3333740234,44.9222755901,true},
        [44]={1357.3333740234,219.7308720931,true},
        [55]={1357.3333740234,171.7839553216,true},
        [58]={1357.3333740234,339.2608606205,true},
        [68]={1357.3333740234,187.1595451707,true},
        [70]={1357.3333740234,85.4328210020,true},
        [72]={1357.3333740234,255.2401048004,true},
        [75]={1357.3333740234,167.6573100832,true},
        [79]={1357.3333740234,165.3878954775,true},
        [84]={1357.3333740234,243.1567840088,true},
        [85]={1357.3333740234,216.7881328159,true},
        [87]={1357.3333740234,219.0667554494,true},
        [559]={1357.3333740234,281.9181196638,true},
        [3242]={1357.3333740234,277.3783959537,true},
    }},
    {width=2560,height=1080,scale=0.75,fov=90,zoom=18,accept=true,markers={
        [10]={1191.1166436631,8.0000000000,true},
        [11]={1126.5200078292,8.0000000000,true},
        [13]={1041.5506806229,8.0000000000,true},
        [18]={8.0000000000,663.8079698329,true},
        [20]={202.3736310733,8.0000000000,true},
        [21]={725.1499184183,8.0000000000,true},
        [22]={1077.1983985527,8.0000000000,true},
        [29]={1165.0927990841,8.0000000000,true},
        [30]={773.0277075167,8.0000000000,true},
        [38]={1300.3059131653,8.0000000000,true},
        [40]={585.2947479208,8.0000000000,true},
        [44]={934.1145369971,8.0000000000,true},
        [55]={839.4083718320,8.0000000000,true},
        [58]={1179.3088037790,8.0000000000,true},
        [68]={869.7348196708,8.0000000000,true},
        [70]={665.9989838479,8.0000000000,true},
        [72]={1006.7147845578,8.0000000000,true},
        [75]={821.0828496842,8.0000000000,true},
        [79]={834.6149361189,8.0000000000,true},
        [84]={980.6024861824,8.0000000000,true},
        [85]={928.2656796345,8.0000000000,true},
        [87]={931.5928563101,8.0000000000,true},
        [559]={1009.3670218766,8.0000000000,true},
        [3242]={1014.8704266028,8.0000000000,true},
    }},
    {width=1280,height=1024,scale=0.8,fov=100,zoom=11,accept=true,markers={
        [10]={1272.0000000000,428.9077753151,true},
        [11]={1272.0000000000,390.8557634703,true},
        [13]={1272.0000000000,351.6006515165,true},
        [18]={677.0144527746,8.0000000000,true},
        [20]={1113.3470425596,8.0000000000,true},
        [21]={1272.0000000000,195.8568494270,true},
        [22]={1272.0000000000,373.3203108004,true},
        [29]={1272.0000000000,414.7777249109,true},
        [30]={1272.0000000000,217.8862616455,true},
        [38]={1272.0000000000,477.7999166799,true},
        [40]={1272.0000000000,122.1038896836,true},
        [44]={1272.0000000000,298.8320522044,true},
        [55]={1272.0000000000,250.1790619926,true},
        [58]={1272.0000000000,418.7328809305,true},
        [68]={1272.0000000000,266.0458294770,true},
        [70]={1272.0000000000,164.3855761911,true},
        [72]={1272.0000000000,333.7098384787,true},
        [75]={1272.0000000000,247.8236627358,true},
        [79]={1272.0000000000,241.8971371283,true},
        [84]={1272.0000000000,322.3268862665,true},
        [85]={1272.0000000000,295.8623487684,true},
        [87]={1272.0000000000,298.2153216645,true},
        [559]={1272.0000000000,364.0535090506,true},
        [3242]={1272.0000000000,358.4462983427,true},
    }},
    {width=3840,height=1080,scale=1,fov=75,zoom=25,accept=true,markers={
        [10]={172.8339048677,8.0000000000,true},
        [11]={86.4829655292,65.2949336631,true},
        [13]={8.0000000000,769.0937306089,true},
        [18]={2576.6103358001,814.3710226997,false},
        [20]={1550.5406377953,807.3921317446,false},
        [21]={211.9111153745,888.3127333951,false},
        [22]={16.2474044481,638.2930612374,true},
        [29]={141.0167813541,8.0000000000,true},
        [30]={8.0000000000,847.1785122125,true},
        [38]={301.8189943046,8.0000000000,true},
        [40]={708.6093026295,830.6052554315,false},
        [44]={8.0000000000,850.8900165681,true},
        [55]={8.0000000000,833.9738523879,true},
        [58]={157.1485207429,8.0000000000,true},
        [68]={8.0000000000,845.0945883293,true},
        [70]={445.2988939037,867.2323231493,false},
        [72]={8.0000000000,813.9351805647,true},
        [75]={8.0000000000,922.0953268055,true},
        [79]={8.0000000000,757.1301718778,true},
        [84]={8.0000000000,853.0795889379,true},
        [85]={8.0000000000,850.2918849415,true},
        [87]={8.0000000000,857.8542236523,true},
        [559]={8.0000000000,1034.3548152876,true},
        [3242]={8.0000000000,1029.7476049602,true},
    }},
    {width=1365.33337402,height=768,scale=0.63999998569489,fov=90,zoom=30,accept=true,markers={
        [10]={738.6464095685,760.0000000000,true},
        [11]={780.9535732785,760.0000000000,true},
        [13]={837.2126741837,760.0000000000,true},
        [18]={1356.3029381623,49.3603448231,true},
        [20]={1357.3333740234,352.5564810644,true},
        [21]={1236.7732471260,690.9501103580,true},
        [22]={812.1315741034,760.0000000000,true},
        [29]={755.3384058123,760.0000000000,true},
        [30]={1152.4888053570,732.1967932534,true},
        [38]={669.8347768419,760.0000000000,true},
        [40]={1353.6522928831,562.3169894141,true},
        [44]={913.9122956002,760.0000000000,true},
        [55]={1018.4977351803,757.6647363597,true},
        [58]={746.5481921712,760.0000000000,true},
        [68]={964.7649767553,760.0000000000,true},
        [70]={1304.1113908492,640.6762058072,true},
        [72]={861.5388077342,760.0000000000,true},
        [75]={1074.2160746793,747.5836937969,true},
        [79]={1014.1224757846,759.2563372693,true},
        [84]={879.5831228640,760.0000000000,true},
        [85]={918.3599086004,760.0000000000,true},
        [87]={915.4071401771,760.0000000000,true},
        [559]={849.4525088586,760.0000000000,true},
        [3242]={848.7272464545,760.0000000000,true},
    }},
    {width=1365.33337402,height=768,scale=0.63999998569489,fov=90,zoom=30,accept=false,markers={
        [10]={1188.4904134330,8.0000000000,true},
        [11]={1149.3304770153,8.0000000000,true},
        [13]={1095.0802432006,8.0000000000,true},
        [18]={147.5483757421,8.0000000000,true},
        [20]={544.3665059902,8.0000000000,true},
        [21]={889.1952032806,8.0000000000,true},
        [22]={1116.5980796325,8.0000000000,true},
        [29]={1172.4071567857,8.0000000000,true},
        [30]={922.6703392266,8.0000000000,true},
        [38]={1257.7435365689,8.0000000000,true},
        [40]={800.0100700041,8.0000000000,true},
        [44]={1026.0320709708,8.0000000000,true},
        [55]={966.1959178806,8.0000000000,true},
        [58]={1181.8631171094,8.0000000000,true},
        [68]={984.9070996504,8.0000000000,true},
        [70]={851.4526148899,8.0000000000,true},
        [72]={1074.3825692090,8.0000000000,true},
        [75]={950.6699514751,8.0000000000,true},
        [79]={967.2055693981,8.0000000000,true},
        [84]={1055.7258052690,8.0000000000,true},
        [85]={1022.3263361039,8.0000000000,true},
        [87]={1024.2447119218,8.0000000000,true},
        [559]={1064.4617323345,8.0000000000,true},
        [3242]={1071.0308099389,8.0000000000,true},
    },only={[10]=true,[11]=true,[13]=true,[18]=true,[20]=true,[21]=true,[22]=true}},
}

local oldRoot,oldCVar,oldFaction,oldZoom,oldValid=WorldFrame,GetCVar,UnitFactionGroup,GetCameraZoom,C_Navigation.HasValidScreenPosition
D:HidePlayerOverlay()
UnitFactionGroup=function()return "Horde","Horde" end
GetCameraZoom=function()return s.edgeCase.zoom end
-- This recording only covers the original nodes. Treat unrecorded positions as unavailable.
C_Navigation.HasValidScreenPosition=function()
    return s.edgeCase.markers[s.gpsNode]~=nil and (not s.edgeCase.only or s.edgeCase.only[s.gpsNode]==true)
end
WorldFrame={IsForbidden=function()return false end,GetCenter=function()return s.edgeCase.width/2,s.edgeCase.height/2 end,
    GetWidth=function()return s.edgeCase.width end,GetHeight=function()return s.edgeCase.height end,
    GetEffectiveScale=function()return 1 end}
GetCVar=function(name)
    if name=="cameraFov" then return s.privateFov and secret or tostring(s.edgeCase.fov) end
    if oldCVar then return oldCVar(name) end
end
local previousSurvey=s.survey
local bounds=PC.DungeonData.floors[city.floorIDs[1]].world
s.survey={north=bounds[3]-.45*(bounds[3]-bounds[1]),west=bounds[4]-.4*(bounds[4]-bounds[2]),z=75}
s.instanceID,s.subZone=2970,"Sunken Hollow"
for i,c in ipairs(edgeCases) do
    s.edgeCase,s.nativeScale=c,c.scale
    event("PLAYER_ENTERING_WORLD")
    check(D:Open("drownedcity"))
    local changes=s.gpsWrites
    D:FocusPlayer();step(600)
    if c.accept then
        check(D.positionRecord and L.active,"screen-edge capture in viewport "..i..": "..D:GetPlayerStatus())
        local candidate=L.view.candidate
        check(candidate and math.abs(candidate.north-s.survey.north)<.1 and math.abs(candidate.west-s.survey.west)<.1,"independent edge reference in viewport "..i)
    else
        check(not D.positionRecord and not L.active,"single-edge ambiguity cannot fabricate a point")
        check(L.visibleCount>=7 and L.anchorCount==39,"ambiguous observations retain their diagnostic counts")
        local stoppedWrites=s.gpsWrites
        step(60)
        eq(s.gpsWrites,stoppedWrites,"failed geometry does not restart from the frame update")
    end
    check(s.gpsWrites-changes<=201,"edge measurements retain the twenty-switch limit")
    D:HidePlayerOverlay()
end
s.edgeCase,s.nativeScale=edgeCases[1],edgeCases[1].scale
s.privateFov=true
D:FocusPlayer();step(100)
check(not D.positionRecord and not L.active,"private camera values stop edge fitting")
s.privateFov=nil
D:HidePlayerOverlay()
WorldFrame,GetCVar,UnitFactionGroup,GetCameraZoom,C_Navigation.HasValidScreenPosition=oldRoot,oldCVar,oldFaction,oldZoom,oldValid
s.edgeCase,s.nativeScale=nil,nil
s.instanceID,s.subZone,s.survey=129,nil,previousSurvey
event("PLAYER_ENTERING_WORLD")
check(D:Open("razorfendowns"))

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
D.frame:Hide()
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
step(20);eq(calls,0,"no map scan while the dungeon map is closed")
s.no3D=true
check(D:Open("razorfendowns"))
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
check(L.active,"reopening the dungeon map restarts the enabled estimator")
step(150)
check(D.positionRecord,"automatic restart after reopening produces a fix")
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
step(24);check(L.active,"a newly available public measurement path resumes automatically")
step(160)
check(D.positionRecord)
-- A player choice while cleanup waits for combat must survive.
s.combat=true;event("PLAYER_REGEN_DISABLED")
C_SuperTrack.SetSuperTrackedQuestID(8551)
clears=s.gpsClears
s.combat=false;event("PLAYER_REGEN_ENABLED");step(15)
eq(s.gpsClears,clears);eq(s.selectedQuest,8551)
C_SuperTrack.SetSuperTrackedQuestID(0)
step(160)
check(D.positionRecord,"clearing the foreign target resumes the enabled estimate")
event("ADDON_ACTION_FORBIDDEN","OtherAddon","other")
check(not L.blocked,"unrelated action is ignored")
event("ADDON_ACTION_BLOCKED","PahnsCodex","mock")
writes=s.gpsWrites
step(60)
eq(s.gpsMode,"idle","release only the test pin")
eq(L:Resume(),nil,"no second blocked attempt in this session")
eq(s.gpsWrites,writes,"blocked session cannot rescan")
D.frame:Hide();check(D:Open("razorfendowns"))
event("PLAYER_REGEN_ENABLED");step(60)
eq(s.gpsWrites,writes,"automatic map and combat resume never retry a blocked session")
eq(s.gpsReads,0);eq(s.forbiddenCalls,0);eq(#s.errors,0)
print("Screen markers: passive defaults, blocked distance, moving RFD, combat, hidden states, foreign target and cleanup passed")
