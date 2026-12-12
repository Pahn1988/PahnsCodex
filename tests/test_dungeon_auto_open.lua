-- Reproduce the live Dire Maul report with the actual manifest and dungeon data.
local checks=0
local function check(value,message)checks=checks+1;assert(value,message)end
local function equal(a,b,message)check(a==b,message..": "..tostring(a).." / "..tostring(b))end
local file=assert(io.open("tests/test_integration.lua"))
local source=file:read("*a");file:close()
local make=assert(loadstring(source:sub(1,assert(source:find("\ndo\n",1,true))-1).."\nreturn setup"))()

local function setup(locale)
    local PC,state,event,flush=make(nil,nil,locale)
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

for _,locale in ipairs({"enUS","deDE"}) do
    local PC,state,event,flush,native=setup(locale)
    state.instanceID,state.mapID=189,nil
    for _,id in ipairs({"sm_graveyard","sm_library","sm_armory","sm_cathedral"}) do
        local dungeon=PC.Dungeons:Get(id)
        local floor=PC.DungeonData.floors[dungeon.floorIDs[1]]
        for _,name in ipairs({PC.Util.LocalizedName(floor),dungeon.rooms[1].names[locale]}) do
            state.subZone=name
            ToggleWorldMap();flush()
            check(PC.DungeonMap:IsEmbedded() and not PC.DungeonMap.choosing,"an exact wing or room opens directly")
            equal(PC.Dungeons.selectedID,id,"M identifies "..name)
            equal(PC.Dungeons.positionRecord,nil,"the wing alone does not provide a player marker")
            ToggleWorldMap();flush()
        end
    end
    state.instanceID,state.subZone=2994,"Alcaz Prison"
    equal(PC.DungeonPosition:Locate().floorID,nil,"a shared dungeon name cannot establish the first floor")
end

for _, locale in ipairs({"enUS", "deDE"}) do
    local PC, state, event, flush = setup(locale)
    local D, covered, raids, rooms = PC.Dungeons, 0, 0, 0
    IsOutdoors = function() return true end
    for _, dungeon in ipairs(D:List()) do
        local any = false
        for _, room in ipairs(dungeon.rooms) do
            if room.areas then
                state.instanceID = dungeon.instanceID
                state.subZone = room.names[locale] or room.names.enUS
                state.mapID = nil
                if dungeon.instanceID == 429 then
                    check(not PC.DungeonPosition:Locate().areas, "The Maul alone cannot identify the wing")
                    state.mapID = room.floorIDs[1]
                end
                event("PLAYER_ENTERING_WORLD");flush()
                ToggleWorldMap();flush()
                equal(D.selectedID,dungeon.id,"room identifies the correct instance")
                equal(dungeon.floorIDs[D.floorIndex],room.floorIDs[1],"shading stays on the reported floor")
                check(D.roomAreas==room.areas and not D.positionRecord and not D.playerFrame:IsShown(),
                      "room shading never supplies a player coordinate")
                for i, texture in ipairs(D.roomShading) do
                    equal(texture:IsShown(),i<=#room.areas,"no leftover shading from previous rooms")
                end
                ToggleWorldMap();flush()
                check(not D.roomAreas,"closing the map releases the room")
                any,rooms=true,rooms+1
            end
        end
        if any then
            if dungeon.raid then raids=raids+1 else covered=covered+1 end
        end
    end
    equal(rooms,207,"room entries with usable bounds")
    equal(covered,28,"dungeon and wing maps with room shading")
    equal(raids,7,"raid maps with room shading")
    IsOutdoors = function() return false end
    state.instanceID,state.subZone=2981,"The Undergrove"
    check(not PC.DungeonPosition:Locate(),"Hyjal interiors never use the outdoor projection")
    IsOutdoors = nil
    state.instanceID,state.subZone=2970,""
    GetMinimapZoneText = function() return locale=="deDE" and "Versunkene Höhle" or "Sunken Hollow" end
    ToggleWorldMap();flush()
    check(D.roomAreas and #D.roomAreas==5,"minimap room name works without a quest or active waypoint")
    local width = D.roomShading[3]:GetWidth()
    D.zoom=2;D:Render()
    equal(D.roomShading[3]:GetWidth(),width*2,"room highlight follows map zoom")
    D:ChangeFloor(1)
    check(not D.roomAreas,"browsing another floor hides the room")
    D:FocusPlayer()
    check(D.roomAreas,"My position returns to the current room")
    local city = D:Get("drownedcity")
    local zone = PC.Util.LocalizedName(city)
    GetMinimapZoneText = function() return zone end
    D:UpdatePlayer(0,true)
    check(not PC.DungeonPosition:Locate().floorID and not D.positionRecord and not D.roomAreas,
          "the instance name alone supplies neither a floor nor coordinates")
    GetAreaText = function() return "Ataal'Byzal" end
    equal(PC.DungeonPosition:Locate().floorID,city.floorIDs[2],"a more specific public area takes priority")
    GetAreaText = nil
    state.worldPosition={north=-13412,west=2607,instanceID=2970}
    D:UpdatePlayer(0,true)
    check(D.positionRecord and math.abs(D.positionRecord.x-.625)<.002 and math.abs(D.positionRecord.y-.614)<.002
          and not D.roomAreas,"measured courtyard coordinates take priority where the lower map has blank margins")
    state.worldPosition={north=-13422,west=2678,instanceID=2970}
    D:UpdatePlayer(0,true)
    check(not D.positionRecord,"overlapping temple rooms still need floor evidence")
    state.worldPosition=nil
    state.subZone="Unknown area"
    D:UpdatePlayer(0,true)
    check(not D.roomAreas and not D.positionRecord,"an unknown room is not a courtyard")
    state.subZone=zone
    D:UpdatePlayer(0,true)
    check(not D.roomAreas,"the generic name never shades an assumed location")
    PC:SetSetting("showDungeonPlayer",false);flush()
    check(not D.roomAreas,"disabling position also disables room shading")
    equal(state.calls,0,"room detection leaves native navigation alone")
    equal(#state.errors+#PC.errors,0,"room detection has no callback errors")
    GetMinimapZoneText = nil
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
