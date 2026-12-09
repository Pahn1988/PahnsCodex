-- Reproduce the live Dire Maul report with the actual manifest and dungeon data.
local checks=0
local function check(value,message)checks=checks+1;assert(value,message)end
local function equal(a,b,message)check(a==b,message..": "..tostring(a).." / "..tostring(b))end
local file=assert(io.open("tests/test_integration.lua"))
local source=file:read("*a");file:close()
local make=assert(loadstring(source:sub(1,assert(source:find("\ndo\n",1,true))-1).."\nreturn setup"))()

local function setup()
    local PC,state,event,flush=make()
    state.inside,state.instanceID,state.mapID,state.allowDungeonPositionReads=true,429,1444,true
    state.worldPosition=nil
    C_Map.GetPlayerMapPosition=function()return nil end
    local native=CreateFrame("Frame","WorldMapFrame",UIParent)
    native:SetSize(1024,768);native:SetFrameStrata("HIGH")
    native.ScrollContainer=CreateFrame("Frame",nil,native)
    native.ScrollContainer:SetSize(900,600)
    native:Hide()
    state.viewedMap,state.mapWrites,state.hooks=1444,0,0
    function native:GetMapID()return state.viewedMap end
    function native:SetMapID(id)state.viewedMap=id;state.mapWrites=state.mapWrites+1 end
    function native:HandleUserActionToggleSelf()
        if self:IsShown() then self:Hide() else self:Show() end
    end
    hooksecurefunc=function(target,key,callback)
        local original=target[key]
        state.hooks=state.hooks+1
        target[key]=function(...)
            local result={original(...)}
            callback(...)
            return unpack(result)
        end
    end
    WorldMapFrame=native
    PC.DungeonMap:TryAttach(native)
    ToggleWorldMap=function()native:HandleUserActionToggleSelf()end
    return PC,state,event,flush,native
end

