local addonName, PC = ...
local T = PC.Translate or function(text) return text end

PC.name = "PahnsCodex"
PC.version = "1.0.6"
PC.title = PC.name .. " " .. PC.version
PC.modules = {}
PC.events = {}
PC.callbacks = {}
PC.errors = {}
PC.Util = {}

local U = PC.Util

function U.Read(fn, ...)
    if type(fn) ~= "function" then return false end
    return pcall(fn, ...)
end

function U.IsPublic(value)
    if issecretvalue and issecretvalue(value) then return false end
    -- A public table reference can still have restricted contents.
    if type(value) == "table" then
        if issecrettable and issecrettable(value) then return false end
        if canaccesstable and not canaccesstable(value) then return false end
    end
    return true
end

function U.NPCID(guid)
    if not U.IsPublic(guid) or type(guid) ~= "string" then return end
    local kind, id = guid:match("^([^-]+)%-[^-]+%-[^-]+%-[^-]+%-[^-]+%-(%d+)%-")
    if kind == "Creature" or kind == "Vehicle" then
        id = tonumber(id)
        if U.IsInteger(id) and id > 0 then return id end
    end
end

function U.IsNumber(value)
    return U.IsPublic(value) and type(value) == "number"
        and value == value and value ~= math.huge and value ~= -math.huge
end

function U.IsInteger(value)
    return U.IsNumber(value) and value % 1 == 0
end

-- Own map controls must remain above the native canvas pin stack (which can
-- start at level 2000). Read its advertised top level without changing it.
function U.MapOverlayLevel(frame, offset)
    local level = 1
    if frame and type(frame.GetFrameLevel) == "function" then
        local ok, value = pcall(frame.GetFrameLevel, frame)
        if ok and U.IsNumber(value) then level = value end
    end
    if frame and type(frame.GetPinFrameLevelsManager) == "function" then
        local ok, manager = pcall(frame.GetPinFrameLevelsManager, frame)
        if ok and U.IsPublic(manager) and manager and type(manager.GetValidFrameLevel) == "function" then
            local got, top = pcall(manager.GetValidFrameLevel, manager, "PIN_FRAME_LEVEL_TOPMOST", 9000)
            if got and U.IsNumber(top) then level = math.max(level, top) end
        end
    end
    return level + (U.IsNumber(offset) and offset or 10)
end

function U.Text(value, fallback)
    if U.IsPublic(value) and type(value) == "string" then
        return value
    end
    return fallback or ""
end

local localeSuffixes = {deDE="DE",frFR="FR",esES="ES",esMX="ES",itIT="IT",
    ptBR="PT",ruRU="RU",koKR="KO",zhCN="CN",zhTW="TW"}

-- Prefer shipped names for the actual client locale, retaining the original
-- English identity as a fallback. This never changes catalog records.
function U.LocalizedName(record, field)
    if not U.IsPublic(record) or type(record) ~= "table" then return "" end
    field = field or "name"
    local locale = PC.locale or "enUS"
    local names = field == "name" and record.names
    if U.IsPublic(names) and type(names) == "table" then
        local name = U.Text(names[locale])
        if name ~= "" then return name end
    end
    local suffix = localeSuffixes[locale]
    local name = suffix and U.Text(record[field .. suffix]) or ""
    return name ~= "" and name or U.Text(record[field], U.IsPublic(names) and type(names)=="table" and U.Text(names.enUS) or "")
end

function U.Clamp(value, low, high)
    return math.max(low, math.min(high, value))
end

function U.CleanLabel(value, fallback)
    value = U.Text(value):gsub("|", ""):gsub("[%c]", " ")
    value = value:match("^%s*(.-)%s*$")
    if value == "" then return fallback or "" end
    -- Keep complete UTF-8 sequences at the byte limit.
    if #value > 160 then
        value = value:sub(1, 160):gsub("[\194-\244][\128-\191]*$", "")
    end
    return value
end

local anchors = {TOPLEFT=true, TOP=true, TOPRIGHT=true, LEFT=true, CENTER=true, RIGHT=true,
    BOTTOMLEFT=true, BOTTOM=true, BOTTOMRIGHT=true}

