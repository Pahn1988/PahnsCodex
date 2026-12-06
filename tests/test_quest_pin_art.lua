-- Local browsing must never steal the standard yellow quest target.
local file=assert(io.open("tests/test_integration.lua"))
local fixture=file:read("*a");file:close()
local setup=assert(loadstring(fixture:sub(1,assert(fixture:find("\ndo\n",1,true))-1).."\nreturn setup"))()
local PC,s,event,flush=setup()
local cherry,captain=79236,8551
local M,Q=PC.Map,PC.Quests
local names={[cherry]="Cherry for Your Thoughts?",[captain]="The Captain's Chest"}
local id={cherry,captain}
s.playerLevel,s.mapID=45,1434
s.mapPosition={mapID=1434,x=.3,y=.8}
local realCreate=CreateFrame
local function set(t,atlas)t.atlas=atlas end
CreateFrame=function(k,n,p,template,...)
    local w=realCreate(k,n,p,template,...)
    if template=="PahnsCodexMapPinTemplate" then
        w.QuestBackground=w.make()
        w.QuestBackground.SetAtlas,w.Icon.SetAtlas,w.Selected.SetAtlas=set,set,set
    end
    return w
end
C_Texture={GetAtlasInfo=function(atlas)
    if atlas:match("Quest%-In%-Progress") then return {width=20,height=14} end
    return {width=32,height=32}
end}
C_QuestLog.GetNumQuestLogEntries=function()return 2 end
C_QuestLog.GetInfo=function(i)return {questID=id[i],title=names[id[i]],level=40,isHeader=false,isHidden=false} end
C_QuestLog.GetQuestObjectives=function(q)
    return {{text=q==cherry and "0/1 Cherry Grog" or "0/1 Maury's Key",type="item",numRequired=1,numFulfilled=0,finished=false}}
end
C_QuestLog.GetNextWaypoint=function(q) if q==captain then return 1434,.36,.85 end end
s.selectedQuest=captain
C_SuperTrack.IsSuperTrackingQuest=function()return s.selectedQuest~=0 end
event("QUEST_LOG_UPDATE");flush()
assert(Q:Select(cherry))
OpenWorldMap(1434)
local function verify(native)
    M:RefreshPins()
    local checked={}
    for i,p in ipairs(s.mapCanvas.acquisitions)do
        local t=p.questID
        if t==captain or t==cherry then
            assert(not (native and t==captain),"don't draw a second Captain's Chest over Blizzard's pin")
            local b=M.buttons[i]
            local on=t==s.selectedQuest
            assert((p.isTracked==true)==on)
            assert(b:GetWidth()==32 and b:GetHeight()==32)
            assert(b.Icon.atlas==(on and "Quest-In-Progress-Icon-Brown" or "Quest-In-Progress-Icon-yellow"),b.Icon.atlas)
            assert(b.Icon:GetWidth()==20 and b.Icon:GetHeight()==14 and b.Icon.point[1]=="CENTER")
            assert(b.QuestBackground.atlas==(on and "UI-QuestPoi-QuestNumber-SuperTracked" or "UI-QuestPoi-QuestNumber"))
            assert(b.Selected:IsShown()==on)
            checked[t]=true
        end
    end
    assert(checked[cherry] and (native or checked[captain]),"both objectives represented")
end
verify(false)
function s.mapCanvas:ExecuteOnAllPins(fn)
    fn({questID=captain,pinTemplate="QuestPinTemplate",IsShown=function()return true end,
        GetPosition=function()return .36,.85 end})
end
verify(true)
s.mapCanvas.ExecuteOnAllPins=nil
s.selectedQuest=cherry;event("SUPER_TRACKING_CHANGED");flush();verify(false)
s.selectedQuest=0;event("SUPER_TRACKING_CHANGED");flush();verify(false)
assert(s.calls==0 and #s.errors==0)
print("The Captain's Chest and Cherry Grog: selection, tracking, atlas colors, glyphs and Blizzard duplicates passed")
