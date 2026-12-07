local _, PC = ...
local T, U = PC.Translate, PC.Util
local Window = {page = 1}
PC:RegisterModule("CooldownWindow", Window)

local WIDTH, HEADER, ROW, PER_PAGE = 244, 22, 30, 4
local anchors = {TOPLEFT=true, TOP=true, TOPRIGHT=true, LEFT=true, CENTER=true, RIGHT=true,
    BOTTOMLEFT=true, BOTTOM=true, BOTTOMRIGHT=true}

local function tick(frame, elapsed)
    frame.elapsed = frame.elapsed + elapsed
    if frame.elapsed >= 1 then
        frame.elapsed = 0
        Window:UpdateTimes()
    end
end

function Window:UpdateTimes()
    local cooldowns = PC.ProfessionCooldowns
    local now, running = cooldowns:Now(), false
    for i, line in ipairs(self.lines) do
        local entry = self.rows[(self.page - 1) * PER_PAGE + i]
        if entry then
            line.time:SetText(cooldowns:Status(entry, now))
            if now and entry.readyAt > now then running = true end
        end
    end
    self.frame:SetScript("OnUpdate", running and tick or nil)
end

function Window:Render()
    local pages = math.max(1, math.ceil(#self.rows / PER_PAGE))
    self.page = U.Clamp(self.page, 1, pages)
    local offset = (self.page - 1) * PER_PAGE
    self.previous:SetShown(pages > 1)
    self.next:SetShown(pages > 1)
    self.previous:SetEnabled(self.page > 1)
    self.next:SetEnabled(self.page < pages)
    self.frame:SetHeight(HEADER + math.max(1, math.min(PER_PAGE, #self.rows - offset)) * ROW)
    for i, line in ipairs(self.lines) do
        local entry = self.rows[offset + i]
        line.name:SetText(entry and entry.name or (i == 1 and T("No cooldowns recorded.") or ""))
        line.owner:SetText(entry and entry.characterName or "")
        line.time:SetShown(entry ~= nil)
    end
    self:UpdateTimes()
end

function Window:Build()
    local frame = CreateFrame("Frame", "PahnsCodexCooldownWindow", UIParent)
    self.frame = frame
    frame:SetSize(WIDTH, HEADER + ROW)
    frame:SetMovable(true)
    frame:SetClampedToScreen(true)
    local pos = PC.db.cooldownWindowPosition
    if type(pos) == "table" and anchors[pos.point] and anchors[pos.relativePoint]
        and U.IsNumber(pos.x) and U.IsNumber(pos.y) then
        frame:SetPoint(pos.point, UIParent, pos.relativePoint, pos.x, pos.y)
    else
        frame:SetPoint("TOPLEFT", UIParent, "TOPLEFT", 25, -180)
    end
    frame.elapsed = 0
    local header = CreateFrame("Frame", nil, frame)
    self.header = header
    header:SetPoint("TOPLEFT")
    header:SetSize(WIDTH - 44, HEADER)
    header:EnableMouse(true)
    header:RegisterForDrag("LeftButton")
    header:SetScript("OnDragStart", function()
        if not PC:IsCombat() then frame:StartMoving(); self.moving = true end
    end)
    local function stopMoving()
        if not self.moving then return end
        self.moving = nil
        frame:StopMovingOrSizing()
        local point, _, relativePoint, x, y = frame:GetPoint()
        if anchors[point] and anchors[relativePoint] and U.IsNumber(x) and U.IsNumber(y) then
            PC.db.cooldownWindowPosition = {point=point, relativePoint=relativePoint, x=x, y=y}
        end
    end
    header:SetScript("OnDragStop", stopMoving)
    frame:SetScript("OnHide", stopMoving)
    local title = header:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    title:SetAllPoints(header)
    title:SetJustifyH("LEFT")
    title:SetText(T("Profession cooldowns"))

    local function pageButton(symbol, x, delta)
        local button = CreateFrame("Button", nil, frame, "UIPanelButtonTemplate")
        button:SetSize(20, 19)
        button:SetPoint("TOPRIGHT", frame, "TOPRIGHT", x, 0)
        button:SetText(symbol)
        button:SetScript("OnClick", function() self.page = self.page + delta; self:Render() end)
        return button
    end
    self.previous = pageButton("‹", -22, -1)
    self.next = pageButton("›", 0, 1)
    self.lines = {}
    for i = 1, PER_PAGE do
        local name = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        name:SetPoint("TOPLEFT", frame, "TOPLEFT", 0, -HEADER - (i - 1) * ROW)
        name:SetWidth(WIDTH)
        name:SetJustifyH("LEFT")
        name:SetWordWrap(false)
        local time = frame:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        time:SetPoint("TOPRIGHT", name, "BOTTOMRIGHT", 0, -1)
        time:SetWordWrap(false)
        local owner = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        owner:SetPoint("TOPLEFT", name, "BOTTOMLEFT", 0, -1)
        owner:SetPoint("RIGHT", time, "LEFT", -5, 0)
        owner:SetJustifyH("LEFT")
        owner:SetWordWrap(false)
        self.lines[i] = {name=name, owner=owner, time=time}
    end
end

function Window:Refresh()
    if not PC.db.showCooldownWindow or not PC:IsFeatureEnabled("enableProfessions") then
        if self.frame then self.frame:SetScript("OnUpdate", nil); self.frame:Hide() end
        self.rows = nil
        return
    end
    if not self.frame then
        if PC:IsCombat() then return end
        self:Build()
    end
    self.rows = PC.ProfessionCooldowns:List()
    self:Render()
    self.frame:Show()
end

function Window:Initialize()
    PC:RegisterCallback("SETTINGS_CHANGED", function(key)
        if key == "showCooldownWindow" or key == "enabled" or key == "enableProfessions" then self:Refresh() end
    end)
    PC:RegisterCallback("PROFESSION_COOLDOWNS_CHANGED", function()
        if self.pending or not PC.db.showCooldownWindow then return end
        self.pending = true
        C_Timer.After(0, function() self.pending = nil; self:Refresh() end)
    end)
    PC:RegisterEvent("PLAYER_ENTERING_WORLD", function() if self.frame and self.frame:IsShown() then self:UpdateTimes() end end)
    PC:RegisterEvent("PLAYER_REGEN_ENABLED", function() if not self.frame then self:Refresh() end end)
    self:Refresh()
end
