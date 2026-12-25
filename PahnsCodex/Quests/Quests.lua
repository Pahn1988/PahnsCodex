local addonName, PC = ...
local T = PC.Translate or function(text) return text end

-- Public quest-log state is combined with bundled recorded source locations and
-- explicit public waypoint results. This module never enumerates Blizzard's map
-- pins or derives a player's instance location.
-- Accepted objectives and eligible questgivers use separate stages. Unaccepted
-- quests follow the viewed zone and are never automatically supertracked.
local Quests = { entries = {}, byID = {}, dirty = true }
PC.Quests = Quests

local function featureEnabled(key)
    if type(PC.IsFeatureEnabled) == "function" then return PC:IsFeatureEnabled(key) end
    return type(PC.db) == "table" and PC.db[key] ~= false
end

local function enabled()
    return featureEnabled("enableQuests")
end

local function isPublic(value)
    return PC.Util.IsPublic(value)
end

local function isNumber(value)
    return PC.Util.IsNumber(value)
end

local function validID(value)
    return isNumber(value) and value > 0 and value % 1 == 0
end

local function text(value)
    if isPublic(value) and type(value) == "string" then
        return value
    end
end

local function publicBoolean(value)
    return isPublic(value) and type(value) == "boolean" and value or false
end

local function disabledReason()
    return T("Quest features are disabled.")
end

local read = PC.Util.Read

local function outsideInstance()
    -- If the instance-state API itself is unavailable or protected, do not ask
    -- for coordinates. A quest can still be selected through native supertracking.
    local ok, inside = read(IsInInstance)
    return ok and isPublic(inside) and type(inside) == "boolean" and not inside
end

function Quests:IsAvailable()
    if not enabled() then return false end
    return C_QuestLog and type(C_QuestLog.GetInfo) == "function"
        and type(C_QuestLog.GetNumQuestLogEntries) == "function" or false
end

function Quests:ReadWatched(questID)
    if not enabled() then return false end
    if C_QuestLog and type(C_QuestLog.GetQuestWatchType) == "function" then
        local ok, watchType = read(C_QuestLog.GetQuestWatchType, questID)
        return ok and isNumber(watchType) and watchType >= 0
    end
    return false
end

