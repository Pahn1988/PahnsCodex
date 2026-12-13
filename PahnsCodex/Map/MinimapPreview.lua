-- The native minimap has a fixed origin. A temporary north-up view uses
-- the client's zone art without changing the map, zoom, pings or waypoints.
local _,PC=...
local Mini,U=PC.Minimap,PC.Util
local function tableValue(v) return U.IsPublic(v) and type(v)=="table" and v end
local function positive(v) return U.IsInteger(v) and v>0 end
local function cursor(frame)
    local ok,x,y=U.Read(GetCursorPosition)
    if ok and U.IsNumber(x) and U.IsNumber(y) then return x/frame.scale,y/frame.scale end
end

local function reset(frame)
    frame:SetScript("OnUpdate",nil)
    frame:Hide()
    frame.drags,frame.startX,frame.cx,frame.cy=0,nil,nil,nil
    for _,tile in ipairs(frame.tiles) do tile:SetTexture(nil);tile:Hide() end
    frame.used=0
    frame.player:Hide()
end

local function image(frame,texture,x,y,w,h,u,v,overlay)
    local index=frame.used+1
    local tile=frame.tiles[index]
    if not tile then
        tile=frame.canvas:CreateTexture(nil,"BACKGROUND")
        if frame.mask then tile:AddMaskTexture(frame.mask) end
        frame.tiles[index]=tile
    end
    frame.used=index
    tile:SetDrawLayer(overlay and "ARTWORK" or "BACKGROUND")
    tile:SetTexture(texture,nil,nil,"TRILINEAR")
    tile:SetTexCoord(0,u,0,v)
    tile:SetSize(w*frame.zoom,h*frame.zoom)
    tile:ClearAllPoints()
    tile:SetPoint("TOPLEFT",frame.canvas,"TOPLEFT",x*frame.zoom,-y*frame.zoom)
    tile:Show()
end

local function tiles(frame,files,x,y,w,h,overlay)
    if not tableValue(files) or not positive(w) or not positive(h) or w>8192 or h>8192
        or not U.IsNumber(x) or not U.IsNumber(y) then return end
    local tw,th=frame.tw,frame.th
    local cols,rows=math.ceil(w/tw),math.ceil(h/th)
    if cols*rows~=#files or #files+frame.used>192 then return end
    for i=1,#files do if not positive(files[i]) then return end end
    for r=1,rows do
        local height,fh=PC.Fog.TileSize(h,th,r,rows)
        for c=1,cols do
            local width,fw=PC.Fog.TileSize(w,tw,c,cols)
            image(frame,files[(r-1)*cols+c],x+(c-1)*tw,y+(r-1)*th,width,height,
                width/(overlay and fw or tw),height/(overlay and fh or th),overlay)
        end
    end
    return true
end

local function position(frame,x,y)
    frame.cx=U.Clamp(x,frame.w-frame.fullW,0)
    frame.cy=U.Clamp(y,frame.h-frame.fullH,0)
    frame.canvas:ClearAllPoints()
    frame.canvas:SetPoint("TOPLEFT",frame,"TOPLEFT",frame.cx,-frame.cy)
end

local function loadMap(frame)
    local map,x,y=PC:GetPlayerPosition()
    if not map then return end
    local ok,layers=U.Read(C_Map.GetMapArtLayers,map)
    local layer=ok and tableValue(layers) and tableValue(layers[1])
    if not layer or not positive(layer.tileWidth) or not positive(layer.tileHeight)
        or not positive(layer.layerWidth) or not positive(layer.layerHeight) then return end
    local got,files=U.Read(C_Map.GetMapArtLayerTextures,map,1)
    if not got then return end
    local w,h=frame:GetWidth(),frame:GetHeight()
    if not U.IsNumber(w) or not U.IsNumber(h) or w<=0 or h<=0 then return end
    frame.w,frame.h=w,h
    frame.tw,frame.th=layer.tileWidth,layer.tileHeight
    frame.zoom=math.max(w/layer.layerWidth,h/layer.layerHeight)*3
    frame.fullW,frame.fullH=layer.layerWidth*frame.zoom,layer.layerHeight*frame.zoom
    frame.canvas:SetSize(frame.fullW,frame.fullH)
    if not tiles(frame,files,0,0,layer.layerWidth,layer.layerHeight) then return end
    local explored,areas=U.Read(C_MapExplorationInfo and C_MapExplorationInfo.GetExploredMapTextures,map)
    if explored and tableValue(areas) then
        for _,area in ipairs(areas) do
            if tableValue(area) then
                tiles(frame,area.fileDataIDs,area.offsetX,area.offsetY,area.textureWidth,area.textureHeight,true)
            end
        end
    end
    local px,py=x*frame.fullW,y*frame.fullH
    frame.player:ClearAllPoints()
    frame.player:SetPoint("CENTER",frame.canvas,"TOPLEFT",px,-py);frame.player:Show()
    position(frame,w/2-px,h/2-py)
    return true
end

local function drag(frame)
    local x,y=cursor(frame)
    if not x or PC:IsCombat() or not IsControlKeyDown() then reset(frame);return end
    if x==frame.lastX and y==frame.lastY then return end
    frame.lastX,frame.lastY=x,y
    local dx,dy=x-frame.startX,frame.startY-y
    if not frame.moved and dx*dx+dy*dy<9 then return end
    if not frame.cx then
        if not loadMap(frame) then reset(frame);return end
        frame.x,frame.y=frame.cx,frame.cy
    end
    frame.moved=true
    position(frame,frame.x+dx,frame.y+dy)
end

local function createPreview()
    local _,shape=U.Read(GetMinimapShape)
    if not U.IsPublic(shape) or (shape~="SQUARE" and not Minimap.CreateMaskTexture) then return end
    local frame=CreateFrame("Frame",nil,Minimap)
    frame:Hide();frame:SetAllPoints(Minimap);frame:SetClipsChildren(true)
    frame:SetFrameLevel(Minimap:GetFrameLevel()+30);frame:EnableMouse(true)
    frame.canvas=CreateFrame("Frame",nil,frame)
    frame.tiles,frame.used,frame.drags={},0,0
    frame.player=frame.canvas:CreateTexture(nil,"OVERLAY")
    frame.player:SetTexture("Interface\\CharacterFrame\\TempPortraitAlphaMask")
    frame.player:SetVertexColor(1,.84,.12);frame.player:SetSize(10,10);frame.player:Hide()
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
        f.x,f.y,f.lastX,f.lastY,f.moved=f.cx,f.cy,nil,nil,false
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
        self.preview=self.preview or createPreview()
        if self.preview then self.preview:Show() end
    end)
    PC:RegisterCallback("SETTINGS_CHANGED",function(key)
        if not key or key=="minimapPreview" or key=="enableMapTools" then stop() end
    end)
    for _,event in ipairs({"PLAYER_REGEN_DISABLED","PLAYER_ENTERING_WORLD","ZONE_CHANGED_NEW_AREA","PLAYER_STARTED_MOVING"}) do
        PC:RegisterEvent(event,stop)
    end
    if Minimap.HookScript then Minimap:HookScript("OnHide",stop) end
end