function U.MakeDraggable(frame, header, key, yOffset)
    local moving
    frame:SetMovable(true)
    frame:SetClampedToScreen(true)
    local pos = PC.db[key]
    if type(pos) == "table" and anchors[pos.point] and anchors[pos.relativePoint]
        and U.IsNumber(pos.x) and U.IsNumber(pos.y) then
        frame:SetPoint(pos.point, UIParent, pos.relativePoint, pos.x, pos.y)
    else
        frame:SetPoint("TOPLEFT", UIParent, "TOPLEFT", 25, yOffset)
    end
    header:EnableMouse(true)
    header:RegisterForDrag("LeftButton")
    header:SetScript("OnDragStart", function()
        if not PC:IsCombat() then frame:StartMoving(); moving = true end
    end)
    local function stopMoving()
        if not moving then return end
        moving = nil
        frame:StopMovingOrSizing()
        local point, _, relativePoint, x, y = frame:GetPoint()
        if anchors[point] and anchors[relativePoint] and U.IsNumber(x) and U.IsNumber(y) then
            PC.db[key] = {point=point, relativePoint=relativePoint, x=x, y=y}
        end
    end
    header:SetScript("OnDragStop", stopMoving)
    frame:SetScript("OnHide", stopMoving)
end

function PC:IsCombat()
    return type(InCombatLockdown) == "function" and InCombatLockdown() and true or false
end

function PC:IsFeatureEnabled(key)
    if key=="includeReferenceSources" then return false end
    return self.db and (not key or self.db[key] ~= false) or false
end

function PC:IsConfirmedRecord(record)
    return self.Util.IsPublic(record) and type(record)=="table"
        and self.Util.IsPublic(record.confirmed) and self.Util.IsPublic(record.reference) and self.Util.IsPublic(record.isReference)
        and (record.confirmed==true or record.confirmed~=false and record.reference~=true and record.isReference~=true)
end

PC.professionIDs = {129, 164, 165, 171, 182, 185, 186, 197, 202, 333, 356, 393, 755, 773}
local sourceSettings = {
    vendor = "showVendorSources", trainer = "showTrainerSources", drop = "showDropSources",
    quest = "showQuestSources", object = "showObjectSources", container = "showObjectSources",
}

function PC:IsSourceSetting(key)
    for _, setting in pairs(sourceSettings) do
        if key == setting then return true end
    end
    return false
end

function PC:IsSourceEnabled(kind)
    local setting = sourceSettings[kind]
    return setting ~= nil and self:IsFeatureEnabled("enableProfessions") and self:IsFeatureEnabled(setting)
end

function PC:IsInInstance()
    if type(IsInInstance) ~= "function" then return true end
    local ok, inside = pcall(IsInInstance)
    return not ok or not U.IsPublic(inside) or inside ~= false
end

