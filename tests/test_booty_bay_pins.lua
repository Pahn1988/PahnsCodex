-- Real item and area records for Cherry Grog, with nearby trainers/vendors.
local f=assert(io.open("tests/test_integration.lua"))
local src=f:read("*a");f:close()
local setup=assert(loadstring(src:sub(1,assert(src:find("\ndo\n",1,true))-1).."\nreturn setup"))()
local checks=0
local function check(v,m)checks=checks+1;assert(v,m)end
local PC,s,event,flush=setup(nil,{id=11,token="DRUID"})
local Q,M,P=PC.Quests,PC.Map,PC.Professions
s.mapID,s.playerLevel=1434,45
P.faction="Horde"
s.mapPosition={mapID=1434,x=.27,y=.775}
PC.db.showSources=true
local names={[185]="Cooking",[356]="Fishing",[129]="First Aid",[197]="Tailoring",[333]="Enchanting"}
C_SkillInfo.GetSkillLineInfoByID=function(id)
    if names[id] then return {skillID=id,name=names[id],rank=id==356 and 125 or 214,maxRank=id==356 and 150 or 225} end
    if id==171 then return {skillID=id,rank=0} end
end
local title,questID="Cherry for Your Thoughts?",79236
C_QuestLog.GetNumQuestLogEntries=function()return 1 end
C_QuestLog.GetInfo=function()return {questID=questID,title=title,level=40,isHeader=false,isHidden=false}end
C_QuestLog.GetQuestObjectives=function()return {{text="0/1 Cherry Grog",type="item",numFulfilled=0,numRequired=1,finished=false}}end
C_QuestLog.GetNextWaypoint=function()end
event("SKILL_LINES_CHANGED");event("QUEST_LOG_UPDATE");flush()
Q:Select(questID)
OpenWorldMap(1434)
local canvas=s.mapCanvas
local width,zoom,uiScale,screenHeight=836,1,1,768
GetPhysicalScreenSize=function()return screenHeight*16/9,screenHeight end
function canvas:GetEffectiveScale() return uiScale end
function canvas:GetWidth()return width end
function canvas:GetHeight()return width*2/3 end
function canvas:GetCanvasScale()return zoom end
local points=Q:GetDestinations(questID,1434)
check(#points==1 and points[1].npcID==2832 and points[1].objectiveID==4600,"one item target")
check(points[1].x==.27 and points[1].y==.772,"use the precise seller coordinate")
check(#PC.Data.Quests[questID].objectives==2,"the catalogue still retains both sources")
local get=Q.GetEntries
function Q:GetEntries(mapID)
    local rows=get(self,mapID)
    for i,p in ipairs({{.274,.736,"turnin"},{.33,.61},{.342,.625},{.40,.4},{.411,.402},{.398,.418}})do
        rows[#rows+1]={kind="quest",stage=p[3] or "objective",questID=300000+i,mapID=1434,x=p[1],y=p[2],label="Quest "..i}
    end
    return rows
end
local function inspect(w,z,scale,ui,native)
    width,zoom,uiScale=w,z,ui or 1
    if native then
        function canvas:ExecuteOnAllPins(fn)
            fn({questID=300001,pinTemplate="QuestPinTemplate",IsShown=function()return true end,
                GetPosition=function()return .274,.741 end})
        end
    else canvas.ExecuteOnAllPins=nil end
    PC.db.pinScale=scale
    M:RefreshPins()
    local visible,ids={},native and {[300001]=1} or {}
    local selected,selectedButton
    local px=uiScale*screenHeight/768
    for i,pin in ipairs(canvas.acquisitions)do
        local button=M.buttons[i]
        check(button.record==pin and button:GetParent()==canvas,"private button")
        check(math.abs(button:GetScale()*zoom-1)<1e-9,"zoom compensated")
        if pin.questID==questID then
            check(not selected and pin.x==.27 and pin.y==.772,"one selected quest at its original location")
            selected,selectedButton=pin,button
        end
        if pin.kind=="quest" or pin.kind=="trainer" or pin.kind=="vendor" then
            if pin.kind=="quest" then
                check(button:GetWidth()==(pin.stage=="turnin" and 18 or pin.stage=="available" and 26 or 32)*scale,
                    "quest objectives retain their size while turn-ins use small question marks")
            else
                check(math.abs(button:GetWidth()-4-14*scale)<1e-8,"all source symbols have equal size")
            end
            check(not button.VendorCoin,"no vendor overlay")
            check(not pin.leaderX and not pin.leaderY,"no gold guide lines")
            local r=(pin.kind=="quest" and .38*button:GetWidth() or .5*button:GetWidth()-1.5)*px
            local x=button.point[4]*px
            local y=-button.point[5]*px
            local dx=x-pin.x*w*z*px
            local dy=y-pin.y*w*z*2/3*px
            check(dx^2+dy^2<=16+1e-6,"four physical pixels total, including at high zoom")
            for _,p in ipairs(visible) do
                check(math.max(math.abs(x-p.x),math.abs(y-p.y))>=r+p.r-1.001,
                    ("overlap at width %d, zoom %g and size %g: %s and %s"):format(w,z,scale,p.name,pin.label))
            end
            visible[#visible+1]={x=x,y=y,r=r,name=pin.label}
            for _,member in ipairs(pin.members or {pin})do
                local id=member.questID or member.npcID
                if id then ids[id]=(ids[id] or 0)+1 end
            end
        end
    end
    check(selected and ids[questID]==1 and selected.isSelected,"selected once")
    check(ids[2664]==1 and ids[2663]==1 and ids[2670]==1 and ids[2626]==1,"cooking, tailoring and fishing book vendors remain reachable")
    for i=1,6 do check(ids[300000+i]==1,"each quest retains its own selection")end
    PahnsCodexMapPinMixin.OnMouseEnter(selectedButton)
    check(GameTooltip:GetText()==title and s.tooltipLines[1]==(selected.isTracked and "Tracked quest" or "Selected quest")
        and s.tooltipLines[2]=="0/1 Cherry Grog" and s.tooltipLines[3]=="Nixxrax Fillamug","primary quest and single genuine target")
    for i=4,#s.tooltipLines do
        check(not s.tooltipLines[i]:find("destinations") and not s.tooltipLines[i]:find("Nixxrax")
            and s.tooltipLines[i]~=title,"no anonymous duplicate")
    end
    return selectedButton
end
for _,height in ipairs({768,1080,1440,2160}) do
    screenHeight=height
    PixelUtil=height>=1440 and {GetPixelToUIUnitFactor=function()return 768/screenHeight end} or nil
    for _,w in ipairs({720,836,1280})do
        for _,z in ipairs({1,1.2,2,3})do
            for _,scale in ipairs({.65,1,1.75})do
                for _,ui in ipairs({.7,1,1.4}) do inspect(w,z,scale,ui) end
            end
        end
    end
end
screenHeight=768
local button=inspect(836,1,1,1,true)
check(button.record.mixed and button.ServiceBadge:IsShown(),"shared clicks and a fishing badge only when the two points cannot fit")
WorldMapFrame=CreateFrame("Frame","WorldMapFrame",UIParent)
WorldMapFrame.ScrollContainer=CreateFrame("Frame",nil,WorldMapFrame)
WorldMapFrame:Show()
local function pick (button,key,id)
    button.scripts.OnClick(button,"LeftButton")
    check(PC.UI.mapChooser:IsShown() and PC.UI.mapChoiceAction=="mixed","mixed chooser stays on world map")
    for _,row in ipairs(PC.UI.mapChoiceRows)do
        if row.entry and row.entry[key]==id then
            local x,y=row.entry.x,row.entry.y
            row.scripts.OnClick(row)
            check(not PC.UI.mapChooser:IsShown(),"map selection accepted")
            return x,y
        end
    end
    error("missing action")
end
pick(button,"questID",questID)
check(s.calls==0 and #s.errors==0,"spacing never changes native tracking")
check(Q:Navigate(questID,points[1]),"explicit navigation can use this destination")
inspect(836,1,1)
local selected
for _,r in ipairs(canvas.acquisitions)do if r.questID==questID then selected=r end end
check(selected.isActive and selected.npcID==2832,"transient waypoint and full destination share one marker")
Q:StopNavigation()
button=inspect(836,1,1,1,true)
local sx,sy=pick(button,"npcID",2626)
local dest=PC.Waypoints:GetActive()
check(dest.x==sx and dest.y==sy,"waypoint uses the clicked member's real coordinates")
Q.GetEntries=get
-- Reversed source order, a different location, another map and another
-- objective: only the generic observation near the matching seller is redundant.
local record=PC.Data.Quests[questID]
local original=record.objectives
local eventPoint=function(mapID,x,y)return {mapID=mapID,x=x,y=y,approximate=true,confirmed=true}end
record.objectives={{type="event",index=1,indexVerified=true,observed=true,points={
    eventPoint(1434,.271,.773),eventPoint(37,.271,.773),eventPoint(1434,.31,.74)}},
    original[1],{type="event",index=2,indexVerified=true,observed=true,points={eventPoint(1434,.27,.772)}}}
points=Q:BuildCatalogDestinations({id=questID,title=title,objectiveStates={
    {index=1,text="0/1 Cherry Grog",type="item"},{index=2,type="event",text="A different step"}}})
check(#points==4,"other objectives, distinct areas and maps remain intact")
record.objectives=original
C_QuestLog.IsComplete=function()return true end
Q:Refresh()
for _,target in ipairs(Q:GetDestinations(questID,1434))do
    check(target.stage=="turnin" and target.npcID==215643,"completion still leads to Tokal")
end
check(#s.errors==0,"no errors")
print("Booty Bay map and quest pins: "..checks.." assertions passed")
