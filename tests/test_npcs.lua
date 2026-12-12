-- Run from the project root with Lua 5.1 or compatible runtime.
local SECRET = {}
local assertions, scenarios = 0, 0
local function check(value, message)
    assertions = assertions + 1
    if not value then error(message or "assertion failed", 2) end
end
local function equal(actual, expected, message)
    check(actual == expected, (message or "mismatch") .. ": " .. tostring(actual) .. " ~= " .. tostring(expected))
end

local function setup()
    local state = { combat = false, inside = false, units = {}, offers = {}, apiCalls = 0,
        guidCalls = 0, created = 0, protectedChanges = 0, ownHides=0,instanceReads=0,offerReads=0,timers = {}, events = {}, callbacks = {} }
    local frameMethods = {}
    function frameMethods:IsForbidden() return self.forbidden or false end
    function frameMethods:IsProtected() return self.protected or false end
    function frameMethods:GetFrameLevel() return 10 end
    function frameMethods:GetUnit() return self.unit end
    function frameMethods:SetSize(x, y) self.width, self.height = x, y end
    function frameMethods:SetPoint(...) self.anchor = {...} end
    function frameMethods:EnableMouse(enabled) self.mouse = enabled end
    function frameMethods:SetFrameLevel(level) self.level = level end
    function frameMethods:Hide()
        if not self.native then state.ownHides=state.ownHides+1 end
        if self.native then state.protectedChanges = state.protectedChanges + 1 end
        if self.protected then error("protected Hide must not be called") end
        self.shown = false
    end
    function frameMethods:Show()
        if self.native then state.protectedChanges = state.protectedChanges + 1 end
        if self.protected then error("protected Show must not be called") end
        self.shown = true
    end
    function frameMethods:CreateTexture()
        local texture = {}
        function texture:SetAllPoints() end
        function texture:SetTexture(path) self.path = path end
        function texture:SetTexCoord(...) self.coords={...} end
        function texture:SetVertexColor(r,g,b) self.tint={r,g,b} end
        return texture
    end
    local function frame(native)
        return setmetatable({native = native, shown = true}, {__index=frameMethods})
    end
    local function add(unit, npcID, reaction, plate)
        plate = plate or frame(true)
        plate.unit = unit
        state.units[unit] = {guid = "Creature-0-1-0-1-" .. npcID .. "-00001", reaction = reaction or 5,
            player = false, plate = plate}
        return plate
    end
    CreateFrame = function(_, _, parent)
        state.created = state.created + 1
        local result = frame(false)
        result.parent = parent
        if state.createProtected then result.protected = true end
        return result
    end
    C_Timer = {After = function(_, cb) state.timers[#state.timers+1] = cb end}
    C_NamePlate = {
        GetNamePlateForUnit = function(unit, includeForbidden)
            state.apiCalls = state.apiCalls + 1
            equal(includeForbidden, false, "forbidden plates never requested")
            return state.units[unit] and state.units[unit].plate
        end,
        GetNamePlates = function()
            state.apiCalls = state.apiCalls + 1
            local result, seen = {}, {}
            for _, data in pairs(state.units) do
                if not seen[data.plate] then result[#result+1]=data.plate; seen[data.plate]=true end
            end
            return result
        end,
    }
    UnitGUID = function(unit) state.guidCalls=state.guidCalls+1; return state.units[unit] and state.units[unit].guid end
    UnitReaction = function(_, unit) return state.units[unit] and state.units[unit].reaction end
    UnitIsPlayer = function(unit) return state.units[unit] and state.units[unit].player end
    IsInInstance = function() return state.inside end
    SetCVar = function() error("nameplate CVars must not be changed") end
    C_CVar = {SetCVar = SetCVar}
    SetNamePlateFriendlySize = function() error("native nameplate layout must not be changed") end
    local PC = {db={showNPCIcons=true},Util={}}
    assert(loadfile("tests/core_fixture.lua"))(PC)
    PC.Util.IsPublic=function(value) return value ~= SECRET end
    PC.Util.IsNumber=function(value) return value ~= SECRET and type(value)=="number" and value==value and value~=math.huge and value~=-math.huge end
    function PC:RegisterModule(name, module) self[name]=module end
    function PC:RegisterEvent(event, callback) state.events[event]=callback end
    function PC:RegisterCallback(topic, callback) state.callbacks[topic]=callback end
    function PC:IsCombat() return state.combat end
    function PC:IsInInstance() state.instanceReads=state.instanceReads+1;return state.inside end
    PC.Professions={GetNPCOffers=function(_, npcID) state.offerReads=state.offerReads+1;return state.offers[npcID] or {} end}
    PC.Sources={GetNPCLines=function() error("unconfirmed source observations must not drive missing badges") end}
    assert(loadfile("PahnsCodex/Professions/NPCs.lua"))("PahnsCodex",PC)
    equal(state.apiCalls,0,"no API reads at Lua load")
    local function flush()
        local ticks=0
        while #state.timers>0 do
            ticks=ticks+1
            if ticks>20 then error("unbounded refresh loop") end
            table.remove(state.timers,1)()
        end
    end
    local function fire(event,...) state.events[event](event,...) end
    return PC,state,add,flush,fire,frame
end

do
    local PC,s,add,flush=setup()
    local plate=add("nameplate1",42)
    local neutral=add("nameplate2",43,4)
    add("nameplate3",44,3)
    s.offers[42]={{kind="recipe",confirmed=true,known=false,learnable=true}}
    s.offers[43]={{kind="training",confirmed=true,known=false,learnable=false}}
    s.offers[44]={{kind="recipe",confirmed=true,known=false,learnable=true}}
    PC.NPCs:Initialize();flush()
    check(PC.NPCs.badges[plate].shown,"own missing recipe gets badge")
    check(PC.NPCs.badges[neutral].shown,"neutral missing training gets badge")
    equal(PC.NPCs.badges[plate].Icon.tint[2],1,"learnable offer has green tint")
    equal(PC.NPCs.badges[neutral].Icon.tint[1],1,"future offer has gold tint")
    equal(s.created,2,"hostile plate excluded")
    equal(s.protectedChanges,0,"native frames never changed")
    scenarios=scenarios+1
end

do
    local PC,s,add,flush=setup()
    add("nameplate1",42)
    s.offers[42]={{kind="recipe",known=true},{kind="recipe"},{kind="recipe",known=SECRET},
        {kind="vendor",known=false},{kind=SECRET,known=false},SECRET}
    PC.NPCs:Initialize();flush()
    equal(s.created,0,"known, unknown and unrelated offers never become missing badges")
    s.offers[42]={{kind="recipe",known=false,confirmed=false},{kind="training",known=false,confirmed=SECRET}}
    s.callbacks.PROFESSIONS_CHANGED();flush()
    equal(s.created,0,"unconfirmed catalog references never assert an offer above an NPC")
    s.offers[42]={{kind="recipe",confirmed=true,known=false,learnable=SECRET}}
    s.callbacks.PROFESSIONS_CHANGED();flush()
    equal(s.created,1,"explicit missing evidence is sufficient")
    local plate=s.units.nameplate1.plate
    check(PC.NPCs.badges[plate].shown,"missing offer shown")
    s.offers[42][1].known=true
    s.callbacks.PROFESSION_CATALOG_CHANGED();flush()
    equal(PC.NPCs.badges[plate].shown,false,"learned recipe removes badge")
    scenarios=scenarios+1
end

do
    local PC,s,add,flush,fire=setup()
    local plate=add("nameplate1",42)
    s.offers[42]={{kind="recipe",confirmed=true,known=false,learnable=true}}
    PC.NPCs:Initialize();flush()
    s.combat=true
    local calls=s.apiCalls
    fire("PLAYER_REGEN_DISABLED")
    equal(PC.NPCs.badges[plate].shown,false,"own badge hidden at combat start")
    add("nameplate2",43)
    fire("NAME_PLATE_UNIT_ADDED","nameplate2")
    equal(s.apiCalls,calls,"combat performs no nameplate API reads")
    s.callbacks.PROFESSIONS_CHANGED();flush()
    equal(s.apiCalls,calls,"combat catalog change remains deferred")
    s.combat=false
    fire("PLAYER_REGEN_ENABLED");flush()
    check(PC.NPCs.badges[plate].shown,"badge restored after combat")
    equal(s.protectedChanges,0,"combat never mutates native nameplate")
    scenarios=scenarios+1
end

do
    local PC,s,add,flush,fire=setup()
    local plate=add("nameplate1",42)
    s.offers[42]={{kind="recipe",confirmed=true,known=false}}
    PC.NPCs:Initialize();flush()
    s.inside=true
    local calls,guids=s.apiCalls,s.guidCalls
    fire("PLAYER_ENTERING_WORLD");flush()
    equal(PC.NPCs.badges[plate].shown,false,"instance transition hides own badge")
    fire("NAME_PLATE_UNIT_ADDED","nameplate1")
    equal(s.apiCalls,calls,"instance doesn't inspect native nameplates")
    equal(s.guidCalls,guids,"instance doesn't read unit GUIDs")
    s.inside=false
    fire("PLAYER_ENTERING_WORLD");flush()
    check(PC.NPCs.badges[plate].shown,"outdoor badge returns")
    scenarios=scenarios+1
end

do
    local PC,s,add,flush,fire=setup()
    local plate=add("nameplate1",42)
    s.offers[42]={{kind="recipe",confirmed=true,known=false}}
    s.offers[43]={{kind="training",confirmed=true,known=false,learnable=true}}
    PC.NPCs:Initialize();flush()
    local badge=PC.NPCs.badges[plate]
    add("nameplate2",43,5,plate)
    fire("NAME_PLATE_UNIT_ADDED","nameplate2")
    equal(badge.pahnUnit,"nameplate2","recycled plate tagged to new owner")
    fire("NAME_PLATE_UNIT_REMOVED","nameplate1")
    check(badge.shown,"late old-unit removal cannot hide new badge")
    equal(badge.pahnNPCID,43,"recycled badge points to new NPC")
    add("nameplate3",44,3,plate)
    fire("NAME_PLATE_UNIT_ADDED","nameplate3")
    equal(badge.shown,false,"recycled hostile plate clears previous badge immediately")
    fire("NAME_PLATE_UNIT_REMOVED","nameplate2")
    equal(s.protectedChanges,0,"recycle cleanup touches own child only")
    scenarios=scenarios+1
end

do
    local PC,s,add,flush,fire=setup()
    local plate=add("nameplate1",42)
    s.offers[42]={{kind="recipe",confirmed=true,known=false}}
    PC.NPCs:Initialize();flush()
    PC.db.showNPCIcons=false
    s.callbacks.SETTINGS_CHANGED();flush()
    equal(PC.NPCs.badges[plate].shown,false,"settings disable hides badge")
    PC.db.showNPCIcons=true
    s.callbacks.SETTINGS_CHANGED();flush()
    check(PC.NPCs.badges[plate].shown,"reenabling discovers existing plate")
    s.units.nameplate1.player=true
    fire("UNIT_FACTION","nameplate1")
    equal(PC.NPCs.badges[plate].shown,false,"player units excluded")
    s.units.nameplate1.player=false
    s.units.nameplate1.guid=SECRET
    fire("NAME_PLATE_UNIT_ADDED","nameplate1")
    equal(PC.NPCs.badges[plate].shown,false,"secret GUID excluded before parsing")
    s.units.nameplate1.guid="Creature-0-1-0-1-42-00001"
    s.units.nameplate1.reaction=SECRET
    fire("NAME_PLATE_UNIT_ADDED","nameplate1")
    equal(PC.NPCs.badges[plate].shown,false,"secret reaction excluded before comparison")
    scenarios=scenarios+1
end

do
    local PC,s,add,flush=setup()
    local plate=add("nameplate1",42)
    plate.forbidden=true
    s.offers[42]={{kind="recipe",confirmed=true,known=false}}
    PC.NPCs:Initialize();flush()
    equal(s.created,0,"forbidden plate gets no child")
    plate.forbidden=false
    s.createProtected=true
    PC.NPCs:Refresh()
    equal(PC.NPCs.badges[plate],nil,"unexpectedly protected child is not used")
    equal(s.protectedChanges,0,"no protected show/hide")
    scenarios=scenarios+1
end

do
    local PC,s,add,flush=setup()
    add("nameplate1",42)
    PC.Professions=nil
    PC.NPCs:Initialize();flush()
    equal(s.created,0,"absence of knowledge catalog never falls back to unknown observations")
    scenarios=scenarios+1
end

do
    local PC,s,add,flush,fire=setup()
    add("nameplate1",42);s.offers[42]={{kind="recipe",confirmed=true,known=false}}
    PC.NPCs:Initialize();flush()
    local calls,offers=s.apiCalls,s.offerReads
    s.callbacks.SETTINGS_CHANGED("mapScale");s.callbacks.SETTINGS_CHANGED("showCoordinates");flush()
    equal(s.apiCalls,calls,"unrelated settings do not enumerate nameplates")
    equal(s.offerReads,offers,"unrelated settings do not query recipe relevance")
    s.inside=true
    local instances,hides=s.instanceReads,s.ownHides
    for _=1,20 do fire("NAME_PLATE_UNIT_ADDED","nameplate1") end
    equal(s.instanceReads-instances,20,"blocked nameplate event reads its context once")
    equal(s.ownHides-hides,1,"blocked events hide the own badge once, not once per plate event")
    equal(s.apiCalls,calls,"blocked nameplate events do not request native plates")
    PC.db.enableProfessions=false
    instances=s.instanceReads
    s.callbacks.SETTINGS_CHANGED("enableProfessions");fire("NAME_PLATE_UNIT_ADDED","nameplate1");s.callbacks.SOURCES_CHANGED();flush()
    equal(s.instanceReads,instances,"disabled NPC module reads no instance state")
    equal(s.apiCalls,calls,"disabled NPC module reads no native plates")
    scenarios=scenarios+1
end

do
    local PC,s,add,flush=setup()
    local plate=add("nameplate1",42)
    local reads,renders=0,0
    PC.Sources.GetMapPresentation=function(_,record)
        renders=renders+1
        if record.classID==11 then return {texture="NativeDruid",texCoord={.7421875,.98828125,0,.25}} end
        if record.professionID==171 then return {texture=136240} end
    end
    s.offers[42]={{kind="training",sourceKind="trainer",classID=11,confirmed=true,known=false,learnable=true},
        {kind="training",classID=8,confirmed=false,known=false},{kind="recipe",professionID=SECRET,confirmed=true,known=false}}
    PC.NPCs:Initialize();flush()
    local badge=PC.NPCs.badges[plate]
    equal(badge.Icon.path,"NativeDruid","confirmed class offer uses class symbol")
    equal(badge.Icon.coords[1],.7421875,"class atlas crop applied")
    equal(s.offerReads,1,"presentation adds no second catalogue query")
    s.offers[42]={{kind="recipe",sourceKind="vendor",professionID=171,confirmed=true,known=false}}
    s.callbacks.PROFESSIONS_CHANGED();flush()
    equal(PC.NPCs.badges[plate],badge,"badge reuses its own existing nameplate child")
    equal(badge.Icon.path,136240,"confirmed recipe offer uses profession symbol")
    equal(badge.Icon.coords[1],0,"profession icon clears prior class crop")
    equal(badge.Icon.coords[2],1,"profession icon restores full width")
    PC.Sources.GetMapPresentation=nil
    s.offers[42]={{kind="training",confirmed=true,known=false}}
    s.callbacks.PROFESSIONS_CHANGED();flush()
    equal(badge.Icon.path,"Interface\\GossipFrame\\TrainerGossipIcon","known teaching service has native trainer fallback")
    s.offers[42]={{kind="recipe",sourceKind="vendor",confirmed=true,known=false}}
    s.callbacks.PROFESSIONS_CHANGED();flush()
    equal(badge.Icon.path,"Interface\\GossipFrame\\VendorGossipIcon","known purchase service has native vendor fallback")
    s.offers[42]={{kind="recipe",sourceKind=SECRET,classID=SECRET,professionID=SECRET,confirmed=true,known=false}}
    s.callbacks.PROFESSIONS_CHANGED();flush()
    equal(badge.Icon.path,"Interface\\GossipFrame\\GossipGossipIcon","unknown source kind remains neutral rather than guessed")
    equal(s.protectedChanges,0,"symbol updates never modify native nameplates")
    scenarios=scenarios+1
end

print(string.format("NPCs: %d scenarios, %d assertions passed",scenarios,assertions))
