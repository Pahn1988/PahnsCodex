local addonName, PC = ...
local T = PC.Translate or function(text) return text end

-- Only public outdoor player-map coordinates and static destination records are
-- used here. C_Minimap.GetViewRadius provides the real radius for the current
-- zoom/indoor view; there is no guessed radius table or hidden-position recovery.
local Mini = { candidates = {}, buckets = {}, candidateCount = 0, buttons = {}, dirty = true }
PC:RegisterModule("Minimap", Mini)

local U = PC.Util
local MAX_VISIBLE, GRID_CELLS = 40, 50
local UPDATE_SECONDS, ICON_SIZE = 0.2, 16

local ICONS = {
    waypoint = "Interface\\Minimap\\MinimapArrow",
    vendor = "Interface\\GossipFrame\\VendorGossipIcon",
    trainer = "Interface\\GossipFrame\\TrainerGossipIcon",
    drop = "Interface\\Icons\\INV_Misc_Bag_10",
    object = "Interface\\Icons\\INV_Misc_EngGizmos_19",
    container = "Interface\\Icons\\INV_Misc_Bag_10",
    questsource = "Interface\\Icons\\INV_Misc_Note_01",
    boss = "Interface\\TargetingFrame\\UI-TargetingFrame-Skull",
}

local read = U.Read

local public = U.IsPublic
local number = U.IsNumber
local function text(value) return public(value) and type(value) == "string" and value or nil end
local function id(value) return number(value) and value > 0 and value % 1 == 0 and value or nil end
local function feature(key)
    if type(PC.IsFeatureEnabled) == "function" then return PC:IsFeatureEnabled(key) end
    return PC.db and PC.db[key] ~= false
end
local function cell(value)
    return math.max(0, math.min(GRID_CELLS - 1, math.floor(value * GRID_CELLS)))
end

local function usableFrame(frame)
    if not public(frame) or (type(frame) ~= "table" and type(frame) ~= "userdata") then return false end
    if type(frame.IsForbidden) == "function" then
        local ok, forbidden = read(frame.IsForbidden, frame)
        if not ok or not public(forbidden) or forbidden ~= false then return false end
    end
    return true
end

function Mini:IsBlocked()
    if PC:IsCombat() then return true end
    if type(PC.IsInInstance) == "function" then return PC:IsInInstance() end
    local ok, inside = read(IsInInstance)
    return not ok or not public(inside) or inside ~= false
end

-- The quest blob is a client layer, separate from map pins and the world
-- map. On a square minimap its circular fade and outer edge remain visible.
-- These setters have no portable getters. A UI reload restores the skin's
-- own values when the option is turned off, without guessing its opacity.
function Mini:ApplyQuestShading()
    if not feature("enableQuests") or not PC.db.hideSquareQuestAreas
        or PC:IsCombat() or not usableFrame(Minimap) then return end
    local ok,shape=read(GetMinimapShape)
    if not ok or text(shape)~="SQUARE" then return end
    -- Quest and skin updates can restore these values after the first apply.
    read(Minimap.SetQuestBlobRingAlpha,Minimap,0)
    read(Minimap.SetQuestBlobRingScalar,Minimap,0)
    read(Minimap.SetQuestBlobInsideAlpha,Minimap,0)
    read(Minimap.SetQuestBlobOutsideAlpha,Minimap,0)
end

function Mini:IsEnabled()
    if not PC.db or PC.db.showMinimapPins==false or PC.db.quietView then return false end
    return feature("enableWaypoints") and PC.db.showPins~=false
        or feature("enableProfessions") and PC.db.showSources and
            (feature("showVendorSources") or feature("showTrainerSources") or feature("showDropSources")
                or feature("showQuestSources") or feature("showObjectSources"))
end

function Mini:IsSurfaceVisible()
    if not usableFrame(Minimap) then return false end
    local fn=type(Minimap.IsVisible)=="function" and Minimap.IsVisible or Minimap.IsShown
    if type(fn)~="function" then return true end
    local ok,shown=read(fn,Minimap)
    return ok and public(shown) and shown==true
