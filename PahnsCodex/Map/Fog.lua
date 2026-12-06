local addonName, PC = ...

local Fog = {}
PC:RegisterModule("Fog", Fog)
local U = PC.Util

local function Enabled()
    if type(PC.IsFeatureEnabled) == "function" then
        return PC:IsFeatureEnabled("revealFog") and PC.db and PC.db.revealFog == true
    end
    return PC.db and PC.db.enabled ~= false and PC.db.revealFog == true
end

local function Public(value) return U.IsPublic(value) end
local function Number(value) return U.IsNumber(value) end
local function Integer(value) return Number(value) and value % 1 == 0 end
local function Table(value) return Public(value) and type(value) == "table" end
local function Usable(frame) return frame and (not frame.IsForbidden or not frame:IsForbidden()) end
local function Read(method, ...)
    if type(method) ~= "function" then return false end
    return pcall(method, ...)
end

local function Visible(map)
    if not Usable(map) then return false end
    local getter = map.IsVisible or map.IsShown
    if type(getter) ~= "function" then return true end
    local ok, shown = Read(getter, map)
    return ok and Public(shown) and shown == true
end

-- This is darkness, not texture transparency. Keeping the original tile opaque
-- avoids mixing an undiscovered map's fog into its geography and washing it out.
function Fog:GetBrightness()
    local opacity = PC.db and PC.db.fogOpacity
    if not Number(opacity) then opacity = .35 end
    return 1 - math.max(0, math.min(.8, opacity))
end

function Fog:TintTexture(texture, brightness)
    texture:SetVertexColor(brightness, brightness, brightness)
    if type(texture.SetAlpha) == "function" then texture:SetAlpha(1) end
end

function Fog:RefreshTint()
    if not Enabled() then self:Hide(); self.pending = nil; return end
    if not self.frame then self:ApplySettings(); return end
    if not Visible(self.map) then self:Hide(); self.pending = true; return end
    if PC:IsCombat() then self:Hide(); self.pending = true; return end
    local brightness = self:GetBrightness()
    if brightness == self.tintBrightness then return end
    for index = 1, self.activeCount do self:TintTexture(self.textures[index], brightness) end
    self.tintBrightness = brightness
end

local function AreaKey(width, height, x, y)
    if not Integer(width) or not Integer(height) or not Integer(x) or not Integer(y) then return end
    return string.format("%d:%d:%d:%d", width, height, x, y)
end

local function ValidArea(area, tileWidth, tileHeight)
    if not Table(area) then return end
    local width, height, x, y = area[1], area[2], area[3], area[4]
    if not Integer(width) or not Integer(height) or not Integer(x) or not Integer(y)
        or width <= 0 or height <= 0 or width > 4096 or height > 4096
        or x < 0 or y < 0 or x > 8192 or y > 8192 then return end
    local columns, rows = math.ceil(width / tileWidth), math.ceil(height / tileHeight)
    if #area ~= 4 + columns * rows then return end
    for index = 5, #area do
        if not Integer(area[index]) or area[index] <= 0 then return end
    end
    return columns, rows
end

-- File tiles have power-of-two padding at their right/bottom edge. Crop the
-- padding; the displayed rectangle keeps Blizzard's original map-pixel size.
local function TileSize(total, tile, index, count)
    if index < count then return tile, tile end
    local pixels = total % tile
    if pixels == 0 then pixels = tile end
    local fileSize = 16
    while fileSize < pixels do fileSize = fileSize * 2 end
    return pixels, fileSize
end

function Fog:Hide()
    for _, texture in ipairs(self.textures or {}) do texture:Hide() end
    if self.frame then self.frame:Hide() end
    self.activeCount = 0
end

function Fog:AcquireTexture()
    if not Enabled() or not self.frame or not self.textures or not Visible(self.map) then return end
    local index = self.activeCount + 1
    local texture = self.textures[index]
    if not texture then
        texture = self.frame:CreateTexture(nil, "ARTWORK")
        -- Native map masking keeps our art inside the panned viewport. We never
        -- inspect, change or remove Blizzard's exploration provider or textures.
        if self.map.AddMaskableTexture then self.map:AddMaskableTexture(texture) end
        self.textures[index] = texture
    end
    self.activeCount = index
    return texture
