-- Real module lifecycle with controlled Forever quest-log and map responses.
local file=assert(io.open("tests/test_integration.lua"))
local source=file:read("*a");file:close()
local setup=assert(loadstring(source:sub(1,assert(source:find("\ndo\n",1,true))-1).."\nreturn setup"))()
local PC,s,event,flush=setup()
local Q,M=PC.Quests,PC.Map
local tests=0
local function check(value,message)
    tests=tests+1
    assert(value,message)
end
local function indexed(entries)
    local result={}
    for _,point in ipairs(entries) do
        local id=point.questID or point.id
        check(not result[id],"duplicate marker "..id)
        result[id]=point
    end
    return result
end
local plain,again,daily,weekly,task,offer,closed,flagged=99001,99002,99003,99004,96912,96075,99005,99006
local unknown,worldOnly=99007,99008
local rows={{questID=plain},{questID=again},{questID=daily,frequency=1},{questID=weekly,frequency=2},
    {questID=task},{questID=unknown},{questID=worldOnly}}
local ended={[plain]=true,[again]=true,[daily]=true,[weekly]=true,[task]=true,[unknown]=true,[worldOnly]=true}
local function reference(x,y)
    return {mapID=1434,x=x,y=y,reference=true}
end
local counts={reads=0,waypoints=0,offers=0}
s.mapID,s.playerLevel=1434,60
PC.Data.Quests={
    [plain]={referenceEnds={reference(.1,.1),reference(.1,.1)}},
    [again]={specialFlags=1,referenceEnds={reference(.3,.3)}},
    [daily]={referenceEnds={reference(.6,.4)}},
    [weekly]={referenceEnds={reference(.8,.8)}},
    [flagged]={specialFlags=1,minLevel=10,level=60,starts={reference(.8,.3)}},
}
PC.Data.QuestStarterIndex,PC.Data.QuestOverviewStarterIndex=nil,nil
PC.Data.TravelZonesByContinent={[1415]={1434,1453,1436},[1414]={1446}}
C_Map.GetMapInfo=function(id)
    return {mapID=id,mapType=id==947 and 1 or (id==1414 or id==1415) and 2 or 3}
end
C_Map.GetMapChildrenInfo=function(id)if id~=1414 then return {{mapID=1434}} end end
C_Map.GetMapRectOnMap=function(id,parent)
    if parent==947 and id==1415 then return .5,1,0,1 end
    if parent==947 and id==1414 then return 0,.5,0,1 end
    if parent==1415 and id==1434 then return .1,.9,.1,.9 end
    if parent==1415 and id==1436 then return .1,.2,.4,.5 end
    if parent==1415 and id==1453 then return .1,.2,.3,.4 end
    if parent==1414 and id==1446 then return 0,1,0,1 end
end
C_QuestLog.GetNumQuestLogEntries=function() return #rows end
C_QuestLog.GetInfo=function(i)
    local r=rows[i]
    return {questID=r.questID,frequency=r.frequency,title="Quest "..r.questID,isHeader=false,isHidden=false}
end
C_QuestLog.GetQuestObjectives=function()return {{type="item",text="Done",finished=true}} end
C_QuestLog.ReadyForTurnIn=function(id)
    counts.reads=counts.reads+1
    if id~=daily then return ended[id] end
end
C_QuestLog.IsComplete=function(id)return id==daily or id==weekly end
C_QuestLog.IsRepeatableQuest=function(id)return id==99009 end
C_QuestLog.IsQuestFlaggedCompleted=function(id)return id==closed or id==flagged or id==99009 end
C_QuestLog.IsQuestTrivial=function()return false end
C_QuestLog.GetNextWaypoint=function(id)
    if id==unknown then counts.waypoints=counts.waypoints+1;return 1453,.2,.4 end
    if id==again then return 1434,.32,.28 end
end
C_QuestLog.GetNextWaypointForMap=function(id,map)
    if id==plain and map==1453 then return .5,.5 end
    if id==daily and map==1434 then return .58,.41 end
    if id==unknown and map==1434 then return .5,.5 end
end
local function start(id,x,y,extra)
    return {questID=id,mapID=1434,x=x,y=y,isQuestStart=true,isDaily=extra}
end
local starts={start(offer,.1,.1),start(closed,.2,.4),start(flagged,.43,.65),
    start(99009,.4,.25),start(99010,.75,.14,true),start(99011,.92,.6)}
C_QuestLog.GetQuestsOnMap=function(map)
    counts.offers=counts.offers+1
    if map==1434 then return starts end
    if map==947 then return {{questID=worldOnly,mapID=947,x=.9,y=.3,isQuestStart=false}} end
    return {}
end
local original=CreateFrame
local function atlas(self,name)self.atlas=name end
CreateFrame=function(kind,name,parent,template,...)
    local frame=original(kind,name,parent,template,...)
    if template=="PahnsCodexMapPinTemplate" then
        frame.Icon.SetAtlas=atlas
        local create=frame.CreateTexture
        function frame:CreateTexture(...)
            local t=create(self,...);t.SetAtlas=atlas;return t
        end
    end
    return frame
