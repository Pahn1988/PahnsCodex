local f=assert(io.open("tests/test_integration.lua"))
local src=f:read("*a");f:close()
local setup=assert(loadstring(src:sub(1,assert(src:find("\ndo\n",1,true))-1).."\nreturn setup"))()
local PC,s,event,flush=setup()
local mini=PC.Minimap
local ctrl,x,y=false,100,100
local reads,zoneArt,indoors=0,0,false
local radius,world,heading=200,1,0
local north,west=-7158.4,-3813.65 -- Tanaris 52.1, 27.9
s.mapID=1446
s.mapPosition={mapID=1446,x=.521,y=.279}
IsControlKeyDown=function() return ctrl end
IsIndoors=function() return indoors end
GetMinimapShape=function()return "SQUARE"end
GetCursorPosition=function()return x,y end
C_Map.GetMapWorldSize=function()return 6900,4600 end
C_Map.GetWorldPosFromMapPos=function(map,v)
    assert(map==s.mapID)
    reads=reads+1
    return world,CreateVector2D(north,west)
end
C_Minimap.GetViewRadius=function()return radius end
C_CVar.GetCVarBool=function(key)return key=="rotateMinimap" and heading~=0 end
GetPlayerFacing=function()return heading end
local function noMapArt() zoneArt=zoneArt+1;error("zone map art requested") end
C_Map.GetMapArtLayers=noMapArt
C_Map.GetMapArtLayerTextures=noMapArt
C_MapExplorationInfo={GetExploredMapTextures=noMapArt}
local counts={[0]=0,[1]=0}
for map=0,1 do for i=0,63 do for j=0,63 do
    local id=PC.MinimapTile(map,i,j)
    if id then assert(type(id)=="number" and id>0);counts[map]=counts[map]+1 end
