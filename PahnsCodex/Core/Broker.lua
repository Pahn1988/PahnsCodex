local _, PC = ...
local T = PC.Translate or function(text) return text end
-- Display addons save placement by object name. Keep the established key.
local objectName = "PahnMaps"
local Broker = {}
PC:RegisterModule("Broker", Broker)
local U = PC.Util

local function enabled()
    return PC:IsFeatureEnabled()
end
local function cooldownView()
    return PC.db and PC.db.infotextDisplay == "cooldowns"
end
local function clock()
    local read = GetServerTime or time
    if type(read) ~= "function" then return end
    local ok, value = pcall(read)
    if ok and U.IsNumber(value) and value > 0 then return value end
end

function Broker:UpdateText()
    if not self.object then return end
    local value = PC.name
    if enabled() and cooldownView() and PC:IsFeatureEnabled("enableProfessions") then
        local now, ready = clock(), 0
        if now and #self.cooldowns > 0 then
            for _, row in ipairs(self.cooldowns) do if row.readyAt <= now then ready = ready + 1 end end
            value = string.format(T("Cooldowns: %d ready"), ready)
            if ready == #self.cooldowns and self.ticker then self.ticker:Cancel(); self.ticker = nil end
        else value = T("No cooldowns recorded.") end
    elseif enabled() and not cooldownView() and PC:IsFeatureEnabled("enableQuests") then
        value = string.format(T("%d quests · %d tracked"), self.questCount or 0, self.watchedCount or 0)
    end
    if self.object.text ~= value then self.object.text = value end
end

function Broker:Refresh()
    if not self.object then return end
    self.questCount, self.watchedCount = 0, 0
    -- Read the existing accepted-log snapshot, independently of map filters.
    -- A display update must not refresh recipes, positions or native quest pins.
    for _, quest in ipairs(PC.Quests and PC.Quests.entries or {}) do
        self.questCount = self.questCount + 1
        if quest.isWatched then self.watchedCount = self.watchedCount + 1 end
    end
    self.cooldowns = cooldownView() and PC.ProfessionCooldowns and PC.ProfessionCooldowns:List() or {}
    local now, future = clock(), false
    for _, row in ipairs(self.cooldowns) do if now and row.readyAt > now then future = true; break end end
    local ticking = enabled() and cooldownView() and PC:IsFeatureEnabled("enableProfessions") and future
    if self.ticker and not ticking then self.ticker:Cancel(); self.ticker = nil end
    if ticking and not self.ticker and C_Timer and type(C_Timer.NewTicker) == "function" then
        self.ticker = C_Timer.NewTicker(5, function() self:UpdateText() end)
    end
    self:UpdateText()
end

function Broker:Tooltip(tooltip)
    if not tooltip then return end
    tooltip:SetText(PC.name, 1, .82, 0)
    if not enabled() then
        tooltip:AddLine(T("PahnsCodex is disabled."), 1, 1, 1, true)
    elseif cooldownView() then
        if #self.cooldowns == 0 then
            tooltip:AddLine(T("Open each character's profession window once to record learned cooldowns."), 1, 1, 1, true)
        else
            for _, row in ipairs(self.cooldowns) do
                tooltip:AddDoubleLine(row.label, PC.ProfessionCooldowns:Status(row), 1, 1, 1, 1, .82, 0)
            end
        end
    else
        tooltip:AddLine(string.format(T("%d quests · %d tracked"), self.questCount or 0, self.watchedCount or 0), 1, 1, 1)
    end
    tooltip:AddLine(" ")
    tooltip:AddLine(T("Left-click: Open"), .75, .75, .75)
    tooltip:AddLine(T("Right-click: Settings"), .75, .75, .75)
end

function Broker:Click(button)
    if not enabled() or PC:IsCombat() or not PC.UI or button ~= "LeftButton" and button ~= "RightButton" then return false end
    if not PC.UI:ShowMain() then return false end
    if button == "RightButton" then
        PC.UI.settingsCategory = "infotext"
        return PC.UI:SetTab("settings")
    elseif button == "LeftButton" then
        if cooldownView() then
            PC.UI:SetTab("recipes")
            return PC.UI:ShowProfessionCooldowns()
        end
        return PC.UI:SetTab("quests")
    end
    return false
end

function Broker:TryRegister()
    if self.object or PC:IsCombat() or not U.IsPublic(LibStub) or type(LibStub) ~= "table" or type(LibStub.GetLibrary) ~= "function" then return end
    local ok, library = pcall(LibStub.GetLibrary, LibStub, "LibDataBroker-1.1", true)
    if not ok or not U.IsPublic(library) or type(library) ~= "table" or type(library.NewDataObject) ~= "function" then return end
    -- Never replace a foreign object that happened to use the same name.
    if type(library.GetDataObjectByName) == "function" and library:GetDataObjectByName(objectName) then return end
    self.object = library:NewDataObject(objectName, {
        type = "data source", label = PC.name, text = PC.name,
        icon = "Interface\\Icons\\INV_Misc_Map_01",
        OnClick = function(_, button) return self:Click(button) end,
        OnTooltipShow = function(tooltip) self:Tooltip(tooltip) end,
    })
    self:Refresh()
end

function Broker:Initialize()
    self.cooldowns = {}
    for _, event in ipairs({"QUESTS_CHANGED", "PROFESSION_COOLDOWNS_CHANGED", "SETTINGS_CHANGED"}) do
        PC:RegisterCallback(event, function() self:Refresh() end)
    end
    PC:RegisterEvent("ADDON_LOADED", function() self:TryRegister() end)
    PC:RegisterEvent("PLAYER_ENTERING_WORLD", function() self:TryRegister(); self:Refresh() end)
    PC:RegisterEvent("PLAYER_REGEN_ENABLED", function() self:TryRegister(); self:Refresh() end)
    PC:RegisterEvent("PLAYER_LOGOUT", function() if self.ticker then self.ticker:Cancel(); self.ticker = nil end end)
    self:TryRegister()
end