do
    local PC,state,event,flush,native=setup()
    local host=PC.DungeonMap
    equal(PC.Dungeons.selectedID,"ragefire","default selection reproduces the diagnostic")
    equal(PC.Dungeons:GetCurrent(),nil,"instance 429 alone cannot prove a particular wing")
    ToggleWorldMap();flush()
    check(host.choosing and host:IsEmbedded(),"M opens an inline wing choice for ambiguous Dire Maul")
    equal(#host.choices,3,"only the three Dire Maul wings are offered")
    local west
    for index,dungeon in ipairs(host.choices)do
        equal(dungeon.instanceID,429,"every offered wing belongs to the current instance")
        if dungeon.id=="diremaul_west" then west=host.choiceButtons[index] end
    end
    check(west~=nil,"West is available in the actual catalog")
    west.scripts.OnClick(west);flush()
    equal(PC.Dungeons.selectedID,"diremaul_west","the user can open the reported West wing")
    check(host:IsEmbedded() and not host.choosing,"the chosen map fills the native viewport")
    equal(host.instanceSelection.dungeonID,"diremaul_west","the wing preference belongs to this visit")
    local sample=assert(PC.DungeonPosition:Locate())
    equal(sample.instanceID,429,"the actual instance remains known")
    equal(sample.dungeonID,nil,"viewing West does not invent location evidence")
    local player,reason=PC.DungeonPosition:GetPlayer("diremaul_west",236,sample)
    equal(player,nil,"no fabricated player position is drawn")
    equal(reason,"The current floor is not confirmed.","unknown floor is not reported as the wrong dungeon")
    ToggleWorldMap();flush()
    check(not native:IsShown() and not host:IsEmbedded(),"M closes the hosted map normally")
    ToggleWorldMap();flush()
    check(host:IsEmbedded() and not host.choosing,"reopening M restores the selected wing")
    equal(PC.Dungeons.selectedID,"diremaul_west","reopening keeps West")
    host.button.scripts.OnClick();flush()
    check(native:IsShown() and not host:IsEmbedded(),"World map return remains available in the dungeon")
    equal(state.viewedMap,1444,"the native world-map selection is preserved")
    equal(state.mapWrites,0,"automatic display never calls the native map setter")
    equal(state.calls,0,"the map test creates no navigation target")
    check(PC:DebugText():find("M-hook=true",1,true),"diagnostics report the installed native M observer")
    equal(#state.errors,0,"the reported workflow has no callback errors")
    ToggleWorldMap();flush()
    event("PLAYER_ENTERING_WORLD");flush()
    equal(host.instanceSelection,nil,"a loading transition clears the preceding visit preference")
    ToggleWorldMap();flush()
    check(host.choosing,"a new ambiguous visit asks for its wing again")
end

do
    local PC,state,event,flush,native=setup()
    PC.DungeonMap:OpenDungeon("diremaul_east");flush()
    native:Hide();flush()
    state.mapID=236
    ToggleWorldMap();flush()
    equal(PC.Dungeons.selectedID,"diremaul_west","actual floor evidence overrides a remembered different wing")
    check(not PC.DungeonMap.choosing,"a confirmed West floor opens directly")
    local _,reason=PC.DungeonPosition:GetPlayer("diremaul_east",239)
    equal(reason,"You are not in the displayed dungeon.","a proven different wing still receives the correct message")
    equal(#state.errors,0,"confirmed floor opening is error-free")
end

do
    local PC,state,event,flush,native=setup()
    state.instanceID,state.mapID=389,213
    PC:SetSetting("showDungeonPlayer",false);flush()
    ToggleWorldMap();flush()
    check(PC.DungeonMap:IsEmbedded(),"M can open a known dungeon with player position disabled")
    equal(PC.Dungeons.selectedID,"ragefire","unique actual instance chooses its own map")
    native:Hide();state.instanceID,state.mapID=2970,1434
    GetSubZoneText=function()return "Ataal'Byzal"end
    UnitPosition=function()error("hidden position overlay must not request player coordinates")end
    ToggleWorldMap();flush()
    equal(PC.Dungeons.selectedID,"drownedcity","room identity selects the actual instance with player display off")
    equal(PC.Dungeons.floorIndex,2,"M opens the known second floor independently of player-position display")
    native:Hide();state.instanceID=999999;ToggleWorldMap();flush()
    check(not PC.DungeonMap:IsEmbedded(),"unsupported instances retain their native map")
    native:Hide();state.inside=false;ToggleWorldMap();flush()
    check(not PC.DungeonMap:IsEmbedded(),"outdoor M remains the ordinary world map")
end

do
    local PC,state,event,flush,native=setup()
    state.combat=true
    ToggleWorldMap();flush()
    check(not PC.DungeonMap:IsEmbedded(),"M cannot create or reparent dungeon content in combat")
    state.combat=false;event("PLAYER_REGEN_ENABLED");flush()
    check(not PC.DungeonMap:IsEmbedded(),"combat end does not unexpectedly open a map")
    native:Hide()
    for _,key in ipairs({"enableDungeons","dungeonMapButton"})do
        PC:SetSetting(key,false);flush()
        ToggleWorldMap();flush()
        check(not PC.DungeonMap:IsEmbedded(),"disabled dungeon options suppress automatic M display")
        native:Hide();PC:SetSetting(key,true);flush()
    end
    ToggleWorldMap();ToggleWorldMap();flush()
    check(not PC.DungeonMap:IsEmbedded(),"closing M cancels its deferred opening")
end

do
    local PC,state,event,flush,native=setup()
    native:Show();flush()
    check(not PC.DungeonMap:IsEmbedded(),"an explicit native open is not treated as the M action")
    check(PC.DungeonMap:OpenDungeon("ragefire"),"Guide browsing remains possible inside a different instance")
    flush()
    equal(PC.Dungeons.selectedID,"ragefire","an explicit Guide request retains its selected dungeon")
    native:Hide();flush()
    ToggleWorldMap()
    PC.DungeonMap:CancelPendingOpen() -- The real ShowPoint action cancels a pending instance view.
    flush()
    check(not PC.DungeonMap:IsEmbedded(),"an explicit point preview wins over a queued M opening")
    native:Hide();flush()
    PC.DungeonMap:RememberInstanceSelection("diremaul_west")
    state.inside=false;event("ZONE_CHANGED_NEW_AREA");flush()
    equal(PC.DungeonMap.instanceSelection,nil,"leaving the actual instance clears the wing preference")
    equal(state.mapWrites,0,"preview and Guide transitions never write native map selection")
    equal(state.calls,0,"preview and Guide transitions start no navigation")
    equal(#state.errors,0,"explicit requests remain error-free")
end

do
    local PC,state,event,flush,native=setup()
    PC.locale="deDE"
    native:Show();PC.DungeonMap:OpenChooser(429);flush()
    for _,button in ipairs(PC.DungeonMap.choiceButtons)do
        if button.dungeon then
            equal(button:GetText(),PC.Util.LocalizedName(button.dungeon),"dungeon choices use the current client language")
        end
    end
end

print("Automatic dungeon maps: "..checks.." assertions passed")
