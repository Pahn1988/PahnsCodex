-- The client keeps its minimap centred on the player. During a drag, draw
-- the same outdoor terrain at the current radius without moving the widget.
local _,PC=...
local Mini,U=PC.Minimap,PC.Util
local TILE=1600/3 -- yards per terrain tile
local function cursor(frame)
    local ok,x,y=U.Read(GetCursorPosition)
    if ok and U.IsNumber(x) and U.IsNumber(y) then return x/frame.scale,y/frame.scale end
end

local function reset(frame)
    frame:SetScript("OnUpdate",nil)
    frame:Hide()
    frame.drags,frame.startX,frame.view=0,nil,nil
    frame.dx,frame.dy=0,0
    for _,tile in ipairs(frame.tiles) do tile:SetTexture(nil);tile:Hide() end
    for _,pin in ipairs(frame.pins) do pin:Hide() end
    frame.player:Hide()
end

local function location(frame)
    local map,x,y=PC:GetPlayerPosition()
    if not map then return end
    local ok,v=U.Read(CreateVector2D,x,y)
    if not ok or not U.IsPublic(v) or not v then return end
    local got,continent,world=U.Read(C_Map.GetWorldPosFromMapPos,map,v)
    if not got or not U.IsInteger(continent) or not U.IsPublic(world) or not world then return end
    local valid,north,west=U.Read(world.GetXY,world)
    if not valid or not U.IsNumber(north) or not U.IsNumber(west) then return end
    local col,row=32-west/TILE,32-north/TILE
    if not PC.MinimapTile(continent,math.floor(col),math.floor(row)) then return end
    local g=Mini:GetGeometry(map)
    if not g or g.radius>TILE or g.square~=(frame.mask==nil) then return end
    g.continent,g.col,g.row,g.map,g.x,g.y=continent,col,row,map,x,y
    g.cos,g.sin=math.cos(g.facing),math.sin(g.facing)
    g.tw,g.th=g.width*TILE/(2*g.radius),g.height*TILE/(2*g.radius)
    g.half=g.radius/TILE*(g.square and (math.abs(g.cos)+math.abs(g.sin)) or 1)
    local facing=0
    if g.facing==0 then
        local facingOK,angle=U.Read(GetPlayerFacing)
        if facingOK and U.IsNumber(angle) then facing=angle end
    end
    frame.player:SetRotation(facing)
    frame.canvas:SetSize(g.width*8,g.height*8)
    return g
end

-- Rotate the four corners without resampling the tile outside its own UVs.
local function corner(t,g,vertex,x,y)
    t:SetVertexOffset(vertex,(x*(g.cos-1)+y*g.sin)*g.tw,(y*(g.cos-1)-x*g.sin)*g.th)
end

local function place(frame,g,i,col,row,id)
    local tile=frame.tiles[i]
    if not tile then
        tile=frame.canvas:CreateTexture(nil,"BACKGROUND")
        if frame.mask then tile:AddMaskTexture(frame.mask) end
        if tile.SetSnapToPixelGrid then tile:SetSnapToPixelGrid(false) end
        if tile.SetTexelSnappingBias then tile:SetTexelSnappingBias(0) end
        frame.tiles[i]=tile
    end
    if tile:SetTexture(id,"CLAMP","CLAMP","LINEAR")==false then return end
    local x,y=col+.5-g.col,g.row-row-.5
    tile:ClearAllPoints()
    tile:SetPoint("CENTER",frame.canvas,"CENTER",(x*g.cos+y*g.sin)*g.tw,(y*g.cos-x*g.sin)*g.th)
    tile:SetSize(g.tw,g.th)
    if g.facing~=0 or tile.rotated then
        if not tile.SetVertexOffset then return end
        corner(tile,g,1,-.5,.5);corner(tile,g,2,-.5,-.5)
        corner(tile,g,3,.5,.5);corner(tile,g,4,.5,-.5)
        tile.rotated=g.facing~=0
    end
    tile:Show()
    return true
end

local function pan(frame,g,dx,dy)
    local east=dy/g.th*g.sin-dx/g.tw*g.cos
    local south=dx/g.tw*g.sin+dy/g.th*g.cos
    local cx,cy=g.col+east,g.row+south
    local l,r=math.floor(cx-g.half),math.floor(cx+g.half)
    local t,b=math.floor(cy-g.half),math.floor(cy+g.half)
    if l~=g.l or r~=g.r or t~=g.t or b~=g.b then
        -- Stop at the last complete view instead of exposing an empty edge.
        local i=0
        for col=l,r do for row=t,b do
            i=i+1
            frame.ids[i]=PC.MinimapTile(g.continent,col,row)
            if not frame.ids[i] then return g.l~=nil end
        end end
        i=0
        for col=l,r do for row=t,b do
            i=i+1
            if not place(frame,g,i,col,row,frame.ids[i]) then return end
        end end
        for n=i+1,#frame.tiles do
            frame.tiles[n]:Hide();frame.tiles[n]:SetTexture(nil)
        end
        g.l,g.r,g.t,g.b=l,r,t,b
    end
    frame.canvas:ClearAllPoints()
    frame.canvas:SetPoint("CENTER",frame,"CENTER",dx,dy)
    frame.dx,frame.dy=dx,dy
    return true
