-- Opening the map in combat with a pre-existing native quest pin. The mock
-- checks API use, not WoW's secure execution or real combat taint.
local f=assert(io.open("tests/test_integration.lua"))
local src=f:read("*a");f:close()
local setup=assert(loadstring(src:sub(1,assert(src:find("\ndo\n",1,true))-1).."\nreturn setup"))()
local PC,s,event,flush=setup({settings={mapZoom=true}})
local M=PC.Map
local checks=0
local function check(v,m)checks=checks+1;assert(v,m)end

s.mapID=1434
OpenWorldMap(1434)
local frame=CreateFrame("Frame","WorldMapFrame",UIParent)
frame.mapID=1434
frame.ScrollContainer=CreateFrame("Frame",nil,frame)
for k,v in pairs(s.mapCanvas.ScrollContainer)do frame.ScrollContainer[k]=v end
local zoom,ui=1,.85
local art=CreateFrame("Frame",nil,frame.ScrollContainer)
art:SetSize(836,836*2/3)
function art:GetEffectiveScale() return ui*zoom end
function frame:GetMapID()return self.mapID end
function frame:GetCanvas()return art end
function frame:GetCanvasScale()return zoom end
function frame:AddDataProvider(p)p:OnAdded(self) end
local levels={GetValidFrameLevel=function()return 2051 end}
function frame:GetPinFrameLevelsManager()return levels end
local forbidden,reads=0,0
local function fail()
    forbidden=forbidden+1
    error("protected call or mutation of native pin state")
end
local watched={AcquirePin=true,RemoveAllPinsByTemplate=true,ReleasePin=true,SetPinPosition=true,
    InstantPanAndZoom=true,ResetZoom=true,SetPanTarget=true,SetZoomTarget=true,
    SetFocusedQuestID=true,ClearFocusedQuestID=true,SetMouseWheelZoomMode=true,
    CheckMouseButtonPassthrough=true,SetPassThroughButtons=true,RefreshAllDataProviders=true}
for name in pairs(watched)do frame[name]=fail end
local scroll=frame.ScrollContainer
scroll.InstantPanAndZoom,scroll.ResetZoom,scroll.SetPanTarget,scroll.SetZoomTarget=fail,fail,fail,fail
-- The retained targets belong to Blizzard and are checked even if the
-- currentScale field has been cleared by MarkCanvasDirty.
local targets={targetScale=zoom,targetScrollX=.27,targetScrollY=.77}
local methods=getmetatable(scroll).__index
setmetatable(scroll,{
    __index=function(_,k)return targets[k] or methods[k]end,
    __newindex=function(t,k,v)if targets[k]then fail()else rawset(t,k,v)end end
})
local function nativeWheel(_,delta)
    zoom=delta>0 and 2.14 or 1
    targets.targetScale=zoom
    M.provider:OnCanvasScaleChanged()
end
scroll:SetScript("OnMouseWheel",nativeWheel)
hooksecurefunc=function(_,method)if watched[method]then fail()end end
MapCanvasPinMixin={CheckMouseButtonPassthrough=fail,SetPosition=fail,SetDataProvider=fail}
local native=setmetatable({
    questID=197,pinTemplate="QuestPinTemplate",lastOwningMapID=1434,
    IsShown=function()return true end,
    GetPosition=function()return .301169,.429050 end,
    SetPosition=fail,SetPassThroughButtons=fail,SetScale=fail,Hide=fail,Show=fail,
},{__newindex=fail})
function frame:ExecuteOnAllPins(fn)
    if s.combat then fail()end
    reads=reads+1
    fn(native)
end
PC.db.showQuests,PC.db.showSources=true,false
PC.db.enableDungeons=false
function PC.Quests:GetEntries(mapID)
    return {{kind="quest",questID=197,mapID=mapID,x=.301169,y=.429050,label="Native quest"},
        {kind="quest",questID=79236,mapID=mapID,x=.27,y=.772,isSelected=true,label="Cherry for Your Thoughts?"},
        {kind="quest",questID=300001,mapID=mapID,x=.274,y=.741,label="Turn in",stage="turnin"}}