end

function Mini:HideButtons()
    for _, button in ipairs(self.buttons) do
        if GameTooltip and type(GameTooltip.IsOwned) == "function" and GameTooltip:IsOwned(button) then GameTooltip:Hide() end
        button:Hide()
        button.point = nil
    end
end

function Mini:HideAll()
    self:HideButtons()
    if self.driver then self.driver:Hide() end
end

local function normalizedPoint(entry, mapID, saved)
    if not public(entry) or type(entry) ~= "table" or not id(entry.mapID) or entry.mapID ~= mapID
        or not number(entry.x) or not number(entry.y) or entry.x < 0 or entry.x > 1
        or entry.y < 0 or entry.y > 1 then return nil end
    if not public(entry.confirmed) or not public(entry.reference) then return nil end
    if not saved and entry.confirmed~=true and (entry.reference==true or entry.confirmed==false) then return nil end
    -- Blizzard supplies these layers. Skip them before copying any metadata.
    local kind=text(entry.kind) or "waypoint"
    if kind=="quest" and id(entry.sourceID) and not id(entry.questID) then kind="questsource" end
    if kind=="quest" or kind=="entrance" or kind=="dungeon" or id(entry.questID) then return nil end
    local point = {mapID = mapID, x = entry.x, y = entry.y,
        label = text(entry.label) or T("Destination"),
        kind = kind=="custom" and "waypoint" or kind, details = {},
        isRaid=public(entry.isRaid) and entry.isRaid==true or text(entry.dungeonType)=="raid",
        isActive=public(entry.isActive) and entry.isActive==true or false,
        npcID = id(entry.npcID),
        isSelected = public(entry.isSelected) and entry.isSelected == true or false,
        approximate = public(entry.approximate) and entry.approximate == true or false,
        isApproximate = public(entry.isApproximate) and entry.isApproximate == true or false,
        reference = entry.confirmed~=true and public(entry.reference) and entry.reference == true or false,
        destinationID = text(entry.destinationID) or id(entry.destinationID),
        objectiveType = text(entry.objectiveType), objectiveID = id(entry.objectiveID), stage = text(entry.stage),
        sourceType = text(entry.sourceType), itemID = id(entry.itemID), recipeID = id(entry.recipeID),
        professionID = id(entry.professionID), classID = id(entry.classID), classToken = text(entry.classToken),
        serviceType = text(entry.serviceType), serviceLabel = text(entry.serviceLabel), sourceID = id(entry.sourceID), rankID=text(entry.rankID),
        objectID = id(entry.objectID), creatureID = id(entry.creatureID),
        dungeonID = text(entry.dungeonID) or id(entry.dungeonID), stopID = text(entry.stopID) or id(entry.stopID),
    }
    if public(entry.professionIDs) and type(entry.professionIDs)=="table" then
        local ids,seen={},{}
        for index=1,math.min(#entry.professionIDs,32) do
            local professionID=id(entry.professionIDs[index])
            if professionID and not seen[professionID] then ids[#ids+1]=professionID;seen[professionID]=true end
        end
        table.sort(ids)
        if #ids>0 then point.professionIDs=ids end
    end
    if saved and public(entry.id) and (id(entry.id) or entry.id == 0) then point.waypointID = entry.id end
    if public(entry.details) and type(entry.details) == "table" then
        for index = 1, math.min(#entry.details, 8) do
            local line = text(entry.details[index])
            if line then point.details[#point.details + 1] = line end
        end
    end
    -- Some providers group several destinations under a single label. Keep
    -- their original validated records for the deliberate destination chooser.
    for _, key in ipairs({"points", "destinations"}) do
        local entries = entry[key]
        if public(entries) and type(entries) == "table" then
            local points = {}
            for index = 1, math.min(#entries, 100) do
                local candidate = entries[index]
                if public(candidate) and type(candidate) == "table" and id(candidate.mapID)
                    and number(candidate.x) and candidate.x >= 0 and candidate.x <= 1
                    and number(candidate.y) and candidate.y >= 0 and candidate.y <= 1 then
                    points[#points + 1] = candidate
                end
            end
            if #points > 1 then point.points = points; break end
        end
    end
    return point
end

function Mini:RefreshCandidates(mapID)
    self.candidates, self.buckets, self.candidateCount = {}, {}, 0
    self.mapID, self.dirty = mapID, false
    if not id(mapID) or self:IsBlocked() or not self:IsEnabled() then return end
    local seen = {}
    local function append(entries, saved, selected, layer)
        if not public(entries) or type(entries) ~= "table" then return end
        for _, entry in ipairs(entries) do
            local point = normalizedPoint(entry, mapID, saved)
            if point then
                point.feature = layer
                if selected then point.isSelected=true;point.isActive=true end
                local key = point.kind .. ":" .. (point.npcID or "")
                    .. ":" .. string.format("%.6f:%.6f", point.x, point.y) .. ":" .. point.label
                    .. ":" .. (point.destinationID or "") .. ":" .. (point.objectiveType or "")
                    .. ":" .. (point.objectiveID or "") .. ":" .. (point.stage or "")
                if not seen[key] then
                    seen[key] = true
                    local bucketID = cell(point.x) * GRID_CELLS + cell(point.y)
                    local bucket = self.buckets[bucketID]
                    if not bucket then bucket = {}; self.buckets[bucketID] = bucket end
                    bucket[#bucket + 1] = point
                    self.candidateCount = self.candidateCount + 1
                end
            end
        end
    end
    -- Explicit active destination gets first consideration before catalogue
    -- records, while the visible result is still ordered by selected/nearest.
    if feature("enableWaypoints") and PC.db.showPins ~= false and PC.Waypoints and type(PC.Waypoints.GetActive) == "function" then
        local active = PC.Waypoints:GetActive()
        if active then append({active}, true, true, "enableWaypoints") end
    end
    if feature("enableWaypoints") and PC.db.showPins ~= false and PC.Waypoints and type(PC.Waypoints.List) == "function" then
        append(PC.Waypoints:List(), true, false, "enableWaypoints")
    end
    if feature("enableProfessions") and PC.db.showSources and PC.Sources and type(PC.Sources.GetEntries) == "function" then
        append(PC.Sources:GetEntries(mapID), false, false, "enableProfessions")
    end

end

local function rotation()
    local ignoredOK, ignored = read(C_Minimap and C_Minimap.IsRotateMinimapIgnored)
    if ignoredOK and public(ignored) and ignored == true then return 0 end
    local ok, rotate = read(C_CVar and C_CVar.GetCVarBool or GetCVarBool, "rotateMinimap")
    if not ok or not public(rotate) or type(rotate) ~= "boolean" then
        local stringOK, raw = read(C_CVar and C_CVar.GetCVar or GetCVar, "rotateMinimap")
        if not stringOK or not text(raw) or (raw ~= "0" and raw ~= "1") then return nil end
        rotate = raw == "1"
    end
    if not rotate then return 0 end
    local facingOK, facing = read(GetPlayerFacing)
    return facingOK and number(facing) and facing or nil
end

function Mini:GetGeometry(mapID)
    if not usableFrame(Minimap) then return nil end
    local radiusOK, radius = read(C_Minimap and C_Minimap.GetViewRadius)
    if not radiusOK or not number(radius) or radius <= 0 then return nil end
    local widthOK, width = read(Minimap.GetWidth, Minimap)
    local heightOK, height = read(Minimap.GetHeight, Minimap)
    if not widthOK or not heightOK or not number(width) or not number(height) or width <= ICON_SIZE or height <= ICON_SIZE then return nil end
    if self.sizeMapID ~= mapID then
        self.sizeMapID, self.zoneWidth, self.zoneHeight = nil, nil, nil
        local sizeOK, zoneWidth, zoneHeight = read(C_Map and C_Map.GetMapWorldSize, mapID)
        if not sizeOK or not number(zoneWidth) or not number(zoneHeight) or zoneWidth <= 0 or zoneHeight <= 0 then return nil end
        self.sizeMapID, self.zoneWidth, self.zoneHeight = mapID, zoneWidth, zoneHeight
    end
    local facing = rotation()
    if not number(facing) then return nil end
    local shapeOK, shape = read(GetMinimapShape)
    -- Unknown custom masks use the inscribed circle: conservative clipping,
    -- never drawing a marker outside the known visible part of that mask.
    shape = shapeOK and text(shape) or "ROUND"
    return {radius = radius, width = width, height = height,
        zoneWidth = self.zoneWidth, zoneHeight = self.zoneHeight,
        facing = facing, square = shape == "SQUARE"}
end

function Mini:Project(point, playerX, playerY, geometry)
    local east = (point.x - playerX) * geometry.zoneWidth
    local north = (playerY - point.y) * geometry.zoneHeight
    local cosine, sine = math.cos(geometry.facing), math.sin(geometry.facing)
    -- GetPlayerFacing is counterclockwise from north. Rotate the terrain in the
    -- opposite visual sense so the player's heading remains at the top.
    local right = east * cosine + north * sine
    local up = north * cosine - east * sine
    local x = right / geometry.radius * geometry.width / 2
    local y = up / geometry.radius * geometry.height / 2
    local halfWidth, halfHeight = geometry.width / 2 - ICON_SIZE / 2, geometry.height / 2 - ICON_SIZE / 2
    if math.abs(x) > halfWidth or math.abs(y) > halfHeight then return nil end
    if not geometry.square and (x * x / (halfWidth * halfWidth) + y * y / (halfHeight * halfHeight)) > 1 then return nil end
    return x, y, east * east + north * north
end

local function better(a, b)
    if a.point.isSelected ~= b.point.isSelected then return a.point.isSelected end
    if a.distance ~= b.distance then return a.distance < b.distance end
    return a.point.label < b.point.label
end

-- A max-heap keeps only the best visible markers while examining every nearby
-- record. Catalogue order and distant spawn records cannot hide a closer pin.
local function consider(heap, entry)
    if #heap < MAX_VISIBLE then
        heap[#heap + 1] = entry
        local index = #heap
        while index > 1 do
            local parent = math.floor(index / 2)
            if not better(heap[parent], heap[index]) then break end
            heap[parent], heap[index] = heap[index], heap[parent]
            index = parent
        end
    elseif better(entry, heap[1]) then
        heap[1] = entry
        local index = 1
        while index * 2 <= #heap do
            local child = index * 2
            if child < #heap and better(heap[child], heap[child + 1]) then child = child + 1 end
            if not better(heap[index], heap[child]) then break end
            heap[index], heap[child] = heap[child], heap[index]
            index = child
        end
    end
end

function Mini:GetVisible(playerX, playerY, geometry)
    local visible = {}
    -- Spatial cells are built once per provider refresh. Movement only examines
    -- cells intersecting the visible area, never the entire quest/source DB.
    local reach = geometry.radius * (geometry.square and math.sqrt(2) or 1)
    local left, right = cell(playerX - reach / geometry.zoneWidth), cell(playerX + reach / geometry.zoneWidth)
    local top, bottom = cell(playerY - reach / geometry.zoneHeight), cell(playerY + reach / geometry.zoneHeight)
    for column = left, right do
        for row = top, bottom do
            local bucket = self.buckets[column * GRID_CELLS + row]
            if bucket then
                for _, point in ipairs(bucket) do
                    local x, y, distance = self:Project(point, playerX, playerY, geometry)
                    if x then consider(visible, {point = point, x = x, y = y, distance = distance}) end
                end
            end
        end
    end
    table.sort(visible, better)
    self.candidates = visible
    return visible
end

function Mini:Click(point)
    if self:IsBlocked() or not self:IsEnabled() or not point then return end
    if point.feature and not feature(point.feature) then return end
    if point.questID or point.kind=="quest" or point.kind=="entrance" or point.kind=="dungeon" then return end
    if point.rankID and PC.ProfessionRanks and not PC.ProfessionRanks:IsRankNeeded(point.rankID) then return end
    if PC.Availability and not PC.Availability:IsAvailable(point.npcID) then
        local reason=PC.Availability:Reason(point.npcID)
        if PC.UI and type(PC.UI.SetStatus)=="function" then PC.UI:SetStatus(reason,true) end
        return nil,reason
    end
    if point.points and PC.UI and type(PC.UI.ChooseDestination) == "function" then
        return PC.UI:ChooseDestination(point.label, point.points)
    end
    local ok, reason
    if point.waypointID ~= nil and PC.Waypoints then
        ok, reason = PC.Waypoints:Activate(point.waypointID)
    elseif PC.Waypoints and type(PC.Waypoints.NavigatePoint) == "function" then
        ok, reason = PC.Waypoints:NavigatePoint(point.mapID, point.x, point.y, point.label, point)
    end
    if not ok and reason and PC.UI and type(PC.UI.SetStatus) == "function" then PC.UI:SetStatus(reason, true) end
    return ok, reason
end

function Mini:GetButton(index)
    if self.buttons[index] then return self.buttons[index] end
    if self:IsBlocked() or not usableFrame(Minimap) then return nil end
    local button = CreateFrame("Button", nil, Minimap)
    button:SetSize(ICON_SIZE, ICON_SIZE)
    button:EnableMouse(true)
    button:RegisterForClicks("LeftButtonUp")
    local texture = button:CreateTexture(nil, "ARTWORK")
    texture:SetAllPoints()
    button.Icon = texture
    local selected = button:CreateTexture(nil, "OVERLAY")
    selected:SetAllPoints()
    selected:SetTexture("Interface\\Minimap\\UI-Minimap-Ping-Rotate")
    selected:SetVertexColor(1, 0.82, 0.1)
    selected:Hide()
    button.Selected = selected
    button:SetScript("OnClick", function(self) Mini:Click(self.point) end)
    button:SetScript("OnEnter", function(self)
        if Mini:IsBlocked() or not self.point or not GameTooltip then return end
        local point = self.point
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:AddLine(point.label, 1, 0.82, 0, true)
        if point.serviceLabel then GameTooltip:AddLine(point.serviceLabel,.75,.75,.75,true) end
        for _, line in ipairs(point.details) do GameTooltip:AddLine(line, 1, 1, 1, true) end
        if point.approximate or point.isApproximate then GameTooltip:AddLine(T("Approximate location"), 0.8, 0.8, 0.8) end
        if not point.questID then GameTooltip:AddLine(T("Click: navigate"), 0.4, 1, 0.4) end
        GameTooltip:Show()
    end)
    button:SetScript("OnLeave", function(self)
        if GameTooltip and (not GameTooltip.IsOwned or GameTooltip:IsOwned(self)) then GameTooltip:Hide() end
    end)
    self.buttons[index] = button
    return button
end

local function updateIcon(button,point)
    local renderer=PC.Map and type(PC.Map.SetPinIcon)=="function" and PC.Map.SetPinIcon or nil
    local sourceRenderer=PC.Sources and type(PC.Sources.GetMapPresentation)=="function" and PC.Sources.GetMapPresentation or nil
    local old=button.iconStyle
    -- Candidate records are rebuilt only on catalogue changes. Retain their
    -- identity so a pooled trainer button cannot keep the previous NPC/class
    -- symbol, while movement updates reuse artwork without catalogue queries.
    if old and old.point==point and old.renderer==renderer and old.sourceRenderer==sourceRenderer
        and old.kind==point.kind and old.isRaid==point.isRaid
        and old.isActive==point.isActive and old.questID==point.questID and old.stage==point.stage then return end
    local service=point.kind=="trainer" or point.kind=="vendor"
    local size=service and PC.professionIconSize or ICON_SIZE
    button:SetSize(size,size)
    local icon=button.Icon or button
    local presentation
    if renderer then
        presentation=renderer(PC.Map,icon,point)
    else
        if type(icon.SetTexCoord)=="function" then icon:SetTexCoord(0,1,0,1) end
        if service and sourceRenderer then presentation=sourceRenderer(PC.Sources,point) end
        icon:SetTexture(presentation and presentation.texture or ICONS[point.kind] or ICONS.waypoint)
        if presentation and presentation.texCoord and icon.SetTexCoord then
            icon:SetTexCoord(unpack(presentation.texCoord))
        end
    end
    if presentation and text(presentation.label) then point.serviceLabel=presentation.label end
    button.iconStyle={renderer=renderer,sourceRenderer=sourceRenderer,point=point,kind=point.kind,isRaid=point.isRaid,isActive=point.isActive,
        questID=point.questID,stage=point.stage}
end

-- Query the existing spatial index once per drag. These passive icons move
-- with the terrain and never intercept a click or trigger navigation.
function Mini:DrawPanPins(frame,g)
    local used=0
    if self:IsEnabled() and self.mapID==g.map and self.candidateCount>0 then
        local dx,dy=frame.x/g.width*2*g.radius,frame.y/g.height*2*g.radius
        local x=g.x+(dy*g.sin-dx*g.cos)/g.zoneWidth
        local y=g.y+(dx*g.sin+dy*g.cos)/g.zoneHeight
        local region={radius=g.radius*3,width=g.width*3,height=g.height*3,
            zoneWidth=g.zoneWidth,zoneHeight=g.zoneHeight,facing=g.facing,square=true}
        for i,entry in ipairs(self:GetVisible(x,y,region)) do
            local pin=frame.pins[i]
            if not pin then
                pin=frame.canvas:CreateTexture(nil,"ARTWORK")
                if frame.mask then pin:AddMaskTexture(frame.mask) end
                frame.pins[i]=pin
            end
            updateIcon(pin,entry.point)
            pin:ClearAllPoints()
            pin:SetPoint("CENTER",frame.canvas,"CENTER",entry.x-frame.x,entry.y-frame.y)
            pin:Show()
            used=i
        end
    end
    for i=used+1,#frame.pins do frame.pins[i]:Hide() end
end

function Mini:Update(currentMapID)
    if not self:IsEnabled() or not self:IsSurfaceVisible() or self:IsBlocked() then self:HideAll(); return end
    if self.preview and self.preview.view and not self.dirty then return end
    local mapID, x, y = PC:GetPlayerPosition(currentMapID)
    if not id(mapID) or not number(x) or not number(y) or x < 0 or x > 1 or y < 0 or y > 1 then self:HideAll(); return end
    if self.dirty or self.mapID ~= mapID then self:RefreshCandidates(mapID) end
    if self.candidateCount == 0 then self:HideAll(); return end
    local geometry = self:GetGeometry(mapID)
    if not geometry then
        self:HideButtons()
        if self.driver then self.driver:Show() end
        return
    end
    local visible = self:GetVisible(x, y, geometry)
    for index = 1, math.min(#visible, MAX_VISIBLE) do
        local entry = visible[index]
        local button = self:GetButton(index)
        if button then
            button.point = entry.point
            if button.lastX~=entry.x or button.lastY~=entry.y then
                button:ClearAllPoints()
                button:SetPoint("CENTER", Minimap, "CENTER", entry.x, entry.y)
                button.lastX,button.lastY=entry.x,entry.y
            end
            updateIcon(button,entry.point)
            button.Selected:SetShown(entry.point.isSelected)
            button:Show()
        end
    end
    for index = math.min(#visible, MAX_VISIBLE) + 1, #self.buttons do
        self.buttons[index]:Hide(); self.buttons[index].point = nil
    end
    -- Candidates may move into view without a catalogue change. Keep a low-rate
    -- geometry update alive whenever the current zone has candidate records.
    if self.driver then self.driver:Show() end
end

function Mini:Refresh()
    self.refreshPending = false
    self.dirty = true
    self:Update()
end

function Mini:ScheduleRefresh()
    self.dirty = true
    if not self:IsEnabled() then self:HideAll();return end
    if self.refreshPending then return end
    if not self:IsSurfaceVisible() or self:IsBlocked() then self:HideAll();return end
    if C_Timer and type(C_Timer.After) == "function" then
        self.refreshPending = true
        C_Timer.After(0.05, function() self:Refresh() end)
    else self:Refresh() end
end

function Mini:OnPlayerAreaChanged()
    self:ApplyQuestShading()
    if not self:IsEnabled() or self:IsBlocked() then self:HideAll();return end
    local got,mapID=read(C_Map and C_Map.GetBestMapForUnit,"player")
    if got and id(mapID) and mapID==self.mapID and not self.dirty then
        -- Radius/rotation are read afresh by Update; a doorway does not change
        -- the cached destination catalogue on the same map.
        self:Update(mapID)
    else self:ScheduleRefresh() end
end

function Mini:Initialize()
    if not usableFrame(Minimap) or type(CreateFrame) ~= "function" then return end
    if self.InitializePreview then self:InitializePreview() end
    local driver = CreateFrame("Frame", nil, Minimap)
    self.driver = driver
    driver:Hide()
    driver:SetScript("OnUpdate", function(_, elapsed)
        self.elapsed = (self.elapsed or 0) + elapsed
        if self.elapsed >= UPDATE_SECONDS then self.elapsed = 0; self:Update() end
    end)
    if type(Minimap.HookScript) == "function" then
        Minimap:HookScript("OnShow", function() self:ApplyQuestShading(); self:Update() end)
        Minimap:HookScript("OnHide", function() self:HideAll() end)
    end
    local layers={WAYPOINTS_CHANGED={"enableWaypoints","showPins"},
        SOURCES_CHANGED={"enableProfessions","showSources"},PROFESSIONS_CHANGED={"enableProfessions","showSources"}}
    for topic,keys in pairs(layers) do
        local layer,display=keys[1],keys[2]
        PC:RegisterCallback(topic,function()
            if feature(layer) and (display=="showSources" and PC.db.showSources or display~="showSources" and PC.db[display]~=false) then self:ScheduleRefresh() end
        end)
    end
    local settings={showMinimapPins=true,quietView=true,enableWaypoints=true,enableQuests=true,enableProfessions=true,
        showPins=true,showQuests=true,showSources=true,questDisplayMode=true,
        questCurrentZoneOnly=true,showAvailableQuests=true,recipeDisplayMode=true,showVendorSources=true,
        showTrainerSources=true,showDropSources=true,showQuestSources=true,showObjectSources=true,mapProfessionFilters=true}
    PC:RegisterCallback("SETTINGS_CHANGED",function(key)
        if key==nil or key=="enableQuests" or key=="hideSquareQuestAreas" then self:ApplyQuestShading() end
        if key==nil or text(key) and settings[key] then self:ScheduleRefresh() end
    end)
    for _, event in ipairs({"PLAYER_ENTERING_WORLD", "ZONE_CHANGED_NEW_AREA"}) do
        PC:RegisterEvent(event, function() self:ApplyQuestShading(); self:ScheduleRefresh() end)
    end
    for _,event in ipairs({"QUEST_LOG_UPDATE","QUEST_POI_UPDATE","SUPER_TRACKING_CHANGED"})do
        PC:RegisterEvent(event,function()self:ApplyQuestShading()end)
    end
    for _,event in ipairs({"ZONE_CHANGED","ZONE_CHANGED_INDOORS"}) do
        PC:RegisterEvent(event,function()self:OnPlayerAreaChanged()end)
    end
    PC:RegisterEvent("PLAYER_REGEN_ENABLED", function() self:ApplyQuestShading(); self:Update() end)
    PC:RegisterEvent("MINIMAP_UPDATE_ZOOM", function() self:ApplyQuestShading(); self:Update() end)
    PC:RegisterEvent("PLAYER_REGEN_DISABLED", function() self:HideAll() end)
    PC:RegisterEvent("CVAR_UPDATE", function(_, key)
        if text(key) == "rotateMinimap" then self:Update() end
    end)
    self:ApplyQuestShading()
    self:ScheduleRefresh()
end
