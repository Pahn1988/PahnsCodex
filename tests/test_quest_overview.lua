-- Overview markers retain actual zone destinations and the existing eligibility rules.
local checks=0
local function check(value,message)checks=checks+1;assert(value,message)end
local function equal(a,b,message)check(a==b,message..": "..tostring(a).." / "..tostring(b))end
local function near(a,b,message)check(math.abs(a-b)<.000001,message)end
local file=assert(io.open("tests/test_integration.lua"));local source=file:read("*a");file:close()
local make=assert(loadstring(source:sub(1,assert(source:find("\ndo\n",1,true))-1).."\nreturn setup"))()
local OPEN,REMOTE,CHAIN,OTHER,TURNIN,ACTIVE,PRE=900101,900102,900103,900104,900105,900106,900107

local function setup()
    local PC,s,event,flush=make()
    s.mapID,s.playerLevel,s.done=1429,20,{}
    s.offers,s.childrenReads,s.rectReads=0,0,0
    PC.Data.TravelZonesByContinent={[1415]={1429,1436},[1414]={1411}}
    local catalog={}
    local function quest(id,map,x,y)
        catalog[id]={name="Quest "..id,level=15,minLevel=10,coverage="reference",starts={},ends={},objectives={},
            referenceStarts={{mapID=map,x=x,y=y,npcID=id,reference=true,source="LibQuestDB"}}}
        return catalog[id]
    end
    quest(OPEN,1429,.2,.3)
    quest(REMOTE,1436,.4,.5)
    quest(CHAIN,1436,.6,.7).preQuestSingle={PRE}
    quest(OTHER,1411,.5,.5)
    quest(ACTIVE,1429,.1,.1)
    quest(900108,1429,.2,.4).minLevel=40
    quest(900109,1429,.2,.5).requiredFaction="Horde"
    quest(900110,1429,.2,.6).requiredClasses=128
    quest(900111,1429,.2,.7);s.done[900111]=true
    catalog[TURNIN]={name="Hand in",coverage="reference",starts={},ends={},objectives={},
        referenceEnds={{mapID=1436,x=.8,y=.25,npcID=500,reference=true,source="LibQuestDB"}}}
    PC.Data.Quests=catalog
    PC.Data.QuestStarterIndex,PC.Data.QuestOverviewStarterIndex=nil,nil
    local rows={{questID=TURNIN,title="Hand in",isHeader=false,isHidden=false},
        {questID=ACTIVE,title="Still active",isHeader=false,isHidden=false}}
    C_QuestLog.GetNumQuestLogEntries=function()return #rows end
    C_QuestLog.GetInfo=function(i)return rows[i]end
    C_QuestLog.IsComplete=function(id)return id==TURNIN end
    C_QuestLog.GetQuestObjectives=function(id)return{{text="Objective",type="item",finished=id==TURNIN}}end
    C_QuestLog.IsQuestFlaggedCompleted=function(id)return s.done[id]==true end
    C_QuestLog.IsQuestTrivial=function()return false end
    C_QuestLog.GetQuestsOnMap=function()s.offers=s.offers+1;return{}end
    C_QuestLog.GetNextWaypoint,C_QuestLog.GetNextWaypointForMap=nil,nil
    UnitClass=function()return "Warrior","WARRIOR",1 end
    UnitFactionGroup=function()return "Alliance"end
    C_Map.GetMapInfo=function(id)return{mapID=id,name="Map "..id,mapType=id==947 and 1 or(id==1415 or id==1414)and 2 or 3}end
    C_Map.GetMapChildrenInfo=function(id,kind,recursive)
        s.childrenReads=s.childrenReads+1
        check(kind==3 and recursive==true,"overview requests public zone children")
        local maps=id==947 and{1429,1436,1411}or PC.Data.TravelZonesByContinent[id]or{}
        local result={};for _,map in ipairs(maps)do result[#result+1]={mapID=map,mapType=3}end
        return result
    end
    local rects={
        [1415]={[1429]={.1,.3,.2,.6},[1436]={.4,.6,.5,.9}},
        [1414]={[1411]={.3,.5,.1,.4}},
        [947]={[1429]={.1,.2,.2,.3},[1436]={.3,.4,.4,.5},[1411]={.7,.8,.2,.4}},
    }
    C_Map.GetMapRectOnMap=function(zone,map)
        s.rectReads=s.rectReads+1
        local r=rects[map]and rects[map][zone];if r then return unpack(r)end
    end
    event("QUEST_LOG_UPDATE");flush()
    return PC,s,event,flush,rects
end

local function byID(entries)
    local result={}
    for _,point in ipairs(entries)do if point.questID then result[point.questID]=point end end
    return result
end

do
    local PC,s,event,flush=setup()
    local Q=PC.Quests
    equal(#Q:GetEntries(1415),0,"overview starts optional")
    equal(s.childrenReads+s.rectReads,0,"disabled overview does no zone geometry scan")
    PC:SetSetting("showQuestOverview",true);flush()
    local entries=Q:GetEntries(1415)
    local points=byID(entries)
    check(points[OPEN]and points[REMOTE],"offers from both zones appear without visiting either zone map")
    equal(#entries,2,"level, faction, class, completion and prerequisites still filter offers")
    check(not points[CHAIN]and not points[OTHER]and not points[ACTIVE],"locked, other-continent and accepted quests stay out")
    near(points[OPEN].x,.14,"zone X projects onto the continent")
    near(points[OPEN].y,.32,"zone Y projects onto the continent")
    equal(points[REMOTE].zoneDestination.mapID,1436,"remote quest keeps its actual zone")
    near(points[REMOTE].zoneDestination.x,.4,"remote quest keeps its actual coordinate")
    check(points[OPEN].reference and not points[OPEN].confirmed,"reference positions do not claim live confirmation")
    local reads=s.childrenReads+s.rectReads+s.offers
    Q:GetEntries(1415)
    equal(s.childrenReads+s.rectReads+s.offers,reads,"unchanged overview reuses geometry and eligibility results")
    check(Q:Select(REMOTE),"a remote overview quest can be selected")
    equal(Q.explicitQuestID,REMOTE,"overview selection keeps the clicked quest ID")
    equal(Q:GetEntries(1415)[2].isSelected,true,"selection updates without rebuilding the overview")
    equal(s.calls,0,"overview selection starts no navigation")
    local other=byID(Q:GetEntries(1414))
    check(other[OTHER]and not other[OPEN],"the other continent has its own quest positions")
    local world=byID(Q:GetEntries(947))
    check(world[OPEN]and world[REMOTE]and world[OTHER],"the world overview can show both continents")
    near(world[OPEN].x,.12,"world geometry is separate from cached continent geometry")
    near(world[OPEN].y,.23,"world projection uses its own rectangle")
    near(PC.Data.Quests[OPEN].referenceStarts[1].x,.2,"overview never overwrites source coordinates")
    PC:SetSetting("questCurrentZoneOnly",true);flush()
    equal(#Q:GetEntries(1415),1,"current-zone filtering applies within the overview")
    PC:SetSetting("questCurrentZoneOnly",false);flush()
    s.done[PRE]=true;event("QUEST_TURNED_IN");flush()
    check(byID(Q:GetEntries(1415))[CHAIN],"completing a prerequisite unlocks its overview marker")
    s.done[OPEN]=true;event("QUEST_TURNED_IN");flush()
    check(not byID(Q:GetEntries(1415))[OPEN],"completed offers disappear on quest state changes")
end

do
    local PC,s,event,flush=setup()
    PC:SetSetting("showTurninOverview",true);flush()
    local points=PC.Quests:GetEntries(1415)
    equal(#points,1,"turn-ins can be enabled separately from offers")
    equal(points[1].questID,TURNIN,"only completed accepted quests get question marks")
    equal(points[1].stage,"turnin","turn-in retains its distinct quest stage")
    equal(points[1].zoneDestination.mapID,1436,"turn-in opens its own zone rather than the continent coordinate")
    near(points[1].x,.56,"turn-in reference projects onto the continent")
    local destination=points[1].zoneDestination
    check(PC.Quests:Navigate(TURNIN,destination),"a referenced turn-in can be selected as the destination")
    check(PC.Waypoints:GetActive()~=nil,"quest refresh retains the selected reference turn-in")
    event("QUEST_LOG_UPDATE");flush()
    equal(PC.Waypoints:GetActive().questID,TURNIN,"unchanged quest state preserves the turn-in route")
    local ends=PC.Data.Quests[TURNIN].referenceEnds
    PC.Data.Quests[TURNIN].referenceEnds={}
    event("QUEST_LOG_UPDATE");flush()
    equal(PC.Waypoints:GetActive(),nil,"withdrawing the reference source clears only its own stale route")
    PC.Data.Quests[TURNIN].referenceEnds=ends
    PC:SetSetting("showQuests",false);flush()
    equal(#PC.Quests:GetEntries(1415),0,"master quest-destination visibility also hides overview turn-ins")
    PC:SetSetting("showQuests",true);PC:SetSetting("enableQuests",false);flush()
    equal(#PC.Quests:GetEntries(1415),0,"the disabled quest feature produces no overview pins")
end

do
    local PC,s,event,flush=setup()
    PC:SetSetting("showQuestOverview",true);PC:SetSetting("showTurninOverview",true);flush()
    OpenWorldMap(1415);PC.Map:RefreshPins();flush()
    local points=byID(s.mapCanvas.acquisitions)
    check(points[OPEN]and points[REMOTE]and points[TURNIN],"the actual provider renders optional reference markers")
    local offered,turnin
    for i,point in ipairs(s.mapCanvas.acquisitions)do
        if point.questID==OPEN then offered=PC.Map.buttons[i]end
        if point.questID==TURNIN then turnin=PC.Map.buttons[i]end
    end
    equal(offered:GetWidth(),18,"overview offer is a small exclamation mark")
    equal(turnin:GetWidth(),18,"overview turn-in is a small question mark")
    PahnsCodexMapPinMixin.OnMouseClickAction(offered,"LeftButton");flush()
    equal(PC.Quests.explicitQuestID,OPEN,"rendered overview button keeps quest selection")
    equal(s.mapOpened,1415,"a quest marker click does not force the player into its zone")
    check(PC.Quests:ShowOnMap(OPEN),"explicit show-on-map can inspect its referenced zone destination")
    flush()
    equal(s.mapOpened,1429,"explicit inspection uses the source zone")
    local preview
    for _,point in ipairs(s.mapCanvas.acquisitions)do if point.isPreview and point.questID==OPEN then preview=point end end
    check(preview~=nil,"the deliberate source preview remains visible on its zone map")
    equal(s.calls,0,"rendering and inspection create no route or waypoint")
    equal(#s.errors,0,"overview rendering stays error-free")
end

do
    local PC,s,event,flush=setup()
    PC:SetSetting("showQuestOverview",true);flush()
    C_QuestLog.GetQuestsOnMap=function(zone)
        if zone==1429 then return{{questID=OPEN,mapID=zone,x=.9,y=.1,isQuestStart=true}}end
        return{}
    end
    local points=byID(PC.Quests:GetEntries(1415))
    near(points[OPEN].x,.28,"native quest starts take priority over catalog references")
    check(points[OPEN].confirmed and not points[OPEN].reference,"native starts retain their stronger evidence")
    s.combat=true
    equal(#PC.Quests:GetEntries(1415),0,"overview reads and rendering stop in combat")
    s.combat=false;s.inside=true
    equal(#PC.Quests:GetEntries(1415),0,"outdoor overview positions are not read inside a dungeon")
end

do
    local PC,s,event,flush=make()
    C_QuestLog.GetNumQuestLogEntries=function()return 1 end
    C_QuestLog.GetInfo=function()return {questID=5944,title="In Dreams",isHeader=false,isHidden=false} end
    C_QuestLog.IsComplete=function()return true end
    C_QuestLog.GetQuestObjectives=function()return {} end
    C_QuestLog.GetNextWaypoint,C_QuestLog.GetNextWaypointForMap=nil,nil
    C_QuestLog.GetQuestsOnMap=function()return {} end
    event("QUEST_LOG_UPDATE");flush()
    local Q=PC.Quests
    equal(Q:GetDestinations(5944,1422)[1].npcID,12126,"western event hand-in")
    equal(Q:GetDestinations(5944,1423)[1].npcID,1855,"eastern alternative")
    C_QuestLog.GetQuestsOnMap=function()return {{questID=5944,x=.51,y=.25}} end
    local live=Q:GetDestinations(5944,1422)
    equal(#live,1,"one marker when the event position is available")
    near(live[1].x,.51,"live event position wins")
end

-- Real catalog, German client, no active quests. Do not fetch a whole zone on open.
do
    local PC,s,event,flush=make(nil,{token="DRUID",id=11},"deDE")
    s.mapID,s.playerLevel=1456,18
    PC.db.showAvailableQuests,PC.db.showQuestOverview=true,true
    UnitRace=function() return "Tauren","Tauren",6 end
    UnitFactionGroup=function() return "Horde" end
    C_QuestLog.GetNumQuestLogEntries=function() return 0 end
    C_QuestLog.IsQuestTrivial=function() return false end
    C_QuestLog.IsQuestDisabledForSession=function() return false end
    C_QuestLog.IsQuestFlaggedCompleted=function() return false end
    local ready,requests,reads=false,0,0
    C_QuestLog.GetTitleForQuestID=function(id)
        reads=reads+1
        if id==962 then return ready and "Schlangenflaum" or nil end
        return "Zweite Quest"
    end
    C_QuestLog.GetQuestTagInfo=function(id)
        if id~=962 then return {tagName="Schlachtzug"} end
        if ready then return {tagID=81,tagName="Dungeon"} end
    end
    C_QuestLog.RequestLoadQuestByID=function(id)
        equal(id,962,"only missing titles requested")
        requests=requests+1
    end
    event("QUEST_LOG_UPDATE");flush()
    local quest
    for _,q in ipairs(PC.Quests:ListAvailable(1456,true,{serial=701,offers={}})) do
        if q.id==962 then quest=q end
    end
    local point=quest.destinations[1]
    equal(reads,0,"no title scan for reference offers")
    local pin={record=point}
    local P=PahnsCodexMapPinMixin
    GameTooltip.SetOwner=function(self,owner) self.owner=owner;s.tooltipLines={} end
    GameTooltip.SetText=function(self,text) self.title=text end
    GameTooltip.IsOwned=function(self,owner) return self.owner==owner end
    P.OnMouseEnter(pin)
    equal(GameTooltip.title,"Serpentbloom","catalog fallback")
    equal(s.tooltipLines[1],"Dungeon","verified category available before quest data")
    equal(requests,1,"one load on hover")
    event("QUEST_DATA_LOAD_RESULT",962,true)
    equal(requests,1,"no recursive load on incomplete response")
    P.OnMouseLeave(pin)
    P.OnMouseEnter(pin)
    ready=true
    event("QUEST_DATA_LOAD_RESULT",962,true)
    equal(GameTooltip.title,"Schlangenflaum","live localized title on the same pin")
    equal(s.tooltipLines[1],"Dungeon","localized quest tag")
    equal(s.tooltipLines[2],"Verfügbare Quest","availability retained")
    equal(point.label,"Serpentbloom","shared point remains immutable")
    pin.record={kind="quest",label="Quests (2)",questCount=2,questID=962,members={point,point,
        {kind="quest",stage="available",questID=999,label="Second"}}}
    P.OnMouseEnter(pin)
    equal(GameTooltip.title,"Quests (2)","group title retained")
    equal(s.tooltipLines[2],"! Schlangenflaum · Dungeon","one localized line for repeated quest")
    equal(s.tooltipLines[3],"! Zweite Quest · Schlachtzug","other tags come from the client")
    ready=false
    P.OnMouseEnter(pin)
    GameTooltip.owner=nil
    GameTooltip.title="Other"
    ready=true
    event("QUEST_DATA_LOAD_RESULT",962,true)
    equal(GameTooltip.title,"Other","stale responses do not replace unrelated tooltips")
end

do
    local PC,s,event,flush=make()
    local Q=PC.Quests
    local catalog=PC.Data.Quests
    local count=0
    for _,q in pairs(catalog) do count=count+#(q.startItems or {}) end
    equal(count,521,"all item starts, including three legacy exceptions")
    for quest,item in pairs({[8552]=3985,[3373]=10454,[8227]=19973}) do
        equal(catalog[quest].startItems[1],item,"retained item source")
    end
    for _,id in ipairs({79358,79362,79363,91698,91877,96135,96137,96138,96294}) do
        check(#catalog[id].starts>0 and #catalog[id].startItems>0,"alternative quest giver "..id)
    end
    equal(#catalog[92415].startItems,2,"both new item variants retained")
    equal(#catalog[8308].startItems,2,"old and new item variants retained")
    local first,second=false,false
    s.mapID=1436
    C_QuestLog.GetNumQuestLogEntries=function() return 1 end
    C_QuestLog.GetInfo=function() return {questID=92742,title="Testing the Wells"} end
    C_QuestLog.GetQuestObjectives=function()
        return {{type="item",text="Jansen",finished=first},{type="item",text="Molsen",finished=second}}
    end
    C_QuestLog.IsComplete=function() return first and second end
    C_QuestLog.ReadyForTurnIn=C_QuestLog.IsComplete
    C_QuestLog.GetQuestsOnMap=function()
        if first and second then return {} end
        return {{questID=92742,x=.56619046,y=.18685717}}
    end
    C_QuestLog.GetNextWaypoint,C_QuestLog.GetNextWaypointForMap=nil,nil
    local function wells()
        event("QUEST_LOG_UPDATE");flush()
        return Q:GetDestinations(92742,1436)
    end
    local points=wells()
    equal(#points,2,"two wells, no generic duplicates")
    equal(points[1].objectiveID,254546,"Jansen sample")
    near(points[1].x,.5662,"Jansen X");near(points[1].y,.1869,"Jansen Y")
    near(points[2].x,.4608,"Molsen X");near(points[2].y,.3814,"Molsen Y")
    first=true
    points=wells()
    equal(#points,1,"Jansen complete")
    equal(points[1].objectiveID,254547,"Molsen remains")
    first,second=false,true
    points=wells()
    equal(#points,1,"Molsen complete")
    equal(points[1].objectiveID,254546,"Jansen remains")
    first=true
    points=wells()
    equal(#points,1,"only the hand-in remains")
    equal(points[1].stage,"turnin","Westfall hand-in retained")
end
print("Quest overview: "..checks.." assertions passed")