end
M:TryAttach();flush()
local provider=M.provider
local button=M.buttons[1]
local function verify()
    check(button==M.buttons[1] and button:IsShown() and button:GetParent()==art,"private button restored")
    check(button:GetFrameLevel()==2051 and #frame.acquisitions==2,"native levels read, no duplicate for quest 197")
    check(not button.CheckMouseButtonPassthrough and not PahnsCodexMapPinMixin.SetPosition,"no native pin behavior")
    for visible in pairs(M.pins)do
        local p=visible.record
        local dx=(visible.point[4]-p.x*art:GetWidth()*zoom)*ui
        local dy=(-visible.point[5]-p.y*art:GetHeight()*zoom)*ui
        check(p.questID~=197 and math.abs(visible.scale*zoom-1)<1e-7 and dx^2+dy^2<=16.000001,"own marker aligned")
    end
end
verify()
check(scroll:GetScript("OnMouseWheel")==nativeWheel and not M.wheelSurface,"no addon wheel interception on upgrade")
check(not PC:SetSetting("mapZoom",true),"old preference cannot re-enable the unsafe zoom")
-- Combat can start on the frame that opens the map, before the regen
-- event reaches the addon. Closing with Esc refreshes quest details again.
scroll.scripts.OnMouseWheel(scroll,1);verify()
frame:Hide()
local before=reads
s.combat=true
frame:Show();provider:RefreshAllData(true);provider:OnShow()
event("PLAYER_REGEN_DISABLED")
frame:Hide();provider:RefreshAllData();flush()
check(not frame:IsShown() and reads==before and forbidden==0,"attack, M then Esc never update native map state")
check(scroll.targetScale==2.14 and scroll.targetScrollX==.27 and scroll.targetScrollY==.77,"retained zoom and pan survive unchanged")
s.combat=false;event("PLAYER_REGEN_ENABLED");flush()
frame:Show();flush()
scroll.scripts.OnMouseWheel(scroll,-1);flush();verify()
-- Reverse a zoom before the first deferred redraw completes.
zoom=1.25;provider:OnCanvasScaleChanged();verify()
zoom=1;provider:OnCanvasScaleChanged();verify()
for i=1,4 do
    local before=reads
    s.combat=true;event("PLAYER_REGEN_DISABLED")
    frame:Hide();frame:Show()
    provider:OnShow()
    provider:RefreshAllData(true)
    provider:OnMapChanged()
    provider:OnCanvasScaleChanged()
    provider:OnCanvasSizeChanged()
    event("QUEST_POI_UPDATE");flush()
    check(frame:IsShown() and native:IsShown() and not button:IsShown(),"native map is available in combat")
    check(reads==before and M.refreshPending and forbidden==0,"no protected calls or native pin reads in combat")
    s.combat=false;event("PLAYER_REGEN_ENABLED");flush()
    check(not M.refreshPending and reads>before,"own layer returns after battle")
    verify()
end
frame:Hide();check(not button.record and not next(M.pins),"closing map releases data")
frame:Show();flush();verify()
local probes=0
issecurevariable=function(t,k)
    probes=probes+1
    check(t==scroll and targets[k],"diagnostics only probe scroll target ownership")
    if k=="targetScrollX"then return false,"OtherAddon"end
    return true,nil
end
local debug=PC:DebugText()
check(probes==3 and debug:find("targetScale true nil",1,true) and debug:find("targetScrollX false OtherAddon",1,true),"keep actual client attribution")
s.combat=true;PC:DebugText();s.combat=false
check(probes==3,"no probes during combat")
check(#s.errors==0 and forbidden==0 and s.forbiddenCalls==0,s.errors[1] or "no shared pin modifications")
print("Combat world map with native quest 197: "..checks.." assertions passed")
