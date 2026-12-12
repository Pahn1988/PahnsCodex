local _, PC = ...
local T, U = PC.Translate, PC.Util
local D = PC.Dungeons
local Rares = {}
PC:RegisterModule("DungeonRares", Rares)

local labels = {
    live = {T("In sight"), .35, 1, .52},
    seen = {T("Seen earlier"), 1, .8, .32},
    dead = {DEAD or "Dead", 1, .36, .3},
    unknown = {T("Not available"), .72, .72, .72},
}

-- A shared marker stays active while any member is visible. One corpse
-- cannot establish that the other rare at that location has been killed.
function Rares:Status(stopID)
    local ids = self.stops and self.stops[stopID]
    if not ids then return "unknown" end
    local seen, allDead = false, true
    for _, id in ipairs(ids) do
        local state = self.npcs[id]
        if state ~= "dead" then
            allDead = false
            for _, visible in pairs(self.units) do
                if visible == id then return "live", id end
            end
            if state == "seen" then seen = true end
        end
    end
    return allDead and "dead" or seen and "seen" or "unknown"
end

function Rares:Tooltip(stop)
    local ref = PC.DungeonGuide:GetReference(D.selectedID, stop)
    if ref and ref.separateNPCs and self.stops and self.stops[stop.id] then
        for _, row in ipairs(self.rows) do
            for _, id in ipairs(ref.memberCreatureIDs) do
                if row.creatureID == id then
                    local state = self:Status(row.id)
                    local label = labels[state]
                    GameTooltip:AddLine(row.name .. " · " .. label[1], label[2], label[3], label[4])
                end
            end
        end
        return
    end
    local state = self:Status(stop.id)
    local label = labels[state]
    GameTooltip:AddLine(T("Rare boss") .. " · " .. label[1], label[2], label[3], label[4])
end

