-- Exercise the real map's attachment hooks, pooled pin and provider lifecycles,
-- plus both generations of client NPC tooltip and profession events.
local f=assert(io.open("tests/test_integration.lua"))
local src=f:read("*a");f:close()
local setup=assert(loadstring(src:sub(1,assert(src:find("\ndo\n",1,true))-1).."\nreturn setup"))()
GetNumCrafts=function()return 0 end
local PC,s,event,flush=setup()
local n=0
local function check(v,why)n=n+1;assert(v,why)end
local M,P,S=PC.Map,PC.Professions,PC.Sources
local function noop()end
local function fire(frame,name,...)
    assert(frame.scripts[name],name)(frame,...)
end
event("CRAFT_SHOW");check(P.craftOpen and P.tradeOpen)
event("CRAFT_UPDATE");event("CRAFT_CLOSE");event("CRAFT_UPDATE");flush()
check(not P.tradeOpen and not P.craftOpen)

-- Isolate recorded visits from the static profession trainer catalogue.
local getEntries,list=S.GetEntries,P.List
P.List=function()return {}end
S.GetEntries=function()return {
    {kind="trainer",id="trainer:12",npcID=12},{kind="trainer",id="trainer:10",npcID=10},
    {kind="trainer",id="trainer:10",npcID=10}
}end
local rows=P:ListTrainers();check(#rows==2 and rows[1].npcID==10 and rows[2].npcID==12)
S.GetEntries,P.List=getEntries,list

local offers=P.GetNPCOffers
P.GetNPCOffers=function(_,id)
    if id~=123 then return {} end
    return {{name="Spell",kind="training",learnable=true},{name="Recipe"}, {name="Other"}, {name="Fourth"}}
end
PC.db.showSourceTooltips=true
local modern
Enum=Enum or {};Enum.TooltipDataType={Unit=0}
TooltipDataProcessor={AddTooltipPostCall=function(id,fn)check(id==0);modern=fn end}
S.tooltipHookInstalled=nil;S:InstallTooltipHook()
s.tooltipLines={}
local data={guid="Creature-0-1-0-1-123-000001"}
modern(GameTooltip,data)
check(#s.tooltipLines==6 and S.tooltipUnits[GameTooltip]==123)
modern(GameTooltip,data);check(#s.tooltipLines==6)
fire(GameTooltip,"OnTooltipCleared");check(not S.tooltipUnits[GameTooltip])
TooltipDataProcessor=nil
GameTooltip.HasScript=function(_,key)return key=="OnTooltipSetUnit" end
GameTooltip.GetUnit=function()return "NPC","npc" end;s.trainerNPCID=123
S.tooltipHookInstalled=nil;S:InstallTooltipHook()
fire(GameTooltip,"OnTooltipSetUnit")
check(#s.tooltipLines==12 and S.tooltipUnits[GameTooltip]==123)
P.GetNPCOffers=offers

local hooks={}
hooksecurefunc=function(target,key,fn)hooks[key]=fn end
OpenWorldMap(37)
local frame=CreateFrame("Frame","WorldMapFrame",UIParent)
frame.ScrollContainer=CreateFrame("Frame",nil,frame)
for k,v in pairs(s.mapCanvas.ScrollContainer)do frame.ScrollContainer[k]=v end
frame.mapID=37;frame.acquisitions={}
frame.GetMapID=s.mapCanvas.GetMapID
frame.GetCanvas=s.mapCanvas.GetCanvas
frame.AcquirePin=s.mapCanvas.AcquirePin
frame.RemoveAllPinsByTemplate=s.mapCanvas.RemoveAllPinsByTemplate
frame.AddDataProvider=function(self,p)p:OnAdded(self)end
frame.RemoveDataProvider,frame.ResetZoom,frame.Minimize,frame.Maximize=noop,noop,noop,noop
MapCanvasPinMixin={OnReleased=function(pin)pin.nativeRelease=true end}
PC.db.mapUnlocked=true
M:TryAttach();flush()
check(M.frame==frame and M.provider:GetMap()==frame)
fire(M.drag,"OnDragStart");check(M.dragging)
frame:SetPoint("CENTER",UIParent,"CENTER",24,36)
fire(M.drag,"OnDragStop");check(not M.dragging and PC.db.mapPosition.y==36)
fire(M.captionDriver,"OnUpdate",.4);check(M.infoElapsed==0)
check(not M.wheelSurface and not hooks.ResetZoom and not hooks.InstantPanAndZoom)
M.provider:OnCanvasSizeChanged();flush()
hooks.Minimize(frame);hooks.Maximize(frame)
check(not hooks.AcquirePin and not hooks.RemoveAllPinsByTemplate)
event("QUEST_POI_UPDATE")
flush()
local desc={}
desc.Label={Name=frame:CreateFontString(),Description=frame:CreateFontString(),
    dataProvider=desc,labelInfoByType={},EvaluateLabels=noop,GetHighestPriorityLabelInfo=noop}
hooks.AddDataProvider(frame,desc);check(M.captionProvider==desc)
hooks.RemoveDataProvider(frame,desc);check(not M.captionProvider and not M.captionLabel)
M.preview={};fire(M.drag,"OnDragStart");frame:Hide()
check(not M.dragging and not M.preview)
frame:Show();flush();check(PC.db.mapPosition.x==24 and M.drag:IsShown())
local pin=CreateFrame("Button",nil,frame)
pin.SetIgnoreGlobalPinScale=function(self,val)self.ignore=val end
pin.SetScalingLimits=noop;pin.SetAlphaLimits=noop
check(not PahnsCodexMapPinMixin.CheckMouseButtonPassthrough)
M.pins[pin]=true;pin.record={}
GameTooltip.IsOwned=function(_,owner)return owner==pin end
GameTooltip:Show()
PahnsCodexMapPinMixin.OnMouseLeave(pin);check(not GameTooltip:IsShown())
GameTooltip:Show()
PahnsCodexMapPinMixin.OnReleased(pin)
check(not pin.nativeRelease and not M.pins[pin] and not pin.record and not GameTooltip:IsShown())
check(#s.errors==0,s.errors[1])

-- The core and broker use plain English when a translation callback is absent.
local q={}
C_Map=nil
assert(loadfile("PahnsCodex/Core/Core.lua"))("PahnsCodex",q)
local restricted = setmetatable({}, {__index = function() error("restricted field read") end})
local previousSecret, previousAccess = issecrettable, canaccesstable
issecrettable = function(t) return t == restricted end
check(not q.Util.IsPublic(restricted) and q.Util.IsPublic({}))
check(not q:IsConfirmedRecord(restricted))
issecrettable = nil
canaccesstable = function(t) return t ~= restricted end
check(not q.Util.IsPublic(restricted) and q.Util.IsPublic({}))
issecrettable, canaccesstable = previousSecret, previousAccess
local attempts = 0
q.eventFrame.RegisterEvent = function()
    attempts = attempts + 1
    return attempts > 1
end
check(not q:RegisterEvent("ZONE_CHANGED", noop) and not q.events.ZONE_CHANGED)
check(q:RegisterEvent("ZONE_CHANGED", noop) and #q.events.ZONE_CHANGED == 1 and attempts == 2)
q.db = {enableProfessions=true, showObjectSources=false}
check(not q:IsSourceEnabled("container") and not q:IsSourceEnabled("unknown"))
check(q:IsSourceSetting("showObjectSources") and not q:IsSourceSetting("showInns"))
check(q:GetMapName(888)=="Map 888")
assert(loadfile("PahnsCodex/Core/Broker.lua"))("PahnsCodex",q)
q.db={enableQuests=true};q.Broker.object={};q.Broker:UpdateText()
check(q.Broker.object.text=="0 quests · 0 tracked")
print("Client event lifecycle: "..n.." assertions passed")