end

local function drag(frame)
    local x,y=cursor(frame)
    if not x or PC:IsCombat() or not IsControlKeyDown() then reset(frame);return end
    if x==frame.lastX and y==frame.lastY then return end
    frame.lastX,frame.lastY=x,y
    local dx,dy=x-frame.startX,y-frame.startY
    if not frame.moved and dx*dx+dy*dy<9 then return end
    local g=frame.view or location(frame)
    if not g then reset(frame);return end
    dx=frame.x+U.Clamp(dx,-g.width,g.width)
    dy=frame.y+U.Clamp(dy,-g.height,g.height)
    if not pan(frame,g,dx,dy) then reset(frame);return end
    if not frame.moved then
        Mini:DrawPanPins(frame,g)
        frame.player:Show()
    end
    frame.view,frame.moved=g,true
end

local function createPreview()
    local _,shape=U.Read(GetMinimapShape)
    if not U.IsPublic(shape) or (shape~="SQUARE" and not Minimap.CreateMaskTexture) then return end
    local frame=CreateFrame("Frame",nil,Minimap)
    frame:Hide();frame:SetAllPoints(Minimap);frame:SetClipsChildren(true)
    frame:SetFrameLevel(Minimap:GetFrameLevel()+30);frame:EnableMouse(true)
    frame.canvas=CreateFrame("Frame",nil,frame)
    frame.tiles,frame.pins,frame.ids={},{},{}
    frame.drags,frame.dx,frame.dy=0,0,0
    frame.player=frame.canvas:CreateTexture(nil,"OVERLAY")
    frame.player:SetTexture("Interface\\Minimap\\MinimapArrow")
    frame.player:SetPoint("CENTER",frame.canvas,"CENTER",0,0)
    frame.player:SetSize(30,30);frame.player:Hide()
    if shape~="SQUARE" then
        local mask=frame.canvas:CreateMaskTexture()
        mask:SetTexture("Interface\\CHARACTERFRAME\\TempPortraitAlphaMask","CLAMPTOBLACKADDITIVE","CLAMPTOBLACKADDITIVE")
        mask:SetAllPoints(frame);frame.mask=mask
        frame.player:AddMaskTexture(mask)
    end
    frame:SetScript("OnMouseDown",function(f,button)
        if button~="LeftButton" or Mini:IsBlocked() or not IsControlKeyDown() then reset(f);return end
        f.scale=f:GetEffectiveScale()
        if not U.IsNumber(f.scale) or f.scale<=0 then reset(f);return end
        f.startX,f.startY=cursor(f)
        if not f.startX then reset(f);return end
        f.x,f.y,f.lastX,f.lastY,f.moved=f.dx,f.dy,nil,nil,false
        f:SetScript("OnUpdate",drag)
    end)
    frame:SetScript("OnMouseUp",function(f,button)
        if button~="LeftButton" or not f.startX then return end
        drag(f)
        if not f.startX then return end
        f:SetScript("OnUpdate",nil);f.startX=nil
        if f.moved then f.drags=f.drags+1 end
        if f.drags>=3 then reset(f) end
    end)
    return frame
end

function Mini:InitializePreview()
    local function stop()
        if self.preview and self.preview:IsShown() then reset(self.preview) end
    end
    PC:RegisterEvent("MODIFIER_STATE_CHANGED",function(_,key)
        if not PC.db.minimapPreview or not U.IsPublic(key) or (key~="LCTRL" and key~="RCTRL") then return end
        if not IsControlKeyDown() then stop();return end
        if not PC:IsFeatureEnabled("enableMapTools") or self:IsBlocked() or not self:IsSurfaceVisible() then return end
        local ok,inside=U.Read(IsIndoors)
        if ok and (not U.IsPublic(inside) or inside) then return end
        self.preview=self.preview or createPreview()
        if self.preview then self.preview:Show() end
    end)
    PC:RegisterCallback("SETTINGS_CHANGED",function(key)
        if not key or key=="minimapPreview" or key=="enableMapTools" then stop() end
    end)
    for _,event in ipairs({"PLAYER_REGEN_DISABLED","PLAYER_ENTERING_WORLD","ZONE_CHANGED_NEW_AREA",
        "ZONE_CHANGED_INDOORS","PLAYER_STARTED_MOVING","MINIMAP_UPDATE_ZOOM"}) do
        PC:RegisterEvent(event,stop)
    end
    if Minimap.HookScript then Minimap:HookScript("OnHide",stop) end
end