function Rares:SetRing(marker, active)
    if active and not marker.ring then
        local ring = marker:CreateTexture(nil, "BACKGROUND")
        marker.ring = ring
        ring:SetPoint("CENTER")
        ring:SetColorTexture(.14, 1, .38, 1)
        if marker.CreateMaskTexture and ring.AddMaskTexture then
            local mask = marker:CreateMaskTexture()
            mask:SetTexture("Interface\\CharacterFrame\\TempPortraitAlphaMask", "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
            mask:SetAllPoints(ring)
            ring:AddMaskTexture(mask)
        end
        if ring.CreateAnimationGroup then
            local pulse = ring:CreateAnimationGroup()
            local fade = pulse:CreateAnimation("Alpha")
            fade:SetFromAlpha(.35)
            fade:SetToAlpha(1)
            fade:SetDuration(.9)
            fade:SetSmoothing("IN_OUT")
            pulse:SetLooping("BOUNCE")
            marker.pulse = pulse
        end
    end
    if not marker.ring then return end
    if active then marker.ring:SetSize(37 * marker.scaleFactor, 37 * marker.scaleFactor) end
    marker.ring:SetShown(active)
    if marker.pulse then
        if active and PC.db.pulseRareBosses then
            if not marker.pulse:IsPlaying() then marker.pulse:Play() end
        else
            marker.pulse:Stop()
        end
    end
end

local MAX_WIDTH, PADDING, HEADER, ROW = 198, 7, 18, 15

local function BuildWindow()
    local frame = CreateFrame("Frame", "PahnsCodexRareWindow", UIParent)
    frame:SetSize(MAX_WIDTH, HEADER)
    local bg = frame:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints()
    bg:SetColorTexture(.04, .035, .025, .78)
    U.MakeDraggable(frame, frame, "rareWindowPosition", -360)
    local function HideHint()
        if GameTooltip and GameTooltip:IsOwned(frame) then GameTooltip:Hide() end
    end
    frame:SetScript("OnEnter", function()
        if PC:IsCombat() or not GameTooltip then return end
        GameTooltip:SetOwner(frame, "ANCHOR_TOP")
        GameTooltip:SetText(T("Left-drag to move"), 1, 1, 1)
        GameTooltip:Show()
    end)
    frame:SetScript("OnLeave", HideHint)
    frame:HookScript("OnDragStart", HideHint)
    frame:HookScript("OnHide", HideHint)
    local title = frame:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    title:SetPoint("LEFT", frame, "TOPLEFT", PADDING, -HEADER / 2)
    title:SetText(T("Rare bosses"))
    frame.minWidth = math.max(116, title:GetUnboundedStringWidth() + 2 * PADDING)
    frame.lines = {}
    return frame
end

local function CreateLine(frame)
    local line = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    line:SetJustifyH("LEFT")
    line:SetWordWrap(true)
    line:SetNonSpaceWrap(true)
    line.status = frame:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    line.status:SetWordWrap(false)
    -- Reserve the longest status so a sighting never resizes the window.
    if not frame.reservedWidth then
        local statusWidth = 0
        for _, label in pairs(labels) do
            statusWidth = math.max(statusWidth, line.status:GetUnboundedStringWidthForText(label[1]))
        end
        frame.reservedWidth = math.ceil(statusWidth) + 2 * PADDING + 8
    end
    frame.lines[#frame.lines + 1] = line
    return line
end

function Rares:ShowWindow()
    local count, widest = 0, 0
    if self.instanceID and PC.db.showRareWindow and (self.frame or not PC:IsCombat()) then
        for _, row in ipairs(self.rows) do
            local state = self:Status(row.id)
            if row.dungeonID == self.wing or (not self.wing and state ~= "unknown") then
                count = count + 1
                self.frame = self.frame or BuildWindow()
                local line = self.frame.lines[count] or CreateLine(self.frame)
                local label = labels[state]
                line:SetText(row.name)
                widest = math.max(widest, line:GetUnboundedStringWidth())
                line.status:SetText(label[1])
                line.status:SetTextColor(label[2], label[3], label[4])
            end
        end
    end
    local frame = self.frame
    if not frame then return end
    if count == 0 then frame:Hide(); return end
    local width = math.min(MAX_WIDTH, math.ceil(math.max(frame.minWidth, widest + frame.reservedWidth)))
    local y = HEADER
    for i, line in ipairs(frame.lines) do
        if i <= count then
            line:SetWidth(width - frame.reservedWidth)
            line:SetPoint("TOPLEFT", PADDING, -y)
            line.status:SetPoint("TOPRIGHT", -PADDING, -y)
            y = y + math.max(ROW, math.ceil(line:GetStringHeight()) + 2)
        end
        line:SetShown(i <= count)
        line.status:SetShown(i <= count)
    end
    frame:SetSize(width, y + 3)
    frame:Show()
end

function Rares:Refresh()
    if D.frame and D.frame:IsShown() then
        for _, marker in ipairs(D.markers) do
            if marker:IsShown() and marker.record.kind == "rare" then D:UpdateBossMarker(marker) end
        end
    end
    self:ShowWindow()
end

function Rares:MarkDead(id)
    if not self.npcs[id] or self.npcs[id] == "dead" then return end
    if D:CurrentBossInstance() ~= self.instanceID then return end
    local visit = D:BossVisit(self.instanceID)
    visit.rares = visit.rares or {}
    visit.rares[id] = true
    self.npcs[id] = "dead"
    self:Refresh()
end

function Rares:UpdateKills()
    if not self.instanceID or PC:IsCombat() then return end
    D:ApplyVisitKills(self.instanceID, self.rows)
    for _, row in ipairs(self.rows) do
        if row.defeated then
            for _, id in ipairs(self.stops[row.id]) do self.npcs[id] = "dead" end
        end
    end
    self:Refresh()
end

-- Recheck only tokens that actually showed a rare. Mouseover can disappear
-- without another UPDATE_MOUSEOVER_UNIT, and nameplate tokens can be reused.
function Rares:Observe(unit, removed)
    if not self.instanceID or not U.IsPublic(unit) or type(unit) ~= "string" then return end
    local old, live = self.units[unit]
    if not removed then
        local ok, guid = U.Read(UnitGUID, unit)
        local id = ok and U.NPCID(guid)
        local state = self.npcs[id]
        if state and state ~= "dead" then
            local visibleOK, visible = U.Read(UnitIsVisible, unit)
            local deadOK, dead = U.Read(UnitIsDead, unit)
            if visibleOK and U.IsPublic(visible) and visible == true and deadOK and U.IsPublic(dead) and type(dead) == "boolean" then
                if dead then self:MarkDead(id)
                else self.npcs[id], live = "seen", id end
            end
        end
    end
    if old == live then return end
    self.units[unit] = live
    if not next(self.units) and self.ticker then
        self.ticker:Cancel()
        self.ticker = nil
    elseif live and not self.ticker and C_Timer and C_Timer.NewTicker then
        self.ticker = C_Timer.NewTicker(1, function()
            for token in pairs(self.units) do self:Observe(token) end
        end)
    end
    self:Refresh()
end

local function AddRare(self, dungeon, boss)
    if boss.kind ~= "rare" or self.stops[boss.id] then return end
    local ref = PC.DungeonGuide:GetReference(dungeon.id, boss)
    local ids = ref and ref.confirmed and ref.memberCreatureIDs
    if not ids or #ids == 0 then return end
    self.stops[boss.id] = ids
    for _, id in ipairs(ids) do self.npcs[id] = "unknown" end
    if not ref.separateNPCs then
        self.rows[#self.rows + 1] = {
            id=boss.id, name=U.LocalizedName(boss), dungeonID=dungeon.id,
            creatureID=ref.creatureID, encounterIDs=boss.encounterIDs,
        }
    end
end

local function ObserveBossFrames()
    if not Rares.instanceID then return end
    for i = 1, MAX_BOSS_FRAMES or 5 do Rares:Observe("boss" .. i) end
end

function Rares:Enter(reset)
    local enabled = PC:IsFeatureEnabled("enableDungeons") and (PC.db.showDungeonBosses or PC.db.showRareWindow)
    local instanceID = enabled and D:CurrentBossInstance() or nil
    if reset or self.instanceID ~= instanceID then
        if self.ticker then self.ticker:Cancel(); self.ticker = nil end
        self.instanceID, self.wing, self.shared = nil, nil, nil
        self.units, self.npcs, self.stops, self.rows = {}, {}, {}, {}
        if instanceID then
            local wings = 0
            for _, dungeon in ipairs(D:List()) do
                if dungeon.instanceID == instanceID then
                    wings = wings + 1
                    self.wing = dungeon.id
                    for _, route in ipairs(dungeon.routes) do
                        for _, boss in ipairs(route.stops) do AddRare(self, dungeon, boss) end
                    end
                    for _, boss in ipairs(PC.Data.GuideExtraBosses[dungeon.id] or {}) do AddRare(self, dungeon, boss) end
                end
            end
            self.shared = wings > 1
            if #self.rows > 0 then
                self.instanceID = instanceID
                local visit = PC.char.dungeonBossKills
                if visit and visit.instanceID == instanceID and visit.rares then
                    for id in pairs(visit.rares) do if self.npcs[id] then self.npcs[id] = "dead" end end
                end
            end
        end
    end
    if not self.instanceID then self:Refresh(); return end
    if self.shared and PC.db.showRareWindow then
        self.wing = D:GetCurrentWing()
    end
    if PC:IsCombat() then self:Refresh() else self:UpdateKills() end
    self:Observe("target")
    self:Observe("focus")
    self:Observe("mouseover")
    ObserveBossFrames()
    for i = 1, 4 do self:Observe("party" .. i .. "target") end
    if not PC:IsCombat() then U.ForEachNameplate(function(unit) self:Observe(unit) end) end
end

function Rares:Initialize()
    PC:RegisterEvent("PLAYER_ENTERING_WORLD", function() self:Enter(true) end)
    PC:RegisterEvent("ZONE_CHANGED_NEW_AREA", function() self:Enter() end)
    local function UpdateWing()
        if self.shared and PC.db.showRareWindow then
            self.wing = D:GetCurrentWing()
            self:ShowWindow()
        end
    end
    PC:RegisterEvent("ZONE_CHANGED_INDOORS", UpdateWing)
    PC:RegisterEvent("ZONE_CHANGED", UpdateWing)
    PC:RegisterEvent("PLAYER_REGEN_ENABLED", function() if self.instanceID then self:Enter() end end)
    PC:RegisterCallback("SETTINGS_CHANGED", function(key)
        if not key or key == "enableDungeons" or key == "showRareWindow" or key == "showDungeonBosses" then self:Enter() end
    end)
    PC:RegisterEvent("NAME_PLATE_UNIT_ADDED", function(_, unit) self:Observe(unit) end)
    PC:RegisterEvent("NAME_PLATE_UNIT_REMOVED", function(_, unit) self:Observe(unit, true) end)
    PC:RegisterEvent("PLAYER_TARGET_CHANGED", function() self:Observe("target") end)
    PC:RegisterEvent("PLAYER_FOCUS_CHANGED", function() self:Observe("focus") end)
    PC:RegisterEvent("UPDATE_MOUSEOVER_UNIT", function() self:Observe("mouseover") end)
    PC:RegisterEvent("INSTANCE_ENCOUNTER_ENGAGE_UNIT", ObserveBossFrames)
    PC:RegisterEvent("UNIT_TARGET", function(_, unit)
        if self.instanceID and U.Text(unit):match("^party[1-4]$") then self:Observe(unit .. "target") end
    end)
    PC:RegisterEvent("UNIT_DIED", function(_, guid)
        if not self.instanceID then return end
        self:MarkDead(U.NPCID(guid))
    end)
end