end

function Fog:DrawArea(area, tileWidth, tileHeight)
    if not Enabled() or not self.frame or not Visible(self.map) then return end
    local columns, rows = ValidArea(area, tileWidth, tileHeight)
    if not columns then return end
    for row = 1, rows do
        local height, fileHeight = TileSize(area[2], tileHeight, row, rows)
        for column = 1, columns do
            local width, fileWidth = TileSize(area[1], tileWidth, column, columns)
            local texture = self:AcquireTexture()
            if not texture then return end
            texture:SetTexture(area[4 + (row - 1) * columns + column], nil, nil, "TRILINEAR")
            texture:SetSize(width, height)
            texture:SetTexCoord(0, width / fileWidth, 0, height / fileHeight)
            texture:ClearAllPoints()
            texture:SetPoint("TOPLEFT", self.frame, "TOPLEFT", area[3] + tileWidth * (column - 1),
                -(area[4] + tileHeight * (row - 1)))
            -- Only our missing exploration tiles receive this adjustable tint.
            -- Already explored native artwork stays with Blizzard's provider.
            self:TintTexture(texture, self:GetBrightness())
            texture:Show()
        end
    end
end

function Fog:RefreshAlpha()
    if not Enabled() then self:Hide(); self.pending = nil; return end
    if not self.frame then return end
    if not Visible(self.map) then self:Hide(); self.pending = true; return end
    if PC:IsCombat() then self:Hide(); self.pending = true; return end
    local ok, alpha = Read(self.map.GetGlobalAlpha, self.map)
    if ok and Number(alpha) then self.frame:SetAlpha(math.max(0, math.min(1, alpha))) end
end

function Fog:GetLayer()
    if not Enabled() or not Visible(self.map) then return end
    local ok, container = Read(self.map.GetCanvasContainer, self.map)
    if not ok or not Usable(container) or not container.GetCurrentLayerIndex then return end
    local indexOK, index = Read(container.GetCurrentLayerIndex, container)
    if indexOK and Integer(index) and index > 0 then return index end
end

function Fog:Refresh()
    self:Hide()
    if not Enabled() then self.pending = nil; return end
    if self.map and not Visible(self.map) then self.pending = true; return end
    if PC:IsCombat() then self.pending = true; return end
    self.pending = nil
    if not self.frame or not Usable(self.map) then return end
    local data = PC.Data and PC.Data.Fog
    if not Table(data) or not Table(data.overlays) then return end
    local mapOK, mapID = Read(self.map.GetMapID, self.map)
    if not mapOK or not Integer(mapID) or mapID <= 0 then return end
    local artOK, artID = Read(C_Map and C_Map.GetMapArtID, mapID)
    if not artOK or not Integer(artID) or artID <= 0 then return end
    local areas = data.overlays[artID]
    if not Table(areas) then return end
    local layerIndex = self:GetLayer()
    if not layerIndex then return end
    local layersOK, layers = Read(C_Map and C_Map.GetMapArtLayers, mapID)
    if not layersOK or not Table(layers) or not Table(layers[layerIndex]) then return end
    local layer = layers[layerIndex]
    if not Integer(layer.tileWidth) or not Integer(layer.tileHeight)
        or layer.tileWidth <= 0 or layer.tileHeight <= 0 then return end
    -- The imported table describes 256px file tiles. A different client layer
    -- must not accidentally re-use those IDs as a different tile layout.
    if not Integer(data.tileWidth) or not Integer(data.tileHeight)
        or layer.tileWidth ~= data.tileWidth or layer.tileHeight ~= data.tileHeight then return end
    local exploredOK, exploredTextures = Read(C_MapExplorationInfo and C_MapExplorationInfo.GetExploredMapTextures, mapID)
    if not exploredOK or not Public(exploredTextures)
        or (exploredTextures ~= nil and type(exploredTextures) ~= "table") then return end
    local explored = {}
    for _, area in ipairs(exploredTextures or {}) do
        if Table(area) then
            local key = AreaKey(area.textureWidth, area.textureHeight, area.offsetX, area.offsetY)
            if key then explored[key] = true end
        end
    end
    self.layerIndex = layerIndex
    local level
    if self.map.GetPinFrameLevelsManager then
        local managerOK, manager = Read(self.map.GetPinFrameLevelsManager, self.map)
        if managerOK and Public(manager) and manager then
            local levelOK, value = Read(manager.GetValidFrameLevel, manager, "PIN_FRAME_LEVEL_MAP_EXPLORATION")
            if levelOK and Integer(value) and value > 0 then level = value - 1 end
        end
    end
    if level then self.frame:SetFrameLevel(level) end
    for _, area in ipairs(areas) do
        if Table(area) then
            local key = AreaKey(area[1], area[2], area[3], area[4])
            if key and not explored[key] then self:DrawArea(area, layer.tileWidth, layer.tileHeight) end
        end
    end
    self.tintBrightness = self:GetBrightness()
    self:RefreshAlpha()
    self.frame:SetShown(self.activeCount > 0)
