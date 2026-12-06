-- Native M-map integration: own children only, no native navigation or takeover.
local scenarios, assertions = 0, 0
local SECRET = {}
local function check(value, message)
    assertions = assertions + 1
    if not value then error(message or "assertion failed", 2) end
end
local function equal(actual, expected, message)
    check(actual == expected, (message or "mismatch") .. ": " .. tostring(actual) .. " ~= " .. tostring(expected))
end

local function setup(settings, options)
    options = options or {}
    local state = {combat=false, frames=0, opens=0, nativeMapWrites=0,
        nativeScriptReplacements=0, nativeShows=0, nativeHides=0, errors={}, mapID=213}
    state.currentID=not options.outside and "ragefire" or nil
    state.currentFloor=1
    local events, callbacks = {}, {}
    local methods = {}
    function methods:SetScript(name, fn)
        if self.native then state.nativeScriptReplacements = state.nativeScriptReplacements + 1 end
        self.scripts[name] = fn
    end
    function methods:GetScript(name) return self.scripts[name] end
    function methods:HookScript(name, fn)
        local old = self.scripts[name]
        self.scripts[name] = function(...) if old then old(...) end; fn(...) end
    end
    function methods:Show()
        local was = self.shown; self.shown = true
        if not was and self.scripts.OnShow then self.scripts.OnShow(self) end
    end
    function methods:Hide()
        local was = self.shown; self.shown = false
        if was and self.scripts.OnHide then self.scripts.OnHide(self) end
    end
    function methods:IsShown() return self.shown end
    function methods:SetShown(value) if value then self:Show() else self:Hide() end end
    function methods:SetParent(parent)
        check(not state.combat, "reparenting never happens during combat")
        self.parent = parent
    end
    function methods:GetParent() return self.parent end
    function methods:SetSize(width,height) self.width,self.height = width,height end
    function methods:GetWidth() return self.allPoints and self.allPoints:GetWidth() or self.width or 100 end
    function methods:GetHeight() return self.allPoints and self.allPoints:GetHeight() or self.height or 100 end
    function methods:SetPoint(...) self.points[#self.points+1] = {...} end
    function methods:GetPoint(index) return unpack(self.points[index or 1] or {}) end
    function methods:GetNumPoints() return #self.points end
    function methods:ClearAllPoints() self.points = {} end
    function methods:SetAllPoints(target) self.allPoints = target or self.parent end
    function methods:SetScale(scale) self.scale = scale end
    function methods:GetScale() return self.scale or 1 end
    function methods:SetFrameStrata(strata) self.strata = strata end
    function methods:GetFrameStrata() return self.strata or "HIGH" end
    function methods:SetFrameLevel(level) self.level = level end
    function methods:GetFrameLevel() return self.level or 1 end
    function methods:SetMovable(value) self.movable = value end
    function methods:IsMovable() return self.movable == true end
    function methods:SetText(text) self.text = text end
    function methods:CreateFontString()return self:CreateTexture()end
    function methods:SetScrollChild(child)self.scrollChild=child end
    function methods:SetVerticalScroll(value)self.verticalScroll=value end
    function methods:GetVerticalScroll()return self.verticalScroll or 0 end
    function methods:SetTexture(value)self.fileID=value end
    function methods:SetTexCoord(...)self.texcoord={...}end
    function methods:SetEnabled(enabled) self.enabled = enabled end
    function methods:IsForbidden() return self.forbidden == true end
    function methods:IsProtected() return self.protected == true end
    function methods:EnableMouse(enabled) self.mouse = enabled end
    function methods:SetHitRectInsets(...) self.hitInsets={...} end
    function methods:SetColorTexture(...) self.color = {...} end
    local make
    function methods:CreateTexture() state.lastTexture=make(self);return state.lastTexture end
    make = function(parent)
        return setmetatable({parent=parent, shown=false, scripts={}, points={}}, {__index=methods})
    end
    UIParent = make()
    UIParent:Show()
    CreateFrame = function(_, _, parent) state.frames=state.frames+1; return make(parent) end
    GetLocale = function() return "enUS" end
    GameTooltip = make()
    function GameTooltip:SetOwner(owner) self.owner = owner end
    function GameTooltip:AddLine(text) self.line = text end
    function GameTooltip:IsOwned(owner) return self.owner == owner end
    local native = make(UIParent)
    native:SetSize(850,600)
    native:SetScript("OnShow", function() state.nativeShows=state.nativeShows+1 end)
    native:SetScript("OnHide", function() state.nativeHides=state.nativeHides+1 end)
    native.native = true
    native.ScrollContainer = make(native)
    native.ScrollContainer:SetSize(800,560)
    native.ScrollContainer:Show()
    function native:GetMapID() return state.mapID end
    function native:SetMapID(id) state.mapID=id;state.nativeMapWrites=state.nativeMapWrites+1 end
    function native:Maximize()
        self.ScrollContainer:SetSize(1200,850)
        local fn=self.ScrollContainer:GetScript("OnSizeChanged");if fn then fn(self.ScrollContainer,1200,850) end
    end
    function native:Minimize()
        self.ScrollContainer:SetSize(800,560)
        local fn=self.ScrollContainer:GetScript("OnSizeChanged");if fn then fn(self.ScrollContainer,800,560) end
    end
    if options.late then WorldMapFrame=nil else WorldMapFrame=native end
    hooksecurefunc = function(target, name, callback)
        local old = target[name]
        target[name] = function(...)
            local result = {old(...)}
            callback(...)
            return unpack(result)
        end
    end
    local function forbidden() error("native binding/navigation/provider mutation is forbidden") end
    ToggleWorldMap,OpenWorldMap,SetBinding,SetOverrideBindingClick = forbidden,forbidden,forbidden,forbidden
    C_Map={SetUserWaypoint=forbidden,ClearUserWaypoint=forbidden,
        OpenWorldMap=function(id)
            state.mapRequests=(state.mapRequests or 0)+1
            state.requestedMap=id
            if id then state.mapID=id end
            WorldMapFrame=native
            native:Show()
        end}
    C_SuperTrack={SetSuperTrackedUserWaypoint=forbidden,SetSuperTrackedQuestID=forbidden}
    native.AddDataProvider,native.RemoveDataProvider,native.RemoveAllPinsByTemplate = forbidden,forbidden,forbidden
    local PC={db={enabled=true,enableDungeons=true,dungeonMapButton=true,enableMapTools=false},Util={}}
    for key,value in pairs(settings or {}) do PC.db[key]=value end
    function PC.Util.IsPublic(value) return value ~= SECRET end
    function PC.Util.IsNumber(value) return value~=SECRET and type(value)=="number" and value==value and value~=math.huge and value~=-math.huge end
    function PC.Util.Text(value, fallback) return value~=SECRET and type(value)=="string" and value or fallback or "" end
    if options.pinTop then
        function PC.Util.MapOverlayLevel(worldMap,offset)
            check(worldMap==native,"shared overlay helper reads only this native map's layering metadata")
            return math.max(worldMap:GetFrameLevel(),options.pinTop)+offset
        end
    end
    function PC:IsCombat() return state.combat end
    function PC:IsFeatureEnabled(key) return self.db.enabled~=false and (not key or self.db[key]~=false) end
    function PC:RegisterModule(name,module) self[name]=module end
    function PC:RegisterEvent(name,callback) events[name]=callback end
    function PC:RegisterCallback(name,callback) callbacks[name]=callback end
    function PC:ReportError(context,message) state.errors[#state.errors+1]={context,message} end
    PC.Dungeons={}
    local catalog={{id="ragefire",instanceID=389,floorIDs={213}},
        {id="deadmines",instanceID=36,floorIDs={291,292}}}
    function PC.Dungeons:Get(id) for _,dungeon in ipairs(catalog)do if dungeon.id==id then return dungeon end end end
    function PC.Dungeons:List() return catalog end
    function PC.Dungeons:GetCurrent() return state.currentID,state.currentFloor end
    PC.DungeonData={floors={[213]={nativeMapID=213},[291]={nativeMapID=291},[292]={nativeMapID=292}}}
    PC.DungeonPosition={GetNativePlacement=function(_,floorID)
        return state.verifiedNative and {mapID=floorID,geometryVerified=true} or nil
    end}
    PC.UI={SetTab=function(_,tab)state.uiTab=tab end}
    PC.Map={ApplySettings=function()
        state.worldToolbarShown=not (PC.DungeonMap and PC.DungeonMap:IsEmbedded())
        state.worldToolsRefreshes=(state.worldToolsRefreshes or 0)+1
    end}
    function PC:Open() state.uiOpens=(state.uiOpens or 0)+1 end
    function PC.Dungeons:Show(id)
        state.opens=state.opens+1
        state.openedID=id
        if options.openError then error("broken dungeon renderer") end
        if options.openFailure then return nil,"No dungeon data available" end
        if not self.frame then
            local frame=make(UIParent)
            self.frame=frame
            frame:SetSize(1000,700);frame:SetScale(1.2);frame:SetFrameStrata("DIALOG");frame:SetFrameLevel(8)
            frame:SetMovable(true)
            frame:SetPoint("TOPRIGHT",UIParent,"TOPRIGHT",-50,-20)
            self.dragStart=function()state.dragStarted=true end
            self.dragStop=function()state.dragStopped=true end
            frame:SetScript("OnDragStart",self.dragStart);frame:SetScript("OnDragStop",self.dragStop)
            frame:SetScript("OnHide",function()state.originalDungeonHide=true end)
        end
        self.frame:Show()
        return true
    end
    function PC.Dungeons:Open(id)
        return PC.DungeonMap:OpenDungeon(id or state.currentID or "ragefire")
    end
    function PC.Dungeons:SetEmbeddedLayout(enabled)
        state.compactCalls=(state.compactCalls or 0)+1
        self.embeddedLayout=enabled and true or nil
        self.frame:SetSize(enabled and 784 or 1000,enabled and 584 or 700)
    end
    function PC.Dungeons:SetEmbeddedViewport(width,height)
        state.fitCalls=(state.fitCalls or 0)+1
        self.frame:SetSize(width,height)
        state.viewportWidth,state.viewportHeight=width,height-36
        return true
    end
    assert(loadfile("PahnsCodex/Dungeons/DungeonMap.lua"))("PahnsCodex",PC)
    PC.DungeonMap:Initialize()
    return PC,state,native,events,callbacks
end

do
    local PC,state,native=setup()
    equal(state.opens,0,"initialization never opens a dungeon popup")
    equal(PC.Dungeons.frame,nil,"dungeon renderer remains lazy")
    equal(PC.DungeonMap.button,nil,"enabled integration creates no duplicate map-view button")
    equal(state.frames,0,"integration attachment is lazy and creates no eager frames")
    native:Show()
    equal(PC.DungeonMap.button,nil,"normal map keeps map-view access in the filter only")
    equal(state.frames,0,"opening normal map leaves the owned renderer lazy")
    equal(state.opens,0,"normal map opening never takes over the view")
    equal(state.nativeShows,1,"native OnShow still runs")
    equal(state.nativeScriptReplacements,0,"native scripts are only posthooked")
    equal(state.nativeMapWrites,0,"normal map selection is untouched")
    check(not PC.db.enableMapTools,"test runs with independent map-tools feature disabled")
    scenarios=scenarios+1
end

do
    local PC,state,native=setup()
    native:Show()
    check(PC.DungeonMap:ToggleView(),"map filter view action succeeds")
    check(PC.DungeonMap:IsEmbedded(),"explicit filter view action opens embedded dungeon view")
    check(state.worldToolbarShown==false,"successful embed refreshes and hides world-only controls")
    local frame=PC.Dungeons.frame
    equal(frame:GetParent(),PC.DungeonMap.overlay,"only owned dungeon frame is reparented")
    equal(frame:GetWidth(),800,"embedded view fills the actual native viewport width")
    equal(frame:GetHeight(),560,"embedded view fills the actual native viewport height")
    check(PC.Dungeons.embeddedLayout,"shared renderer receives compact layout request")
    check(frame:IsShown() and native:IsShown(),"owned view is hosted by already-open native map")
    equal(PC.DungeonMap.overlay.hitInsets[3],0,"owned overlay covers the entire native header instead of leaving artwork exposed")
    equal(PC.DungeonMap.background.allPoints,PC.DungeonMap.overlay,"original client backdrop covers the complete host including header")
    equal(PC.DungeonMap.background.fileID,"Interface\\EncounterJournal\\UI-EJ-JournalBG","backdrop uses available original client parchment")
    equal(PC.DungeonMap.background.color,nil,"header is never painted black")
    check(PC.DungeonMap.button and PC.DungeonMap.button:IsShown(),"hosted dungeon has one visible world-map return control")
    equal(PC.DungeonMap.button.text,"World map","return control names the world map")
    local anchor,parent,relative,x,y=PC.DungeonMap.button:GetPoint(1)
    equal(anchor,"BOTTOMRIGHT","return control sits at the lower-right")
    equal(parent,PC.DungeonMap.overlay,"return belongs only to the hosted dungeon surface")
    equal(x,-12,"return has a small right margin");equal(y,12,"return has a small bottom margin")
    check(PC.DungeonMap.button:GetFrameLevel()>frame:GetFrameLevel(),"return stays above hosted map content")
    equal(frame:GetScale(),1,"host uses native scale without shrinking an entire inner window")
    equal(frame:GetPoint(),"TOPLEFT","owned map aligns directly with the native canvas")
    equal(state.viewportHeight,524,"map body reserves only the native filter strip")
    check(not frame:IsMovable(),"embedded frame cannot be dragged over native controls")
    equal(frame:GetScript("OnDragStart"),nil,"only owned standalone drag handler suppressed")
    equal(state.nativeMapWrites,0,"embedding does not select a native map or navigate")
    PC.DungeonMap.button:GetScript("OnClick")()
    check(not PC.DungeonMap:IsEmbedded(),"lower-right return restores normal map access")
    check(not PC.DungeonMap.button:IsShown(),"world view has no dungeon launch button")
    local opens=state.opens
    PC.DungeonMap.button:GetScript("OnClick")()
    equal(state.opens,opens,"a stale hidden return click never launches a dungeon")
    check(state.worldToolbarShown==true,"detaching refreshes world controls after embedded state clears")
    check(not frame:IsShown() and not PC.DungeonMap.overlay:IsShown(),"return does not spawn standalone window")
    equal(frame:GetParent(),UIParent,"standalone parent restored")
    equal(frame:GetScale(),1.2,"standalone scale restored exactly")
    equal(frame:GetWidth(),1000,"standalone width restored")
    equal(frame:GetHeight(),700,"standalone height restored")
    check(not PC.Dungeons.embeddedLayout,"standalone layout is restored before hierarchy")
    equal(frame:GetFrameStrata(),"DIALOG","standalone strata restored")
    equal(frame:GetFrameLevel(),8,"standalone level restored")
    equal(frame:GetPoint(),"TOPRIGHT","standalone anchor restored")
    equal(frame:GetScript("OnDragStart"),PC.Dungeons.dragStart,"original own drag script restored")
    check(frame:IsMovable(),"standalone movement state restored")
    equal(state.nativeMapWrites,0,"return does not navigate native map")
    scenarios=scenarios+1
end

do
    local PC,state,native=setup()
    native:Show();PC.DungeonMap:Embed(native)
    local frame=PC.Dungeons.frame
    local scale=frame:GetScale()
    native:Maximize()
    equal(frame:GetWidth(),1200,"maximize expands actual map viewport instead of scaling nested chrome")
    equal(frame:GetHeight(),850,"maximized view fills native content height")
    equal(state.viewportHeight,814,"maximized map body preserves only native filter band")
    native:Minimize()
    equal(frame:GetScale(),scale,"native content retains scale one after minimize")
    equal(frame:GetWidth(),800,"minimize restores actual viewport width")
    equal(state.opens,1,"resizing does not reopen or reset dungeon selection")
    equal(state.compactCalls,1,"resizing preserves compact layout without toggling renderer")
    equal(state.nativeMapWrites,0,"resizing does not navigate")
    frame:Hide()
    check(not PC.DungeonMap:IsEmbedded(),"own close button restores normal map")
    check(not PC.DungeonMap.overlay:IsShown(),"no opaque empty overlay remains after own close")
    check(state.originalDungeonHide,"existing owned OnHide handler preserved")
    native:Show()
    equal(state.opens,1,"normal map show still never reopens dungeon view")
    scenarios=scenarios+1
end

do
    local PC,state,native=setup()
    native:Show();PC.DungeonMap:Embed(native)
    native:SetMapID(213)
    check(PC.DungeonMap:IsEmbedded(),"same native map refresh preserves explicit view")
    native:SetMapID(37)
    check(not PC.DungeonMap:IsEmbedded(),"browsing another native map restores native canvas")
    equal(state.mapID,37,"user-selected world map remains selected")
    equal(state.nativeMapWrites,2,"only user map changes occurred")
    PC.DungeonMap:Embed(native)
    native:Hide()
    check(not PC.DungeonMap:IsEmbedded(),"closing M hides and detaches owned view")
    equal(PC.Dungeons.frame:GetParent(),UIParent,"native close restores standalone hierarchy")
    native:Show()
    equal(state.opens,2,"reopening M does not auto-resume embedded view")
    equal(state.nativeHides,1,"native map hide remains intact")
    scenarios=scenarios+1
end

do
    for _,key in ipairs({"enabled","enableDungeons","dungeonMapButton"})do
        local PC,state,native,_,callbacks=setup({[key]=false})
        native:Show()
        equal(PC.DungeonMap.button,nil,"disabled startup creates no map addon button")
        equal(PC.DungeonMap:Embed(native),nil,"disabled access cannot open a view")
        equal(state.opens,0,"disabled map integration creates no dungeon frame")
        PC.db[key]=true;callbacks.SETTINGS_CHANGED()
        check(PC.DungeonMap:IsAvailable(),"reenabling makes explicit access available without popup")
        equal(PC.DungeonMap.button,nil,"reenabling leaves the map filter as the only view access")
        equal(state.opens,0,"reenabling never opens a dungeon")
        PC.DungeonMap:Embed(native)
        PC.db[key]=false;callbacks.SETTINGS_CHANGED()
        check(not PC.DungeonMap:IsEmbedded(),"switch off closes only owned view")
        check(native:IsShown(),"switch off preserves native world map")
        check(not PC.DungeonMap:IsAvailable(),"switch off rejects explicit integration access")
        check(not PC.DungeonMap.button:IsShown(),"disabled integration hides its lazy return control")
    end
    scenarios=scenarios+1
end

do
    local PC,state,native,events,callbacks=setup()
    native:Show();state.combat=true
    equal(PC.DungeonMap:Embed(native),nil,"combat cannot create/reparent dungeon view")
    equal(state.opens,0,"combat blocked before opening renderer")
    state.combat=false;PC.DungeonMap:Embed(native)
    local frame,parent=PC.Dungeons.frame,PC.DungeonMap.overlay
    state.combat=true
    events.PLAYER_REGEN_DISABLED()
    check(not PC.DungeonMap.button.enabled,"combat disables the hosted return control")
    equal(PC.DungeonMap:ToggleView(),nil,"combat rejects stale explicit access action")
    PC.db.dungeonMapButton=false;callbacks.SETTINGS_CHANGED()
    check(PC.DungeonMap.pendingDetach,"combat restoration is deferred")
    check(not PC.DungeonMap:IsEmbedded(),"hidden pending restoration is not an active view")
    equal(frame:GetParent(),parent,"no protected hierarchy mutation attempted in combat")
    check(not parent:IsShown(),"own overlay disappears immediately")
    state.combat=false;events.PLAYER_REGEN_ENABLED()
    equal(frame:GetParent(),UIParent,"regen restores original hierarchy")
    check(not frame:IsShown(),"regen does not open standalone view")
    equal(PC.DungeonMap.saved,nil,"pending restoration completed")
    scenarios=scenarios+1
end

do
    local PC,state,native,events=setup(nil,{late=true})
    equal(PC.DungeonMap.button,nil,"native map is never force-loaded")
    WorldMapFrame=native;events.ADDON_LOADED("ADDON_LOADED","Blizzard_WorldMap")
    native:Show();equal(PC.DungeonMap.worldMap,native,"late native map load attaches the host without a button")
    equal(state.opens,0,"late addon load creates no popup")
    PC.DungeonMap:Embed(native)
    PC.Dungeons:Open()
    check(PC.DungeonMap:IsEmbedded(),"public Open keeps using the shared native host")
    check(PC.Dungeons.frame:IsShown(),"public action retains its hosted renderer")
    equal(PC.Dungeons.frame:GetParent(),PC.DungeonMap.overlay,"public action never restores a separate visible window")
    equal(state.nativeMapWrites,0,"public action preserves selected native map")
    scenarios=scenarios+1
end

do
    local PC,state,native=setup(nil,{openFailure=true})
    native:Show()
    PC.DungeonMap:ToggleView()
    equal(PC.DungeonMap.lastError,"No dungeon data available","expected source failure remains available to the explicit caller")
    check(not PC.DungeonMap:IsEmbedding() and not PC.DungeonMap:IsEmbedded(),"failed opening releases embedding state")
    check(not PC.DungeonMap.overlay:IsShown(),"failed opening leaves native canvas accessible")
    equal(#state.errors,0,"ordinary unavailable-data failure avoids global errors")
    equal(state.nativeMapWrites,0,"failed opening preserves native map")
    local broken,brokenState,brokenNative=setup(nil,{openError=true})
    brokenNative:Show()
    equal(broken.DungeonMap:Embed(brokenNative),nil,"unexpected renderer failure remains recoverable")
    equal(#brokenState.errors,1,"unexpected programming error remains reportable")
    check(not broken.DungeonMap:IsEmbedding(),"unexpected renderer failure releases guard")
    scenarios=scenarios+1
end

do
    local PC,state,native=setup()
    native:Show();PC.Dungeons:Show("ragefire") -- Prepare the owned renderer restoration fixture.
    local frame=PC.Dungeons.frame
    frame:ClearAllPoints()
    frame:SetPoint("TOPLEFT",UIParent,"TOPLEFT",40,-50)
    frame:SetPoint("BOTTOMRIGHT",UIParent,"BOTTOMRIGHT",-60,70)
    frame:SetMovable(false)
    PC.DungeonMap:Embed(native)
    native:SetMapID(SECRET)
    check(not PC.DungeonMap:IsEmbedded(),"unknown native map change returns access without examining secret value")
    equal(frame:GetNumPoints(),2,"all original standalone anchors restored")
    local p1,r1,rp1,x1,y1=frame:GetPoint(1)
    local p2,r2,rp2,x2,y2=frame:GetPoint(2)
    equal(p1,"TOPLEFT","first original anchor retained");equal(r1,UIParent,"first relative frame retained")
    equal(rp1,"TOPLEFT","first relative anchor retained");equal(x1,40,"first x retained");equal(y1,-50,"first y retained")
    equal(p2,"BOTTOMRIGHT","second original anchor retained");equal(r2,UIParent,"second relative frame retained")
    equal(rp2,"BOTTOMRIGHT","second relative anchor retained");equal(x2,-60,"second x retained");equal(y2,70,"second y retained")
    check(not frame:IsMovable(),"original locked standalone state retained")
    equal(state.nativeMapWrites,1,"only user's native map-change call occurred")
    scenarios=scenarios+1
end

do
    local PC,state,native=setup()
    native.forbidden=true
    equal(PC.DungeonMap:Embed(native),nil,"forbidden native frame is not used as a host")
    equal(state.opens,0,"forbidden native frame never opens own renderer")
    equal(state.nativeMapWrites,0,"forbidden frame failure never navigates")
    scenarios=scenarios+1
end

do
    local PC,state,native=setup(nil,{outside=true})
    native:Show()
    PC.Dungeons.selectedID="ragefire" -- The old first/last selection is not context.
    equal(PC.DungeonMap:Embed(native),nil,"outside unverified native map cannot silently open the first dungeon")
    equal(state.opens,0,"context failure leaves renderer lazy")
    equal(PC.DungeonMap.overlay,nil,"context failure creates no opaque overlay")
    PC.DungeonMap:ToggleView()
    equal(state.uiOpens,nil,"contextless map action opens no separate main window")
    equal(state.uiTab,nil,"map selection does not open the Dungeon Guide")
    equal(state.opens,0,"opening the chooser never selects Ragefire on the user's behalf")
    check(PC.DungeonMap:IsEmbedded() and PC.DungeonMap.choosing,"selection stays within the map viewport")
    equal(state.nativeMapWrites,0,"opening selection does not navigate the world map")
    scenarios=scenarios+1
end

do
    local PC,state,native=setup(nil,{outside=true})
    native:Show()
    equal(PC.DungeonMap:OpenDungeon("unknown"),nil,"explicit map selection validates the catalog ID")
    equal(PC.DungeonMap:OpenDungeon(SECRET),nil,"unknown selection is not inspected as an ID")
    equal(state.opens,0,"invalid selection never opens a dungeon")
    check(PC.DungeonMap:OpenDungeon("deadmines"),"deliberately selected outdoor dungeon can be embedded")
    equal(state.openedID,"deadmines","explicit dungeon ID reaches the shared renderer")
    local saved=PC.DungeonMap.saved
    check(PC.DungeonMap:OpenDungeon("ragefire"),"another deliberate selection can update an existing owned view")
    equal(state.openedID,"ragefire","explicit switch displays the requested dungeon")
    check(PC.DungeonMap.saved==saved,"switching selections preserves original standalone restoration metadata")
    equal(state.compactCalls,1,"switching does not recapture compact layout as standalone")
    PC.DungeonMap:Detach()
    equal(PC.Dungeons.frame:GetParent(),UIParent,"explicit selection still restores standalone parent")
    equal(PC.Dungeons.frame:GetWidth(),1000,"explicit switch restores original standalone size")
    equal(state.nativeMapWrites,0,"explicit selection changes only owned content")
    scenarios=scenarios+1
end

do
    local PC,state,native=setup()
    state.currentID,state.currentFloor="deadmines",2
    local render=PC.Dungeons.Show
    function PC.Dungeons:Show(id,floorIndex,manual)
        local ok,reason=render(self,id)
        state.openedFloor,state.manualSelection=floorIndex,manual
        return ok,reason
    end
    native:Show()
    check(PC.DungeonMap:Embed(native),"confirmed current instance is valid context")
    equal(state.openedID,"deadmines","actual instance overrides a stale default selection")
    equal(state.openedFloor,2,"current instance preserves its identified floor")
    check(state.manualSelection==false,"current-instance action can continue optional floor following")
    check(PC.DungeonMap:OpenDungeon("ragefire"),"explicit browsing is available even inside another instance")
    check(state.manualSelection==true,"explicit selection suspends following instead of immediately reverting to current instance")
    equal(state.nativeMapWrites,0,"current context never changes native map selection")
    scenarios=scenarios+1
end

do
    local PC,state,native=setup(nil,{outside=true})
    native:Show()
    state.mapID,state.verifiedNative=292,true
    local render=PC.Dungeons.Show
    function PC.Dungeons:Show(id,floorIndex,manual)
        local ok,reason=render(self,id)
        state.openedFloor=floorIndex
        return ok,reason
    end
    check(PC.DungeonMap:Embed(native),"viewed native map is usable after independent geometry validation")
    equal(state.openedID,"deadmines","validated native map resolves its actual dungeon")
    equal(state.openedFloor,2,"validated native map resolves its matching floor")
    PC.DungeonMap:Detach()
    state.verifiedNative=false
    equal(PC.DungeonMap:Embed(native),nil,"removing native geometry proof removes automatic native context")
    equal(state.opens,1,"bare Retail candidate ID cannot reopen the renderer")
    equal(state.nativeMapWrites,0,"static native-context validation never navigates")
    scenarios=scenarios+1
end

do
    local PC,state,native=setup(nil,{outside=true})
    native:Show()
    for _,key in ipairs({"enabled","enableDungeons","dungeonMapButton"})do
        PC.db[key]=false
        equal(PC.DungeonMap:OpenDungeon("deadmines"),nil,"explicit selected dungeon honors "..key)
        equal(PC.DungeonMap:OpenChooser(),nil,"chooser honors "..key)
        PC.DungeonMap:ToggleView()
        PC.db[key]=true
    end
    state.combat=true
    equal(PC.DungeonMap:OpenDungeon("deadmines"),nil,"combat blocks explicit hierarchy changes")
    equal(PC.DungeonMap:OpenChooser(),nil,"combat blocks creating a chooser")
    PC.DungeonMap:ToggleView()
    equal(state.opens,0,"disabled or combat actions never open a renderer")
    equal(state.uiOpens,nil,"disabled or combat actions never pop up selection")
    equal(state.nativeMapWrites,0,"disabled or combat context handling leaves native map alone")
    scenarios=scenarios+1
end

do
    local PC,state,native=setup(nil,{outside=true})
    native:Show()
    local chooser=CreateFrame("Frame",nil,UIParent)
    PC.UI.frame=chooser
    function PC:Open()
        state.uiOpens=(state.uiOpens or 0)+1
        chooser:SetShown(not chooser:IsShown())
    end
    chooser:Show()
    PC.DungeonMap:ToggleView()
    check(not chooser:IsShown(),"map selection closes a previously visible own main window")
    equal(state.uiOpens,nil,"map selection never calls the main-window toggle")
    equal(state.uiTab,nil,"map selection opens no separate guide tab")
    chooser:Hide()
    PC.DungeonMap:ToggleView();PC.DungeonMap:ToggleView()
    check(not chooser:IsShown(),"reopening map selection keeps the main window hidden")
    equal(state.uiOpens,nil,"inline chooser does not create or reopen another window")
    equal(state.opens,0,"opening existing chooser still does not select an unrelated dungeon")
    scenarios=scenarios+1
end

do
    local PC,state,native=setup(nil,{pinTop=2090})
    native:Show()
    equal(PC.DungeonMap.button,nil,"high native pin levels do not create a separate switch")
    check(PC.DungeonMap:Embed(native),"native high pin levels do not prevent embedding")
    check(PC.DungeonMap.overlay:GetFrameLevel()>2090,"owned opaque map overlay covers native pins without changing them")
    check(PC.Dungeons.frame:GetFrameLevel()>PC.DungeonMap.overlay:GetFrameLevel(),"owned dungeon content remains above its opaque background")
    check(PC.DungeonMap.button:IsShown(),"full opaque map also has the requested lower-right return")
    check(PC.DungeonMap.button:GetFrameLevel()>PC.Dungeons.frame:GetFrameLevel(),"return control stays above high-level dungeon content")
    check(PC.DungeonMap:ToggleView(),"filter action can restore the native map above a high pin stack")
    check(not PC.DungeonMap:IsEmbedded(),"explicit return clears the hosted view")
    equal(state.nativeMapWrites,0,"layering never navigates native maps")
    equal(state.nativeScriptReplacements,0,"layering never replaces native scripts")
    scenarios=scenarios+1
end

do
    local PC,state,native=setup(nil,{outside=true})
    native:Show()
    assert(PC.DungeonMap:ToggleView())
    local host=PC.DungeonMap
    check(host.selector:IsShown() and host.selector:GetParent()==host.overlay,"map selector is inside the existing viewport")
    equal(state.uiOpens,nil,"map selector creates no main or Guide window")
    host.selectorScroll:SetVerticalScroll(128)
    host.choiceButtons[2].scripts.OnClick(host.choiceButtons[2])
    equal(state.openedID,"deadmines","a deliberate inline selection opens exactly that dungeon")
    check(host.backButton:IsShown(),"a map opened from the list has a visible back button")
    equal(host.backButton.text,"Back to dungeon list","back button identifies the previous menu")
    host.backButton.scripts.OnClick(host.backButton)
    check(host.choosing and host.selector:IsShown(),"back returns to the preceding inline dungeon menu")
    equal(host.selectorScroll:GetVerticalScroll(),128,"back restores the preceding menu's scroll position")
    check(not host.backButton:IsShown(),"chooser has no recursive back button")
    host.choiceButtons[2].scripts.OnClick(host.choiceButtons[2])
    check(host:IsEmbedded() and not host.choosing,"selection becomes the existing embedded renderer")
    check(not host.selector:IsShown(),"map replaces its selector cleanly")
    host:ToggleView()
    check(not host.overlay:IsShown() and native:IsShown(),"return restores the same world-map window")
    equal(host.backTarget,nil,"world-map return clears the old menu return context")
    scenarios=scenarios+1
end

-- Explicit Guide requests load the one native map without a popup fallback.
do
    local PC,state,native,events=setup(nil,{late=true,outside=true})
    PC.Dungeons:Get("deadmines").entrances={{mapID=1436}}
    C_Map.OpenWorldMap=function(id)state.requestedMap=id;state.mapRequests=(state.mapRequests or 0)+1 end
    local target={dungeonID="deadmines",boss={id="selected"}}
    check(PC.DungeonMap:OpenDungeon("deadmines",target),"delayed native open accepts the selected dungeon")
    equal(state.requestedMap,1436,"native request uses the existing entrance zone, not a guessed dungeon map ID")
    equal(state.opens,0,"pending load never opens an independent renderer")
    WorldMapFrame=native;events.ADDON_LOADED("ADDON_LOADED","Blizzard_WorldMap")
    native:Show()
    equal(state.opens,0,"temporary player map on OnShow does not consume the request")
    state.mapID=1436;PC.DungeonMap:OnNativeMapChanged()
    equal(state.openedID,"deadmines","final native map state opens exactly the requested dungeon")
    check(PC.DungeonMap:IsEmbedded(),"loaded dungeon uses the ordinary world-map host")
    equal(PC.DungeonMap.pendingOpen,nil,"successful handoff consumes its pending selection")
    equal(PC.DungeonMap.backTarget,target,"delayed world-map load retains the preceding Guide view")
    check(PC.DungeonMap.backButton:IsShown(),"Back appears after delayed loading")
    events.WORLD_MAP_OPEN();PC.DungeonMap:OnNativeMapChanged()
    equal(state.opens,1,"later map events cannot reopen the consumed request")
    equal(state.nativeMapWrites,0,"opening never calls the insecure native map setter")
    equal(state.nativeScriptReplacements,0,"native scripts remain posthooked only")
    scenarios=scenarios+1
end

do
    local PC,state,native,events=setup(nil,{outside=true})
    C_Map.OpenWorldMap=function()end
    check(PC.DungeonMap:OpenDungeon("ragefire"),"first pending map action accepted")
    check(PC.DungeonMap:OpenDungeon("deadmines"),"new selected dungeon replaces the earlier request")
    native:Show()
    equal(state.openedID,"deadmines","newest pending dungeon wins")
    equal(state.opens,1,"only one renderer is opened")
    native:Hide()
    check(not PC.DungeonMap:IsEmbedded(),"closing the map releases its dungeon view")
    check(not PC.Dungeons.frame:IsShown(),"closing map does not reveal the former separate window")
    C_Map.OpenWorldMap=function()end
    check(PC.DungeonMap:OpenDungeon("ragefire"),"another pending request accepted")
    PC.DungeonMap:HideForWindow()
    native:Show();events.WORLD_MAP_OPEN()
    equal(state.opens,1,"returning to the main window cancels an unfulfilled request")
    equal(PC.DungeonMap.pendingOpen,nil,"canceled request stays canceled")
    scenarios=scenarios+1
end

do
    local PC,state,native,events=setup(nil,{outside=true})
    C_Map.OpenWorldMap=function()end
    check(PC.DungeonMap:OpenDungeon("deadmines"),"pending request before combat accepted")
    state.combat=true;native:Show();events.WORLD_MAP_OPEN()
    equal(state.opens,0,"async native visibility never changes owned hierarchy in combat")
    native:Hide()
    state.combat=false;events.PLAYER_REGEN_ENABLED();native:Show()
    equal(state.opens,0,"closing while waiting cancels the later combat-end opening")
    C_Map.OpenWorldMap=function()error("native request unavailable")end
    equal(PC.DungeonMap:OpenDungeon("ragefire"),true,"an already visible ordinary map requires no opening request")
    native:Hide()
    equal(PC.DungeonMap:OpenDungeon("ragefire"),nil,"failed native request does not report a separate fallback as success")
    equal(PC.DungeonMap.pendingOpen,nil,"failed native request clears pending selection")
    check(not PC.Dungeons.frame:IsShown(),"failed request leaves no separate visible map")
    scenarios=scenarios+1
end

print(string.format("DungeonMap: %d scenarios, %d assertions passed",scenarios,assertions))