end end end
assert(counts[0]==736 and counts[1]==988)
assert(PC.MinimapTile(1,39,45)==208305 and PC.MinimapTile(0,39,45)==204772)
assert(not PC.MinimapTile(0,24,44) and not PC.MinimapTile(42,39,45))
local function modifier(value)
    ctrl=value
    event("MODIFIER_STATE_CHANGED","LCTRL",value and 1 or 0)
    assert(#s.errors==0,s.errors[1])
end
modifier(true);assert(not mini.preview)
modifier(false);PC:SetSetting("minimapPreview",true);flush()
modifier(true)
local frame=assert(mini.preview);frame:SetSize(140,140)
local function drag(dx,dy)
    frame.scripts.OnMouseDown(frame,"LeftButton")
    x,y=x+dx,y+(dy or 0)
    if frame.scripts.OnUpdate then frame.scripts.OnUpdate(frame) end
    frame.scripts.OnMouseUp(frame,"LeftButton")
    assert(not frame.scripts.OnUpdate)
end
local function near(a,b)assert(math.abs(a-b)<.00001,tostring(a).." ~= "..b)end
local function waypoint()
    for _,pin in ipairs(frame.pins) do
        if pin:IsShown() and pin.iconStyle.point.label=="Test" then return pin end
    end
    error("missing test waypoint")
end
local function tile(id)
    for _,t in ipairs(frame.tiles) do if t.texture==id and t:IsShown() then return t end end
end
local function stopped()
    assert(not frame.view and not frame:IsShown() and not frame.scripts.OnUpdate)
    assert(not frame.player:IsShown() and frame.drags==0 and frame.dx==0 and frame.dy==0)
    for _,t in ipairs(frame.tiles)do assert(not t:IsShown() and not t.texture)end
    for _,p in ipairs(frame.pins)do assert(not p:IsShown())end
end
local function start()modifier(false);modifier(true)end
-- Use the same candidate index as the normal minimap, without a new scan.
PC.Waypoints.List=function() return {{mapID=1446,kind="waypoint",id=8,x=.531,y=.279,label="Test"}} end
mini:RefreshCandidates(1446)
assert(mini.candidateCount>0)
drag(0);drag(1,1);assert(not frame.view and reads==0)
drag(15,8)
assert(frame.view and frame.drags==1 and frame.player:IsShown())
assert(frame.player.parent==frame.canvas and frame.canvas.point[4]==15 and frame.canvas.point[5]==8)
local center=assert(tile(208305))
near(center:GetWidth(),140*1600/3/400)
near(center.point[4],(39.5-32+west/(1600/3))*center:GetWidth())
near(center.point[5],(32-north/(1600/3)-45.5)*center:GetHeight())
assert(waypoint().parent==frame.canvas)
near(waypoint().point[4],69*140/400)
local before=s.locationReads
mini:Update()
assert(before==s.locationReads)
drag(-25,-4)
near(frame.dx,-10);near(frame.dy,4);assert(frame.drags==2)
near(waypoint().point[4],69*140/400)
drag(30);stopped()
assert(reads==1 and zoneArt==0)
local frames=s.frames
start();drag(15,8);modifier(false);stopped();assert(s.frames==frames)
radius=100
start();drag(5);near(tile(208305):GetWidth(),140*1600/3/200)
event("MINIMAP_UPDATE_ZOOM");stopped()
-- Crossing a tile boundary must reveal the adjacent minimap, never a zone map.
radius=200
start();drag(140,0);assert(tile(PC.MinimapTile(1,38,45)))
event("PLAYER_STARTED_MOVING");stopped()
start();drag(-6);s.combat=true;event("PLAYER_REGEN_DISABLED");stopped()
start();stopped()
s.combat=false;s.inside=true;start();stopped()
s.inside=false;indoors=true;start();stopped()
indoors=false;world=999;start();drag(20);stopped()
world=0;start();drag(4);assert(tile(204772))
event("ZONE_CHANGED_NEW_AREA");stopped()
world=1
local methods=getmetatable(frame).__index
methods.SetVertexOffset=function(t,n,a,b)t.offsets=t.offsets or {};t.offsets[n]={a,b}end
heading=math.pi/2
start();drag(5);center=assert(tile(208305));assert(center.offsets[4])
near(center.point[4],(32-north/(1600/3)-45.5)*center:GetWidth())
near(center.point[5],-(39.5-32+west/(1600/3))*center:GetHeight())
heading=0
start();drag(10);center=assert(tile(208305))
for _,pair in ipairs(center.offsets)do near(pair[1],0);near(pair[2],0)end
modifier(false);stopped()
-- A missing texture must close the overlay, even part way through a draw.
local setTexture=methods.SetTexture
methods.SetTexture=function(t,id,...)
    if id==208305 then return false end
    return setTexture(t,id,...)
end
start();drag(5);stopped()
methods.SetTexture=setTexture
-- Moving a scaled UI by 12 physical pixels must move its terrain by 12.
frame:SetScale(.75);start();drag(12,6)
near(frame.dx,16);near(frame.dy,8)
modifier(false);stopped()
-- Round masks clip the terrain, arrow and passive pins at the frame edge.
methods.CreateMaskTexture=methods.CreateTexture
methods.AddMaskTexture=function(t,m)t.mask=m end
GetMinimapShape=function()return "ROUND"end
mini.preview=nil;start();frame=assert(mini.preview);frame:SetSize(140,140)
drag(15);assert(frame.mask and frame.mask.allPoints==frame)
assert(tile(208305).mask==frame.mask and frame.player.mask==frame.mask and frame.pins[1].mask==frame.mask)
modifier(false);stopped()
radius=0;start();drag(10);stopped()
radius=200;start();drag(20);PC:SetSetting("minimapPreview",false);flush();stopped()
assert(s.calls==0 and #s.errors==0 and zoneArt==0)
print("Minimap panning: 1724 client tiles, zoom, rotation, masks, pins, drag, snap and unavailable terrain passed")