end

function Fog:TryAttach()
    if not Enabled() or self.map or PC:IsCombat() then return end
    local map = WorldMapFrame
    if not Usable(map) or not map.AddDataProvider or not map.GetCanvas or not map.GetMapID
        or not map.GetCanvasContainer or not CreateFromMixins or not MapCanvasDataProviderMixin then return end
    local canvasOK, canvas = Read(map.GetCanvas, map)
    if not canvasOK or not Usable(canvas) then return end
    local frame = CreateFrame("Frame", nil, canvas)
    frame:SetAllPoints(canvas)
    frame:Hide()
    self.map, self.frame, self.textures, self.activeCount = map, frame, {}, 0
    local provider = CreateFromMixins(MapCanvasDataProviderMixin)
    provider.RemoveAllData = function() self:Hide() end
    provider.RefreshAllData = function() self:Refresh() end
    provider.OnMapChanged = function() self:Refresh() end
    provider.OnShow = function() self:Refresh() end
    provider.OnHide = function() self:Hide() end
    provider.OnCanvasScaleChanged = function()
        if not Enabled() then self:Hide(); self.pending = nil; return end
        if not Visible(self.map) then self:Hide(); self.pending = true; return end
        if PC:IsCombat() then self:Hide(); self.pending = true; return end
        if self.layerIndex ~= self:GetLayer() then self:Refresh() end
    end
    provider.OnGlobalAlphaChanged = function() self:RefreshAlpha() end
    self.provider = provider
    map:AddDataProvider(provider)
end

function Fog:ApplySettings()
    if not Enabled() then self:Hide(); self.pending = nil; return end
    if self.map and not Visible(self.map) then self:Hide(); self.pending = true; return end
    if PC:IsCombat() then self:Hide(); self.pending = true; return end
    self:TryAttach()
    self:Refresh()
end

function Fog:Initialize()
    self.textures, self.activeCount = {}, 0
    PC:RegisterEvent("ADDON_LOADED", function(_, name)
        if name == "Blizzard_WorldMap" or name == "Blizzard_MapCanvas" then self:ApplySettings() end
    end)
    PC:RegisterEvent("PLAYER_REGEN_DISABLED", function() self:Hide(); self.pending = Enabled() and true or nil end)
    PC:RegisterEvent("PLAYER_REGEN_ENABLED", function() if self.pending then self:ApplySettings() end end)
    PC:RegisterEvent("MAP_EXPLORATION_UPDATED", function() self:Refresh() end)
    PC:RegisterEvent("PLAYER_ENTERING_WORLD", function() self:ApplySettings() end)
    PC:RegisterCallback("SETTINGS_CHANGED", function(key)
        if key == "fogOpacity" then self:RefreshTint(); return end
        if key and key ~= "enabled" and key ~= "revealFog" then return end
        self:ApplySettings()
    end)
    self:ApplySettings()
end
