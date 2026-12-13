-- Simulate a Horde character in Thunder Bluff looking at Azshara.
local f=assert(io.open("tests/test_integration.lua"))
local src=f:read("*a");f:close()
local setup=assert(loadstring(src:sub(1,assert(src:find("\ndo\n",1,true))-1).."\nreturn setup"))()
local PC,s,event,flush=setup(nil,{id=11,token="DRUID"})
local Q,M,P=PC.Quests,PC.Map,PC.Professions
s.mapID,s.playerLevel=1456,55
UnitFactionGroup=function()return "Horde" end
P.faction="Horde"
for _,id in ipairs(PC.professionIDs) do P.own[id]=300 end
local active,ready,live=91737,true,false
local reads={}
C_Map.GetMapInfo=function(id)
    return {mapID=id,mapType=id==947 and 1 or id==1414 and 2 or 3}
end
C_Map.GetMapChildrenInfo=function(id)
    if id==1414 then return {{mapID=1447},{mapID=1456}} end
    if id==947 then return {{mapID=1414}} end
end
C_Map.GetMapRectOnMap=function(id,parent)
    if parent==947 and id==1414 then return 0,.5,0,1 end
    if parent==1414 and id==1447 then return .5528,.6906,.304,.4418 end
    if parent==1414 and id==1456 then return .4,.45,.5,.55 end
end
C_QuestLog.GetNumQuestLogEntries=function()return active and 1 or 0 end
C_QuestLog.GetInfo=function()return {questID=active,title="Quest "..active,isHeader=false,isHidden=false} end
C_QuestLog.GetQuestObjectives=function()return {}end
C_QuestLog.ReadyForTurnIn=function()return ready end
C_QuestLog.IsComplete=function()return false end
C_QuestLog.GetNextWaypoint,C_QuestLog.GetNextWaypointForMap=nil,nil
C_QuestLog.GetQuestsOnMap=function(id)
    reads[id]=(reads[id] or 0)+1
    if id==1456 and active==91737 then return {{questID=active,x=.2,y=.3}} end
    if id==1447 and live then return {{questID=active,x=.225,y=.515}} end
    return {}
end
local create=CreateFrame
local function set(t,atlas)t.atlas=atlas end
CreateFrame=function(k,n,p,template,...)
    local w=create(k,n,p,template,...)
    if template=="PahnsCodexMapPinTemplate" then
        w.QuestBackground=w.make()
        w.QuestBackground.SetAtlas,w.Icon.SetAtlas=set,set
    end
    return w
end
C_Texture={GetAtlasInfo=function()return {width=32,height=32} end}
PC.db.showAvailableQuests=false
PC.db.showTurninOverview=true
PC.db.questCurrentZoneOnly=false
PC.db.showSources=true
PC.db.showQuestSources=true
local function draw(map)
    OpenWorldMap(map);M:RefreshPins();flush()
end
local function find(key,id)
    local found
    for _,button in ipairs(M.buttons) do
        if button.record and button.record[key]==id then
            assert(not found,"duplicate "..key.." "..id)
            found=button
        end
    end
    return found