function Quests:ReadObjectives(questID)
    local result, states = {}, {}
    if not enabled() then return result, states end
    if not C_QuestLog or type(C_QuestLog.GetQuestObjectives) ~= "function" then
        return result, states
    end
    local ok, objectives = read(C_QuestLog.GetQuestObjectives, questID)
    if not ok or not isPublic(objectives) or type(objectives) ~= "table" then
        return result, states
    end
    -- Avoid trusting a malformed or unexpectedly large API result.
    for index = 1, math.min(#objectives, 100) do
        local objective = objectives[index]
        if isPublic(objective) and type(objective) == "table" then
            local objectiveText = text(objective.text)
            local finished
            if isPublic(objective.finished) and type(objective.finished) == "boolean" then
                finished = objective.finished
            end
            if finished == nil and isNumber(objective.numRequired) and objective.numRequired > 0
                and isNumber(objective.numFulfilled) then
                finished = objective.numFulfilled >= objective.numRequired
            end
            states[#states + 1] = {
                index = index,
                text = objectiveText,
                type = text(objective.type),
                finished = finished,
                numFulfilled = isNumber(objective.numFulfilled) and objective.numFulfilled or nil,
                numRequired = isNumber(objective.numRequired) and objective.numRequired or nil,
            }
            if objectiveText and objectiveText ~= "" then
                result[#result + 1] = objectiveText
            end
        end
    end
    return result, states
end

local function objectiveType(value)
    value = text(value)
    if not value then return nil end
    value = string.lower(value)
    if value == "npc" or value == "creature" or value == "kill" then return "monster" end
    if value == "gameobject" or value == "game_object" then return "object" end
    return value
end

local function comparable(value)
    value = text(value)
    if not value then return nil end
    -- Native quest strings may include item links or colour escapes.
    value = value:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")
    value = value:gsub("|H.-|h(.-)|h", "%1"):gsub("|T.-|t", "")
    value = string.lower(value):gsub("%s+", " "):match("^%s*(.-)%s*$")
    return value ~= "" and value or nil
end

local MAX_NPC_NAMES = 512

function Quests:InitializeNameCache()
    if not enabled() then return end
    local locale = PC.locale or "enUS"
    local saved = PC.char and PC.char.questNPCNames
    if type(saved) ~= "table" or saved.locale ~= locale then saved = { locale = locale } end
    local clean, ordered = {}, {}
    for npcID, entry in pairs(type(saved.entries) == "table" and saved.entries or {}) do
        if validID(npcID) and type(entry) == "table" and text(entry.name) and #entry.name <= 160 then
            ordered[#ordered + 1] = {
                id = npcID, name = entry.name,
                seen = isNumber(entry.seen) and entry.seen >= 0 and entry.seen <= 1000000000 and entry.seen or 0,
            }
        end
    end
    table.sort(ordered, function(left, right)
        if left.seen == right.seen then return left.id < right.id end
        return left.seen > right.seen
    end)
    local counter, count = 0, 0
    for index = 1, math.min(#ordered, MAX_NPC_NAMES) do
        local entry = ordered[index]
        clean[entry.id] = { name = entry.name, seen = entry.seen }
        counter, count = math.max(counter, entry.seen), count + 1
    end
    self.npcNames = { locale = locale, entries = clean, counter = counter, count = count }
    if PC.char then PC.char.questNPCNames = self.npcNames end
end

function Quests:GetObservedName(npcID)
    if not enabled() then return nil end
    local entry = self.npcNames and self.npcNames.entries[npcID]
    return type(entry) == "table" and text(entry.name) or nil
end

function Quests:ObserveNPCName(unit)
    -- Read only the player's existing target/mouseover outdoors. No unit scan,
    -- target change, combat data, instance data, position or player name is used.
    if not enabled() or (unit ~= "target" and unit ~= "mouseover") then return false end
    if PC:IsCombat() or not outsideInstance() then return false end
    local guidOK, guid = read(UnitGUID, unit)
    local npcID = guidOK and PC.Util.NPCID(guid)
    if not validID(npcID) then return false end
    local nameOK, name = read(UnitName, unit)
    name = nameOK and text(name) or nil
    if not name or name == "" or #name > 160 then return false end
    name = name:gsub("|", ""):gsub("[%c]", " ")
    if not self.npcNames then self:InitializeNameCache() end
    local cache, entries = self.npcNames, self.npcNames.entries
    local existing = entries[npcID]
    local changed = not existing or existing.name ~= name
    if not existing and cache.count >= MAX_NPC_NAMES then
        local oldestID, oldestSeen
        for id, entry in pairs(entries) do
            if not oldestSeen or entry.seen < oldestSeen then oldestID, oldestSeen = id, entry.seen end
        end
        if oldestID then entries[oldestID] = nil; cache.count = cache.count - 1 end
    end
    if cache.counter >= 1000000000 then
        -- Keep saved recency counters bounded without changing the cached names.
        for _, entry in pairs(entries) do entry.seen = 0 end
        cache.counter = 0
    end
    cache.counter = cache.counter + 1
    if not existing then cache.count = cache.count + 1 end
    entries[npcID] = { name = name, seen = cache.counter }
    return changed, self.objectiveNPCIDs and self.objectiveNPCIDs[npcID] == true
end

local function sourceLabels(objective)
    local labels, seen = {}, {}
    local function add(value)
        value = comparable(value)
        if value and #value >= 3 and not seen[value] then
            seen[value] = true
            labels[#labels + 1] = value
        end
    end
    local locale = PC.locale or "enUS"
    if objectiveType(objective.type) == "monster" and validID(objective.id) then
        add(Quests:GetObservedName(objective.id))
    end
    if objectiveType(objective.type) == "item" and validID(objective.id) then
        local lookup = C_Item and (C_Item.GetItemNameByID or C_Item.GetItemInfo) or GetItemInfo
        local ok, itemName = read(lookup, objective.id)
        if ok then add(itemName) end
    end
    if type(objective.names) == "table" then add(objective.names[locale]) end
    add(objective.label)
    add(objective.name)
    add(objective.text)
    return labels
end

function Quests:GetCatalog(questID)
    if not enabled() then return nil end
    local catalog = PC.Data and PC.Data.Quests
    if type(catalog) ~= "table" or not validID(questID) then return nil end
    local record = catalog[questID]
    return type(record) == "table" and record or nil
end

-- Quest-log frequency is available after acceptance. Map offers normally
-- only identify dailies, so keep the Forever weeklies explicit here.
local inDemand = { [96075]=true, [96076]=true, [96087]=true, [96088]=true }
local function seasonTask(id)
    return id>=96912 and id<=96921 -- PvP Season Journey, QuestLine 6293
end

local function recurrence(id, info, catalog, live)
    local f=info and info.frequency
    local frequencies=Enum and Enum.QuestFrequency
    if inDemand[id] or id==8193 or seasonTask(id) or isNumber(f) and f==(frequencies and frequencies.Weekly or 2)
        or info and publicBoolean(info.isWeekly) then return "weekly" end
    if isNumber(f) and f==(frequencies and frequencies.Daily or 1)
        or info and publicBoolean(info.isDaily) then return "daily" end
    if info and publicBoolean(info.isRepeatable)
        or isNumber(f) and f==(frequencies and frequencies.ResetByScheduler or 3)
        or catalog and isNumber(catalog.specialFlags) and catalog.specialFlags%2==1 then return "repeatable" end
    if live then
        local ok,value=read(C_QuestLog and C_QuestLog.IsRepeatableQuest,id)
        if ok and publicBoolean(value) then return "repeatable" end
    end
end

function Quests:RecurrenceLabel(kind)
    if kind=="weekly" then return T("Weekly quest") end
    if kind=="daily" then return T("Daily quest") end
    if kind=="repeatable" then return T("Repeatable quest") end
end

local function readyForTurnIn(id)
    local ok,ready=read(C_QuestLog.ReadyForTurnIn,id)
    if ok and isPublic(ready) and type(ready)=="boolean" then return ready end
    local got,complete=read(C_QuestLog.IsComplete,id)
    return got and publicBoolean(complete) or false
end

function Quests:InvalidateOverview()
    self.overviewCache,self.overviewAvailableMaps=nil,nil
end

function Quests:MatchObjective(source, allSources, states)
    if not enabled() then return nil end
    if type(source) ~= "table" or type(states) ~= "table" then return nil end
    local wantedType = objectiveType(source.type)
    if source.indexVerified == true and validID(source.index) then
        for _, state in ipairs(states) do
            -- Observed source records can know the exact native index while
            -- lacking an entity ID/type. The verified index is the identity.
            if state.index == source.index then
                return state
            end
        end
    end
    if not wantedType then return nil end
    local candidates = {}
    for _, state in ipairs(states) do
        if objectiveType(state.type) == wantedType then candidates[#candidates + 1] = state end
    end
    -- Prefer an unambiguous localized/observed label before broader source
    -- labels. A generic English fragment must not override an exact local name.
    for _, label in ipairs(sourceLabels(source)) do
        local match, count = nil, 0
        for _, state in ipairs(candidates) do
            local nativeText = comparable(state.text)
            if nativeText and nativeText:find(label, 1, true) then
                match, count = state, count + 1
            end
        end
        if count == 1 then return match end
    end
    -- Required counts are also public objective facts. A unique type/count pair
    -- can identify a localized objective without assuming source-table order.
    if isNumber(source.count) and source.count > 0 then
        local sameCountSources, sameCountState, sameCountStates = 0, nil, 0
        for _, other in ipairs(allSources or {}) do
            if type(other) == "table" and objectiveType(other.type) == wantedType
                and isNumber(other.count) and other.count == source.count then
                sameCountSources = sameCountSources + 1
            end
        end
        for _, state in ipairs(candidates) do
            if state.numRequired == source.count then
                sameCountStates = sameCountStates + 1
                sameCountState = state
            end
        end
        if sameCountSources == 1 and sameCountStates == 1 then return sameCountState end
    end
    -- A single objective of a particular type is unambiguous without relying
    -- on the order of separately grouped monster/item/object source tables.
    if #candidates == 1 then
        local sourceCount = 0
        for _, other in ipairs(allSources or {}) do
            if type(other) == "table" and objectiveType(other.type) == wantedType then
                sourceCount = sourceCount + 1
            end
        end
        if sourceCount == 1 then return candidates[1] end
    end
end

local function validPoint(point)
    return isPublic(point) and type(point) == "table" and validID(point.mapID)
        and isNumber(point.x) and isNumber(point.y)
        and point.x >= 0 and point.x <= 1 and point.y >= 0 and point.y <= 1
end

local function sourcePoint(point)
    return PC.GetQuestPoint and PC:GetQuestPoint(point) or type(point)=="table" and point or nil
end

function Quests:BuildCatalogDestinations(quest)
    local result, hasPoints = {}, false
    if not enabled() then return result, hasPoints end
    local catalog = self:GetCatalog(quest.id)
    if not catalog then return result, hasPoints end
    self.objectiveItemIDs = self.objectiveItemIDs or {}
    self.objectiveNPCIDs = self.objectiveNPCIDs or {}
    local seen = {}
    local function append(point, stage, objective, state)
        point=sourcePoint(point)
        if not validPoint(point) then return end
        if point.confirmed~=true and (point.reference==true or catalog.coverage=="reference") then return end
        hasPoints = true
        -- Indexed client POIs already cover this map, including completed objectives.
        if point.source=="QuestPOI" then quest.objectiveMapID=point.mapID end
        if state and state.finished == true then return end
        local sourceType = objective and objectiveType(objective.type) or nil
        local sourceID = objective and objective.id or nil
        local key = table.concat({
            quest.id, stage, sourceType or "", validID(sourceID) and sourceID or "",
            point.mapID, string.format("%.6f", point.x), string.format("%.6f", point.y),
        }, ":")
        if seen[key] then return end
        seen[key] = true
        local details = {}
        if stage == "turnin" then
            details[1] = T("Turn in quest")
        else
            details[1] = state and text(state.text) or objective and (text(objective.label) or text(objective.name))
                or T("Quest objective")
        end
        local targetLabel = validID(point.npcID) and self:GetObservedName(point.npcID) or nil
        targetLabel = targetLabel or text(point.label) or text(point.name)
        if not targetLabel and objective then
            local locale = "enUS"
            targetLabel = type(objective.names) == "table" and text(objective.names[locale]) or nil
            targetLabel = targetLabel or text(objective.label) or text(objective.name)
        end
        if targetLabel and targetLabel ~= details[1] then details[#details + 1] = targetLabel end
        if point.approximate == true then
            details[#details + 1] = T("Approximate objective area")
        end
        local destinationID = "quest:" .. key
        result[#result + 1] = {
            id = destinationID,
            destinationID = destinationID,
            questID = quest.id,
            mapID = point.mapID,
            x = point.x,
            y = point.y,
            label = quest.title,
            targetLabel = targetLabel,
            kind = "quest",
            stage = stage,
            objectiveType = sourceType,
            objectiveID = validID(sourceID) and sourceID or nil,
            objectiveIndex = state and state.index or nil,
            npcID = validID(point.npcID) and point.npcID or nil,
            isComplete = quest.isComplete, recurrence = quest.recurrence,
            details = details,
            catalogSource = text(point.source) or text(catalog.source),
            catalogCoverage = text(catalog.coverage),
            reference = false,
            confirmed = true,
            isEntrance = point.isEntrance == true,
            isApproximate = point.approximate == true,
        }
    end
    if quest.isComplete then
        for _, point in ipairs(type(catalog.ends) == "table" and catalog.ends or {}) do
            append(point, "turnin")
        end
    else
        local objectives = type(catalog.objectives) == "table" and catalog.objectives or {}
        for _, objective in ipairs(objectives) do
            if type(objective) == "table" then
                if objectiveType(objective.type) == "item" and validID(objective.id) then
                    self.objectiveItemIDs[objective.id] = true
                elseif objectiveType(objective.type) == "monster" and validID(objective.id) then
                    self.objectiveNPCIDs[objective.id] = true
                end
                local matchedState = self:MatchObjective(objective, objectives, quest.objectiveStates)
                for _, point in ipairs(type(objective.points) == "table" and objective.points or {}) do
                    append(point, "objective", objective, matchedState)
                end
            end
        end
        -- An anonymous area observation can describe the same log objective
        -- as a precise item/NPC location. Keep the latter when the two
        -- coordinates agree to within one tenth of a map percent.
        if #objectives > 1 then
            for i = #result, 1, -1 do
                local area = result[i]
                if area.isApproximate and area.objectiveIndex and area.objectiveType == "event"
                    and not area.objectiveID and not area.npcID and not area.targetLabel then
                    for _, point in ipairs(result) do
                        if not point.isApproximate and (point.objectiveID or point.npcID)
                            and point.objectiveIndex == area.objectiveIndex and point.mapID == area.mapID
                            and math.abs(point.x - area.x) <= .001001 and math.abs(point.y - area.y) <= .001001 then
                            table.remove(result, i)
                            break
                        end
                    end
                end
            end
        end
    end
    return result, hasPoints
end

local function sameQuestState(a,b)
    if not a or a.id~=b.id or a.title~=b.title or a.level~=b.level
        or a.isComplete~=b.isComplete or a.recurrence~=b.recurrence or a.isWatched~=b.isWatched then return false end
    local left,right=a.objectiveStates or {},b.objectiveStates or {}
    if #left~=#right then return false end
    for index,state in ipairs(left) do
        local other=right[index]
        for _,key in ipairs({"index","text","type","finished","numFulfilled","numRequired"}) do
            if state[key]~=other[key] then return false end
        end
    end
    return true
end

function Quests:Refresh(checkOnly)
    if not enabled() or PC:IsCombat() then
        self.dirty = true
        return
    end
    self.dirty = false
    self.refreshCheckOnly = nil
    local previous=self.entries
    local changed=checkOnly~=true
    local entries, byID = {}, {}
    self.objectiveItemIDs = {}
    self.objectiveNPCIDs = {}
    if self:IsAvailable() then
        local ok, count = read(C_QuestLog.GetNumQuestLogEntries)
        if ok and isNumber(count) and count >= 0 then
            count = math.min(math.floor(count), 1000)
            for index = 1, count do
                local infoOK, info = read(C_QuestLog.GetInfo, index)
                if infoOK and isPublic(info) and type(info) == "table"
                    and isPublic(info.isHeader) and not info.isHeader
                    and isPublic(info.isHidden) and not info.isHidden
                    and validID(info.questID) and not byID[info.questID] then
                    local questID = info.questID
                    local title = text(info.title)
                    if not title or title == "" then
                        title = T(("Quest ")) .. questID
                    end
                    local objectiveTexts, objectiveStates = self:ReadObjectives(questID)
                    local entry = {
                        id = questID,
                        title = title,
                        level = isNumber(info.level) and info.level or nil,
                        isComplete = readyForTurnIn(questID),
                        recurrence = recurrence(questID,info,self:GetCatalog(questID),true),
                        isWatched = self:ReadWatched(questID),
                        objectives = objectiveTexts,
                        objectiveStates = objectiveStates,
                    }
                    local old=self.byID[questID]
                    if checkOnly and sameQuestState(old,entry) then
                        entry=old
                        local catalog=self:GetCatalog(questID)
                        for _,objective in ipairs(catalog and catalog.objectives or {}) do
                            if objectiveType(objective.type)=="item" and validID(objective.id) then self.objectiveItemIDs[objective.id]=true
                            elseif objectiveType(objective.type)=="monster" and validID(objective.id) then self.objectiveNPCIDs[objective.id]=true end
                        end
                    else
                        entry.catalogDestinations, entry.catalogHasPoints = self:BuildCatalogDestinations(entry)
                        changed=true
                    end
                    if checkOnly and entry==old and old.nativePointRead and not entry.catalogHasPoints then
                        local mapID,x,y=self:GetPublicWaypoint(questID)
                        if not old or old.nativeMapID~=mapID or old.nativeX~=x or old.nativeY~=y then changed=true end
                        entry.nativeMapID,entry.nativeX,entry.nativeY=mapID,x,y
                    end
                    entries[#entries + 1] = entry
                    byID[questID] = entry
                end
            end
        end
    end
    if #entries~=#previous then changed=true end
    for index,entry in ipairs(entries) do if not previous[index] or previous[index].id~=entry.id then changed=true;break end end
    if changed then self.availableCache=nil;self.nativeMapPoints=nil;self:InvalidateOverview() end
    self.entries, self.byID = entries, byID
    -- Selection is owned by an intentional PahnsCodex click. Never adopt a native
    -- supertracked quest at startup or silently change the player's choice.
    if self.explicitQuestID and not byID[self.explicitQuestID] and not self:GetAvailable(self.explicitQuestID) then
        self.explicitQuestID = nil
        self.selectedQuestID = nil
    end
    self:ReconcileNavigation()
    if changed then PC:Fire("QUESTS_CHANGED") end
end

function Quests:ScheduleRefresh(checkOnly)
    self.dirty = true
    self.refreshCheckOnly=self.refreshCheckOnly~=false and checkOnly==true
    if not enabled() or self.refreshPending or PC:IsCombat() then
        return
    end
    if C_Timer and type(C_Timer.After) == "function" then
        self.refreshPending = true
        C_Timer.After(0.2, function()
            self.refreshPending = false
            if self.dirty then self:Refresh(self.refreshCheckOnly) end
        end)
    end
end

function Quests:List()
    if not enabled() then return {} end
    if self.dirty and not PC:IsCombat() then
        self:Refresh(self.refreshCheckOnly)
    end
    return self.entries
end

function Quests:Get(questID)
    if not enabled() or not validID(questID) then
        return nil
    end
    self:List()
    return self.byID[questID]
end

function Quests:ValidateAction(questID)
    if not enabled() then return nil, disabledReason() end
    if PC:IsCombat() then
        return nil, T("Please try again after combat.")
    end
    if not self:Get(questID) then
        return nil, T("This quest is no longer in your quest log.")
    end
    return true
end

function Quests:Track(questID)
    local valid, reason = self:ValidateAction(questID)
    if not valid then
        return nil, reason
    end
    if not C_QuestLog or type(C_QuestLog.AddQuestWatch) ~= "function" then
        return nil, T("Quest tracking is currently unavailable.")
    end
    local ok, watched = read(C_QuestLog.AddQuestWatch, questID)
    if not ok or not isPublic(watched) or watched == false then
        return nil, T("The quest could not be tracked. Check the number of tracked quests.")
    end
    self:Refresh()
    return true
end

function Quests:Untrack(questID)
    local valid, reason = self:ValidateAction(questID)
    if not valid then
        return nil, reason
    end
    if not C_QuestLog or type(C_QuestLog.RemoveQuestWatch) ~= "function" then
        return nil, T("Quest tracking is currently unavailable.")
    end
    local ok, result = read(C_QuestLog.RemoveQuestWatch, questID)
    if not ok or not isPublic(result) or result == false then
        return nil, T("Quest tracking could not be changed.")
    end
    self:Refresh()
    return true
end

-- Map clicks only change our highlight. Native quest focus, tracking and
-- opening a window are separate actions.
function Quests:Select(questID)
    local valid, reason = self:ValidateAction(questID)
    if not valid and enabled() and not PC:IsCombat() and self:GetAvailable(questID) then valid = true end
    if not valid then
        return nil, reason
    end
    self.explicitQuestID = questID
    self.selectedQuestID = questID -- Compatibility alias; still an explicit local choice.
    PC:Fire("QUESTS_CHANGED")
    return true
end

function Quests:ClearSelection()
    if not enabled() then return nil, disabledReason() end
    if PC:IsCombat() then
        return nil, T("Please try again after combat.")
    end
    self.explicitQuestID = nil
    self.selectedQuestID = nil
    -- Only clear our highlight; an unrelated native navigation target is kept.
    PC:Fire("QUESTS_CHANGED")
    return true
end

local function samePoint(left, right)
    return validPoint(left) and validPoint(right) and left.mapID == right.mapID
        and math.abs(left.x - right.x) < 0.000001 and math.abs(left.y - right.y) < 0.000001
end

function Quests:SetNavigationSelection(questID, destinationID)
    if not enabled() then return end
    self.explicitQuestID = questID
    self.selectedQuestID = questID
    self.navigationQuestID = questID
    self.navigationDestinationID = destinationID
    self:Refresh()
    PC:Fire("NAVIGATION_CHANGED", questID)
end

local function navigationUnavailable()
    return T("Quest navigation could not be changed.")
end

-- The quest ID alone is insufficient: it can remain saved while a map pin or
-- user waypoint has priority. A missing/protected getter never proves ownership.
local function nativeQuestState()
    local api = C_SuperTrack
    if not api then return end
    local got, questID = read(api.GetSuperTrackedQuestID)
    if not got or not isPublic(questID)
        or (questID ~= nil and (not isNumber(questID) or questID < 0 or questID % 1 ~= 0)) then return end
    local questType = Enum and Enum.SuperTrackingType and Enum.SuperTrackingType.Quest
    if type(api.GetHighestPrioritySuperTrackingType) == "function" and isNumber(questType) then
        local ok, kind = read(api.GetHighestPrioritySuperTrackingType)
        if not ok or not isPublic(kind) or (kind ~= nil and not isNumber(kind)) then return end
        if kind ~= questType then return "other", questID end
    elseif type(api.IsSuperTrackingQuest) == "function" then
        local ok, active = read(api.IsSuperTrackingQuest)
        if not ok or not isPublic(active) or type(active) ~= "boolean" then return end
        if not active then return "other", questID end
    else
        return
    end
    if validID(questID) then return "quest", questID end
    return "other", questID
end

-- Map selection is local. Only the client's current navigation target
-- gets the supertracked artwork, including quests selected outside Codex.
function Quests:GetTrackedTargetID()
    local kind,id=nativeQuestState()
    if kind=="quest" then return id end
end

function Quests:ReleaseNativeNavigation()
    local previous = self.nativeNavigation
    self.nativeNavigation, self.disabledNativeNavigation = nil, nil
    if previous then
        if self.navigationQuestID == previous.id and self.navigationDestinationID == nil then
            self.navigationQuestID = nil
        end
        PC:Fire("NAVIGATION_CHANGED")
    end
end

local function pausedQuest(target)
    local locator = PC.DungeonLocator
    if target and locator and locator.ownedPin and locator.questID == target.id then return locator end
end

function Quests:InstallNavigationHooks()
    if not enabled() or PC:IsCombat() or type(hooksecurefunc) ~= "function" or not C_SuperTrack then return false end
    if self.navigationHookAPI ~= C_SuperTrack then
        self.navigationHookAPI, self.navigationHooks = C_SuperTrack, {}
    end
    for _, name in ipairs({
        "SetSuperTrackedQuestID", "SetSuperTrackedUserWaypoint", "SetSuperTrackedMapPin",
        "SetSuperTrackedContent", "SetSuperTrackedVignette", "ClearAllSuperTracked",
        "ClearSuperTrackedMapPin", "ClearSuperTrackedContent",
    }) do
        if type(C_SuperTrack[name]) == "function" and not self.navigationHooks[name] then
            local method = name
            local ok, result = read(hooksecurefunc, C_SuperTrack, method, function(id)
                local mutation = self.nativeNavigationMutation
                if mutation and not mutation.observed and method == "SetSuperTrackedQuestID"
                    and isPublic(id) and id == mutation.id then
                    mutation.observed = true
                    return
                end
                local locator = pausedQuest(self.nativeNavigation)
                if locator and locator.settingPin and locator.mutatingMethod == method then return end
                -- An external deliberate choice wins even if it repeats our ID.
                -- This observer never writes to the game's navigation state.
                if mutation then mutation.foreign = true end
                self:ReleaseNativeNavigation()
            end)
            if not ok or not isPublic(result) or result == false then return false end
            self.navigationHooks[method] = true
        end
    end
    return self.navigationHooks.SetSuperTrackedQuestID == true
end

function Quests:GetNavigationTarget()
    if not enabled() or not self.nativeNavigation or self.nativeNavigationMutation or pausedQuest(self.nativeNavigation) then return nil end
    local kind, questID = nativeQuestState()
    if kind == nil then return nil end
    if kind ~= "quest" or questID ~= self.nativeNavigation.id then
        self:ReleaseNativeNavigation()
        return nil
    end
    return { id = self.nativeNavigation.id, title = self.nativeNavigation.title }
end

function Quests:StartNativeNavigation(questID)
    local valid, reason = self:ValidateAction(questID)
    if not valid then return nil, reason end
    if not C_SuperTrack or type(C_SuperTrack.SetSuperTrackedQuestID) ~= "function" then return nil end
    local hooksReady = self:InstallNavigationHooks()
    local previous, beforeKind, beforeID = self.nativeNavigation, nativeQuestState()
    local mutation = { id = questID }
    self.nativeNavigationMutation = mutation
    local ok, result = read(C_SuperTrack.SetSuperTrackedQuestID, questID)
    ok = ok and isPublic(result) and result ~= false
    local kind, currentID = nativeQuestState()
    if not ok and not mutation.foreign and hooksReady and kind == "quest" and currentID == questID
        and beforeKind ~= nil then
        -- A failing setter may already have changed the target. Restore the
        -- previous quest (or remove only this new quest) while it is still ours.
        mutation.id, mutation.observed = beforeKind == "quest" and beforeID or 0, false
        read(C_SuperTrack.SetSuperTrackedQuestID, mutation.id)
        kind, currentID = nativeQuestState()
    end
    self.nativeNavigationMutation = nil
    if not mutation.foreign and ok and kind == "quest" and currentID == questID then
        if hooksReady then
            local quest = self.byID[questID]
            self.nativeNavigation = { id = questID, title = quest and quest.title or (T("Quest ") .. questID) }
            self.disabledNativeNavigation = nil
        else
            self:ReleaseNativeNavigation()
        end
        return true
    end
    -- Older clients can offer native selection without the ownership getters or
    -- secure observers. Preserve that operation, without claiming a Stop target.
    local canReadKind = type(C_SuperTrack.IsSuperTrackingQuest) == "function"
        or type(C_SuperTrack.GetHighestPrioritySuperTrackingType) == "function"
    if not mutation.foreign and ok and kind == nil and not canReadKind then
        self:ReleaseNativeNavigation()
        return true
    end
    if not mutation.foreign and previous and kind == "quest" and currentID == previous.id then
        self.nativeNavigation = previous
    elseif kind ~= nil or mutation.foreign then
        self:ReleaseNativeNavigation()
    end
    return nil, navigationUnavailable()
end

function Quests:StopNativeNavigation(allowDisabled)
    if not allowDisabled and not enabled() then return nil, disabledReason() end
    local owned = self.nativeNavigation
    if not owned then return true end
    if PC:IsCombat() then
        return nil, T("Please try again after combat.")
    end
    local locator = pausedQuest(owned)
    if locator then
        locator.questID = nil
        self:ReleaseNativeNavigation()
        return true
    end
    local kind, questID = nativeQuestState()
    if kind == nil then return nil, navigationUnavailable() end
    if kind ~= "quest" or questID ~= owned.id then
        self:ReleaseNativeNavigation()
        return true
    end
    if not C_SuperTrack or type(C_SuperTrack.SetSuperTrackedQuestID) ~= "function" then
        return nil, navigationUnavailable()
    end
    local mutation = { id = 0 }
    self.nativeNavigationMutation = mutation
    local ok, result = read(C_SuperTrack.SetSuperTrackedQuestID, 0)
    ok = ok and isPublic(result) and result ~= false
    kind, questID = nativeQuestState()
    if not ok and not mutation.foreign and kind == "other" and (questID == nil or questID == 0) then
        mutation.id, mutation.observed = owned.id, false
        read(C_SuperTrack.SetSuperTrackedQuestID, owned.id)
        kind, questID = nativeQuestState()
    end
    self.nativeNavigationMutation = nil
    if mutation.foreign then return nil, navigationUnavailable() end
    if kind ~= nil and (kind ~= "quest" or questID ~= owned.id) then
        self:ReleaseNativeNavigation()
        return ok and true or nil, not ok and navigationUnavailable() or nil
    end
    -- A failed/no-op clear leaves valid ownership available for a later retry.
    return nil, navigationUnavailable()
end

function Quests:StopNavigation()
    return self:StopNativeNavigation(false)
end

function Quests:Navigate(questID, suppliedPoint)
    local valid, reason = self:ValidateAction(questID)
    local available = not valid and enabled() and not PC:IsCombat() and self:GetAvailable(questID)
    if available then valid = true end
    if not valid then
        return nil, reason
    end
    local destination, nativeAttempted
    if suppliedPoint ~= nil then
        if not validPoint(suppliedPoint) then
            return nil, T("This quest destination is no longer available.")
        end
        local suppliedQuestID = suppliedPoint.questID
        if not isPublic(suppliedQuestID) or (suppliedQuestID ~= nil and suppliedQuestID ~= questID) then
            return nil, T("This destination belongs to a different quest.")
        end
        for _, candidate in ipairs(self:GetDestinations(questID,suppliedPoint.mapID)) do
            local matchesIdentity = (not text(suppliedPoint.destinationID) or candidate.id == suppliedPoint.destinationID)
                and (not validID(suppliedPoint.objectiveID) or candidate.objectiveID == suppliedPoint.objectiveID)
                and (not text(suppliedPoint.objectiveType) or candidate.objectiveType == suppliedPoint.objectiveType)
                and (not text(suppliedPoint.stage) or candidate.stage == suppliedPoint.stage)
            if matchesIdentity and samePoint(candidate, suppliedPoint) then destination = candidate; break end
        end
        if not destination then
            return nil, T("The quest destination has changed. Please select it again.")
        end
    else
        -- When the game exposes its next waypoint, retain native quest tracking
        -- so progression is still updated by Blizzard. Catalog coordinates are
        -- the independent fallback when that public waypoint is unavailable.
        local publicMap = not available and self:GetPublicWaypoint(questID)
        if publicMap and C_SuperTrack and type(C_SuperTrack.SetSuperTrackedQuestID) == "function" then
            nativeAttempted = true
            local ok = self:StartNativeNavigation(questID)
            if ok then self:SetNavigationSelection(questID); return true end
        end
        destination = self:ChooseDestination(questID)
    end
    if destination and PC.Waypoints and type(PC.Waypoints.NavigatePoint) == "function" then
        local ok, failure = PC.Waypoints:NavigatePoint(destination.mapID, destination.x, destination.y,
            destination.targetLabel or destination.label, {
                kind = "quest", questID = questID, destinationID = destination.id,
                objectiveType = destination.objectiveType, objectiveID = destination.objectiveID,
                stage = destination.stage,
            })
        if ok then
            self:ReleaseNativeNavigation()
            self:SetNavigationSelection(questID, destination.id)
            return true
        end
        if suppliedPoint then return nil, failure end
    end
    if not available and not nativeAttempted and C_SuperTrack and type(C_SuperTrack.SetSuperTrackedQuestID) == "function" then
        local ok = self:StartNativeNavigation(questID)
        if ok then self:SetNavigationSelection(questID); return true end
    end
    return nil, T("The quest could not be selected as your destination.")
end

local function copyDestination(record)
    local copy = {}
    for key, value in pairs(record) do copy[key] = value end
    return copy
end

-- Forever hand-in POIs only. No quest becomes available from this table.
-- See ThirdParty/Notices/NOTICE-ZoneSources.md for the source records.
local handIns=PC.Data and PC.Data.QuestTurnIns or {}
local pix={{mapID=1434,x=.284,y=.758,npcID=227853}}
local wizzik={{mapID=1446,x=.51902,y=.27217,npcID=267525}}
local function referenceEnds(self,id)
    local catalog=self:GetCatalog(id)
    if catalog and catalog.referenceEnds and #catalog.referenceEnds>0 then return catalog.referenceEnds end
    return handIns[id] or inDemand[id] and pix or seasonTask(id) and wizzik or nil
end

local function possibleHandInZone(self,quest,mapID)
    if not quest.isComplete then return true end
    if quest.catalogHasPoints then return false end
    local ends=referenceEnds(self,quest.id)
    if not ends then return true end
    for _,raw in ipairs(ends) do
        local point=sourcePoint(raw)
        if validPoint(point) and point.mapID==mapID then return true end
    end
    return false
end

local function handInWaypoint(self,quest)
    local api=C_QuestLog and C_QuestLog.GetNextWaypoint
    if not quest.nativePointRead or quest.nativePointAPI~=api then
        quest.nativePointAPI=api
        quest.nativeMapID,quest.nativeX,quest.nativeY=self:GetPublicWaypoint(quest.id)
        quest.nativePointRead=true
    end
    return quest.nativeMapID,quest.nativeX,quest.nativeY
end

-- Map POIs and per-map waypoints are separate public APIs from the generic
-- next waypoint. Read them for every accepted quest, including untracked ones.
-- A small map cache avoids repeating this work for map/minimap refreshes.
function Quests:GetNativeMapPoints(mapID,force,scan)
    if not enabled() or PC:IsCombat() or not validID(mapID) or not outsideInstance() then return nil end
    self.nativeMapPoints=self.nativeMapPoints or {}
    local cache=self.nativeMapPoints[mapID]
    local poiAPI=C_QuestLog and C_QuestLog.GetQuestsOnMap
    local lineAPI=PC.db.showAvailableQuests~=false and (not scan or PC.db.showQuestOverview==true)
        and C_QuestLine and C_QuestLine.GetAvailableQuestLines
    local mapAPI=C_QuestLog and C_QuestLog.GetNextWaypointForMap
    local waypointAPI=C_QuestLog and C_QuestLog.GetNextWaypoint
    if cache and not force and cache.poiAPI==poiAPI and (cache.lineAPI==lineAPI or scan and not lineAPI)
        and cache.mapAPI==mapAPI and cache.waypointAPI==waypointAPI then return cache end
    local rows,offers,seen,signature={},{},{},{}
    local function append(questID,x,y,method)
        if not validID(questID) or not self.byID[questID] or not isNumber(x) or not isNumber(y)
            or x<0 or x>1 or y<0 or y>1 then return end
        if self.byID[questID].objectiveMapID==mapID then return end
        -- A POI left over in the starting zone must not outrank a known
        -- Forever finisher. Keep live positions within the hand-in zone.
        local finish=self.byID[questID].isComplete and handIns[questID]
        if finish and finish[1].mapID~=mapID and not (scan and scan.direct) then return end
        local key=questID..":"..string.format("%.6f:%.6f",x,y)
        if seen[key] then return end
        seen[key]=true;signature[#signature+1]=key
        local points=rows[questID] or {};rows[questID]=points
        points[#points+1]={mapID=mapID,x=x,y=y,method=method}
    end
    local function offer(poi,method)
        if not validID(poi.questID) or self.byID[poi.questID] or not isNumber(poi.x) or not isNumber(poi.y)
            or poi.x<0 or poi.x>1 or poi.y<0 or poi.y>1 then return end
        local key="offer:"..poi.questID..":"..string.format("%.6f:%.6f",poi.x,poi.y)
        if seen[key] then return end
        local kind=recurrence(poi.questID,poi,self:GetCatalog(poi.questID),true)
        seen[key]=true;signature[#signature+1]=key..":"..(kind or "")
        offers[#offers+1]={questID=poi.questID,mapID=mapID,x=poi.x,y=poi.y,method=method,recurrence=kind}
    end
    local ok,pois=read(poiAPI,mapID)
    if ok and isPublic(pois) and type(pois)=="table" then
        for index=1,math.min(#pois,1000) do
            local poi=pois[index]
            if isPublic(poi) and type(poi)=="table" and isPublic(poi.mapID) and (poi.mapID==nil or poi.mapID==mapID)
                and isPublic(poi.isQuestStart) then
                if poi.isQuestStart==true then
                    if isPublic(poi.inProgress) and poi.inProgress~=true then offer(poi,"GetQuestsOnMap") end
                else append(poi.questID,poi.x,poi.y,"GetQuestsOnMap") end
            end
        end
    end
    -- Some clients expose unaccepted starts only through their quest lines.
    -- Read the current line entry, never every subsequent quest in the chain.
    local got,lines=read(lineAPI,mapID)
    if got and isPublic(lines) and type(lines)=="table" then
        for i=1,math.min(#lines,1000) do
            local line=lines[i]
            if isPublic(line) and type(line)=="table" and validID(line.startMapID) and line.startMapID==mapID
                and isPublic(line.isQuestStart) and line.isQuestStart==true and isPublic(line.isHidden) and line.isHidden==false
                and isPublic(line.inProgress) and line.inProgress==false then offer(line,"GetAvailableQuestLines") end
        end
    end
    -- Only unresolved hand-ins need routing lookups during an overview scan.
    -- A route through another zone must never replace a known finisher.
    for _,quest in ipairs(scan and scan.unresolved or self.entries) do
        if quest.objectiveMapID~=mapID and not rows[quest.id] and possibleHandInZone(self,quest,mapID) then
            local routedElsewhere=false
            if quest.isComplete and not scan then
                local zone,x,y=handInWaypoint(self,quest)
                if zone==mapID then append(quest.id,x,y,"GetNextWaypoint")
                elseif zone and not referenceEnds(self,quest.id) then routedElsewhere=true end
            end
            if not routedElsewhere and not rows[quest.id] and type(mapAPI)=="function" then
                local got,x,y=read(C_QuestLog.GetNextWaypointForMap,quest.id,mapID)
                if got then append(quest.id,x,y,"GetNextWaypointForMap") end
            end
            -- A recorded spawn list must not suppress the client's main quest
            -- target. Cache this third independent source with the map snapshot.
            if not rows[quest.id] and not quest.isComplete and not scan then
                local nativeMap,x,y=self:GetPublicWaypoint(quest.id)
                if nativeMap==mapID then append(quest.id,x,y,"GetNextWaypoint") end
            end
        end
    end
    table.sort(signature)
    self.nativeMapSerial=(self.nativeMapSerial or 0)+1
    cache={points=rows,offers=offers,signature=table.concat(signature,";"),serial=self.nativeMapSerial,
        poiAPI=poiAPI,lineAPI=lineAPI,mapAPI=mapAPI,waypointAPI=waypointAPI}
    -- An overview snapshot omits unrelated objectives. Never store it as a
    -- complete zone snapshot or evict the player's current zone.
    if scan then return cache end
    local count,oldest,serial=0
    for id,entry in pairs(self.nativeMapPoints) do
        if id~=mapID then
            count=count+1
            if not serial or entry.serial<serial then oldest,serial=id,entry.serial end
        end
    end
    if count>=4 and oldest then self.nativeMapPoints[oldest]=nil end
    self.nativeMapPoints[mapID]=cache
    return cache
end

function Quests:RefreshNativeMapPoints()
    if not enabled() or PC:IsCombat() then return end
    local ids={}
    for mapID in pairs(self.nativeMapPoints or {}) do ids[#ids+1]=mapID end
    local changed=false
    for _,mapID in ipairs(ids) do
        local before=self.nativeMapPoints[mapID]
        local after=self:GetNativeMapPoints(mapID,true)
        if after and before.signature~=after.signature then changed=true end
    end
    if changed then self.availableCache=nil;self:InvalidateOverview();self:ReconcileNavigation();PC:Fire("QUESTS_CHANGED") end
end

function Quests:GetDebugState()
    local ids,maps={},{}
    for _,quest in ipairs(self.entries or {}) do if validID(quest.id) then ids[#ids+1]=tostring(quest.id) end end
    for mapID,cache in pairs(self.nativeMapPoints or {}) do
        local points={}
        for questID,rows in pairs(cache.points) do points[#points+1]=questID.."("..#rows..")" end
        table.sort(points);maps[#maps+1]=mapID..": "..table.concat(points,",")
    end
    table.sort(maps)
    return {activeIDs=table.concat(ids,","),maps=maps,
        pois=C_QuestLog and type(C_QuestLog.GetQuestsOnMap)=="function" or false,
        mapWaypoint=C_QuestLog and type(C_QuestLog.GetNextWaypointForMap)=="function" or false,
        waypoint=C_QuestLog and type(C_QuestLog.GetNextWaypoint)=="function" or false}
end

local function allObjectivesFinished(quest)
    local count=0
    for _,state in ipairs(quest.objectiveStates or {}) do
        if state.text or state.type then
            count=count+1
            if state.finished~=true then return false end
        end
    end
    return count>0
end

local function needsNativeFallback(quest)
    if not quest.catalogHasPoints then return true end
    if quest.isComplete then return #(quest.catalogDestinations or {})==0 end
    local covered={}
    for _,point in ipairs(quest.catalogDestinations or {}) do
        if point.objectiveIndex then covered[point.objectiveIndex]=true end
    end
    for _,state in ipairs(quest.objectiveStates or {}) do
        if (state.text or state.type) and state.finished~=true and not covered[state.index] then return true end
    end
    return false
end

local function pointKey(point)
    return point.mapID..":"..string.format("%.6f:%.6f",point.x,point.y)
end

local function nativeDestination(quest,point)
    local id="quest:"..quest.id..":native:"..pointKey(point)
    return {id=id,destinationID=id,questID=quest.id,mapID=point.mapID,x=point.x,y=point.y,
        label=quest.title,kind="quest",stage=quest.isComplete and "turnin" or "native",
        isComplete=quest.isComplete,recurrence=quest.recurrence,nativeMethod=point.method,
        details=quest.isComplete and {T("Turn in quest")} or quest.objectives,confirmed=true,reference=false}
end

local function eachReference(self,quest,mapID,add,zones)
    local found=false
    for index,raw in ipairs(referenceEnds(self,quest.id) or {}) do
        local point=sourcePoint(raw)
        if validPoint(point) and (not mapID or point.mapID==mapID) then
            found=true
            if zones then zones[point.mapID]=true end
            local id="quest:"..quest.id..":turnin-reference:"..index
            add({id=id,destinationID=id,questID=quest.id,kind="quest",stage="turnin",label=quest.title,
                mapID=point.mapID,x=point.x,y=point.y,npcID=point.npcID,isComplete=true,
                reference=true,confirmed=false,overviewSource=true,recurrence=quest.recurrence,
                details={T("Turn in quest"),T("Reference location.")}})
        end
    end
    return found
end

function Quests:GetDestinations(questID,mapID)
    if not enabled() then return {} end
    local quest = self:Get(questID)
    if not quest then
        local available = self:GetAvailable(questID)
        local result = {}
        for _, record in ipairs(available and available.destinations or {}) do
            if not mapID or record.mapID==mapID then result[#result + 1] = copyDestination(record) end
        end
        return result
    end
    local result,seen = {},{}
    local function add(record)
        local key=pointKey(record)
        if seen[key] then return end
        seen[key]=true
        result[#result+1]=record
    end
    local function referenceTurnins()
        if #result==0 and quest.isComplete and (mapID or handIns[questID] or PC.db.showTurninOverview==true) then
            eachReference(self,quest,mapID,add)
        end
    end
    for _, record in ipairs(quest.catalogDestinations or {}) do
        if not mapID or record.mapID==mapID then
            add(copyDestination(record))
        end
    end
    if quest.isComplete and quest.catalogHasPoints then return result end
    -- Never revive a completed objective through a stale generic waypoint.
    if not quest.isComplete and allObjectivesFinished(quest) then return {} end
    local function appendNative(point)
        add(nativeDestination(quest,point))
    end
    if mapID then
        local cache=self:GetNativeMapPoints(mapID)
        if cache then
            for _,point in ipairs(cache.points[questID] or {}) do appendNative(point) end
            referenceTurnins()
            return result
        end
    elseif outsideInstance() then
        -- Reuse known map-specific points for explicit quest selection without
        -- changing native quest selection, tracking, filters or map state.
        for _,cache in pairs(self.nativeMapPoints or {}) do
            for _,point in ipairs(cache.points[questID] or {}) do
                if point.method~="GetNextWaypoint" or needsNativeFallback(quest) then appendNative(point) end
            end
        end
    end
    if not needsNativeFallback(quest) or quest.isComplete and #result>0 then return result end
    -- Overview visibility must not disable explicit "Show on map" actions.
    local nativeMapID,x,y
    if quest.isComplete then
        nativeMapID,x,y=handInWaypoint(self,quest)
    else
        nativeMapID,x,y=self:GetPublicWaypoint(questID)
        quest.nativePointRead=true
        quest.nativeMapID,quest.nativeX,quest.nativeY=nativeMapID,x,y
    end
    if nativeMapID and (not mapID or mapID==nativeMapID) and possibleHandInZone(self,quest,nativeMapID) then
        appendNative({mapID=nativeMapID,x=x,y=y,method="GetNextWaypoint"})
    end
    referenceTurnins()
    return result
end

function Quests:ChooseDestination(questID)
    if not enabled() then return nil end
    local currentMap, playerX, playerY
    if type(PC.GetPlayerPosition) == "function" then
        currentMap, playerX, playerY = PC:GetPlayerPosition()
    end
    if not validID(currentMap) then
        local got, mapID = read(C_Map and C_Map.GetBestMapForUnit, "player")
        if got and validID(mapID) then currentMap = mapID end
    end
    if validID(currentMap) and self.byID[questID] then self:GetNativeMapPoints(currentMap) end
    local destinations = self:GetDestinations(questID)
    local best, bestScore
    for _, destination in ipairs(destinations) do
        if destination.mapID == currentMap then
            local score = 0
            if isNumber(playerX) and isNumber(playerY) then
                score = (destination.x - playerX) ^ 2 + (destination.y - playerY) ^ 2
            end
            if not bestScore or score < bestScore then best, bestScore = destination, score end
        end
    end
    return best or destinations[1]
end

function Quests:ReconcileNavigation()
    if not enabled() or PC:IsCombat() then return end
    if self.nativeNavigation then self:GetNavigationTarget() end
    if not PC.Waypoints or type(PC.Waypoints.GetActive) ~= "function"
        or type(PC.Waypoints.ClearActive) ~= "function" then return end
    local active = PC.Waypoints:GetActive()
    if type(active) ~= "table" or active.kind ~= "quest" or not validID(active.questID) then return end
    local quest = self.byID[active.questID]
    local relevant = quest ~= nil
    if active.stage == "available" then
        relevant = false
        local available = self:GetAvailable(active.questID)
        for _, destination in ipairs(available and available.destinations or {}) do
            if destination.id == active.destinationID then relevant = true; break end
        end
    elseif relevant and (active.stage == "native" or type(active.destinationID)=="string"
        and active.destinationID:find("quest:"..active.questID..":native",1,true)==1) then
        relevant=false
        for _,point in ipairs(self:GetDestinations(active.questID,active.mapID)) do
            if point.nativeMethod and samePoint(active,point) then relevant=true;break end
        end
    elseif relevant and type(active.destinationID) == "string" then
        relevant = false
        for _, destination in ipairs(self:GetDestinations(active.questID,active.mapID)) do
            if destination.id == active.destinationID then relevant = true; break end
        end
    end
    if not relevant then
        -- ClearActive itself checks native ownership, so another user's/addon's
        -- newer target cannot be cleared by a late quest-log update.
        PC.Waypoints:ClearActive()
        self.navigationQuestID, self.navigationDestinationID = nil, nil
    end
end

function Quests:GetActive()
    if not enabled() then return nil end
    return self.explicitQuestID and (self:Get(self.explicitQuestID) or self:GetAvailable(self.explicitQuestID)) or nil
end

local function matchesMask(mask, playerID)
    if mask == nil or mask == 0 then return true end
    return isNumber(mask) and mask >= 0 and validID(playerID) and playerID <= 32
        and math.floor(mask / 2 ^ (playerID - 1)) % 2 == 1
end

-- The shared catalogue is indexed once; refreshes inspect only this zone's
-- starters. No full-database scan on movement, no requests or saved player data.
function Quests:GetStarterIndex(includeReferences)
    local catalog = PC.Data and PC.Data.Quests
    if type(catalog) ~= "table" then return {} end
    local dataKey=includeReferences and "QuestOverviewStarterIndex" or "QuestStarterIndex"
    if type(PC.Data[dataKey])=="table" then return PC.Data[dataKey] end
    local catalogKey=includeReferences and "overviewStarterCatalog" or "starterCatalog"
    local indexKey=includeReferences and "overviewStarterIndex" or "starterIndex"
    if self[catalogKey] == catalog then return self[indexKey] end
    local index = {}
    for questID, quest in pairs(catalog) do
        if validID(questID) and type(quest) == "table" and not quest.hidden then
            local seen = {}
            for _,field in ipairs(includeReferences and {"starts","referenceStarts"} or {"starts"}) do
                for _, point in ipairs(type(quest[field]) == "table" and quest[field] or {}) do
                    point=sourcePoint(point)
                    if validPoint(point) and not seen[point.mapID] then
                        local zone = index[point.mapID] or {}
                        index[point.mapID] = zone; zone[#zone + 1] = questID; seen[point.mapID] = true
                    end
                end
            end
        end
    end
    for _, zone in pairs(index) do table.sort(zone) end
    self[catalogKey], self[indexKey] = catalog, index
    return index
end

function Quests:ListAvailable(mapID,includeReferences,snapshot)
    if not enabled() or PC.db and PC.db.showAvailableQuests == false or PC:IsCombat() or not outsideInstance() then return {} end
    includeReferences=includeReferences==true and PC.db.showQuestOverview==true
    if self.dirty then self:List() end
    if mapID==nil then
        local got,currentMap=read(C_Map and C_Map.GetBestMapForUnit,"player")
        if got then mapID=currentMap end
    end
    local levelOK,level=read(UnitLevel,"player")
    if not validID(mapID) or not levelOK or not validID(level) then return {} end
    -- Reuse Blizzard's existing Low-Level Quests map/minimap filter. Never
    -- maintain a competing setting or change the player's tracking filters.
    local filter = Enum and Enum.MinimapTrackingFilter and Enum.MinimapTrackingFilter.TrivialQuests
    local filterOK, filtered = false, nil
    if isNumber(filter) and filter>=0 then filterOK, filtered=read(C_Minimap and C_Minimap.IsFilteredOut, filter) end
    local showLowLevel = filter ~= nil and filterOK and isPublic(filtered) and filtered == false
    local native=snapshot or self:GetNativeMapPoints(mapID)
    local nativeSerial=native and native.serial
    local cached=self.availableCache
    if cached and cached.mapID==mapID and cached.level==level and cached.showLowLevel==showLowLevel
        and cached.includeReferences==includeReferences and cached.nativeSerial==nativeSerial then return cached.entries end
    local classOK, _, _, actualClassID = read(UnitClass, "player")
    local classID = classOK and validID(actualClassID) and actualClassID or nil
    local raceOK, _, _, actualRaceID = read(UnitRace, "player")
    local raceID = raceOK and validID(actualRaceID) and actualRaceID or nil
    local factionOK,faction=read(UnitFactionGroup,"player")
    if not factionOK or not text(faction) then faction=nil end
    local function raceAllowed(quest)
        if quest.requiredFaction and faction~=quest.requiredFaction then return false end
        if type(quest.requiredRaceIDs)=="table" then
            for _,id in ipairs(quest.requiredRaceIDs) do if validID(id) and id==raceID then return true end end
            return false
        end
        return matchesMask(quest.requiredRaces,raceID)
    end
    local greenOK, greenRange = read(C_QuestLog and C_QuestLog.GetTrivialRange or GetQuestGreenRange)
    local function appropriate(questID, quest, nativeOffer)
        if showLowLevel then return true end
        if C_QuestLog and type(C_QuestLog.IsQuestTrivial) == "function" then
            local ok, trivial = read(C_QuestLog.IsQuestTrivial, questID)
            if ok and isPublic(trivial) and type(trivial)=="boolean" then return not trivial end
        end
        if greenOK and isNumber(greenRange) and isNumber(quest.level) then
            return quest.level < 0 or quest.level >= level - greenRange
        end
        return nativeOffer
    end
    local completed = {}
    local function done(id)
        if completed[id] ~= nil then return completed[id] end
        local ok, value = read(C_QuestLog and C_QuestLog.IsQuestFlaggedCompleted, id)
        if ok and isPublic(value) and type(value) == "boolean" then completed[id] = value; return value end
    end
    local function prerequisites(quest)
        local alternatives=type(quest.preQuestSingle)=="table" and quest.preQuestSingle or {}
        if #alternatives>0 then
            local any=false
            for _,id in ipairs(alternatives) do if validID(id) and done(id)==true then any=true;break end end
            if not any then return false end
        end
        for _,id in ipairs(type(quest.preQuestGroup)=="table" and quest.preQuestGroup or {}) do
            if not validID(id) or done(id)~=true then return false end
        end
        for _, id in ipairs(type(quest.preQuestActive) == "table" and quest.preQuestActive or {}) do
            if not validID(id) or not self.byID[id] then return false end
        end
        for _, id in ipairs(type(quest.exclusiveTo) == "table" and quest.exclusiveTo or {}) do
            if not validID(id) or self.byID[id] or done(id) ~= false then return false end
        end
        local nextID=quest.breadcrumbForQuestId or quest.nextQuestInChain
        if validID(nextID) and (self.byID[nextID] or done(nextID)~=false) then return false end
        -- Do not claim availability when an additional requirement is unknown.
        if quest.requiredSkill then
            local requirement = quest.requiredSkill
            local ok, skill = read(C_SkillInfo and C_SkillInfo.GetSkillLineInfoByID, requirement.skill)
            if not ok or not isPublic(skill) or type(skill) ~= "table" or not validID(skill.skillID) or skill.skillID~=requirement.skill or not isNumber(skill.rank)
                or not isNumber(requirement.value) or skill.rank < requirement.value then return false end
        end
        if quest.requiredMinRep or quest.requiredMaxRep then return false end
        return true
    end
    local function eligible(questID,quest,nativeOffer,kind)
        if self.byID[questID] or quest.hidden then return false end
        -- A recorded location cannot determine the current weekly rotation.
        if kind=="weekly" and not nativeOffer then return false end
        if (inDemand[questID] or seasonTask(questID)) and level<60 then return false end
        if validID(quest.minLevel) then
            if level<quest.minLevel then return false end
        elseif not nativeOffer then return false end
        if not nativeOffer then
            -- An item can be an alternative to a giver. It never establishes an offer on its own.
            if quest.startItems and #quest.startItems>0 and not (quest.starts and #quest.starts>0
                or includeReferences and quest.referenceStarts and #quest.referenceStarts>0) then return false end
            if quest.availabilityUnknown then return false end
            -- A harvested name, level and giver location do not establish
            -- that a Forever quest starts a chain. Wait for an actual offer.
            if (quest.coverage=="text-only" or quest.coverage=="observed" and quest.source=="LibQuestDB")
                and not (quest.preQuestSingle and #quest.preQuestSingle>0
                    or quest.preQuestGroup and #quest.preQuestGroup>0
                    or quest.preQuestActive and #quest.preQuestActive>0) then return false end
        end
        if not matchesMask(quest.requiredClasses,classID) or not raceAllowed(quest)
            or not appropriate(questID,quest,nativeOffer) or not prerequisites(quest) then return false end
        -- A past completion can coexist with an explicit new repeatable offer.
        if not (nativeOffer and kind and not seasonTask(questID)) and done(questID)~=false then return false end
        if C_QuestLog and type(C_QuestLog.IsQuestDisabledForSession)=="function" then
            local ok,disabled=read(C_QuestLog.IsQuestDisabledForSession,questID)
            if not ok or not isPublic(disabled) or disabled~=false then return false end
        end
        return true
    end
    local entries,nativeIDs={},{}
    for _,point in ipairs(native and native.offers or {}) do
        local questID=point.questID
        local quest=self:GetCatalog(questID) or {}
        if not nativeIDs[questID] and eligible(questID,quest,true,point.recurrence) then
            local _,title=read(C_QuestLog and C_QuestLog.GetTitleForQuestID,questID)
            title=text(title) or text(quest.name) or (T("Quest ")..questID)
            local destID="quest:"..questID..":native-offer:"..mapID
            local destination={id=destID,destinationID=destID,questID=questID,kind="quest",stage="available",
                mapID=mapID,x=point.x,y=point.y,label=title,confirmed=true,nativeMethod=point.method,
                recurrence=point.recurrence,details={T("Available quest")}}
            entries[#entries+1]={id=questID,title=title,level=quest.level,recurrence=point.recurrence,isAvailable=true,isWatched=false,destinations={destination}}
            nativeIDs[questID]=true
        end
    end
    for _, questID in ipairs(self:GetStarterIndex(includeReferences)[mapID] or {}) do
        local quest = self:GetCatalog(questID)
        local kind=recurrence(questID,nil,quest,false)
        if quest and not nativeIDs[questID] and eligible(questID,quest,false,kind) then
            local entry = {id = questID, title = text(quest.name) or (T("Quest ") .. questID), level = quest.level,
                isAvailable = true, isWatched = false, recurrence = kind, destinations = {}}
            for _,field in ipairs(includeReferences and {"starts","referenceStarts"} or {"starts"}) do
                for position, point in ipairs(quest[field] or {}) do
                    point=sourcePoint(point)
                    local reference=point and point.confirmed~=true
                        and (field=="referenceStarts" or point.reference==true or quest.coverage=="reference")
                    if validPoint(point) and point.mapID == mapID and (includeReferences or not reference) then
                        local destinationID = "quest:" .. questID .. ":available:"..field..":" .. position
                        local details={T("Available quest"),T("Level ") .. tostring(quest.level or quest.minLevel)}
                        if reference then details[#details+1]=T("Reference location.") end
                        entry.destinations[#entry.destinations + 1] = {
                            id = destinationID, destinationID = destinationID, questID = questID, kind = "quest", stage = "available",
                            mapID = mapID, x = point.x, y = point.y, npcID = point.npcID, label = entry.title, recurrence = kind,
                            reference = reference and true or false,confirmed=not reference,overviewSource=reference and true or false,
                            details = details,
                        }
                    end
                end
            end
            if #entry.destinations>0 then entries[#entries + 1] = entry end
        end
    end
    table.sort(entries, function(a, b)
        if (a.level or 0) == (b.level or 0) then return a.id < b.id end
        return (a.level or 0) < (b.level or 0)
    end)
    self.availableCache = {mapID = mapID, level = level, showLowLevel = showLowLevel,
        includeReferences=includeReferences,nativeSerial=nativeSerial, entries = entries}
    return entries
end

function Quests:GetAvailable(questID)
    if not validID(questID) or not enabled() or PC:IsCombat() or PC.db.showAvailableQuests==false then return end
    local maps=PC.db.showQuestOverview==true and self.overviewAvailableMaps and self.overviewAvailableMaps[questID]
    if maps then
        local result
        for _,mapID in ipairs(maps)do
            for _,quest in ipairs(self:ListAvailable(mapID,true))do
                if quest.id==questID then
                    if not result then result=copyDestination(quest);result.destinations={} end
                    for _,point in ipairs(quest.destinations)do result.destinations[#result.destinations+1]=point end
                    break
                end
            end
        end
        return result
    end
    local viewedMap=self.availableCache and self.availableCache.mapID
    for _,quest in ipairs(self:ListAvailable(viewedMap,PC.db.showQuestOverview==true)) do if quest.id==questID then return quest end end
end

local function displayMode()
    local mode=text(PC.db and PC.db.questDisplayMode)
    return (mode=="watched" or mode=="selected") and mode or "active"
end

local function displayZone()
    local only=not PC.db or PC.db.questCurrentZoneOnly~=false
    if not only then return false end
    local ok,mapID=read(C_Map and C_Map.GetBestMapForUnit,"player")
    return true,ok and validID(mapID) and mapID or nil
end

local typeFilter={normal="showNormalQuests",repeatable="showRepeatableQuests",
    daily="showDailyQuests",weekly="showWeeklyQuests"}

local function typeVisible(quest)
    return PC.db[typeFilter[quest.recurrence or "normal"]]~=false
end

local function acceptedForDisplay(quest,mode,selectedID,allTypes)
    return (allTypes or typeVisible(quest)) and (mode=="active" or mode=="watched" and quest.isWatched==true
        or mode=="selected" and quest.id==selectedID)
end

local function offerForDisplay(quest,mode,selectedID,allTypes)
    return (allTypes or typeVisible(quest)) and (mode~="selected" or quest.id==selectedID)
end

-- Shared by retained quest destinations, so a saved/active target cannot
-- bypass the current map display filters. This never changes navigation.
function Quests:IsVisibleQuest(questID,mapID,stage)
    if not enabled() or not validID(questID) or not validID(mapID) then return false end
    local only,current=displayZone()
    if only and current~=mapID then return false end
    local mode=displayMode()
    if stage=="available" then
        if PC.db.showAvailableQuests==false then return false end
        for _,quest in ipairs(self:ListAvailable(mapID,PC.db.showQuestOverview==true)) do
            if quest.id==questID then return offerForDisplay(quest,mode,self.explicitQuestID) end
        end
        return false
    end
    if PC.db.showQuests==false then return false end
    local quest=self:Get(questID)
    return quest~=nil and acceptedForDisplay(quest,mode,self.explicitQuestID) or false
end

function Quests:ListForDisplay()
    local entries,seen={},{}
    if not enabled() then return entries end
    local only,current=displayZone()
    local mode=displayMode()
    for _,quest in ipairs(self:List()) do
        -- The current-zone option filters MAP markers, not accepted log rows.
        -- Unknown/remote positions must not hide an accepted quest or require
        -- coordinate reads just to inspect the quest list.
        if acceptedForDisplay(quest,mode,self.explicitQuestID) then
            entries[#entries+1]=quest;seen[quest.id]=true
        end
    end
    -- Explicit remote giver inspection remains possible when the zone filter
    -- is off. Ordinary offers still follow the player's current zone.
    local viewedMap=only and current or self.explicitQuestID and not self.byID[self.explicitQuestID]
        and self.availableCache and self.availableCache.mapID or nil
    for _,quest in ipairs(self:ListAvailable(viewedMap,PC.db.showQuestOverview==true)) do
        if not seen[quest.id] and offerForDisplay(quest,mode,self.explicitQuestID) then
            entries[#entries+1]=quest;seen[quest.id]=true
        end
    end
    return entries
end

function Quests:GetPublicWaypoint(questID)
    if not enabled() or not validID(questID) or PC:IsCombat() or not outsideInstance()
        or not C_QuestLog or type(C_QuestLog.GetNextWaypoint) ~= "function" then
        return nil
    end
    local ok, mapID, x, y = read(C_QuestLog.GetNextWaypoint, questID)
    if ok and validID(mapID) and isNumber(x) and isNumber(y)
        and x >= 0 and x <= 1 and y >= 0 and y <= 1 then
        return mapID, x, y
    end
end

function Quests:ShowOnMap(questID)
    local selected, reason = self:Select(questID)
    if not selected then
        return nil, reason
    end
    local destination = self:ChooseDestination(questID)
    local hasPreview = PC.Map and type(PC.Map.ShowPoint) == "function"
    if destination and hasPreview then
        -- Explicit previews also work when quest markers are hidden.
        return PC.Map:ShowPoint(destination)
    end
    -- Older hosts without the common preview may open a known map. Never
    -- invoke native Lua quest-detail or ping callbacks from addon context.
    local destinationMap
    if not hasPreview then
        destinationMap = self:GetPublicWaypoint(questID)
        destinationMap = destinationMap or destination and destination.mapID
    end
    local open=C_Map and C_Map.OpenWorldMap or OpenWorldMap
    if destinationMap and type(open) == "function" then
        local opened = read(open, destinationMap)
        if opened then
            return true
        end
    end
    if PC.UI and type(PC.UI.ShowQuestDetails)=="function" then return PC.UI:ShowQuestDetails(questID) end
    return nil, T("Open the map to view the selected quest.")
end

-- Switching a type only filters the already projected markers. Keep the
-- full selection and navigation records even when their markers are hidden.
local function visibleOverview(self,cache)
    if not cache.visible then
        local visible={}
        for _,point in ipairs(cache.entries) do
            if typeVisible(point) then visible[#visible+1]=point end
        end
        cache.visible=visible
    end
    for _,point in ipairs(cache.visible) do point.isSelected=point.questID==self.explicitQuestID end
    return cache.visible
end

function Quests:GetOverviewEntries(mapID,zones)
    self:List()
    local only,current=displayZone()
    local mode=displayMode()
    local selection=mode=="selected" and self.explicitQuestID or nil
    local api=C_QuestLog and C_QuestLog.GetQuestsOnMap
    local cached=self.overviewCache
    if cached and cached.mapID==mapID and cached.only==only and cached.current==current
        and cached.mode==mode and cached.selection==selection and cached.api==api then
        return visibleOverview(self,cached)
    end
    local result,seen,completed={},{},{}
    local scan={unresolved={},zones={}}
    local offers=PC.db.showQuestOverview==true and PC.db.showAvailableQuests~=false
    local scanAll=offers
    local turnins,visibleIDs={},{}
    local previousAvailable=self.availableCache
    self.overviewAvailableMaps=self.overviewAvailableMaps or {}
    local function project(point)
        local projected
        if point.mapID==mapID then
            projected=copyDestination(point)
            projected.isOverview=true
        else
            projected=PC.Map:ProjectZonePoint(point,mapID)
        end
        return projected
    end
    local function collect(point)
        if only and point.mapID~=current then return end
        -- Only a point that actually projects onto this map can replace the
        -- fallback. Ignore travel steps outside the recorded finisher zone.
        local rank=point.reference and 1 or point.nativeMethod=="GetNextWaypointForMap" and 2
            or point.nativeMethod=="GetNextWaypoint" and 3 or point.nativeMethod and 4 or 5
        local group=turnins[point.questID]
        if group and group.rank>rank then return end
        local projected=project(point)
        if not projected then return end
        if not group or group.rank<rank then group={rank=rank};turnins[point.questID]=group end
        group[#group+1]=projected
    end
    local function append(point,projected)
        projected=projected or project(point)
        if not projected then return false end
        local key=point.questID..":"..point.stage..":"..pointKey(point)
        if not seen[key] then
            seen[key]=true;projected.isSelected=point.questID==self.explicitQuestID
            result[#result+1]=projected
        end
        return true
    end
    if PC.db.showTurninOverview==true and PC.db.showQuests~=false then
        for _,quest in ipairs(self.entries)do
            if quest.isComplete and acceptedForDisplay(quest,mode,self.explicitQuestID,true) then
                completed[#completed+1]=quest
                visibleIDs[quest.id]=quest
                if quest.catalogHasPoints then
                    for _,point in ipairs(quest.catalogDestinations) do collect(point) end
                else
                    -- When only turn-ins are enabled, known finishers need
                    -- POI checks only in the zones that can contain them.
                    if not eachReference(self,quest,nil,collect,scan.zones) then scanAll=true end
                    local zone,x,y=handInWaypoint(self,quest)
                    if zone and possibleHandInZone(self,quest,zone) then
                        collect(nativeDestination(quest,{mapID=zone,x=x,y=y,method="GetNextWaypoint"}))
                    else
                        scan.unresolved[#scan.unresolved+1]=quest
                    end
                end
            end
        end
    end
    local got,playerMap=read(C_Map and C_Map.GetBestMapForUnit,"player")
    if got and validID(playerMap) and (scanAll or scan.zones[playerMap]) and (not only or current==playerMap) then
        self:GetNativeMapPoints(playerMap)
    end
    for _,zoneID in ipairs(zones)do
        if (scanAll or scan.zones[zoneID]) and (not only or zoneID==current) then
            local snapshot=self:GetNativeMapPoints(zoneID,false,scan)
            if offers then
                for _,quest in ipairs(self:ListAvailable(zoneID,true,snapshot))do
                    if offerForDisplay(quest,mode,self.explicitQuestID,true)then
                        local visible=false
                        for _,point in ipairs(quest.destinations)do if append(point)then visible=true end end
                        if visible then
                            local maps=self.overviewAvailableMaps[quest.id]or{}
                            self.overviewAvailableMaps[quest.id]=maps
                            local found=false;for _,id in ipairs(maps)do if id==zoneID then found=true;break end end
                            if not found then maps[#maps+1]=zoneID end
                        end
                    end
                end
            end
            for id,points in pairs(snapshot and snapshot.points or {}) do
                local quest=visibleIDs[id]
                if quest and possibleHandInZone(self,quest,zoneID) then
                    for _,point in ipairs(points) do collect(nativeDestination(quest,point)) end
                end
            end
        end
    end
    local direct
    for _,quest in ipairs(completed) do
        local placed=false
        for _,projected in ipairs(turnins[quest.id] or {}) do
            if append(projected.zoneDestination or projected,projected) then placed=true end
        end
        -- Some quests only expose a public POI on the overview itself.
        if not placed and not only then
            direct=direct or self:GetNativeMapPoints(mapID,false,{unresolved={},direct=true})
            if direct and direct.points[quest.id] then
                for _,point in ipairs(direct.points[quest.id]) do
                    if point.method=="GetQuestsOnMap" then append(nativeDestination(quest,point)) end
                end
            end
        end
    end
    self.availableCache=previousAvailable
    self.overviewCache={mapID=mapID,only=only,current=current,mode=mode,selection=selection,api=api,entries=result}
    return visibleOverview(self,self.overviewCache)
end

function Quests:GetEntries(mapID)
    local result={}
    if not enabled() or not validID(mapID) or PC:IsCombat() then return result end
    if (PC.db.showQuestOverview==true or PC.db.showTurninOverview==true)and outsideInstance()
        and PC.Map and PC.Map.GetOverviewZones and PC.Map.ProjectZonePoint then
        local zones=PC.Map:GetOverviewZones(mapID)
        if zones then return self:GetOverviewEntries(mapID,zones)end
    elseif PC.Map and PC.Map.GetCaptionMapType then
        local mapType=PC.Map:GetCaptionMapType(mapID)
        if mapType==1 or mapType==2 then return result end
    end
    local only,current=displayZone()
    if only and current~=mapID then return result end
    self:List()
    local mode=displayMode()
    for _,quest in ipairs(self:ListAvailable(mapID,PC.db.showQuestOverview==true)) do
        if offerForDisplay(quest,mode,self.explicitQuestID) then
            for _,point in ipairs(quest.destinations) do
                if point.mapID==mapID then
                    local destination=copyDestination(point)
                    destination.isSelected=quest.id==self.explicitQuestID
                    result[#result+1]=destination
                end
            end
        end
    end
    if PC.db and PC.db.showQuests==false then return result end
    for _,quest in ipairs(self:List()) do
        if acceptedForDisplay(quest,mode,self.explicitQuestID) then
            for _,destination in ipairs(self:GetDestinations(quest.id,mapID)) do
                if destination.mapID==mapID then
                    destination.isSelected=quest.id==self.explicitQuestID
                    result[#result+1]=destination
                end
            end
        end
    end
    return result
end

function Quests:GetSummary()
    if not enabled() then return disabledReason() end
    local list = self:List()
    if not self:IsAvailable() then
        return T("The quest log is currently unavailable.")
    end
    if #list == 0 then
        return T("No quests in your quest log.")
    end
    local watched = 0
    for _, quest in ipairs(list) do
        if quest.isWatched then
            watched = watched + 1
        end
    end

    return string.format(T("%d quests · %d tracked"), #list, watched)
end

local function normalQuestClick(frame, button)
    if PC:IsCombat() or not isPublic(frame) or (type(frame) ~= "table" and type(frame) ~= "userdata")
        or not isPublic(button) or button ~= "LeftButton" then return false end
    local headerOK, isHeader = pcall(function() return frame.isHeader end)
    if not headerOK or not isPublic(isHeader) or isHeader then return false end
    for _, name in ipairs({ "IsShiftKeyDown", "IsControlKeyDown", "IsAltKeyDown" }) do
        local ok, down = read(_G[name])
        if ok and (not isPublic(down) or down == true) then return false end
    end
    local modifiedOK, chatLink = read(IsModifiedClick, "CHATLINK")
    if modifiedOK and (not isPublic(chatLink) or chatLink == true) then return false end
    return true
end

function Quests:OnNativeQuestClick(kind, frame, button)
    if not enabled() or not featureEnabled("questClickSelection") then return end
    if not normalQuestClick(frame, button) then return end
    local questID
    if kind == "modern" then
        local ok, id = pcall(function() return frame.questID end)
        if ok and validID(id) then questID = id end
    elseif kind == "classic" then
        -- The original click handler already applied the scroll offset and
        -- selection. Read its resulting public log index rather than infer it.
        local selectedOK, index = read(GetQuestLogSelection)
        if selectedOK and validID(index) then
            local idOK, id = read(GetQuestIDFromLogIndex, index)
            if idOK and validID(id) then questID = id end
        end
    end
    if questID and self:Get(questID) then self:Select(questID) end
end

function Quests:InstallNativeQuestHooks()
    if not enabled() or not featureEnabled("questClickSelection") or PC:IsCombat()
        or type(hooksecurefunc) ~= "function" then return end
    self.nativeQuestHooks = self.nativeQuestHooks or {}
    for _, definition in ipairs({
        { "QuestLogTitleButton_OnClick", "classic" },
        { "QuestMapLogTitleButton_OnClick", "modern" },
    }) do
        local name, kind = definition[1], definition[2]
        if not self.nativeQuestHooks[name] and type(_G[name]) == "function" then
            local ok = pcall(hooksecurefunc, name, function(frame, button)
                self:OnNativeQuestClick(kind, frame, button)
            end)
            if ok then self.nativeQuestHooks[name] = true end
        end
    end
end

function Quests:ClearDisabledNavigation()
    if self.disabledNativeNavigation then self:StopNativeNavigation(true) end
    local ownership = self.disabledNavigation
    if not ownership then return end
    local waypoints = PC.Waypoints
    -- PeekActive is a pure local lookup. Do not query the native target while
    -- disabled unless this setting transition needs to remove our own route.
    local active = waypoints and type(waypoints.PeekActive) == "function" and waypoints:PeekActive() or nil
    if type(active) ~= "table" or active.id ~= 0 or active.kind ~= "quest"
        or active.questID ~= ownership.questID
        or (ownership.destinationID and active.destinationID ~= ownership.destinationID) then
        self.disabledNavigation = nil
        return
    end
    if PC:IsCombat() then return end
    if type(waypoints.ClearActive) == "function" then
        -- ClearActive rechecks ownership, preserving newer external native
        -- targets even when this local transient has become stale.
        local cleared = waypoints:ClearActive()
        if cleared then self.disabledNavigation = nil end
    else
        self.disabledNavigation = nil
    end
end

function Quests:ApplyFeatureSettings()
    local nowEnabled, wasEnabled = enabled(), self.featureEnabledState
    self.featureEnabledState = nowEnabled
    self.dirty = true
    if not nowEnabled then
        if wasEnabled and self.nativeNavigation then self.disabledNativeNavigation = true end
        if wasEnabled and validID(self.navigationQuestID) then
            self.disabledNavigation = {
                questID = self.navigationQuestID, destinationID = self.navigationDestinationID,
            }
            self.navigationQuestID, self.navigationDestinationID = nil, nil
        end
        self:ClearDisabledNavigation()
        PC:Fire("QUESTS_CHANGED")
        return
    end
    self:ClearDisabledNavigation()
    if not self.npcNames then self:InitializeNameCache() end
    self:InstallNativeQuestHooks()
    self:ScheduleRefresh()
    -- Refresh can restore visible accepted quests and the local highlight;
    -- re-enabling never calls Navigate or restarts the old native route.
end

function Quests:Initialize()
    self.featureEnabledState = enabled()
    if self.featureEnabledState then self:InitializeNameCache() end
    PC:RegisterEvent("QUEST_POI_UPDATE",function()
        self:RefreshNativeMapPoints()
        if #self.entries>0 and C_QuestLog and C_QuestLog.ReadyForTurnIn then self:ScheduleRefresh(true) end
    end)
    PC:RegisterEvent("WORLD_MAP_OPEN",function()self:InvalidateOverview()end)
    PC:RegisterEvent("QUEST_DATA_LOAD_RESULT",function(_,questID,success)
        if enabled() and validID(questID) and self.byID[questID] and isPublic(success) and success==true then
            self.nativeMapPoints=nil;self:ScheduleRefresh()
        end
    end)
    for _, event in ipairs({
        "QUEST_LOG_UPDATE", "QUEST_WATCH_UPDATE", "QUEST_ACCEPTED", "QUEST_REMOVED", "QUESTLINE_UPDATE",
        "QUEST_WATCH_LIST_CHANGED", "QUEST_TURNED_IN", "SUPER_TRACKING_CHANGED",
        "ZONE_CHANGED", "ZONE_CHANGED_NEW_AREA", "ZONE_CHANGED_INDOORS", "PLAYER_LEVEL_UP", "PLAYER_ENTERING_WORLD",
        "UPDATE_FACTION", "SKILL_LINES_CHANGED", "MINIMAP_UPDATE_TRACKING",
    }) do
        local stateCheck=event=="QUEST_LOG_UPDATE" or event=="QUEST_WATCH_UPDATE" or event=="SUPER_TRACKING_CHANGED"
            or event=="ZONE_CHANGED" or event=="ZONE_CHANGED_INDOORS"
        PC:RegisterEvent(event,function() self:ScheduleRefresh(stateCheck) end)
    end
    PC:RegisterEvent("PLAYER_REGEN_ENABLED", function()
        self:ClearDisabledNavigation()
        if not enabled() then return end
        self:InstallNativeQuestHooks()
        local targetChanged, targetRelevant = self:ObserveNPCName("target")
        local mouseChanged, mouseRelevant = self:ObserveNPCName("mouseover")
        if (targetChanged and targetRelevant) or (mouseChanged and mouseRelevant) then self.dirty = true end
        if self.dirty then
            self:ScheduleRefresh()
        end
    end)
    PC:RegisterCallback("SETTINGS_CHANGED", function(key)
        for _,option in pairs(typeFilter) do
            if key==option then
                if self.overviewCache then self.overviewCache.visible=nil end
                return
            end
        end
        self.availableCache = nil
        self:InvalidateOverview()
        -- Only lifecycle changes invalidate accepted quests and their recorded
        -- destinations. A nil key is the existing full-settings reset contract.
        -- Display modes are read live by GetEntries; map, minimap and UI already
        -- refresh their own presentation on SETTINGS_CHANGED.
        if key == nil or text(key) == "enableQuests" then
            self:ApplyFeatureSettings()
        elseif text(key) == "questClickSelection" then
            -- Existing hooks check this preference on every click. Enabling it
            -- only needs to attach any observer that was deliberately skipped.
            self:InstallNativeQuestHooks()
        end
    end)
    PC:RegisterEvent("ADDON_LOADED", function() self:InstallNativeQuestHooks() end)
    PC:RegisterEvent("GET_ITEM_INFO_RECEIVED", function(_, itemID)
        if enabled() and validID(itemID) and self.objectiveItemIDs and self.objectiveItemIDs[itemID] then
            self:ScheduleRefresh()
        end
    end)
    for _, pair in ipairs({ { "PLAYER_TARGET_CHANGED", "target" }, { "UPDATE_MOUSEOVER_UNIT", "mouseover" } }) do
        local event, unit = pair[1], pair[2]
        PC:RegisterEvent(event, function()
            local nameChanged, relevant = self:ObserveNPCName(unit)
            if nameChanged and relevant then self:ScheduleRefresh() end
        end)
    end
    self:ObserveNPCName("target")
    self:ObserveNPCName("mouseover")
    self:Refresh()
    self:InstallNativeQuestHooks()
end

PC:RegisterModule("Quests", Quests)