function PC:ReportError(context, message)
    local text = U.Text(message, T("Unknown error"))
    if #self.errors >= 20 then table.remove(self.errors, 1) end
    self.errors[#self.errors + 1] = {context = U.Text(context), message = text}
    if type(geterrorhandler) == "function" then
        local handler = geterrorhandler()
        if type(handler) == "function" then handler(self.name .. ": " .. U.Text(context) .. ": " .. text) end
    end
end

local function Dispatch(callbacks, ...)
    if not callbacks then return end
    for _, callback in ipairs(callbacks) do
        local ok, err = pcall(callback, ...)
        if not ok then PC:ReportError("callback", err) end
    end
end

function PC:RegisterEvent(event, callback)
    if type(event) ~= "string" or type(callback) ~= "function" then return false end
    if not self.events[event] then
        local ok, registered = pcall(self.eventFrame.RegisterEvent, self.eventFrame, event)
        if not ok or not U.IsPublic(registered) or registered == false then return false end
        self.events[event] = {}
    end
    table.insert(self.events[event], callback)
    return true
end

function PC:RegisterCallback(topic, callback)
    self.callbacks[topic] = self.callbacks[topic] or {}
    table.insert(self.callbacks[topic], callback)
end

function PC:Fire(topic, ...)
    Dispatch(self.callbacks[topic], ...)
end

function PC:RegisterModule(name, module)
    self[name] = module
    self.modules[#self.modules + 1] = {name = name, module = module}
end

local defaults = {
    enableMapTools = true,
    enableWaypoints = true,
    enableQuests = true,
    enableProfessions = true,
    showCooldownWindow = false,
    enableDungeons = true,
    questClickSelection = true,
    observeSources = true,
    showVendorSources = true,
    showTrainerSources = true,
    trainerClassBackground = true,
    trainerBackgroundBrightness = 1,
    windowBackgrounds = true,
    windowBackgroundBrightness = 1,
    backgroundSaturation = 1,
    backgroundOpacity = .25,
    showDropSources = true,
    showQuestSources = true,
    showObjectSources = true,
    showDungeonBosses = true,
    pulseRareBosses = true,
    showRareWindow = false,
    showDungeonJournal = true,
    showDungeonRoutes = false,
    showDungeonPlayer = true,
    dungeonFollowPlayer = true,
    dungeonMapButton = true,
    dungeonMarkerPosition = false,
    mapFilterButton = true,
    mapScale = 1,
    mapUnlocked = false,
    showCoordinates = true,
    showLevels = true,
    showBiomes = true,
    showBiomeItems = true,
    showMinimapBiomes = true,
    showMinimapBiomeItems = true,
    biomeTooltip = true,
    showPins = true,
    showInns = true,
    showFlightPoints = true,
    showSourceTooltips = true,
    showQuests = true,
    showPinCounts = false,
    showAvailableQuests = true,
    showQuestOverview = false,
    showTurninOverview = false,
    showNormalQuests = true,
    showRepeatableQuests = true,
    showDailyQuests = true,
    showWeeklyQuests = true,
    showSources = true,
    quietView = false,
    questCurrentZoneOnly = false,
    questDisplayMode = "active",
    recipeDisplayMode = "missing",
    infotextDisplay = "quests",
    showNavigation = true,
    showWorldMarker = true,
    showDirectionArrow = true,
    navigationScale = 1,
    navigationLocked = true,
    autoAdvance = false,
    showNPCIcons = true,
    showMinimapPins = true,
    hideSquareQuestAreas = true,
    minimapPreview = false,
    showMinimapButton = true,
    minimapButtonAngle = 225,
    showFishing = true,
    revealFog = true,
    fogOpacity = .35,
    pinScale = 1,
    questAvailablePinScale = 1,
    questTurninPinScale = 1,
    questObjectivePinScale = 1,
    innPinScale = 1,
    flightPinScale = 1,
    trainerPinScale = 1,
    vendorPinScale = 1,
    dropPinScale = 1,
    objectPinScale = 1,
    waypointPinScale = 1,
    entrancePinScale = 1,
    bossPinScale = 1,
    maxPins = 100,
}

local ranges = {
    mapScale={.65,1.5}, navigationScale={.65,1.5}, pinScale={.65,1.75},
    maxPins={30,250}, fogOpacity={0,.8}, trainerBackgroundBrightness={.35,1},
    windowBackgroundBrightness={.35,1}, backgroundSaturation={0,1}, backgroundOpacity={0,1},
}
-- Shared limits for profile loading, live sliders and per-map resets.
PC.biomeLayout = {
    biomeIconSize      = {8,48,default=18},
    biomeGap           = {0,160,default=4},
    biomeX             = {-320,320,default=0},
    biomeY             = {-320,320,default=-4},
    worldBiomeIconSize = {8,48,default=0,world=true,auto=true},
    worldBiomeGap      = {0,160,default=4,world=true},
    worldBiomeX        = {-320,320,default=0,world=true},
    worldBiomeY        = {-320,320,default=0,world=true},
}
for key,range in pairs(PC.biomeLayout) do
    defaults[key],ranges[key]=range.default,range
end
local function settingValue(key,value,range)
    if PC.biomeLayout[key] then
        value=math.floor(value+.5)
        if range.auto and value<range[1] then return 0 end
    end
    return U.Clamp(value,range[1],range[2])
end
for _,key in ipairs({"questAvailablePinScale","questTurninPinScale","questObjectivePinScale",
    "innPinScale","flightPinScale","trainerPinScale","vendorPinScale","dropPinScale",
    "objectPinScale","waypointPinScale","entrancePinScale","bossPinScale"}) do
    ranges[key]={.5,2}
end

local function MergeDefaults(target, source)
    for key, value in pairs(source) do
        if type(target[key]) ~= type(value) then target[key] = value end
    end
end

function PC:InitializeDatabase()
    -- A copy of the old account file may still use its original table name.
    -- Never merge into or replace an existing Codex profile.
    if PahnsCodexDB == nil and type(PahnMapsDB) == "table"
        and type(PahnMapsDB.settings) == "table" and type(PahnMapsDB.characters) == "table" then
        PahnsCodexDB = PahnMapsDB
    end
    if type(PahnsCodexDB) ~= "table" then PahnsCodexDB = {} end
    local saved = PahnsCodexDB
    if type(saved.settings) ~= "table" then saved.settings = {} end
    if type(saved.characters) ~= "table" then saved.characters = {} end
    -- Older profiles used a single flag for all versions.
    if type(saved.commandHintPrinted) ~= "table" then saved.commandHintPrinted = {} end
    -- The original minimap gap measured distance below the map. Preserve
    -- that position once, then use gap exclusively between adjacent icons.
    if saved.settings.biomeY==nil and U.IsNumber(saved.settings.biomeGap) then
        saved.settings.biomeY=-saved.settings.biomeGap
        saved.settings.biomeGap=nil
    end
    MergeDefaults(saved.settings, defaults)
    if saved.backgroundPresentationVersion~=1 then
        -- Reduce the former defaults once; keep deliberately adjusted values.
        if saved.settings.trainerBackgroundBrightness==.65 then saved.settings.trainerBackgroundBrightness=.55 end
        if saved.settings.windowBackgroundBrightness==.6 then saved.settings.windowBackgroundBrightness=.5 end
        saved.backgroundPresentationVersion=1
    end
    if saved.backgroundOpacityVersion~=1 then
        -- Replace the previous default darkening with actual image opacity.
        if saved.settings.trainerBackgroundBrightness==.55 then saved.settings.trainerBackgroundBrightness=1 end
        if saved.settings.windowBackgroundBrightness==.5 then saved.settings.windowBackgroundBrightness=1 end
        if saved.settings.backgroundSaturation==.55 then saved.settings.backgroundSaturation=1 end
        saved.backgroundOpacityVersion=1
    end
    if saved.catalogPresentationVersion~=1 then
        -- Visible catalogues on first use; explicit filters remain available.
        if saved.settings.recipeDisplayMode=="missing" then saved.settings.recipeDisplayMode="all" end
        saved.settings.questCurrentZoneOnly=false
        saved.catalogPresentationVersion=1
    end
    if saved.recipeVisibilityVersion~=1 then
        -- Unknown learned state is visible; the normal view hides only known
        -- recipes. Older skill/all defaults must not keep hiding catalog rows.
        saved.settings.recipeDisplayMode="missing"
        saved.recipeVisibilityVersion=1
    end
    -- Retire unused preferences without touching character data.
    saved.settings.enabled=nil
    saved.settings.dungeonDistancePosition=nil
    saved.settings.showDungeonPins=nil
    saved.settings.includeReferenceSources=nil
    if saved.zoneLayersVersion~=1 then
        saved.settings.showSources=true
        saved.settings.showAvailableQuests=true
        saved.zoneLayersVersion=1
    end
    if saved.questVisibilityVersion~=1 then
        -- Migrate older profiles to the full active-quest view once.
        saved.settings.questDisplayMode="active"
        saved.settings.questCurrentZoneOnly=false
        saved.questVisibilityVersion=1
    end
    if not U.IsNumber(saved.settings.minimapButtonAngle) then saved.settings.minimapButtonAngle=225 end
    saved.settings.minimapButtonAngle=saved.settings.minimapButtonAngle%360
    -- Migrate the old unexplored-area setting once per profile.
    if saved.fogPresentationVersion~=1 then
        saved.settings.revealFog=true
        saved.fogPresentationVersion=1
    end
    for key, range in pairs(ranges) do
        if not U.IsNumber(saved.settings[key]) then saved.settings[key] = defaults[key] end
        saved.settings[key] = settingValue(key,saved.settings[key],range)
    end
    if saved.settings.infotextDisplay ~= "quests" and saved.settings.infotextDisplay ~= "cooldowns" then saved.settings.infotextDisplay="quests" end
    if saved.settings.questDisplayMode ~= "active" and saved.settings.questDisplayMode ~= "watched"
        and saved.settings.questDisplayMode ~= "selected" then saved.settings.questDisplayMode = "active" end
    if not U.IsPublic(saved.settings.recipeDisplayMode) or (saved.settings.recipeDisplayMode ~= "missing"
        and saved.settings.recipeDisplayMode ~= "all") then
        saved.settings.recipeDisplayMode = "missing"
    end
    if type(saved.settings.mapPosition) ~= "table" then saved.settings.mapPosition = nil end
    if type(saved.settings.windowPosition) ~= "table" then saved.settings.windowPosition = nil end
    local guid
    if type(UnitGUID) == "function" then
        local ok, value = pcall(UnitGUID, "player")
        if ok then guid = U.Text(value) end
    end
    -- Never merge two unknown characters into a persisted shared profile.
    local key = guid and guid ~= "" and guid or nil
    if key then
        if type(saved.characters[key]) ~= "table" then saved.characters[key] = {} end
        self.char = saved.characters[key]
    else
        self.char = {}
    end
    if type(self.char.waypoints) ~= "table" then self.char.waypoints = {} end
    self.db = saved.settings
    saved.schema = 1
end

function PC:GetPlayerPosition(currentMapID)
    if self:IsInInstance() or not C_Map or type(C_Map.GetBestMapForUnit) ~= "function"
        or type(C_Map.GetPlayerMapPosition) ~= "function" then return nil end
    local mapID=currentMapID
    if not mapID then
        local ok,id=pcall(C_Map.GetBestMapForUnit,"player")
        if not ok then return end
        mapID=id
    end
    if not U.IsInteger(mapID) or mapID<=0 then return end
    local got, position = pcall(C_Map.GetPlayerMapPosition, mapID, "player")
    if not got or not U.IsPublic(position) or not position then return nil end
    local good, x, y = pcall(function() return position:GetXY() end)
    if not good or not U.IsNumber(x) or not U.IsNumber(y)
        or x < 0 or x > 1 or y < 0 or y > 1 then return nil end
    return mapID, x, y
end

function PC:GetMapName(mapID)
    if C_Map and type(C_Map.GetMapInfo) == "function" and U.IsInteger(mapID) then
        local ok, info = pcall(C_Map.GetMapInfo, mapID)
        if ok and U.IsPublic(info) and type(info) == "table" then
            local name = U.Text(info.name)
            if name ~= "" then return name end
        end
    end
    return U.IsNumber(mapID) and (T("Map ") .. mapID) or ""
end

function PC:StopOwnNavigation()
    local quests = self.Quests
    if quests and quests.GetNavigationTarget and quests.StopNavigation and quests:GetNavigationTarget() then
        return quests:StopNavigation()
    end
    if self.Waypoints then return self.Waypoints:ClearActive() end
    return true
end

function PC:SetSetting(key, value)
    if self:IsCombat() then return false end
    if not U.IsPublic(key) or type(key) ~= "string" or not U.IsPublic(value) then return false end
    if defaults[key] == nil or type(value) ~= type(defaults[key]) then return false end
    if key == "questDisplayMode" and value ~= "active" and value ~= "watched" and value ~= "selected" then return false end
    if key == "infotextDisplay" and value ~= "quests" and value ~= "cooldowns" then return false end
    if key == "recipeDisplayMode" and value ~= "missing" and value ~= "all" then return false end
    if key == "minimapButtonAngle" then
        if not U.IsNumber(value) then return false end
        value = value % 360
    end
    if ranges[key] then
        if not U.IsNumber(value) then return false end
        value = settingValue(key,value,ranges[key])
    end
    if self.db[key]==value then return true end
    self.db[key] = value
    -- Slider drags only affect one display. Skip unrelated map and quest work.
    local layout=self.biomeLayout[key]
    if layout then self:Fire("BIOME_LAYOUT_CHANGED",key,value,layout.world)
    else self:Fire("SETTINGS_CHANGED", key, value) end
    return true
end

function PC:DebugText()
    local _, build, _, interface
    if type(GetBuildInfo) == "function" then _, build, _, interface = GetBuildInfo() end
    local lines = {
        self.name .. " " .. self.version,
        "Client build: " .. tostring(build or "?") .. "; interface: " .. tostring(interface or "?"),
        "Modules: " .. #self.modules,
        "Saved destinations: " .. #(self.char.waypoints or {}),
        "Map: " .. tostring(self.Map and self.Map.frame ~= nil or false),
        "Native waypoint API: " .. tostring(C_Map and type(C_Map.SetUserWaypoint) == "function" or false),
        "Combat: " .. tostring(self:IsCombat()),
        "Recorded errors: " .. #self.errors,
    }
    -- Read the retained targets only on request. The current scale may have
    -- been cleared by the client just before the native quest pins refresh.
    local map = self.Map and self.Map.frame
    local scroll = map and map.ScrollContainer
    if not self:IsCombat() and scroll and type(issecurevariable)=="function" then
        for _,key in ipairs({"targetScale","targetScrollX","targetScrollY"}) do
            local ok,secure,owner = pcall(issecurevariable,scroll,key)
            if ok and U.IsPublic(secure) and type(secure)=="boolean" then
                lines[#lines+1]=key.." "..tostring(secure).." "..U.Text(owner,"nil")
            end
        end
    end
    if self.Dungeons and self.Dungeons.GetPlayerStatus then
        lines[#lines+1]=self.Dungeons:GetPlayerStatus()
    end
    if self.DungeonMap and self.DungeonMap.GetDebugState then
        local ok,state=pcall(self.DungeonMap.GetDebugState,self.DungeonMap)
        if ok and U.IsPublic(state) and type(state)=="table" then
            lines[#lines+1]="Dungeon map: instance="..tostring(state.instanceID or "-")
                .."; player map="..tostring(state.playerMapID or "-").."; viewed map="..tostring(state.mapID or "-")
            lines[#lines+1]="Dungeon view: enabled="..tostring(state.enabled).."; M-hook="..tostring(state.toggleHooked)
                .."; embedded="..tostring(state.embedded).."; chooser="..tostring(state.choosing)
                .."; visit selection="..U.Text(state.selection,"-")
        end
    end
    if self.Navigation and type(self.Navigation.GetDebugState)=="function" then
        local ok,state=pcall(self.Navigation.GetDebugState,self.Navigation)
        if ok and U.IsPublic(state) and type(state)=="table" then
            lines[#lines+1]="Compass: "..U.Text(state.status,"unknown").."; point: "..U.Text(state.point,"unknown")
                .."; geometry: "..U.Text(state.geometry,"unknown")
            if U.IsPublic(state.artwork) and type(state.artwork)=="boolean" then
                lines[#lines+1]="Compass artwork: "..tostring(state.artwork)
            end
            if U.IsPublic(state.arrowVisible) and type(state.arrowVisible)=="boolean" then
                lines[#lines+1]="Compass arrow: "..tostring(state.arrowVisible)
            end
        end
    end
    if self.Quests and type(self.Quests.GetDebugState)=="function" then
        local ok,state=pcall(self.Quests.GetDebugState,self.Quests)
        if ok and U.IsPublic(state) and type(state)=="table" then
            lines[#lines+1]="Active quest IDs (last log read): "..U.Text(state.activeIDs)
            lines[#lines+1]="Quest map APIs: POIs="..tostring(state.pois).."; map waypoint="..tostring(state.mapWaypoint).."; next waypoint="..tostring(state.waypoint)
            for _,map in ipairs(state.maps or {}) do lines[#lines+1]="Quest map snapshot "..U.Text(map) end
        end
    end
    for _, err in ipairs(self.errors) do lines[#lines + 1] = err.context .. ": " .. err.message end
    return table.concat(lines, "\n")
end

function PC:Print(message, frame)
    frame = frame or DEFAULT_CHAT_FRAME
    if frame and type(frame.AddMessage) == "function" then
        local result = frame:AddMessage("|cffffd100" .. self.name .. "|r " .. U.Text(message))
        return U.IsPublic(result) and result ~= false
    end
end

local frame = CreateFrame("Frame")
PC.eventFrame = frame
frame:SetScript("OnEvent", function(_, event, ...)
    -- Measuring a temporary map pin does not change the player's goal.
    -- Avoid rebuilding the quest list, compass and map for each sample.
    local loc=PC.DungeonLocator
    if loc and loc.active and (event=="SUPER_TRACKING_CHANGED" or event=="SUPER_TRACKING_PATH_UPDATED"
        or event=="NAVIGATION_FRAME_CREATED" or event=="NAVIGATION_FRAME_DESTROYED")
        and (loc.settingPin or loc:Owns()) then return end
    Dispatch(PC.events[event], event, ...)
end)

PC:RegisterEvent("PLAYER_LOGIN", function()
    if PC.initialized then return end
    PC:InitializeDatabase()
    for _, entry in ipairs(PC.modules) do
        local ok, err = pcall(entry.module.Initialize, entry.module)
        if not ok then PC:ReportError(entry.name, err) end
    end
    PC.initialized = true
    PC:Fire("READY")
end)

SLASH_PAHNSCODEX1 = "/pahnscodex"
SLASH_PAHNSCODEX2 = "/pcodex"
SlashCmdList.PAHNSCODEX = function(command)
    if not PC.initialized then return end
    command = U.Text(command):match("^%s*(.-)%s*$")
    if command == "debug" then
        if PC.UI and PC.UI.ShowDebug then PC.UI:ShowDebug(PC:DebugText()) end
    elseif command == "position" and PC.Dungeons then
        PC:Print(PC.Dungeons:GetPlayerStatus())
    elseif command == "map" then
        local open = C_Map and C_Map.OpenWorldMap or OpenWorldMap or ToggleWorldMap
        if not PC:IsCombat() and type(open) == "function" then open() end
    elseif command == "clear" then
        PC:StopOwnNavigation()
    else
        PC:Open()
    end
end
