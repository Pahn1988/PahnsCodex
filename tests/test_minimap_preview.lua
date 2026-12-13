local f=assert(io.open("tests/test_integration.lua"))
local src=f:read("*a");f:close()
local setup=assert(loadstring(src:sub(1,assert(src:find("\ndo\n",1,true))-1).."\nreturn setup"))()
local PC,s,event,flush=setup()
local mini=PC.Minimap
local ctrl,x,y=false,100,100
local layers,art,overlays=0,0,0
IsControlKeyDown=function() return ctrl end
GetMinimapShape=function()return "SQUARE"end
GetCursorPosition=function()return x,y end
C_Map.GetMapArtLayers=function()
    layers=layers+1
    return {{layerWidth=1002,layerHeight=668,tileWidth=256,tileHeight=256}}
end
C_Map.GetMapArtLayerTextures=function(_,index)
    art=art+1;assert(index==1)
    return {1,2,3,4,5,6,7,8,9,10,11,12}
end
C_MapExplorationInfo={GetExploredMapTextures=function()
    overlays=overlays+1
    return {{textureWidth=125,textureHeight=102,offsetX=20,offsetY=20,fileDataIDs={13}}}
end}
local function modifier(value)
    ctrl=value
    event("MODIFIER_STATE_CHANGED","LCTRL",value and 1 or 0)
    assert(#s.errors==0,s.errors[1])
end
modifier(true);assert(not mini.preview)
modifier(false);PC:SetSetting("minimapPreview",true);flush()
modifier(true)
local frame=assert(mini.preview);frame:SetSize(140,140)
local function drag(dx)
    frame.scripts.OnMouseDown(frame,"LeftButton")
    x=x+dx
    if frame.scripts.OnUpdate then frame.scripts.OnUpdate(frame) end
    frame.scripts.OnMouseUp(frame,"LeftButton")
    assert(not frame.scripts.OnUpdate)
end
drag(0);assert(not frame.cx and layers==0)
drag(15);assert(frame.used==13 and frame.drags==1 and frame.player:IsShown())
local initial=frame.cx
drag(-25);assert(frame.cx==initial-25 and frame.drags==2)
drag(30);assert(frame.drags==0 and not frame:IsShown() and not frame.player:IsShown())
assert(layers==1 and art==1 and overlays==1)
for _,tile in ipairs(frame.tiles) do assert(not tile:IsShown() and not tile.texture) end
local frames=s.frames
modifier(false);modifier(true);drag(50);modifier(false)
assert(not frame:IsShown() and s.frames==frames)
modifier(true);drag(4);event("PLAYER_STARTED_MOVING");assert(not frame:IsShown())
modifier(false);modifier(true);drag(-6);s.combat=true;event("PLAYER_REGEN_DISABLED")
assert(not frame:IsShown() and not frame.scripts.OnUpdate)
modifier(false);modifier(true);assert(not frame:IsShown())
s.combat=false;s.inside=true;modifier(false);modifier(true);assert(not frame:IsShown())
s.inside=false;modifier(false);modifier(true);C_Map.GetMapArtLayerTextures=nil
drag(20);assert(not frame:IsShown() and not frame.scripts.OnUpdate)
modifier(false);modifier(true);PC:SetSetting("minimapPreview",false);flush()
assert(not frame:IsShown() and s.calls==0 and #s.errors==0)
print("Minimap preview: drag, snap, reuse, combat and unavailable map data passed")
