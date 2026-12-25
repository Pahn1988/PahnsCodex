-- Run from the project root, with Lua 5.1 or the shared check.py harness.
local tests, assertions = 0, 0
local SECRET = {}

local function check(value, message)
    assertions = assertions + 1
    if not value then error(message or "assertion failed", 2) end
end

local function equal(actual, expected, message)
    check(actual == expected, (message or "value mismatch") .. ": " .. tostring(actual) .. " ~= " .. tostring(expected))
end

local function setup(enabled, loaded)
    local state = {combat = false, combatReads = 0, mapReads = 0, dataReads = 0, frames = 0, mapID = 37, layer = 1, providers = 0, masks = 0, shown = true, tintWrites = 0}
    local events, callbacks = {}, {}
    local PC = {db = {revealFog = enabled}, Util = {}, Data = {Fog = {
        tileWidth = 256, tileHeight = 256,
        overlays = {
            [1] = {{300, 260, 10, 20, 101, 102, 103, 104}, {256, 256, 500, 10, 105}},
            [2] = {{256, 256, 5, 6, 201}},
        },
    }}}
    assert(loadfile("tests/core_fixture.lua"))(PC)
    PC.Util.IsPublic = function(value) return value ~= SECRET end
    PC.Util.IsNumber = function(value)
        return value ~= SECRET and type(value) == "number" and value == value
            and value ~= math.huge and value ~= -math.huge
    end
    function PC:RegisterModule(name, module) self[name] = module end
    function PC:RegisterEvent(name, callback) events[name] = callback end
    function PC:RegisterCallback(name, callback) callbacks[name] = callback end
    function PC:IsCombat() state.combatReads = state.combatReads + 1; return state.combat end
    local canvas, nativeSentinel = {}, {}
    local container = {GetCurrentLayerIndex = function() state.mapReads=state.mapReads+1; return state.layer end}
    local manager = {GetValidFrameLevel = function(_, key)
        state.mapReads=state.mapReads+1
        equal(key, "PIN_FRAME_LEVEL_MAP_EXPLORATION", "frame level chosen from native exploration level")
        return 40
    end}
    local map = {
        nativeSentinel = nativeSentinel,
        IsShown = function() return state.shown end,
        GetMapID = function() state.mapReads=state.mapReads+1; return state.mapID end,
        GetCanvas = function() state.mapReads=state.mapReads+1; return canvas end,
        GetCanvasContainer = function() state.mapReads=state.mapReads+1; return container end,
        GetPinFrameLevelsManager = function() state.mapReads=state.mapReads+1; return manager end,
        GetGlobalAlpha = function() state.mapReads=state.mapReads+1; return .8 end,
        AddDataProvider = function(self, provider)
            state.providers = state.providers + 1
            provider:OnAdded(self)
        end,
        AddMaskableTexture = function() state.masks = state.masks + 1 end,
    }
    CreateFromMixins = function(base)
        local result = {}
        for key, value in pairs(base) do result[key] = value end
        return result
    end
    MapCanvasDataProviderMixin = {OnAdded = function(self, owner) self.map = owner end}
    CreateFrame = function(kind, name, parent)
        state.frames = state.frames + 1
        equal(kind, "Frame", "only own overlay frame created")
        equal(name, nil, "overlay has no global name")
        check(parent == canvas, "overlay belongs to native map canvas")
        local frame = {textures = {}}
        function frame:SetAllPoints(target) self.anchor = target end
        function frame:Hide() self.shown = false end
        function frame:SetShown(value) self.shown = value end
        function frame:SetFrameLevel(value) self.level = value end
        function frame:SetAlpha(value) self.alpha = value end
        function frame:CreateTexture(_, layer)
            equal(layer, "ARTWORK", "own texture layer")
            local texture = {}
            function texture:SetTexture(id) self.fileID = id end
            function texture:SetSize(width, height) self.width, self.height = width, height end
            function texture:SetTexCoord(left, right, top, bottom) self.crop = {left, right, top, bottom} end
            function texture:ClearAllPoints() self.anchor = nil end
            function texture:SetPoint(point, relative, relativePoint, x, y) self.anchor = {point, relative, relativePoint, x, y} end
            function texture:SetVertexColor(r, g, b) self.tint = {r, g, b}; state.tintWrites = state.tintWrites + 1 end
            function texture:SetAlpha(alpha) self.alpha = alpha end
            function texture:Show() self.shown = true end
            function texture:Hide() self.shown = false end
            self.textures[#self.textures + 1] = texture
            return texture
        end
        return frame
    end
    WorldMapFrame = loaded and map or nil
    C_Map = {
        GetMapArtID = function(mapID)
            state.dataReads = state.dataReads + 1
            if state.artID then return state.artID end
            return mapID == 37 and 1 or 2
        end,
        GetMapArtLayers = function()
            state.dataReads = state.dataReads + 1
            return {{tileWidth = 256, tileHeight = 256}, {tileWidth = 512, tileHeight = 512}}
        end,
    }
    state.explored = {{textureWidth = 256, textureHeight = 256, offsetX = 500, offsetY = 10}}
    C_MapExplorationInfo = {GetExploredMapTextures = function()
        state.dataReads = state.dataReads + 1
        return state.explored
    end}
    SetCVar = function() error("fog reveal must not change CVars") end
    C_AddOns = {LoadAddOn = function() error("native map must stay load on demand") end}
    assert(loadfile("PahnsCodex/Map/Fog.lua"))("PahnsCodex", PC)
    equal(state.dataReads + state.frames, 0, "no game reads or frames at file load")
    PC.Fog:Initialize()
    return PC, state, map, events, callbacks
end

do
    local PC, state, map, _, callbacks = setup(false, true)
    equal(state.frames + state.providers, 0, "default-off fog creates no frames or providers")
    PC.db.revealFog = true
    callbacks.SETTINGS_CHANGED()
    equal(state.providers, 1, "own provider registered when enabled")
    equal(PC.Fog.activeCount, 4, "only missing overlay rectangles drawn")
    equal(PC.Fog.frame.level, 39, "below native explored overlays")
    equal(PC.Fog.frame.alpha, .8, "overlay follows native map alpha")
    local textures = PC.Fog.textures
    equal(textures[1].fileID, 101, "installed client art referenced by ID")
    equal(textures[2].width, 44, "right edge cropped to map rectangle")
    equal(textures[2].crop[2], 44 / 64, "right texture padding cropped")
    equal(textures[3].height, 4, "bottom edge cropped to map rectangle")
    equal(textures[3].crop[4], 4 / 16, "bottom texture padding cropped")
    equal(textures[1].tint[1], .65, "default unexplored geography has 35 percent darkness")
    equal(textures[1].alpha, 1, "native missing tile stays opaque beneath parent map fade")
    check(map.nativeSentinel ~= nil, "native exploration state retained")
    PC.db.revealFog = false
    callbacks.SETTINGS_CHANGED()
    equal(PC.Fog.activeCount, 0, "disable hides all own tiles")
    check(not PC.Fog.frame.shown, "disable hides own overlay frame")
    PC.db.revealFog = true
    callbacks.SETTINGS_CHANGED()
    equal(state.providers, 1, "toggle reuses own registered provider")
    equal(state.frames, 1, "toggle reuses own frame")
    equal(state.masks, 4, "reused textures registered with native mask once")
    tests = tests + 1
end

do
    local PC, state, map, events = setup(true, true)
    -- The native API has no explored rows for an entirely unknown zone. The
    -- original client tiles in our numeric catalogue must still reveal it.
    state.explored = nil
    PC.Fog:Refresh()
    equal(PC.Fog.activeCount, 5, "an entirely unexplored map receives every known geography tile")
    check(PC.Fog.frame.shown, "nil native exploration data does not leave known geography hidden")
    for index = 1, PC.Fog.activeCount do
        equal(PC.Fog.textures[index].tint[1], .65, "unknown geography is visibly darker than explored art")
        equal(PC.Fog.textures[index].alpha, 1, "unknown geography is not faded back into the blank map")
    end
    local sentinel = map.nativeSentinel
    state.explored = {{textureWidth = 300, textureHeight = 260, offsetX = 10, offsetY = 20}}
    events.MAP_EXPLORATION_UPDATED()
    equal(PC.Fog.activeCount, 1, "discovery removes dark replacement only from the newly known area")
    equal(PC.Fog.textures[1].fileID, 105, "remaining unexplored area keeps its own original file")
    check(map.nativeSentinel == sentinel, "revealing art does not grant exploration or modify native state")
    tests = tests + 1
end

do
    local PC, state, map, events = setup(true, false)
    equal(state.frames, 0, "unloaded native map is left alone")
    WorldMapFrame = map
    events.ADDON_LOADED("ADDON_LOADED", "Blizzard_WorldMap")
    equal(state.providers, 1, "attach after native map finishes loading")
    equal(PC.Fog.activeCount, 4, "late attachment draws current map")
    state.mapID = 47
    PC.Fog.provider:OnMapChanged()
    equal(PC.Fog.activeCount, 1, "changing zones replaces own overlays")
    equal(PC.Fog.textures[1].fileID, 201, "new zone art replaces previous texture")
    check(not PC.Fog.textures[2].shown, "unused previous-zone textures hidden")
    state.layer = 2
    PC.Fog.provider:OnCanvasScaleChanged()
    equal(PC.Fog.activeCount, 0, "unsupported art layer is not drawn with mismatched file layout")
    tests = tests + 1
end

do
    local PC, state, _, events = setup(true, true)
    state.combat = true
    local reads, frames, masks = state.dataReads, state.frames, state.masks
    events.PLAYER_REGEN_DISABLED("PLAYER_REGEN_DISABLED")
    PC.Fog:Refresh()
    PC.Fog.provider:OnCanvasScaleChanged()
    equal(PC.Fog.activeCount, 0, "combat hides only our overlay")
    equal(state.dataReads, reads, "combat performs no map-data reads")
    equal(state.frames, frames, "combat creates no frames")
    equal(state.masks, masks, "combat does not register native masks")
    check(PC.Fog.pending, "combat update deferred")
    state.combat = false
    events.PLAYER_REGEN_ENABLED("PLAYER_REGEN_ENABLED")
    equal(PC.Fog.activeCount, 4, "deferred overlay restored after combat")
    state.explored[#state.explored + 1] = {textureWidth = 300, textureHeight = 260, offsetX = 10, offsetY = 20}
    events.MAP_EXPLORATION_UPDATED("MAP_EXPLORATION_UPDATED")
    equal(PC.Fog.activeCount, 0, "newly explored area left entirely to native provider")
    tests = tests + 1
end

do
    local PC, state = setup(true, true)
    state.mapID = SECRET
    PC.Fog:Refresh()
    equal(PC.Fog.activeCount, 0, "secret map identity rejected")
    state.mapID, state.artID = 37, SECRET
    PC.Fog:Refresh()
    equal(PC.Fog.activeCount, 0, "secret art identity rejected")
    state.artID = nil
    state.explored = SECRET
    PC.Fog:Refresh()
    equal(PC.Fog.activeCount, 0, "secret exploration payload rejected")
    state.explored = {SECRET, {textureWidth = SECRET, textureHeight = 256, offsetX = 1, offsetY = 1}}
    PC.Fog:Refresh()
    equal(PC.Fog.activeCount, 5, "secret rows omitted without formatting their fields")
    C_MapExplorationInfo = nil
    PC.Fog:Refresh()
    equal(PC.Fog.activeCount, 0, "missing exploration API gracefully skips feature")
    tests = tests + 1
end

do
    local PC = {Data = {}}
    assert(loadfile("PahnsCodex/Data/Fog.lua"))("PahnsCodex", PC)
    local maps, rectangles, tiles = 0, 0, 0
    for artID, areas in pairs(PC.Data.Fog.overlays) do
        check(type(artID) == "number" and artID > 0, "generated native art identity")
        maps = maps + 1
        for _, area in ipairs(areas) do
            equal(#area - 4, math.ceil(area[1] / 256) * math.ceil(area[2] / 256), "generated file tile count matches rectangle")
            rectangles = rectangles + 1
            tiles = tiles + #area - 4
        end
    end
    equal(maps, 45, "recorded data revision map coverage")
    equal(rectangles, 572, "recorded data revision overlay coverage")
    equal(tiles, 972, "complete client texture references")
    equal(PC.Data.Fog.source, "Blizzard WorldMapOverlay", "client overlay source")
    equal(PC.Data.Fog.build, "1.60.1.71619", "client build provenance retained")
    tests = tests + 1
end

do
    local PC,state,_,events,callbacks=setup(false,true)
    equal(state.frames+state.providers+state.mapReads+state.dataReads+state.combatReads,0,"disabled fog startup makes no frames or API queries")
    PC.Fog:Refresh()
    PC.Fog:RefreshAlpha()
    PC.Fog:GetLayer()
    PC.Fog:TryAttach()
    PC.Fog:DrawArea(PC.Data.Fog.overlays[1][1],256,256)
    equal(PC.Fog:AcquireTexture(),nil,"disabled fog direct texture acquisition skipped")
    equal(state.mapReads+state.dataReads+state.combatReads,0,"all disabled public entry points skip native queries")
    local data=PC.Data.Fog
    PC.db.revealFog=true
    callbacks.SETTINGS_CHANGED()
    equal(PC.Fog.activeCount,4,"reenabling fog draws existing reference data")
    local frame,textures=PC.Fog.frame,PC.Fog.textures
    local reads,frames,providers=state.mapReads+state.dataReads+state.combatReads,state.frames,state.providers
    PC.db.revealFog=false
    callbacks.SETTINGS_CHANGED()
    PC.Fog.provider:OnShow()
    PC.Fog.provider:OnMapChanged()
    PC.Fog.provider:OnCanvasScaleChanged()
    PC.Fog.provider:OnGlobalAlphaChanged()
    PC.Fog:GetLayer()
    events.MAP_EXPLORATION_UPDATED()
    events.PLAYER_REGEN_DISABLED()
    equal(state.mapReads+state.dataReads+state.combatReads,reads,"disabled existing provider makes no native queries")
    equal(PC.Fog.activeCount,0,"fog toggle hides all own fog art")
    check(not frame.shown,"disabled overlay frame hidden")
    check(PC.Data.Fog==data and PC.Fog.frame==frame and PC.Fog.textures==textures,"fog toggle retains data, frame and texture pool")
    callbacks.SETTINGS_CHANGED("showFishing")
    equal(PC.Fog.activeCount,0,"unrelated settings keep fog hidden")
    equal(state.mapReads+state.dataReads+state.combatReads,reads,"unrelated settings perform no map queries")
    PC.db.revealFog=true
    callbacks.SETTINGS_CHANGED()
    equal(PC.Fog.activeCount,4,"individual re-enable restores art")
    equal(state.frames,frames,"re-enable reuses same frame")
    equal(state.providers,providers,"re-enable reuses provider")
    tests=tests+1
end

do
    local PC,state,_,_,callbacks=setup(true,true)
    local allow=false
    function PC:IsFeatureEnabled(key)
        equal(key,"revealFog","central gate receives exact fog key")
        return allow
    end
    local reads=state.mapReads+state.dataReads+state.combatReads
    callbacks.SETTINGS_CHANGED()
    PC.Fog.provider:OnCanvasScaleChanged()
    PC.Fog.provider:OnGlobalAlphaChanged()
    equal(PC.Fog.activeCount,0,"central policy hides existing fog")
    equal(state.mapReads+state.dataReads+state.combatReads,reads,"central policy blocks all native fog reads")
    allow=true
    callbacks.SETTINGS_CHANGED()
    equal(PC.Fog.activeCount,4,"central re-enable restores fog")
    tests=tests+1
end

do
    local PC,state,map,_,callbacks=setup(true,true)
    local textures,frame,data=PC.Fog.textures,PC.Fog.frame,PC.Data.Fog
    local reads,frames,masks=state.mapReads+state.dataReads,state.frames,state.masks
    local native=map.nativeSentinel
    PC.db.fogOpacity=.4
    callbacks.SETTINGS_CHANGED("fogOpacity")
    for index=1,PC.Fog.activeCount do
        local texture=textures[index]
        equal(texture.tint[1],.6,"slider changes revealed missing area's brightness")
        equal(texture.tint[2],.6,"green uses same neutral tint")
        equal(texture.tint[3],.6,"blue uses same neutral tint")
        equal(texture.alpha,1,"darkness does not wash the tile into native fog")
        check(texture.fileID>=101 and texture.fileID<=104,"only original unexplored tiles are tinted")
    end
    equal(state.mapReads+state.dataReads,reads,"opacity adjustment does not rescan native map/exploration data")
    equal(state.frames,frames,"opacity adjustment creates no frame")
    equal(state.masks,masks,"opacity adjustment creates no texture/mask registrations")
    equal(frame.alpha,.8,"darkness does not replace native global alpha")
    check(map.nativeSentinel==native and PC.Data.Fog==data,"native exploration and reference data stay intact")
    local writes=state.tintWrites
    callbacks.SETTINGS_CHANGED("fogOpacity")
    equal(state.tintWrites,writes,"unchanged opacity reuses cached tint")
    callbacks.SETTINGS_CHANGED("showNPCIcons")
    equal(state.mapReads+state.dataReads,reads,"unrelated display setting does not read map data")
    tests=tests+1
end

do
    local PC,state,_,_,callbacks=setup(true,true)
    local values={
        {0,1,"zero darkening matches explored brightness"},
        {.8,1-.8,"upper slider limit remains visible"},
        {-1,1,"negative malformed value clamps at full brightness"},
        {4,1-.8,"oversized malformed value clamps at visible lower brightness"},
        {SECRET,.65,"secret setting uses ordinary default without arithmetic"},
        {0/0,.65,"NaN setting uses ordinary default"},
        {math.huge,.65,"infinite setting uses ordinary default"},
        {"0.2",.65,"wrong setting type uses ordinary default"},
    }
    local reads=state.mapReads+state.dataReads
    for _,row in ipairs(values)do
        PC.db.fogOpacity=row[1]
        callbacks.SETTINGS_CHANGED("fogOpacity")
        equal(PC.Fog.textures[1].tint[1],row[2],row[3])
        check(PC.Fog.textures[1].shown,"all supported darkness values keep missing geography visible")
        equal(PC.Fog.textures[1].alpha,1,"each tint retains original texture opacity")
    end
    equal(state.mapReads+state.dataReads,reads,"malformed display values never trigger native map scans")
    tests=tests+1
end

do
    local PC,state,_,events,callbacks=setup(true,true)
    state.shown=false
    local reads,combat=state.mapReads+state.dataReads,state.combatReads
    local frames,masks=state.frames,state.masks
    events.MAP_EXPLORATION_UPDATED()
    PC.Fog.provider:OnCanvasScaleChanged()
    PC.Fog.provider:OnGlobalAlphaChanged()
    equal(PC.Fog:GetLayer(),nil,"hidden native map has no queried active layer")
    PC.Fog:DrawArea(PC.Data.Fog.overlays[1][1],256,256)
    equal(PC.Fog:AcquireTexture(),nil,"hidden map does not allocate offscreen art")
    PC.db.fogOpacity=.6
    callbacks.SETTINGS_CHANGED("fogOpacity")
    callbacks.SETTINGS_CHANGED("showNavigation")
    events.PLAYER_REGEN_ENABLED()
    equal(state.mapReads+state.dataReads,reads,"hidden provider events and slider changes do no data queries")
    equal(state.combatReads,combat,"hidden fog does not query combat on every deferred event")
    equal(state.frames,frames,"hidden events reuse overlay frame")
    equal(state.masks,masks,"hidden events do not allocate textures")
    equal(PC.Fog.activeCount,0,"stale missing-area art is hidden")
    check(PC.Fog.pending,"hidden updates keep only dirty state")
    state.mapID,state.shown=47,true
    PC.Fog.provider:OnShow()
    equal(PC.Fog.activeCount,1,"opening the map resolves deferred art for current zone")
    equal(PC.Fog.textures[1].fileID,201,"opening does not resurrect the preceding zone")
    equal(PC.Fog.textures[1].tint[1],.4,"deferred slider choice applies on map opening")
    tests=tests+1
end

do
    local PC,state,_,events,callbacks=setup(true,true)
    local reads,combat=state.mapReads+state.dataReads,state.combatReads
    events.PLAYER_REGEN_ENABLED()
    equal(state.mapReads+state.dataReads,reads,"clean combat-end does not rebuild fog")
    equal(state.combatReads,combat,"clean combat-end does not query context")
    state.combat=true
    events.PLAYER_REGEN_DISABLED()
    PC.db.fogOpacity=.2
    callbacks.SETTINGS_CHANGED("fogOpacity")
    equal(state.mapReads+state.dataReads,reads,"combat slider update does not read native geometry")
    state.combat=false
    events.PLAYER_REGEN_ENABLED()
    equal(PC.Fog.textures[1].tint[1],.8,"pending combat change applies after combat")
    equal(PC.Fog.activeCount,4,"only the previous missing areas are restored")
    tests=tests+1
end

do
    local PC,state,_,_,callbacks=setup(false,true)
    PC.db.fogOpacity=.7
    callbacks.SETTINGS_CHANGED("fogOpacity")
    equal(state.frames+state.providers+state.mapReads+state.dataReads+state.combatReads,0,"optional darkness setting does not activate disabled fog")
    PC.db.revealFog=true
    callbacks.SETTINGS_CHANGED("revealFog")
    equal(PC.Fog.textures[1].tint[1],1-.7,"first enable uses chosen darkness")
    tests=tests+1
end

do
    local PC=setup(true,true)
    local fog=PC.Fog
    fog.provider:RemoveAllData()
    equal(fog.activeCount,0,"clearing the provider hides its art")
    fog.provider:RefreshAllData()
    equal(fog.activeCount,4,"provider refresh restores the zone")
    fog.provider:OnHide()
    equal(fog.activeCount,0,"closing the map hides the fog layer")
    tests=tests+1
end
print("Fog: " .. tests .. " scenarios, " .. assertions .. " assertions passed")
