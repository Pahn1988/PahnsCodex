local _, PC = ...
local T = PC.Translate or function(text) return text end
local Cooldowns = {}
PC:RegisterModule("ProfessionCooldowns", Cooldowns)
local U = PC.Util

local read = PC.Util.Read
local function text(value)
    return U.IsPublic(value) and type(value) == "string" and value or nil
end
function Cooldowns:Now()
    local ok, value = read(GetServerTime or time)
    return ok and U.IsNumber(value) and value > 0 and value or nil
end
local function enabled()
    return PC:IsFeatureEnabled("enableProfessions")
end

local function currentProfession()
    if not PC.Professions.tradeOpen or PC.Professions.craftOpen then return end
    local ok, info = read(C_TradeSkillUI and C_TradeSkillUI.GetBaseProfessionInfo)
    if ok and U.IsPublic(info) and type(info)=="table" and U.IsInteger(info.professionID) then return info.professionID end
end

local function recipeExpiry(now, remaining, charges, previous)
    if U.IsInteger(charges) and charges > 0 then return 0 end
    if U.IsNumber(remaining) and remaining > 0 then return now + remaining end
    -- Recipe data can briefly disappear or return zero while a book switches.
    -- Keep positive evidence until its real timestamp expires naturally.
    if previous and U.IsNumber(previous.readyAt) and previous.readyAt > now then return end
    return 0
end

function Cooldowns:Store(key, professionID, name, readyAt, spellID, icon)
    if not self.store or not U.IsNumber(readyAt) then return end
    if not (U.IsInteger(icon) and icon>0 or text(icon) and icon~="") then icon=nil end
    local old = self.store.recipes[key]
    if old and old.professionID == professionID and old.name == name and U.IsNumber(old.readyAt) and math.abs(old.readyAt - readyAt) < 2 then return end
    self.store.recipes[key] = {professionID=professionID, name=name, readyAt=readyAt, spellID=spellID, icon=icon}
    PC:Fire("PROFESSION_COOLDOWNS_CHANGED")
end

-- Reuse the recipe scan from the player's profession window.
function Cooldowns:ObserveRecipe(record, info, professionID, scannedProfession)
    if not enabled() or PC:IsCombat() or not self.store then return end
    local spellID = record.id
    if (scannedProfession or currentProfession()) ~= professionID or not PC.Professions.own[professionID]
        or info.recipeID ~= nil and info.recipeID ~= spellID then return end
    if info.learned == false then
        if self.store.recipes[spellID] then
            self.store.recipes[spellID] = nil
            PC:Fire("PROFESSION_COOLDOWNS_CHANGED")
        end
        return
    end
    if info.learned ~= true then return end
    local ok, remaining, _, charges = read(C_TradeSkillUI and C_TradeSkillUI.GetRecipeCooldown, spellID)
    if not ok or not U.IsPublic(remaining) or not U.IsPublic(charges) then return end
    -- These known recipes also appear when their native cooldown is ready.
    -- Durations and transmute timers are always read individually from the client.
    local identity = type(record.names)=="table" and text(record.names.enUS) or ""
    local expected = spellID == 18560 or professionID == 171 and identity:match("^Transmute:")
    if not expected and not self.store.recipes[spellID] and not (U.IsNumber(remaining) and remaining > 2) then return end
    if remaining ~= nil and (not U.IsNumber(remaining) or remaining < 0) then return end
    -- Only a timer we could actually store needs the post-read book guard.
    if currentProfession() ~= professionID then return end
    local now=self:Now()
    if not now then return end
    local readyAt = recipeExpiry(now, remaining, charges, self.store.recipes[spellID])
    if readyAt == nil then return end
    self:Store(spellID, professionID, PC.Professions:GetName(record), readyAt, spellID, info.icon)
end

function Cooldowns:Refresh()
    if not enabled() or PC:IsCombat() or not self.store then return end
    local own = PC.Professions.own or {}
    local now = self:Now()
    if not now then return end
    -- Only ObserveRecipe writes recipe timers, from a verified own profession
    -- scan. Generic spell and bag events cannot establish a recipe cooldown.
    for key, row in pairs(self.store.recipes) do
        if not own[row.professionID] then
            self.store.recipes[key] = nil
            PC:Fire("PROFESSION_COOLDOWNS_CHANGED")
        end
    end
    if not own[165] or own[165] < 250 then
        if self.store.recipes.salt then self.store.recipes.salt=nil; PC:Fire("PROFESSION_COOLDOWNS_CHANGED") end
        return
    end
    local ok, count = read(C_Item and C_Item.GetItemCount or GetItemCount, 15846)
    if not ok or not U.IsNumber(count) then return end
    if count <= 0 then
        if self.store.recipes.salt then self.store.recipes.salt=nil; PC:Fire("PROFESSION_COOLDOWNS_CHANGED") end
        return
    end
    local got, start, duration, available = read(C_Item and C_Item.GetItemCooldown or GetItemCooldown, 15846)
    local timed, uptime = read(GetTime)
    if got and timed and U.IsNumber(start) and U.IsNumber(duration) and U.IsNumber(uptime)
        and U.IsPublic(available) and (available == true or available == 1) and duration >= 0 then
        local elapsed = uptime - start
        if duration > 0 and duration <= 2 then return end
        if elapsed < 0 then
            -- A cooldown begun before system startup can wrap the 32-bit
            -- millisecond clock. Only accept a start within the real duration.
            elapsed = elapsed + 2^32 / 1000
            if elapsed < 0 or elapsed > duration then return end
        end
        self:Store("salt", 165, T("Salt Shaker"), duration > 0 and now + math.max(0, duration - elapsed) or 0,
            nil, "Interface\\Icons\\INV_Egg_05")
    end