end
C_Texture={GetAtlasInfo=function()return {width=32,height=32} end}
event("QUEST_ACCEPTED");flush()
check(Q:Get(plain).isComplete,"ready beats a stale negative completion flag")
check(Q:Get(daily).isComplete,"missing readiness falls back to completion")
check(Q:Get(weekly).recurrence=="weekly" and Q:Get(task).recurrence=="weekly","frequency and season task")
check(Q:Get(daily).recurrence=="daily" and Q:Get(again).recurrence=="repeatable","daily and catalog repeat")
check(#Q:GetEntries(947)==0,"overview opt-outs also hide direct world POIs")
local zone=indexed(Q:GetEntries(1434))
check(not zone[unknown],"an intermediate route cannot duplicate a generic target in another zone")
check(zone[plain] and zone[plain].stage=="turnin" and zone[plain].reference,"deduplicated local reference hand-in")
check(zone[again].x==.32 and zone[daily].x==.58,"live hand-in coordinates refine same-zone references")
check(zone[offer].recurrence=="weekly" and zone[offer].stage=="available","active weekly offer")
check(zone[flagged] and zone[99009] and zone[99009].recurrence=="repeatable","explicit re-offers after previous completion")
check(not zone[closed] and zone[99010].recurrence=="daily","one-time completion and daily POI")
check(not indexed(Q:GetEntries(1453))[plain],"an intermediate waypoint is not a turn-in")
PC:SetSetting("showQuestOverview",true);PC:SetSetting("showTurninOverview",true);flush()
local world=indexed(Q:GetEntries(947))
check(world[again].zoneDestination.x==.32 and world[daily].zoneDestination.x==.58,"overview keeps the live destinations")
check(world[worldOnly] and world[worldOnly].x==.9,"direct world fallback")
check(world[unknown] and world[unknown].zoneDestination.mapID==1453,"omitted child zone with a generic waypoint")
check(world[task] and world[task].zoneDestination.mapID==1446,"season task in Tanaris")
check(world[plain] and math.abs(world[plain].x-.59)<.000001,"world via continent")
check(counts.waypoints==1,"one generic lookup for all overview zones")
local before=counts.offers
local keys={"showNormalQuests","showRepeatableQuests","showDailyQuests","showWeeklyQuests"}
local ids={{plain,99011},{again,99009},{daily,99010},{weekly,offer}}
for mask=0,15 do
    for i,key in ipairs(keys) do PC:SetSetting(key,math.floor(mask/2^(i-1))%2==1) end
    flush()
    local points=indexed(Q:GetEntries(947))
    local list=indexed(Q:ListForDisplay())
    for i,pair in ipairs(ids) do
        for _,id in ipairs(pair) do
            check((points[id]~=nil)==PC.db[keys[i]],"type filter on overview "..id)
            check((list[id]~=nil)==PC.db[keys[i]],"type filter on list "..id)
            check(Q:IsVisibleQuest(id,1434,id==pair[1] and "turnin" or "available")==PC.db[keys[i]],"retained target follows filter")
        end
    end
end
check(counts.offers==before,"switching types reuses zone and overview snapshots")
check(indexed(Q:GetEntries(1415))[plain] and not indexed(Q:GetEntries(1415))[task],"continent boundaries")
OpenWorldMap(1434);M:RefreshPins();flush()
local button
for _,b in ipairs(M.buttons) do
    if b.record and b.record.questID==plain then button=b end
end
check(button and button.Icon.atlas=="QuestTurnin","turn-in visible beside the weekly offer")
check(button.QuestBadge and button.QuestBadge.atlas=="QuestDaily","co-located blue offer")
check(button.WeeklyBadge and button.WeeklyBadge:IsShown() and button.WeeklyBadge:GetText()=="W","weekly badge")
PahnsCodexMapPinMixin.OnMouseEnter(button)
check(table.concat(s.tooltipLines,"\n"):find("Weekly quest",1,true),"group tooltip includes category")
PC:SetSetting("showWeeklyQuests",false);flush()
check(not indexed(Q:GetEntries(1434))[offer],"weekly toggle also filters zone offers")
check(not button.WeeklyBadge:IsShown() and not button.QuestBadge:IsShown(),"pooled badges cleared")
PC:SetSetting("showWeeklyQuests",true);flush()
local b={kind="quest",questID=again,stage="turnin",recurrence="repeatable",label="Repeat",x=.2,y=.3,details={}}
PahnsCodexMapPinMixin.OnAcquired(button,b)
check(button.Icon.atlas=="QuestRepeatableTurnin","blue repeat hand-in")
local native={{questID=again,x=.8,y=.6,template="QuestPinTemplate"}}
check(not M:IsOccupied(b,native,s.mapCanvas),"old objective with the same ID cannot hide a distant turn-in")
native[1].x,native[1].y=b.x,b.y
check(M:IsOccupied(b,native,s.mapCanvas),"no duplicate at an identical native marker")
ended[weekly]=false
event("QUEST_POI_UPDATE");flush()
check(not Q:Get(weekly).isComplete and not indexed(Q:GetEntries(1434))[weekly],"public false is authoritative even when IsComplete remains true")
starts={}
rows={{questID=offer},{questID=92748},{questID=92752}}
ended[offer],ended[92748],ended[92752]=true,true,true
event("QUEST_LOG_UPDATE");flush()
local handIns=indexed(Q:GetEntries(947))
check(handIns[offer].stage=="turnin" and handIns[offer].zoneDestination.npcID==227853,"Pix Xizzix hand-in")
check(handIns[92748].zoneDestination.mapID==1453 and handIns[92752].zoneDestination.mapID==1436,"cross-zone hand-ins in opposite directions")
check(not handIns[flagged],"completion history cannot re-enable a static starter")
rows={};event("QUEST_TURNED_IN");flush()
check(not indexed(Q:GetEntries(947))[offer],"no speculative weekly after hand-in")
check(#s.errors==0 and s.calls==0,"filters and pins leave navigation untouched")
print("Quest recurrence and turn-ins: "..tests.." assertions passed")
