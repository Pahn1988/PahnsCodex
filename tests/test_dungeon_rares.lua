local f=assert(io.open("tests/test_integration.lua"))
local src=f:read("*a"); f:close()
local setup, secret=assert(loadstring(src:sub(1,src:find("\ndo\n",1,true)-1).."\nreturn setup,SECRET"))()
DEAD="Tot"
local pc,s,event,flush=setup(nil,nil,"deDE")
local d,r,j=pc.Dungeons,pc.DungeonRares,pc.DungeonGuide
local units,hidden,dead={},{},{}
local function guid(id) return "Creature-0-1-189-1-"..id.."-00001" end
local original=UnitGUID
UnitGUID=function(unit) return units[unit] or original(unit) end
UnitIsVisible=function(unit) return not hidden[unit] end
UnitIsDead=function(unit) return dead[unit] or false end
C_Timer.NewTicker=function(delay,fn)
    assert(delay>=1)
    return {tick=fn,Cancel=function(self) self.cancelled=true end}
end
local function enter(id,map,reload)
    s.inside,s.instanceID,s.mapID,s.allowDungeonPositionReads=true,id,map,true
    event("PLAYER_ENTERING_WORLD",false,reload or false)
    flush()
    assert(#s.errors==0,s.errors[1])
end
local function markerFor(key)
    for _,m in ipairs(d.markers)do if m:IsShown() and m.record.id==key then return m end end
    error(key)
end
local iron="sm_graveyard:1:2"
local azshir="sm_graveyard:1:3"
local champion="sm_graveyard:1:5"
enter(189,302)
assert(not r.frame and not r.ticker and r:Status(iron)=="unknown")
local reads=s.worldPositionReads+s.locationReads
pc:SetSetting("showRareWindow",true); flush()
assert(s.worldPositionReads+s.locationReads==reads)
assert(r.frame:IsShown() and #r.rows==3 and r.frame.lines[1].status.text=="Nicht verfügbar")
local window = r.frame
local width = window:GetWidth()
local height = window:GetHeight()
assert(width <= 198 and height >= 66 and height <= 81)
assert(-window.lines[3].point[3] >= -window.lines[2].point[3] + window.lines[2]:GetStringHeight())
assert(window:IsMovable() and window:GetScript("OnDragStart"))
local tooltipOwner, tooltipAnchor
local oldSetOwner, oldIsOwned = GameTooltip.SetOwner, GameTooltip.IsOwned
GameTooltip.SetOwner = function(_, owner, anchor) tooltipOwner, tooltipAnchor = owner, anchor end
GameTooltip.IsOwned = function(_, owner) return tooltipOwner == owner end
window:GetScript("OnEnter")(window)
assert(tooltipOwner == window and GameTooltip:IsShown() and GameTooltip:GetText()=="Mit links ziehen")
assert(tooltipAnchor == "ANCHOR_TOP", "show the drag hint above the rare boss window")
window:GetScript("OnDragStart")(window)
assert(not GameTooltip:IsShown())
window:SetPoint("TOPLEFT",UIParent,"TOPLEFT",54,-187)
window:GetScript("OnDragStop")(window)
assert(pc.db.rareWindowPosition.x==54 and pc.db.rareWindowPosition.y==-187)
window:GetScript("OnEnter")(window)
tooltipOwner = UIParent
window:GetScript("OnLeave")(window)
assert(GameTooltip:IsShown(), "keep other tooltips open")
GameTooltip:Hide()
s.combat=true
window:GetScript("OnEnter")(window)
window:GetScript("OnDragStart")(window)
window:GetScript("OnDragStop")(window)
assert(not GameTooltip:IsShown() and pc.db.rareWindowPosition.x==54)
s.combat=false
GameTooltip.SetOwner, GameTooltip.IsOwned = oldSetOwner, oldIsOwned
assert(d:Show("sm_graveyard",1))
local m=markerFor(iron)
local function animate()
    local pulse={playing=false}
    function pulse:CreateAnimation(kind)
        assert(kind=="Alpha")
        return {SetFromAlpha=function()end,SetToAlpha=function()end,SetDuration=function()end,SetSmoothing=function()end}
    end
    function pulse:SetLooping(mode) assert(mode=="BOUNCE") end
    function pulse:IsPlaying() return self.playing end
    function pulse:Play() self.playing=true end
    function pulse:Stop() self.playing=false end
    return pulse
end
local texture=m.CreateTexture
m.CreateTexture=function(...)
    local t=texture(...);t.CreateAnimationGroup=animate;return t
end
units.target=secret;event("PLAYER_TARGET_CHANGED")
units.target=guid(6489);hidden.target=true;event("PLAYER_TARGET_CHANGED")
hidden.target=false;dead.target=secret;event("PLAYER_TARGET_CHANGED")
event("UNIT_DIED",secret)
assert(not m.ring and not r.ticker and r:Status(iron)=="unknown")
dead.target=false;event("PLAYER_TARGET_CHANGED")
assert(m.ring:IsShown() and m.pulse:IsPlaying() and r:Status(iron)=="live")
assert(r.frame.lines[1].status.text=="In Sicht" and r:Status(azshir)=="unknown")
assert(window:GetWidth()==width and window:GetHeight()==height)
m.scripts.OnEnter(m)
assert(s.tooltipLines[1]=="Rareboss · In Sicht")
pc:SetSetting("pulseRareBosses",false);flush()
assert(m.ring:IsShown() and not m.pulse:IsPlaying())
pc:SetSetting("pulseRareBosses",true);flush()
assert(m.pulse:IsPlaying())
units.nameplate2=guid(6489);event("NAME_PLATE_UNIT_ADDED","nameplate2")
units.target=nil;event("PLAYER_TARGET_CHANGED")
assert(m.ring:IsShown())
local ticker=r.ticker
units.nameplate2=nil;event("NAME_PLATE_UNIT_REMOVED","nameplate2")
assert(r:Status(iron)=="seen" and r.frame.lines[1].status.text=="Gesichtet")
assert(not m.ring:IsShown() and not m.pulse:IsPlaying() and ticker.cancelled and not r.ticker)
units.mouseover=guid(6490);event("UPDATE_MOUSEOVER_UNIT")
assert(r:Status(azshir)=="live")
units.mouseover=nil;r.ticker.tick()
assert(r:Status(azshir)=="seen" and not r.ticker)
units.party2target=guid(6488);event("UNIT_TARGET","party2")
assert(r:Status(champion)=="live")
s.combat=true
event("UNIT_DIED",guid(6488))
assert(r:Status(champion)=="dead" and markerFor(champion).Dead:IsShown())
units.party2target=nil;s.combat=false;event("PLAYER_REGEN_ENABLED");flush()
units.focus=guid(6489);event("PLAYER_FOCUS_CHANGED")
assert(m.pulse:IsPlaying())
assert(d:Show("sm_cathedral",1))
assert(not m.ring:IsShown() and not m.pulse:IsPlaying() and not m.dead)
s.mapID=305;event("ZONE_CHANGED_INDOORS");flush();assert(not r.frame:IsShown())
s.mapID=302;event("ZONE_CHANGED_INDOORS");flush();assert(r.frame:IsShown())
dead.focus=true;r.ticker.tick();units.focus=nil
assert(r:Status(iron)=="dead")
enter(189,302,true)
assert(r:Status(iron)=="dead" and r:Status(champion)=="dead")
enter(189,302)
assert(r:Status(iron)=="unknown" and r:Status(champion)=="unknown")
units.boss1=guid(6490);event("INSTANCE_ENCOUNTER_ENGAGE_UNIT")
assert(r:Status(azshir)=="live")
units.boss1=nil;event("INSTANCE_ENCOUNTER_ENGAGE_UNIT")
assert(r:Status(azshir)=="seen")
units.nameplate4=guid(6489)
C_NamePlate={GetNamePlates=function()
    return {{GetUnit=function()return "nameplate4" end},
            {IsForbidden=function()return true end,GetUnit=function()error("forbidden plate")end}}
end}
enter(189,302)
assert(r:Status(iron)=="live")
pc:SetSetting("showDungeonBosses",false);flush()
assert(r.frame:IsShown() and r:Status(iron)=="live")
pc:SetSetting("showRareWindow",false);flush()
assert(not r.instanceID and not r.ticker and not r.frame:IsShown())
C_NamePlate=nil;units.nameplate4=nil
pc:SetSetting("showRareWindow",true)
pc:SetSetting("showDungeonBosses",true);flush()
enter(3039,1030391)
assert(#r.rows==1 and r.rows[1].name=="Kroog")
assert(window:GetWidth()<width and window:GetHeight()==36)
units.target=guid(262716);event("PLAYER_TARGET_CHANGED")
assert(r.frame.lines[1].status.text=="In Sicht")
units.target=nil
enter(229,252)
assert(d:Show("lowerblackrock",3))
local shared="lowerblackrock:1:3"
local pin=markerFor(shared)
local ref=j:GetReference("lowerblackrock",pin.record)
local other=ref.portraitCreatureID==9217 and 9218 or 9217
units.target=guid(other);event("PLAYER_TARGET_CHANGED")
assert(r:Status(shared)=="live" and pin.ring:IsShown())
pin.scripts.OnClick(pin)
assert(j.details.reference.creatureID==other)
event("UNIT_DIED",guid(other))
assert(not pin.dead and not pin.ring:IsShown())
event("UNIT_DIED",guid(ref.portraitCreatureID))
assert(pin.dead and pin.Dead:IsShown())
units.target=nil
enter(36,291)
event("BOSS_KILL",3676,"Miner Johnson")
assert(r:Status("deadmines:1:2")=="dead")
pc:SetSetting("enableDungeons",false);flush()
assert(not r.frame:IsShown() and not r.ticker and not r.instanceID)
pc:SetSetting("enableDungeons",true);flush()
assert(r.frame:IsShown() and r:Status("deadmines:1:2")=="dead")
pc:SetSetting("showRareWindow",false);flush()
assert(not r.frame:IsShown())
local entries,pins=0,0
for _,instance in ipairs(d:List()) do
    enter(instance.instanceID,instance.floorIDs[1])
    for _,boss in ipairs(j:GetBosses(instance.id)) do
        if boss.kind=="rare" then
            assert(r.stops[boss.id],boss.name)
            entries=entries+1
        end
    end
    for _,floor in ipairs(instance.floorIDs) do
        for _,boss in ipairs(d:GetBosses(instance.id,floor))do
            if boss.kind=="rare" then
                local id=assert(r.stops[boss.id])[1]
                units.target=guid(id);event("PLAYER_TARGET_CHANGED")
                assert(r:Status(boss.id)=="live",boss.name)
                units.target=nil;event("PLAYER_TARGET_CHANGED")
                pins=pins+1
            end
        end
    end
end
s.inside=false;event("PLAYER_ENTERING_WORLD");flush()
assert(entries==39 and pins==33 and not r.instanceID and not r.ticker)
assert(#pc.errors==0 and #s.errors==0,s.errors[1])
assert(s.calls==0)
local reload, again, enterWorld, settle = setup(PahnsCodexDB,nil,"enUS")
again.inside,again.instanceID,again.mapID,again.allowDungeonPositionReads=true,2970,1029701,true
reload:SetSetting("showRareWindow",true)
enterWorld("PLAYER_ENTERING_WORLD",false,true);settle()
local rares = reload.DungeonRares
local panel = rares.frame
local _,_,_,x,y = panel:GetPoint()
assert(x==54 and y==-187 and panel:IsShown())
assert(#rares.rows==3 and panel:GetWidth()<=198 and panel:GetHeight()==66)
assert(panel.lines[1].status.text=="Not available")
panel:GetScript("OnEnter")(panel)
assert(GameTooltip:GetText()=="Left-drag to move")
rares.rows[1].name=string.rep("Long ",9)
rares:ShowWindow()
assert(panel:GetWidth()==198 and panel:GetHeight()>66)
assert(-panel.lines[2].point[3]>=18+panel.lines[1]:GetStringHeight())
assert(#again.errors==0 and #reload.errors==0)
print("Dungeon rares: 39 guide entries, 33 map markers, sightings, deaths, recycled pins, wings and instance resets passed")