end

function Cooldowns:ScheduleRefresh()
    if self.pending or not enabled() or not self.store then return end
    local skill=PC.Professions.own and PC.Professions.own[165]
    if not next(self.store.recipes) and not (U.IsNumber(skill) and skill>=250) then return end
    self.pending = true
    if C_Timer and type(C_Timer.After) == "function" then
        C_Timer.After(.2, function() self.pending=nil; self:Refresh() end)
    else self.pending=nil; self:Refresh() end
end

function Cooldowns:List()
    local rows = {}
    if not enabled() then return rows end
    local catalog=PC.ProfessionData and PC.ProfessionData.recipes
    for guid, character in pairs(PahnsCodexDB and PahnsCodexDB.characters or {}) do
        local store = type(character) == "table" and character.professionCooldowns
        if type(store) == "table" and text(store.name) and type(store.recipes) == "table" then
            local characterName = store.name .. (text(store.realm) and store.realm ~= "" and "-" .. store.realm or "")
            for key, saved in pairs(store.recipes) do
                if (key=="salt" or U.IsInteger(key) and key>0 and (not catalog or catalog[key]))
                    and type(saved) == "table" and text(saved.name)
                    and U.IsInteger(saved.professionID) and U.IsNumber(saved.readyAt) and saved.readyAt >= 0 then
                    rows[#rows+1] = {id=guid .. ":cooldown:" .. key, kind="professionCooldown", name=saved.name,
                        label=characterName .. " · " .. saved.name, characterName=characterName,
                        professionID=saved.professionID, readyAt=saved.readyAt, spellID=saved.spellID, icon=saved.icon}
                end
            end
        end
    end
    table.sort(rows, function(a,b)
        if a.characterName == b.characterName then return a.name < b.name end
        return a.characterName < b.characterName
    end)
    return rows
end

function Cooldowns:Status(row, now)
    now = now or self:Now()
    if not now then return "" end
    local seconds = math.max(0, math.ceil(row.readyAt - now))
    if seconds == 0 then return T("Ready") end
    if seconds >= 86400 then return string.format(T("Ready in %dd %dh"), math.floor(seconds/86400), math.floor(seconds%86400/3600)) end
    if seconds >= 3600 then return string.format(T("Ready in %dh %dm"), math.floor(seconds/3600), math.floor(seconds%3600/60)) end
    if seconds >= 60 then return string.format(T("Ready in %dm %ds"), math.floor(seconds/60), seconds%60) end
    return string.format(T("Ready in %ds"), seconds)
end

function Cooldowns:Initialize()
    local saved = PC.char.professionCooldowns
    if type(saved) ~= "table" then saved = {recipes={}} end
    if type(saved.recipes) ~= "table" then saved.recipes = {} end
    for key, row in pairs(saved.recipes) do
        if not (U.IsInteger(key) and key > 0 or key == "salt") or type(row) ~= "table"
            or not text(row.name) or not U.IsInteger(row.professionID)
            or not U.IsNumber(row.readyAt) or row.readyAt < 0 then saved.recipes[key] = nil end
    end
    local _, name, realm = read(UnitFullName or UnitName, "player")
    local _, fallbackRealm = read(GetRealmName)
    saved.name = text(name) or saved.name
    saved.realm = text(realm) and realm ~= "" and realm or text(fallbackRealm) or saved.realm
    PC.char.professionCooldowns = saved
    self.store = saved
    local function bagChanged()
        local skill = PC.Professions.own and PC.Professions.own[165]
        if U.IsNumber(skill) and skill >= 250 then self:ScheduleRefresh() end
    end
    PC:RegisterEvent("BAG_UPDATE_COOLDOWN", bagChanged)
    PC:RegisterEvent("BAG_UPDATE_DELAYED", bagChanged)
    for _, event in ipairs({"PLAYER_REGEN_ENABLED", "PLAYER_ENTERING_WORLD"}) do
        PC:RegisterEvent(event, function() self:ScheduleRefresh() end)
    end
    PC:RegisterCallback("PROFESSIONS_CHANGED", function() self:ScheduleRefresh() end)
    PC:RegisterCallback("SETTINGS_CHANGED", function(key)
        if key == "enableProfessions" then self:ScheduleRefresh() end
    end)
    PC:RegisterEvent("PLAYER_LOGOUT", function() self:Refresh() end)
    self:Refresh()
end