end
event("QUEST_ACCEPTED");flush()
draw(1447)
local turn=assert(find("questID",active),"Jediga on zone map")
assert(turn.Icon.atlas=="QuestTurnin" and turn.record.npcID==8587 and turn.record.reference)
assert(#Q:GetDestinations(active,1456)==0,"a stale starting POI cannot become a turn-in")
local scroll=assert(find("sourceID",86812),"Transmuted Tincture")
assert(scroll.record.kind=="questsource" and not scroll.record.questID)
assert(scroll.Icon.texture=="Interface\\Icons\\INV_Misc_Note_01" and not scroll.QuestBackground:IsShown())
assert(table.concat(scroll.record.details,"\n"):find("Powerful Poultice",1,true))
assert(not table.concat(scroll.record.details,"\n"):find("stock",1,true))
local function miniSource()
    PC.Minimap:RefreshCandidates(1447)
    for _,bucket in pairs(PC.Minimap.buckets) do
        for _,marker in ipairs(bucket) do
            if marker.sourceID==86812 then return marker end
        end
    end
end
PC:SetSetting("showMinimapPins",true);flush()
assert(miniSource().kind=="questsource","reward uses the note on the minimap too")
assert(M:IsOccupied(scroll.record,{{questID=86812,x=scroll.record.x,y=scroll.record.y}},s.mapCanvas))
local row=scroll.record
assert(M:ShowPoint(row));flush()
assert(find("sourceID",86812).record.isPreview)
PC:SetSetting("showQuestSources",false);flush()
assert(not M.preview and not miniSource(),"source switch clears preview and minimap reward")
assert(not find("sourceID",86812) and find("questID",active),"source switch leaves hand-in visible")
PC:SetSetting("showQuestSources",true);flush()
reads={}
for _,map in ipairs({1414,947}) do
    draw(map)
    local pin=assert(find("questID",active),"missing projected hand-in on "..map)
    local dest=pin.record.zoneDestination
    assert(dest and dest.mapID==1447 and dest.x==.2251 and dest.y==.5142)
    assert(pin.Icon.atlas=="QuestTurnin")
end
for zone in pairs(reads)do assert(zone==1447,"unnecessary zone lookup "..zone)end
PC:SetSetting("showTurninOverview",false);flush()
assert(not find("questID",active),"overview off")
assert(Q:ChooseDestination(active).mapID==1447,"explicit navigation works with overview off")
draw(1447)
assert(find("questID",active),"overview off leaves the zone hand-in enabled")
PC:SetSetting("showTurninOverview",true);flush()
PC:SetSetting("questCurrentZoneOnly",true);flush()
assert(not find("questID",active),"current zone restriction")
PC:SetSetting("questCurrentZoneOnly",false);flush()
live=true;event("QUEST_POI_UPDATE");flush()
assert(find("questID",active).record.x==.225,"live zone position wins")
live=false
active=86812;event("QUEST_LOG_UPDATE");flush()
turn=assert(find("questID",active),"Ursolan hand-in")
assert(turn.record.stage=="turnin" and turn.Icon.atlas=="QuestTurnin")
assert(turn.record.mixed and not find("sourceID",active),"source and real hand-in share a click target")
ready=false;event("QUEST_LOG_UPDATE");flush()
turn=find("questID",active)
assert(not turn or turn.record.stage~="turnin","incomplete quest")
active=nil;event("QUEST_TURNED_IN");flush()
assert(not find("questID",86812),"turn-in disappears")
assert(#s.errors==0 and s.calls==0)
local clicked=assert(find("sourceID",86812))
PahnsCodexMapPinMixin.OnMouseClickAction(clicked,"LeftButton");flush()
local waypoint=assert(PC.Waypoints:PeekActive(),"click navigates to reward")
assert(waypoint.kind=="questsource" and waypoint.sourceID==86812 and not waypoint.questID)
assert(not Q.explicitQuestID,"source click never selects a quest")
assert(not find("sourceID",86812).record.members,"no duplicate active waypoint and recipe source")
local entries={}
for i=1,130 do
    entries[i]={kind="quest",mapID=1414,questID=i,stage="available",x=(i%13)/13,y=math.floor((i-1)/13)/10}
end
for i=1,2 do
    entries[#entries+1]={kind="quest",mapID=1414,questID=200+i,stage="turnin",x=i==1 and .18 or .88,y=.5}
end
PC.db.maxPins=30
local pins=M:Cluster(entries,s.mapCanvas)
local count=0
for _,pin in ipairs(pins) do if pin.stage=="turnin" then count=count+1 end end
assert(count==2 and #pins<=30,"crowded overview keeps separate hand-in locations")
print("Azshara: quest rewards, hand-in locations, overview filters and dense maps passed")
