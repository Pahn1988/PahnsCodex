-- End-to-end addon lifecycle and user workflows against public API stubs.
-- Does not replace an actual WoW client or a taint/visual test.
local scenarios, assertions = 0, 0
local function check(value, message)
    assertions = assertions + 1
    if not value then error(message or "assertion failed", 2) end
end
local function equal(actual, expected, message)
    check(actual == expected, (message or "mismatch") .. ": " .. tostring(actual) .. " ~= " .. tostring(expected))
end

local FIRST, SECOND, THIRD = 2000001, 2000002, 2000003
local SECRET = {}
local function setup(saved,playerClass,clientLocale,playerGUID)
    local state = {combat = false, inside = false, guid = playerGUID or "Player-1-Test", nativePoint = nil,
        selectedQuest = 700, userTracking = false, calls = 0, chat = 0, timers = {}, errors = {}, mapID = 37,
        recipeInfo = {}, profession = 171, locationReads = 0, worldPositionReads=0, nativePlayerDraws = 0, frames = 0, forbiddenCalls = 0,
        spellInfo = {}, spellKnown = {}, tooltipLines = {}, playerLevel = 25}
    state.classToken=playerClass and playerClass.token or "MAGE"
    state.classID=playerClass and playerClass.id or 8
    local Methods = {}
    function Methods:SetScript(event, callback) self.scripts[event] = callback end
    function Methods:GetScript(event) return self.scripts[event] end
    function Methods:HookScript(event, callback)
        local old = self.scripts[event]
        self.scripts[event] = function(...) if old then old(...) end; callback(...) end
    end
    function Methods:RegisterEvent(event) self.events[event] = true end
    function Methods:SetText(text) self.text = tostring(text or "") end
    function Methods:GetText() return self.text or "" end
    function Methods:GetUnboundedStringWidthForText(text)
        -- Inline textures take up their rendered width, independent of path length.
        local pixels=0
        local plain=text:gsub("|T[^:]-:%d+:(%d+).-|t",function(width)
            pixels=pixels+(width=="0" and 18 or tonumber(width));return ""
        end)
        return #plain*5.5+pixels
    end
    function Methods:GetUnboundedStringWidth() return self:GetUnboundedStringWidthForText(self:GetText()) end
    function Methods:SetNonSpaceWrap(wrap) self.nonSpaceWrap = wrap end
    function Methods:GetStringHeight()
        local text=self.text or ""
        if text=="" then return 0 end
        if self.nonSpaceWrap and self.width then return 10*math.ceil(self:GetUnboundedStringWidth()/self.width) end
        local _,lines=text:gsub("\n","")
        return (lines+1)*18
    end
    function Methods:SetValue(value) self.value = value; if self.scripts.OnValueChanged then self.scripts.OnValueChanged(self, value) end end
    function Methods:GetValue() return self.value end
    function Methods:SetChecked(value) self.checked = value end
    function Methods:GetChecked() return self.checked end
    function Methods:SetEnabled(value) self.enabled = value end
    function Methods:IsEnabled() return self.enabled ~= false end
    function Methods:SetSize(w,h) self.width,self.height = w,h end
    function Methods:SetWidth(w) self.width = w end
    function Methods:SetHeight(h) self.height = h end
    function Methods:GetWidth() return self.width or 650 end
    function Methods:GetHeight() return self.height or 560 end
    function Methods:SetPoint(...) self.point = {...} end
    function Methods:GetPoint() return unpack(self.point or {"CENTER",UIParent,"CENTER",0,0}) end
    function Methods:GetNumPoints() return 1 end
    function Methods:SetParent(parent) self.parent=parent end
    function Methods:GetParent() return self.parent end
    function Methods:GetSize()return self:GetWidth(),self:GetHeight()end
    function Methods:ClearAllPoints() self.point = nil end
    function Methods:Show() local old=self.shown;self.shown=true;if not old and self.scripts.OnShow then self.scripts.OnShow(self) end end
    function Methods:Hide() local old=self.shown;self.shown=false;if old and self.scripts.OnHide then self.scripts.OnHide(self) end end
    function Methods:SetShown(value) if value then self:Show() else self:Hide() end end
    function Methods:IsShown() return self.shown end
    function Methods:SetScrollChild(child) self.scrollChild = child end
    function Methods:SetVerticalScroll(value) self.scroll = value;if self.scripts.OnVerticalScroll then self.scripts.OnVerticalScroll(self,value) end end
    function Methods:GetVerticalScroll() return self.scroll or 0 end
    function Methods:SetHorizontalScroll(value) self.horizontalScroll = value end
    function Methods:GetHorizontalScroll() return self.horizontalScroll or 0 end
    function Methods:SetButtonState(value)self.buttonState=value end
    function Methods:SetAlpha(value)self.alpha=value end
    function Methods:GetAlpha()return self.alpha or 1 end
    function Methods:SetScale(value) self.scale = value end
    function Methods:GetScale() return self.scale or 1 end
    function Methods:GetEffectiveScale() return self.scale or 1 end
    function Methods:SetFrameLevel(level) self.level=level end
    function Methods:GetFrameLevel() return self.level or 1 end
    function Methods:SetFrameStrata(value)self.strata=value end
    function Methods:GetFrameStrata()return self.strata or "MEDIUM"end
    function Methods:SetRotation(value)self.rotation=value end
    function Methods:SetAllPoints(relative)self.allPoints=relative end
    function Methods:SetTexture(value)self.texture=value end
    function Methods:SetTexCoord(...)self.uv={...} end
    function Methods:IsForbidden() return false end
    function Methods:Disable() self.enabled=false end
    function Methods:Enable() self.enabled=true end
    function Methods:IsMovable() return self.movable end
    function Methods:SetMovable(value) self.movable = value end
    function Methods:CreateFontString() local child=self.make();child.parent=self;return child end
    function Methods:CreateTexture() local child=self.make();child.parent=self;return child end
    function Methods:CreateLine() local child=self.make();child.parent=self;return child end
    function Methods:SetUiMapID(id) self.uiMapID=id end
    function Methods:ClearUnits() end
    function Methods:AddUnit(unit) equal(unit,"player","native dungeon renderer only draws own player");state.nativePlayerDraws=state.nativePlayerDraws+1 end
    function Methods:FinalizeUnits() end
    function Methods:GetName() return self.name end
    for _, name in ipairs({"SetAutoFocus","SetMaxLetters","ClearFocus","SetFocus","SetJustifyH","SetWordWrap",
        "SetColorTexture","SetHighlightTexture","SetTextColor","SetClampedToScreen",
        "EnableMouse","RegisterForDrag","StartMoving","StopMovingOrSizing","SetMinMaxValues","SetValueStep",
        "SetObeyStepOnDrag","SetMultiLine","SetFontObject","HighlightText","SetBackdrop","SetBackdropColor",
        "SetVertexColor","SetBlendMode","RegisterForClicks","EnableMouseWheel","SetJustifyV","SetDrawLayer",
        "SetThickness","SetStartPoint","SetEndPoint","SetClipsChildren","SetShadowColor","SetShadowOffset"}) do
        Methods[name] = function() end
    end
    function Methods:SetHitRectInsets(...) self.hitInsets={...} end
    local function make()
        state.frames=state.frames+1
        local frame = setmetatable({scripts={},events={},shown=true}, {__index=Methods})
        frame.make = make
        return frame
    end
    CreateFrame = function(kind, name, parent, template)
        local frame=make();frame.name=name;frame.kind=kind;frame.parent=parent
        if template == "PahnsCodexMapPinTemplate" then
            frame.Icon=make();frame.Count=make();frame.Selected=make()
            frame.SetPassThroughButtons=function()error("no shared passthrough processing")end
        end
        if template == "BasicFrameTemplateWithInset" then frame.TitleText=make() end
        if template == "OptionsSliderTemplate" then
            frame.Low=make();frame.High=make()
            frame.thumb=make();frame.thumb:Hide()
            frame.GetThumbTexture=function(self)return self.thumb end
            frame.SetMinMaxValues=function(self,lo,hi)
                self.lo,self.hi,self.value=lo,hi,math.max(lo,0)
            end
            frame:SetHitRectInsets(0,0,-10,-10)
        end
        if name then _G[name]=frame end
        return frame
    end
    UIParent = make()
    Minimap = make();Minimap:SetSize(140,140)
    UISpecialFrames = {}
    SlashCmdList = {}
    ChatFontNormal = {}
    GameTooltip = make()
    GameTooltip.SetOwner = function() state.tooltipLines={} end
    GameTooltip.AddLine = function(_,line) state.tooltipLines[#state.tooltipLines+1]=line end
    GameTooltip.IsOwned = function() return false end
    InCombatLockdown = function() return state.combat end
    IsInInstance = function() return state.inside, state.inside and "party" or "none" end
    UnitGUID = function(unit)
        if unit=="player"then return state.guid elseif unit=="npc"and state.trainerNPCID then return "Creature-0-1-0-1-"..state.trainerNPCID.."-000001" end
    end
    UnitName = function(unit) return unit=="npc"and "Native trainer"or "Player" end
    UnitClass = function() return "Klasse",state.classToken,state.classID end
    UnitRace = function() return "Mensch","Human",1 end
    UnitLevel = function() return state.playerLevel end
    UnitFactionGroup = function() return "Alliance" end
    UnitExists = function() return false end
    UnitIsFriend = function() return false end
    GetLocale = function()
        state.localeReads = (state.localeReads or 0) + 1
        return clientLocale or "enUS"
    end
    GetBuildInfo = function() return "1.60.1", "test", "2026-11-27", 16001 end
    issecretvalue = function(value) return value == SECRET end
    geterrorhandler = function() return function(err) state.errors[#state.errors + 1] = err end end
    DEFAULT_CHAT_FRAME = {IsVisible=function() return true end, AddMessage=function() state.chat=state.chat+1 end}
    SELECTED_CHAT_FRAME = DEFAULT_CHAT_FRAME
    C_Timer = {After=function(_, callback) state.timers[#state.timers+1]=callback end}
    CreateVector2D = function(x,y) return {GetXY=function() return x,y end} end
    C_Map = {
        GetMapInfo=function(id) return {mapID=id,name="Zone " .. id,mapType=3} end,
        GetMapDisplayInfo=function() return false end,
        GetBestMapForUnit=function() return state.mapID end,
        GetPlayerMapPosition=function(mapID)
            state.locationReads=state.locationReads+1
            check(not state.inside or state.allowDungeonPositionReads,"only explicit dungeon controller tests may read ordinary public instance coordinates")
            local point=state.mapPosition
            if point==SECRET then return SECRET end
            if point then return point.mapID==mapID and CreateVector2D(point.x,point.y)or nil end
            return CreateVector2D(.25,.5)
        end,
        GetWorldPosFromMapPos=function(mapID,point)
            local floor=state.floorData and state.floorData[mapID]
            local bounds=state.nativeBounds and state.nativeBounds[mapID]or state.instanceID and floor and floor.world
            if bounds then
                local x,y=point:GetXY()
                return state.instanceID,CreateVector2D(bounds[3]-y*(bounds[3]-bounds[1]),bounds[4]-x*(bounds[4]-bounds[2]))
            end
            -- The public API returns yard coordinates, not normalized map
            -- fractions; otherwise every point appears less than a yard away.
            local x,y=point:GetXY()
            return 1,CreateVector2D((.5-y)*1000,(.5-x)*1000)
        end,
        GetMapWorldSize=function() return 1000,1000 end,
        GetAreaInfo=function(id) return "Gebiet "..id end,
        CanSetUserWaypointOnMap=function() return true end,
        GetUserWaypoint=function() return state.nativePoint end,
        SetUserWaypoint=function(point) state.calls=state.calls+1;state.nativePoint=point end,
        ClearUserWaypoint=function() state.calls=state.calls+1;state.nativePoint=nil end,
    }
    C_SuperTrack = {
        SetSuperTrackedUserWaypoint=function(value) state.calls=state.calls+1;state.userTracking=value end,
        IsSuperTrackingUserWaypoint=function() return state.userTracking end,
        SetSuperTrackedQuestID=function(id) state.calls=state.calls+1;state.selectedQuest=id;state.userTracking=false end,
        GetSuperTrackedQuestID=function() return state.selectedQuest end,
    }
    local questRows = {{questID=FIRST,title="Erste Quest",level=10,isHeader=false,isHidden=false},
        {questID=SECOND,title="Zweite Quest",level=11,isHeader=false,isHidden=false},
        {questID=THIRD,title="Ferne Quest",level=12,isHeader=false,isHidden=false}}
    C_QuestLog = {
        GetNumQuestLogEntries=function() return #questRows end,
        GetInfo=function(index) return questRows[index] end,
        IsComplete=function(id) return id==SECOND end,
        GetQuestObjectives=function(id) return {{text="Ziel "..id}} end,
        GetQuestWatchType=function(id) return id==FIRST and 1 or nil end,
        GetNextWaypoint=function(id) return id==THIRD and 47 or 37,id==FIRST and .4 or .7,.6 end,
        AddQuestWatch=function() return true end,
        RemoveQuestWatch=function() end,
        SetSelectedQuest=function(id) state.detailsQuest=id end,
    }
    C_Item,C_Trainer,C_MerchantFrame,C_TooltipInfo,TooltipDataProcessor=nil,nil,nil,nil,nil
    GetNumTrainerServices,GetTrainerServiceInfo,GetTrainerServiceSkillReq,GetTrainerServiceSkillLine,GetTrainerServiceCost=nil,nil,nil,nil,nil
    C_SkillInfo={GetSkillLineInfoByID=function(id) if id==171 then return {skillID=id,rank=75,name="Alchemie"} end end}
    C_TradeSkillUI={GetBaseProfessionInfo=function() return {professionID=state.profession,skillLevel=75,professionName="Alchemie"} end,
        IsTradeSkillLinked=function() return false end,IsTradeSkillGuild=function() return false end,
        IsNPCCrafting=function() return false end,
        GetRecipeInfo=function(id) return state.recipeInfo[id] end}
    C_SpellBook,Enum,C_Spell=nil,nil,nil
    C_Minimap={GetViewRadius=function() return 200 end,IsRotateMinimapIgnored=function() return false end}
    C_CVar={GetCVarBool=function() return false end}
    C_NamePlate=nil
    GetPlayerFacing=function() return 0 end
    UnitPosition=function()
        state.worldPositionReads=state.worldPositionReads+1
        local point=state.worldPosition
        if point==SECRET then return SECRET,SECRET,SECRET,SECRET end
        if point then return point.north,point.west,point.z or 0,point.instanceID end
    end
    GetSubZoneText=function()return state.subZone or ""end
    GetZoneText=function()return state.zone or ""end
    GetRealZoneText=function()return state.realZone or ""end
    GetInstanceInfo=function() return "Test",state.inside and "party"or "none",0,"",0,0,false,state.instanceID or 0 end
    GetProfessions,GetProfessionInfo=nil,nil
    WorldMapFrame,MapCanvasPinMixin,MapCanvasDataProviderMixin,InputUtil,EventRegistry=nil,nil,nil,nil,nil
    local function forbidden() state.forbiddenCalls=state.forbiddenCalls+1;error("forbidden automated/global action") end
    SetCVar,SendChatMessage,BuyTrainerService,BuyMerchantItem,RunMacroText=forbidden,forbidden,forbidden,forbidden,forbidden
    C_ChatInfo={SendAddonMessage=forbidden}
    C_CVar.SetCVar=forbidden
    for _,method in ipairs({"SetShowLearned","SetShowUnlearned","SetRecipeSourceTypeFilter","SetOnlyShowMakeableRecipes",
        "SetOnlyShowSkillUpRecipes","SetRecipeItemNameFilter","CraftRecipe"})do C_TradeSkillUI[method]=forbidden end
    C_QuestLog.SetAbandonQuest,C_QuestLog.AbandonQuest=forbidden,forbidden
    local PC={}
    ToggleWorldMap=function() state.mapOpened=true end
    OpenWorldMap=function(mapID)
        state.mapOpened=mapID
        -- Opening the map supplies its public canvas/provider contract. Keep
        -- the real PahnsCodex provider so explicit UI previews render real pins.
        if PC.Map and not PC.Map.provider then
            MapCanvasDataProviderMixin={
                OnAdded=function(self,canvas)self.owningMap=canvas end,
                GetMap=function(self)return self.owningMap end,
            }
            CreateFromMixins=function(...)
                local result={}
                for index=1,select("#",...)do for key,value in pairs(select(index,...))do result[key]=value end end
                return result
            end
            local canvas={mapID=mapID,acquisitions={}}
            function canvas:GetMapID()return self.mapID end
            function canvas:GetCanvas()return self end
            function canvas:RemoveAllPinsByTemplate()error("no native pool removals")end
            function canvas:AcquirePin()error("no native pool acquisitions")end
            local draw,release=PC.Map.RenderPins,PC.Map.ReleasePins
            function PC.Map:ReleasePins()
                release(self)
                self.provider:GetMap().acquisitions={}
            end
            function PC.Map:RenderPins(map,pins,occupied)
                draw(self,map,pins,occupied)
                for i,record in ipairs(pins)do
                    local button=self.buttons[i]
                    check(button and button.record==record and button:IsShown(),"visible private button")
                    map.acquisitions[i]=record
                end
            end
            canvas.ScrollContainer={HasZoomLevels=function()return true end,GetScaleForMinZoom=function()return 1 end}
            PC.Map.provider=PC.Map:CreateProvider();PC.Map.provider:OnAdded(canvas)
            state.mapCanvas=canvas
        elseif state.mapCanvas then
            state.mapCanvas.mapID=mapID
            PC.Map.provider:OnMapChanged()
        end
        if PC.DungeonMap and PC.DungeonMap.pendingOpen then
            -- Model the native API loading and showing its normal world map.
            if not WorldMapFrame then
                local native=CreateFrame("Frame","WorldMapFrame",UIParent)
                native:SetSize(1024,768);native:SetFrameLevel(10);native:SetFrameStrata("MEDIUM")
                native.ScrollContainer=CreateFrame("Frame",nil,native);native.ScrollContainer:SetSize(900,600)
                function native:GetMapID()return state.mapOpened end
                WorldMapFrame=native
            end
            WorldMapFrame:Show()
        end
    end
    PahnsCodexDB=saved
    local manifest = assert(io.open("PahnsCodex/PahnsCodex.toc","r"))
    for line in manifest:lines() do
        local path=line:match("^%s*(.-)%s*$"):gsub("\\","/")
        if path:match("%.lua$") then assert(loadfile("PahnsCodex/"..path))("PahnsCodex",PC) end
    end
    manifest:close()
    state.floorData=PC.DungeonData and PC.DungeonData.floors
    local function event(name,...)
        PC.eventFrame.scripts.OnEvent(PC.eventFrame,name,...)
    end
    local function flush()
        local rounds=0
        while #state.timers>0 do
            local timers=state.timers;state.timers={}
            for _,callback in ipairs(timers) do callback() end
            rounds=rounds+1;check(rounds<20,"bounded refresh callbacks")
        end
        equal(state.forbiddenCalls,0,"all workflows avoid automated actions and global filter changes")
    end
    event("PLAYER_LOGIN")
    flush()
    return PC,state,event,flush
end
do
    local PC,state,event,flush=setup()
    local calls=state.calls
    check(PC.Quests:Select(THIRD),"explicitly select accepted quest in another zone")
    equal(#PC.Quests:GetEntries(47),1,"selected foreign-zone quest visible")
    equal(#PC.Quests:GetEntries(37),2,"current-zone active quests remain simultaneous")
    equal(state.calls,calls,"cross-zone selection does not start navigation")
    PC:SetSetting("questDisplayMode","watched");flush()
    equal(#PC.Quests:GetEntries(37),1,"watched mode filters passive current-zone quests")
    equal(#PC.Quests:GetEntries(47),0,"watched mode also excludes the untracked explicit selection")
    PC:SetSetting("quietView",true);flush()
    check(PC.Minimap.driver and not PC.Minimap.driver:IsShown(),"quiet browsing hides minimap overlay")
    equal(PC.Quests:GetActive().id,THIRD,"quiet browsing retains quest selection")
    PC:SetSetting("quietView",false);PC:SetSetting("questDisplayMode","selected");flush()
    equal(#PC.Quests:GetEntries(37),0,"selection-only mode hides other accepted quests")
    local chosen=PC.Quests:GetEntries(47)[1]
    check(PC.Quests:Navigate(THIRD,chosen),"clicking exact quest point uses transient navigation")
    equal(PC.Waypoints:GetActive().questID,THIRD,"transient target retains quest identity")
    equal(PC.Waypoints:GetActive().mapID,47,"transient target retains exact map")
    equal(#PC.Waypoints:List(),0,"quest navigation does not populate saved route")
    PC.Quests:ClearSelection();flush()
    equal(#PC.Quests:GetEntries(47),0,"clearing selection hides foreign-zone quest")
    equal(PC.Waypoints:GetActive().questID,THIRD,"selection and navigation stay independent")
    state.nativePoint={uiMapID=37,position=CreateVector2D(.1,.2)};state.userTracking=true
    event("USER_WAYPOINT_UPDATED");flush()
    equal(PC.Waypoints:GetActive(),nil,"external tracking releases quest destination ownership")
    equal(#state.errors,0,"cross-zone workflow stays error-free")
    scenarios=scenarios+1
end

do
    local PC,state=setup()
    equal(#PC.errors,0,"all modules initialize through real core")
    equal(state.calls,0,"login preserves existing tracking")
    equal(state.chat,0,"login is silent")
    equal(PC.db.questDisplayMode,"active","active quest mode default")
    equal(PC.db.recipeDisplayMode,"missing","default hides only recipes positively known by this character")
    equal(PC.db.showSources,true,"zone recipe sources are enabled by default")
    check(PC.db.revealFog,"unexplored geography is visible by default")
    check(PC.db.showMinimapButton,"minimap button is enabled by default")
    equal(PC.db.minimapButtonAngle,225,"minimap launcher has a finite initial position")
    check(PC.db.trainerClassBackground,"class backgrounds are enabled by default")
    check(PC.db.windowBackgrounds,"neutral window scenes are optional and start enabled")
    equal(PC.db.windowBackgroundBrightness,1,"neutral scenes keep original colors")
    equal(PC.db.backgroundSaturation,1,"image opacity controls the default prominence")
    equal(PC.db.backgroundOpacity,.25,"all image tabs have actual reduced opacity")
    equal(PC.db.showPinCounts,false,"map group counts start hidden to avoid label clutter")
    local calls=state.calls
    check(PC:DebugText():find("Compass:",1,true),"existing diagnostic includes safe compass state")
    equal(state.calls,calls,"reading compass diagnostic starts no navigation")
    check(not PC.db.questCurrentZoneOnly,"accepted objectives remain visible in other viewed zones")
    for _,module in ipairs({"Navigation","Professions","Sources","Quests","Dungeons","Map","Fog","Fishing","Minimap","NPCs","UI","Launcher"}) do
        check(PC[module]~=nil,"full manifest loads "..module)
    end
    check(PC.Data and PC.Data.Quests and PC.Data.Areas,"quest catalogue and area crosswalk loaded")
    check(PC.ProfessionData and PC.ProfessionData.recipes,"profession catalogue loaded")
    check(#PC.Dungeons:List()>=40,"full dungeon catalogue initialized")
    equal(PC.Quests:GetActive(),nil,"native startup selection not adopted")
    equal(#PC.Quests:GetEntries(37),2,"several active current-zone quests")
    equal(#PC.Quests:GetEntries(47),1,"browsing another zone retains its accepted quest objectives")
    scenarios=scenarios+1
end
do
    local saved={settings={revealFog=false},characters={}}
    local PC=setup(saved)
    check(PC.db.revealFog,"profiles predating Beta 4 enable the unexplored overlay once")
    equal(saved.fogPresentationVersion,1,"initial reveal migration is recorded")
    check(PC:SetSetting("revealFog",false),"revealing the map remains optional")
    PC=setup(saved)
    check(not PC.db.revealFog,"a later explicit opt-out survives reload")
    scenarios=scenarios+1
end

do
    local saved={settings={questDisplayMode="watched",questCurrentZoneOnly=true},characters={}}
    local PC,state=setup(saved)
    equal(PC.db.questDisplayMode,"active","older profiles migrate to the full active-quest view")
    check(not PC.db.questCurrentZoneOnly,"initial quest migration permits other viewed zones")
    equal(state.calls,0,"restoring the display never changes native tracking")
    PC:SetSetting("questDisplayMode","selected")
    PC:SetSetting("questCurrentZoneOnly",true)
    PC=setup(saved)
    equal(PC.db.questDisplayMode,"selected","later deliberate quest view survives reload")
    check(PC.db.questCurrentZoneOnly,"later deliberate zone restriction survives reload")
    scenarios=scenarios+1
end

do
    local PC,state,event=setup()
    local first=assert(PC.Waypoints:Add(37,.1,.2,"First"))
    local second=assert(PC.Waypoints:Add(37,.3,.4,"Second"))
    PC.Waypoints:Move(second.id,-1)
    equal(PC.Waypoints:List()[1].id,second.id,"order changes")
    check(PC.Waypoints:Activate(first.id),"activate saved point")
    equal(PC.Waypoints:GetActive().id,first.id,"active id")
    equal(state.nativePoint.uiMapID,37,"native target selected")
    state.nativePoint={uiMapID=47,position=CreateVector2D(.8,.9)}
    event("USER_WAYPOINT_UPDATED")
    equal(PC.Waypoints:GetActive(),nil,"external waypoint releases ownership")
    local calls=state.calls
    PC.Waypoints:ClearActive()
    equal(state.calls,calls,"clearing ours leaves other waypoint alone")
    equal(state.nativePoint.uiMapID,47,"external target preserved")
    scenarios=scenarios+1
end
do
    local PC,state,event=setup()
    local point=assert(PC.Waypoints:Add(37,.2,.3,"Keep"))
    local calls=state.calls
    state.combat=true
    check(not PC.Waypoints:Activate(point.id),"combat blocks activation")
    check(not PC.Waypoints:Add(37,.3,.4,"No"),"combat blocks saving")
    check(not PC.Waypoints:Remove(point.id),"combat blocks deletion")
    check(not PC:SetSetting("showPins",false),"combat blocks settings")
    check(not PC.Quests:Navigate(FIRST),"combat blocks quest navigation")
    equal(state.calls,calls,"no native writes in combat")
    state.combat=false;state.inside=true
    equal(PC:GetPlayerPosition(),nil,"instance position refused")
    equal(#PC.Quests:GetEntries(37),0,"no instance quest coordinate reads")
    scenarios=scenarios+1
end
do
    local invalid={settings={mapScale=0/0,fogOpacity=0/0,trainerBackgroundBrightness=0/0,windowBackgroundBrightness=0/0,minimapButtonAngle=0/0,questDisplayMode="bad",recipeDisplayMode="learnable"},characters={['Player-1-Test']={waypoints={
        {id=1,mapID=37,x=.2,y=.3,label="Valid"},
        {id=1,mapID=37,x=.4,y=.5,label="Second"},
        {mapID=37,x=20,y=.2,label="Bad"}}}}}
    local PC=setup(invalid)
    equal(PC.db.mapScale,1,"corrupt scale repaired")
    equal(PC.db.minimapButtonAngle,225,"corrupt minimap angle is repaired without losing the launcher")
    equal(PC.db.fogOpacity,.35,"corrupt darkness repaired to a visible default")
    equal(PC.db.trainerBackgroundBrightness,1,"corrupt background brightness is repaired")
    equal(PC.db.windowBackgroundBrightness,1,"corrupt neutral brightness is repaired")
    equal(PC.db.questDisplayMode,"active","invalid mode repaired")
    equal(PC.db.recipeDisplayMode,"missing","invalid recipe mode repaired to the normal visible catalogue")
    equal(#PC.Waypoints:List(),2,"invalid coordinate record removed")
    check(PC.Waypoints:List()[1].id~=PC.Waypoints:List()[2].id,"duplicate ids repaired")
    local added=PC.Waypoints:Add(37,.5,.5,"  |cff000000New|r\nName  ")
    check(added and not added.label:find("|",1,true),"label markup stripped")
    check(not PC.Waypoints:Add(37,2,.2,"Outside"),"new bad point rejected")
    equal(PC:SetSetting("questDisplayMode","bad"),false,"invalid mode rejected")
    equal(PC:SetSetting("recipeDisplayMode","learnable"),false,"unverified full-learnability mode rejected")
    equal(PC:SetSetting("recipeDisplayMode",SECRET),false,"secret recipe mode never compared or persisted")
    equal(PC.db.recipeDisplayMode,"missing","failed recipe setting preserves valid preference")
    check(PC:SetSetting("fogOpacity",5),"darkness setting accepts numeric user input")
    equal(PC.db.fogOpacity,.8,"darkness cannot make unexplored texture fully black")
    check(PC:SetSetting("fogOpacity",-1),"darkness setting handles range input")
    equal(PC.db.fogOpacity,0,"zero darkness remains available")
    check(not PC:SetSetting("fogOpacity",SECRET),"secret darkness is not persisted")
    check(PC:SetSetting("trainerBackgroundBrightness",5),"background brightness accepts numeric user input")
    equal(PC.db.trainerBackgroundBrightness,1,"background brightness is bounded above")
    check(PC:SetSetting("trainerBackgroundBrightness",-1),"background brightness handles a lower bound")
    equal(PC.db.trainerBackgroundBrightness,.35,"background brightness retains a readable lower bound")
    check(not PC:SetSetting("trainerBackgroundBrightness",SECRET),"secret background brightness is not persisted")
    check(PC:SetSetting("windowBackgroundBrightness",5),"neutral brightness accepts numeric input")
    equal(PC.db.windowBackgroundBrightness,1,"neutral brightness is bounded above")
    check(PC:SetSetting("windowBackgroundBrightness",-1),"neutral brightness accepts lower-bound input")
    equal(PC.db.windowBackgroundBrightness,.35,"neutral brightness is bounded below")
    check(not PC:SetSetting("windowBackgroundBrightness",SECRET),"secret neutral brightness is not persisted")
    scenarios=scenarios+1
end
do
    local PC,state,_,flush=setup()
    PC:Open();flush()
    check(PC.UI.frame:IsShown(),"native-style UI opens")
    equal(#state.errors,0,"UI build has no runtime errors")
    check(PC.UI.nameInput==nil and PC.UI.xInput==nil,"removed Targets form is not constructed")
    equal(PC.UI.tab,"quests","unified window starts on quests")
    local home=assert(PC.Waypoints:Add(37,.25,.5,"Home"))
    equal(#PC.Waypoints:List(),1,"saved waypoint backend remains available")
    PC.UI:SetTab("quests");flush()
    equal(#PC.UI.entries,3,"quest UI includes all accepted quests")
    PC.UI:GetRow(1).scripts.OnClick(PC.UI:GetRow(1));flush()
    equal(PC.Quests:GetActive().id,FIRST,"explicit UI selection")
    equal(state.selectedQuest,700,"merely selecting does not change navigation")
    PC.UI:Act("navigate");flush()
    equal(state.selectedQuest,FIRST,"navigation deliberately chooses native quest guidance")
    PC.UI:SetTab("settings");flush()
    PC:SetSetting("quietView",true);flush()
    check(PC.UI.quiet:GetChecked(),"quiet view reflects saved state")
    check(not PC.UI:SetTab("waypoints"),"removed Targets view cannot be reopened through stale selection")
    equal(#PC.Waypoints:List(),1,"quiet view and removed tab retain saved waypoint data")
    equal(#state.errors,0,"integrated callbacks stay error-free")
    equal(state.chat,0,"UI workflows do not spam chat")
    scenarios=scenarios+1
end
do
    local PC,state,_,flush=setup()
    local ui=PC.UI
    PC:Open();flush()
    local calls=state.calls
    for _,tab in ipairs({"quests","recipes","trainers","settings"}) do
        ui:SetTab(tab);flush()
        equal(ui.tab,tab,"UI switches to "..tab)
        equal(#state.errors,0,tab.." tab stays error-free")
    end
    check(not ui.tabButtons.waypoints and not ui.tabButtons.sources,"removed redundant tabs have no buttons")
    check(not ui:SetTab("sources"),"removed source browser does not return")
    equal(state.calls,calls,"browsing every tab never changes navigation")
    ui:SetTab("recipes");PC:SetSetting("recipeDisplayMode","all");flush()
    check(#ui.entries>0,"unknown learned state does not erase the native recipe catalog")
    local sampled=0
    for id,record in pairs(PC.ProfessionData.recipes) do
        if PC.Professions:OwnProfession(record) then state.recipeInfo[id]={recipeID=id,learned=true};sampled=sampled+1;if sampled==140 then break end end
    end
    PC.eventFrame.scripts.OnEvent(PC.eventFrame,"TRADE_SKILL_SHOW");flush();ui:Refresh()
    check(#ui.entries>100,"confirmed native recipe catalogue supports virtualized browsing")
    check(#ui.rows<=math.ceil(PC.RecipeList.viewport/PC.RecipeList.height)+1,"large lists only allocate visible row pool")
    local totalRows=#ui.entries
    ui.scroll:SetVerticalScroll(10*PC.RecipeList.height);ui:RenderRows()
    check(ui:GetRow(1).entry==PC.RecipeList.display[11],"scroll reuses visible row with correct dataset offset")
    ui.search:SetText("no such recipe 739129");ui:Refresh()
    equal(#ui.entries,0,"search filters catalogue without new frames")
    ui.search:SetText("");ui:Refresh()
    equal(#ui.entries,totalRows,"clearing search restores catalogue")
    local first=ui.entries[1]
    check(first.known==true,"listed recipe knowledge is confirmed by the native API")
    PC:SetSetting("recipeDisplayMode","missing");flush()
    check(#ui.entries>0,"unknown recipes stay visible with their honest learned state")
    local stillUnknown=#ui.entries
    state.recipeInfo[first.id]={recipeID=first.id,learned=false}
    PC.eventFrame.scripts.OnEvent(PC.eventFrame,"TRADE_SKILL_SHOW");flush()
    ui:Refresh()
    equal(#ui.entries,stillUnknown+1,"native unlearned recipe appears alongside unknown catalog recipes")
    equal(ui.entries[1].id,first.id,"missing filter retains exact recipe")
    state.recipeInfo[first.id]={recipeID=first.id,learned=true}
    PC.eventFrame.scripts.OnEvent(PC.eventFrame,"NEW_RECIPE_LEARNED",first.id);flush();ui:Refresh()
    equal(#ui.entries,stillUnknown,"newly learned recipe disappears without hiding unrelated unknown rows")
    equal(state.calls,calls,"recipe knowledge refresh never starts navigation")
    scenarios=scenarios+1
end
do
    local PC,state,_,flush=setup()
    PC:Open();flush()
    local a=assert(PC.Waypoints:Add(37,.1,.2,"Home"))
    assert(PC.Waypoints:Activate(a.id));flush()
    local calls=state.calls
    PC.UI:ChooseDestination("Choose",{{mapID=37,x=.3,y=.4,label="Source A",kind="vendor"},
        {mapID=47,x=.6,y=.7,label="Source B",kind="vendor"}});flush()
    equal(PC.UI.tab,"points","source picker opens")
    equal(#PC.UI.entries,2,"picker retains all source variants")
    equal(state.calls,calls,"opening picker keeps current navigation")
    PC.UI:GetRow(2).scripts.OnClick(PC.UI:GetRow(2));flush()
    equal(state.calls,calls,"selecting source keeps current navigation")
    PC.UI:Act("show");flush()
    equal(state.mapOpened,47,"show opens selected source map")
    equal(PC.Map.preview.mapID,47,"source picker keeps actual selected point on map")
    equal(PC.Map.preview.x,.6,"source picker preview keeps exact source coordinate")
    local preview
    for _,pin in ipairs(state.mapCanvas.acquisitions)do if pin.isPreview then preview=pin end end
    check(preview and preview.label=="Source B"and preview.x==.6 and preview.y==.7,"real provider renders the selected source pin")
    equal(state.calls,calls,"showing source does not navigate")
    PC.UI.frame:Show();PC.UI:Act("navigate");flush()
    equal(PC.Waypoints:GetActive().mapID,47,"navigate deliberately chooses source")
    equal(#PC.Waypoints:List(),1,"temporary source target never pollutes saved route")
    PC.UI:Act("remove");flush()
    equal(PC.UI.tab,"quests","source chooser returns to the valid originating tab")
    equal(#state.errors,0,"picker workflow stays error-free")
    scenarios=scenarios+1
end
do
    local PC,state,_,flush=setup()
    PC:Open()
    local calls,reads=state.calls,state.locationReads
    check(PC.UI:SetTab("dungeons"),"main Dungeons tab directly opens the Guide")
    flush()
    local guide=PC.DungeonGuide
    check(guide.frame:IsShown() and guide.view=="catalog","Guide opens on its real dungeon catalogue")
    check(not PC.UI.frame:IsShown(),"Guide handoff closes redundant control window")
    local count=0;for _,dungeon in ipairs(PC.Dungeons:List())do if not dungeon.raid then count=count+1 end end
    equal(#guide.catalogEntries,count,"catalogue retains every actual dungeon")
    local card
    for _,row in ipairs(guide.catalogRows)do if row.dungeon and row.dungeon.id=="ragefire" then card=row;break end end
    check(card~=nil,"actual Ragefire card is available")
    card.scripts.OnClick(card);flush()
    equal(guide.dungeonID,"ragefire","catalogue card chooses the exact dungeon")
    equal(guide.view,"details","dungeon selection opens boss list")
    local sameFrame=guide.frame
    guide.catalogButton.scripts.OnClick();flush()
    check(guide.frame==sameFrame and guide.view=="catalog","Dungeons returns within the same Guide window")
    check(guide:Open("ragefire"),"explicit Guide dungeon selection stays supported")
    guide:SelectBoss(guide.bosses[2])
    local bossID=guide.stop.id
    guide.bossScroll:SetVerticalScroll(63)
    guide.contentScroll:SetVerticalScroll(58)
    guide.mapButton.scripts.OnClick();flush()
    check(PC.Dungeons.frame and PC.Dungeons.frame:IsShown(),"Guide Map opens the selected dungeon map")
    check(#PC.Dungeons.textures>0,"dungeon map uses actual referenced native texture tiles")
    equal(state.calls,calls,"Guide and map browsing never change tracking")
    PC.Dungeons:SetZoom(2)
    equal(PC.Dungeons.zoom,2,"dungeon zoom remains available")
    PC.Dungeons:ChangeFloor(1)
    check(PC.Dungeons.floorIndex>=1,"floor navigation stays valid")
    local host=PC.DungeonMap
    check(host.backButton:IsShown() and host.button:IsShown(),"both Back and World map remain available after Guide handoff")
    equal(host.backButton:GetText(),"Back","the Guide path does not claim to return to the map list")
    state.combat=true;host:RefreshReturnButton()
    check(not host.backButton:IsEnabled(),"combat disables Back")
    host.backButton.scripts.OnClick()
    check(host:IsEmbedded() and not guide.frame:IsShown(),"no window switch in combat")
    state.combat=false;host:RefreshReturnButton()
    host.backButton.scripts.OnClick();flush()
    check(guide.frame:IsShown() and guide.view=="details","Back reopens the preceding Guide page")
    equal(guide.dungeonID,"ragefire","Back keeps the dungeon")
    equal(guide.stop.id,bossID,"Back keeps the selected boss")
    equal(guide.bossScroll:GetVerticalScroll(),63,"Back restores the boss scroll")
    equal(guide.contentScroll:GetVerticalScroll(),58,"Back restores the loot scroll")
    check(not WorldMapFrame:IsShown() and not host:IsEmbedded() and not host.backTarget,"no duplicate window or stale return target")
    guide.mapButton.scripts.OnClick();flush()
    state.inside=true;PC.Dungeons:Open("ragefire")
    check(not host.backButton:IsShown(),"a subsequent unrelated map does not reuse the Guide target")
    equal(state.locationReads,reads,"dungeon browsing does not query unavailable coordinates")
    equal(#state.errors,0,"Guide catalogue and map workflow stay error-free")
    scenarios=scenarios+1
end

do
    local PC,state,event,flush=setup()
    local p,ui=PC.Professions,PC.UI
    local classes,spellCount=0,0
    for _,spells in pairs(PC.ProfessionData.training)do
        classes=classes+1
        for _ in pairs(spells)do spellCount=spellCount+1 end
    end
    equal(classes,9,"training catalogue covers all nine classes")
    equal(spellCount,1449,"training catalogue complete at pinned source version")
    PC:Open();ui:SetTab("trainers");flush()
    equal(#ui.entries,0,"unavailable native spell APIs do not invent missing training")
    ui.trainerButtons.all.scripts.OnClick();flush()
    equal(#ui.entries,0,"all mode cannot expose unconfirmed historical class offers")
    local spell=next(PC.ProfessionData.training.MAGE)
    C_Spell={GetSpellInfo=function(id)if id==spell then return {spellID=id,name="Lokalisierter Zauber"} end end,
        GetSpellLevelLearned=function(id)if id==spell then return 30 end end,
        GetSpellSubtext=function(id)if id==spell then return "Rang 1" end end}
    Enum={SpellBookSpellBank={Player=0},TrainerType={Tradeskills=2}}
    C_SpellBook={IsSpellKnownOrInSpellBook=function(id)return state.spellKnown[id]or false end}
    ui:Refresh();equal(#ui.entries,1,"native class spell stays listed before a trainer visit");equal(#p:GetTrainingSources(spell),0,"a visible spell alone does not invent an NPC offer")
    local npc
    for id,trainer in pairs(PC.ProfessionData.classTrainers) do if trainer.classID==8 and (not trainer.faction or trainer.faction=="Alliance") then npc=id;break end end
    check(npc~=nil,"fixture has a real own-class trainer identity")
    state.trainerNPCID=npc
    C_Trainer={GetTrainerType=function()return 0 end}
    GetNumTrainerServices=function()return 1 end
    GetTrainerServiceInfo=function()return "Lokalisierter Zauber","available",1,30,"Rang 1" end
    GetTrainerServiceSkillReq=function()end;GetTrainerServiceSkillLine=function()end
    GetTrainerServiceCost=function()return 120 end
    local calls=state.calls
    event("TRAINER_SHOW");flush();ui:Refresh()
    local offers=p:GetNPCOffers(npc)
    equal(#offers,1,"current native trainer confirms one exact service")
    check(offers[1].confirmed and offers[1].known==false and offers[1].learnable,"shown service is confirmed and unlearned")
    equal(offers[1].price,120,"current native price is retained")
    local rows=p:ListTraining()
    equal(#rows,1,"only the observed class offer appears")
    check(rows[1].confirmed and not rows[1].reference,"training row has confirmed evidence")
    equal(rows[1].requiredLevel,30,"native level requirement is retained")
    equal(rows[1].cost,120,"training row uses the actual current price")
    equal(rows[1].costKind,"current","current trainer price takes precedence over catalog base cost")
    check(rows[1].costText and ui.rows[1].sub.text:find(rows[1].costText,1,true),"training price is visible directly in its list row")
    check(#rows[1].sources==1 and rows[1].sources[1].npcID==npc,"source is the observed trainer")
    event("TRAINER_CLOSED");flush()
    equal(#p:GetNPCOffers(npc),0,"closing trainer removes a stale current-service badge")
    state.spellKnown[spell]=true;event("SPELLS_CHANGED");flush()
    equal(state.calls,calls,"observations and browsing do not train or navigate")
    equal(state.forbiddenCalls,0,"training observation changes no protected filter or purchase")
    equal(#state.errors,0,"confirmed training workflow stays error-free")
    local druid,druidState=setup(nil,{token="DRUID",id=11})
    local group
    for _,candidate in ipairs(druid.ProfessionData.trainingOverrides.DRUID or{})do if #candidate>1 then group=candidate;break end end
    check(group~=nil,"class rank replacement groups present")
    local lower,higher=group[1],group[#group]
    druidState.spellKnown[higher]=true
    Enum={SpellBookSpellBank={Player=0}}
    C_SpellBook={IsSpellKnownOrInSpellBook=function(id) return druidState.spellKnown[id] or false end}
    equal(druid.Professions:NativeTrainingKnown(lower),true,"known later grade covers replaced lower grade")
    equal(#druidState.errors,0,"second class initializes without errors")
    scenarios=scenarios+1
end
do
    local PC,state,_,flush=setup()
    PC:Open();PC.UI:SetTab("settings");flush()
    local ui=PC.UI
    equal(#ui.settingsCategories,14,"settings retain existing controls and add quest filters")
    local reached,reachedSliders={},{}
    local calls=state.calls
    for _,category in ipairs(ui.settingsCategories)do
        ui.categoryButtons[category.id].scripts.OnClick();flush()
        equal(ui.settingsCategory,category.id,"category button opens requested settings")
        local allowed={}
        for _,key in ipairs(category.keys)do allowed[key]=true;reached[key]=true end
        local shown=0
        for key,control in pairs(ui.checks)do
            equal(control:IsShown(),allowed[key]==true,"only active category checkbox visible: "..key)
            if control:IsShown()then shown=shown+1 end
        end
        equal(shown,#category.keys,"every category option reachable")
        check(shown<=6,"settings never present more than six checkboxes at once")
        local sliderKeys={}
        for _,key in ipairs(category.sliders or{})do sliderKeys[key]=true;reachedSliders[key]=true end
        for key,data in pairs(ui.sliders)do
            equal(data.slider:IsShown(),sliderKeys[key]==true,"slider visibility follows category")
            equal(data.title:IsShown(),sliderKeys[key]==true,"slider label visibility follows category")
        end
        equal(ui.settingsModes:IsShown(),category.modes==true,"quest mode controls only visible in quest category")
        equal(ui.settingsRecipeModes:IsShown(),category.recipeModes==true,"recipe mode controls only visible in professions category")
        for _,key in ipairs(category.keys)do
            local control,previous=ui.checks[key],PC.db[key]
            control:SetChecked(not previous);control.scripts.OnClick(control);flush()
            equal(PC.db[key],not previous,"checkbox applies its independent option: "..key)
            control:SetChecked(previous);control.scripts.OnClick(control);flush()
            equal(PC.db[key],previous,"checkbox restores its independent option: "..key)
        end
    end
    WorldMapFrame=CreateFrame("Frame",nil,UIParent)
    WorldMapFrame.ScrollContainer=CreateFrame("Frame",nil,WorldMapFrame)
    check(PC.MapFilters:Open(),"world map display controls are accessible")
    for _,key in ipairs({"showInns","showFlightPoints"}) do
        local control=PC.MapFilters.checks[key]
        reached[key]=control and control:IsShown()
    end
    PC.MapFilters:Close()
    ui:SetTab("recipes");ui:ShowProfessionCooldowns();flush()
    reached.showCooldownWindow=ui.cooldownWindowCheck:IsShown()
    ui:SetTab("biomes");flush()
    for key,control in pairs(PC.BiomePanel.checks) do
        reached[key]=control:IsShown()
        local previous=PC.db[key]
        control:SetChecked(not previous);control.scripts.OnClick(control);flush()
        equal(PC.db[key],not previous,"biome control updates "..key)
        control:SetChecked(previous);control.scripts.OnClick(control);flush()
        equal(PC.db[key],previous,"biome control restores "..key)
    end
    ui:SetTab("settings");flush()
    for key,value in pairs(PC.db)do
        if type(value)=="boolean"then
            local unavailableRoute=key=="showDungeonRoutes"and PC.Dungeons:GetConfirmedRouteCount()==0
            check(reached[key]or key=="quietView"or key=="includeReferenceSources"or unavailableRoute,"every available boolean setting has a visible control: "..key)
        end
    end
    equal(ui.checks.showDungeonRoutes,nil,"unconfirmed dungeon routes have no settings checkbox")
    for key in pairs(ui.sliders)do check(reachedSliders[key],"every scale/count setting reachable")end
    ui.categoryButtons.quests.scripts.OnClick();flush()
    for _,mode in ipairs({"watched","selected","active"})do
        ui.settingsModeButtons[mode].scripts.OnClick();flush()
        equal(PC.db.questDisplayMode,mode,"quest mode can be changed from its category")
    end
    ui.categoryButtons.professions.scripts.OnClick();flush()
    for _,mode in ipairs({"all","missing"})do
        ui.settingsRecipeButtons[mode].scripts.OnClick();flush()
        equal(PC.db.recipeDisplayMode,mode,"recipe mode can be changed from its category")
    end
    equal(state.calls,calls,"browsing and changing idle settings never starts navigation")
    equal(#state.errors,0,"all grouped options stay error-free")
    scenarios=scenarios+1
end
do
    local PC,state,event,flush=setup()
    PC:Open();flush()
    local waypoint=assert(PC.Waypoints:Add(37,.3,.55,"Saved"))
    local second=assert(PC.Waypoints:Add(47,.7,.6,"Next"))
    local recipeID
    for id,record in pairs(PC.ProfessionData.recipes)do if PC.Professions:OwnProfession(record)then recipeID=id;break end end
    state.recipeInfo[recipeID]={recipeID=recipeID,learned=true};event("TRADE_SKILL_SHOW");flush()
    local recipe=PC.Professions:List()[1]
    check(recipe~=nil,"native confirmed own recipe is available before toggle")
    event("NEW_RECIPE_LEARNED",recipe.id);flush()
    equal(PC.Professions:GetKnown(recipe.id),true,"positive character recipe knowledge recorded")
    assert(PC.Quests:Select(FIRST));flush()
    assert(PC.Waypoints:Activate(waypoint.id));flush()
    local questData,professionData=PC.Data.Quests,PC.ProfessionData
    check(PC.Navigation.frame:IsShown(),"active destination shows navigation before disabling")
    local features={"enableMapTools","enableWaypoints","enableQuests","enableProfessions","enableDungeons"}
    for _,key in ipairs(features)do PC:SetSetting(key,false) end
    flush()
    equal(PC.Waypoints:GetActive(),nil,"disabling releases owned active navigation")
    equal(state.nativePoint,nil,"disabling clears only owned native waypoint")
    check(not PC.Navigation.frame:IsShown(),"disabled navigation hides own navigation frame")
    check(not PC.Minimap.driver:IsShown(),"disabled map layers stop minimap overlay")
    equal(#PC.Quests:List(),0,"disabled quests return no active display data")
    equal(#PC.Professions:List(),0,"disabled professions return no display data")
    equal(#PC.Sources:GetEntries(),0,"disabled source overlays are empty")
    check(PC.NPCs:IsBlocked(),"disabled professions hide NPC badges")
    check(not PC.Dungeons:Open(),"disabled dungeons cannot open their UI")
    check(not PC.Waypoints:Add(37,.2,.3,"Disabled"),"disabled waypoints prevent saving new targets")
    check(not PC.Quests:Navigate(FIRST),"disabled quests prevent navigation")
    equal(#PC.Waypoints:List(),2,"disabling all features retains saved route")
    equal(PC.Quests.explicitQuestID,FIRST,"disabling all features retains local quest selection")
    equal(PC.char.professions.knowledge[recipe.id].known,true,"disabling all features retains learned recipe evidence")
    equal(PC.Data.Quests,questData,"disabling all features retains quest catalogue")
    equal(PC.ProfessionData,professionData,"disabling all features retains profession catalogue")
    check(PC.UI.frame:IsShown(),"settings remain accessible when all features are off")
    local calls=state.calls
    for _,key in ipairs(features)do PC:SetSetting(key,true) end
    flush()
    equal(state.calls,calls,"re-enabling never resumes previous navigation")
    equal(PC.Waypoints:GetActive(),nil,"re-enabled route waits for explicit navigation")
    equal(#PC.Quests:List(),3,"accepted quests restored after enabling")
    equal(PC.Professions:GetKnown(recipe.id),true,"recipe knowledge restored after enabling")
    equal(PC.Quests:GetActive().id,FIRST,"explicit quest selection restored")
    equal(PC.Waypoints:Find(second.id).label,"Next","saved route order and labels retained")
    for _,key in ipairs(features)do
        PC:SetSetting(key,false);flush()
        check(not PC:IsFeatureEnabled(key),"feature independently disabled: "..key)
        if key=="enableWaypoints"then check(not PC.Waypoints:Activate(waypoint.id),"disabled waypoints cannot start navigation")
        elseif key=="enableQuests"then equal(#PC.Quests:List(),0,"quest module independently off")
        elseif key=="enableProfessions"then equal(#PC.Professions:List(),0,"profession module independently off");equal(#PC.Sources:GetEntries(),0,"profession source display off");check(PC.NPCs:IsBlocked(),"profession badges off")
        elseif key=="enableDungeons"then check(not PC.Dungeons:Open(),"dungeon module independently off")end
        equal(#PC.Waypoints:List(),2,"feature switch retains saved route")
        PC:SetSetting(key,true);flush()
        equal(state.calls,calls,"feature re-enable never resumes navigation")
    end
    assert(PC.Waypoints:Activate(waypoint.id));flush()
    state.nativePoint={uiMapID=47,position=CreateVector2D(.8,.9)}
    state.userTracking=true
    calls=state.calls
    PC:SetSetting("enableWaypoints",false);flush()
    equal(state.calls,calls,"disabling waypoints preserves externally replaced native target")
    equal(state.nativePoint.uiMapID,47,"external target map retained")
    local x,y=state.nativePoint.position:GetXY();equal(x,.8,"external target x retained");equal(y,.9,"external target y retained")
    PC:SetSetting("enableWaypoints",true);flush()
    equal(state.calls,calls,"re-enabling preserves external target without adoption")
    equal(PC.Waypoints:GetActive(),nil,"external target never becomes an owned route")
    equal(#state.errors,0,"feature toggle callbacks stay error-free")
    scenarios=scenarios+1
end
do
    local PC,state,_,flush=setup()
    PC:Open();flush()
    local ui=PC.UI
    ui:ChooseDestination("Multiple locations",{
        {id="recipe:npc:37",mapID=37,x=.2,y=.3,label="First"},
        {id="recipe:npc:37",mapID=37,x=.8,y=.9,label="Second"},
    });flush()
    check(ui.entries[1].id~=ui.entries[2].id,"chooser row identities remain unique for repeated source ID")
    equal(ui.entries[1].sourceEntryID,"recipe:npc:37","chooser retains original source identity")
    equal(ui.entries[2].sourceEntryID,"recipe:npc:37","second location retains original shared source identity")
    ui:GetRow(2).scripts.OnClick(ui:GetRow(2));flush()
    ui:Act("navigate");flush()
    equal(PC.Waypoints:GetActive().x,.8,"second source row navigates to second actual x")
    equal(PC.Waypoints:GetActive().y,.9,"second source row navigates to second actual y")
    local realNavigate=PC.Quests.Navigate
    local questCalls=0
    PC.Quests.Navigate=function(self,...)questCalls=questCalls+1;return realNavigate(self,...)end
    ui:ChooseDestination("Acquisition",{{kind="quest",questID=55,mapID=37,x=.8,y=.9,label="Class quest giver"}});flush()
    ui:GetRow(1).scripts.OnClick(ui:GetRow(1));flush();ui:Act("navigate");flush()
    equal(questCalls,0,"acquisition source is not treated as accepted-quest destination")
    equal(PC.Waypoints:GetActive().label,"Class quest giver","unaccepted class quest giver can be a temporary navigation target")
    local actual=PC.Quests:GetDestinations(FIRST)[1]
    actual.destinationID=actual.id
    ui:ChooseDestination("Actual quest target",{actual});flush()
    ui:GetRow(1).scripts.OnClick(ui:GetRow(1));flush();ui:Act("navigate");flush()
    equal(questCalls,1,"actual quest destination still uses validated quest navigator")
    equal(PC.Waypoints:GetActive().questID,FIRST,"validated quest metadata retained through chooser")
    equal(PC.Waypoints:GetActive().destinationID,actual.destinationID,"quest destination identity preserved despite UI row ID")
    equal(#PC.Waypoints:List(),0,"source and quest chooser navigation remains temporary")
    equal(#state.errors,0,"duplicate and acquisition chooser regressions stay error-free")
    scenarios=scenarios+1
end
do
    local PC,state,event,flush=setup()
    local p=PC.Professions
    local recipe,source
    for id,record in pairs(p.data.recipes)do if p:OwnProfession(record)then state.recipeInfo[id]={recipeID=id,learned=false} end end
    event("TRADE_SKILL_SHOW");flush()
    for _,candidate in ipairs(p:List())do
        for _,place in ipairs(candidate.sources)do
            if place.kind=="vendor"and place.confirmed and place.mapID and place.npcID then recipe,source=candidate,place;break end
        end
        if recipe then break end
    end
    check(recipe and source,"real own-profession catalogue includes confirmed vendor source")
    state.recipeInfo[recipe.id]={recipeID=recipe.id,learned=false}
    event("TRADE_SKILL_SHOW");flush()
    check(#p:GetEntries(source.mapID)>0,"confirmed missing recipe creates source overlay entry")
    check(#p:GetNPCOffers(source.npcID)>0,"confirmed missing recipe gives matching NPC hint")
    local calls=state.calls
    PC:SetSetting("showVendorSources",false);flush()
    for _,entry in ipairs(p:GetEntries(source.mapID))do check(entry.kind~="vendor","vendor layer disabled independently")end
    for _,place in ipairs(p:GetRecipeSources(recipe.id))do check(place.kind~="vendor","vendor source removed from recipe chooser")end
    equal(#p:GetNPCOffers(source.npcID),0,"hidden vendor source also suppresses matching NPC hint")
    equal(p:GetKnown(recipe.id),false,"source display toggle preserves native recipe evidence")
    PC:SetSetting("showVendorSources",true);flush()
    check(#p:GetNPCOffers(source.npcID)>0,"source display restores after re-enabling")
    local spell
    for id,record in pairs(PC.ProfessionData.training.MAGE)do if not record.questHints then spell=id;break end end
    check(spell and #p:GetTrainingSources(spell)==0,"class reference alone never creates a confirmed trainer source")
    PC:SetSetting("showTrainerSources",false);flush()
    equal(#p:GetTrainingSources(spell),0,"trainer source type switch also filters class-training locations")
    PC:SetSetting("showTrainerSources",true);PC:SetSetting("includeReferenceSources",false);flush()
    equal(#p:GetTrainingSources(spell),0,"reference source switch filters unconfirmed class locations")
    check(#p:GetNPCOffers(source.npcID)>0,"confirmed vendor hints remain when historical sources hidden")
    PC:SetSetting("includeReferenceSources",true);flush()
    equal(#p:GetTrainingSources(spell),0,"legacy reference preference cannot restore unconfirmed class locations")
    equal(state.calls,calls,"source-type filters never navigate or train")
    equal(#state.errors,0,"source-type filter callbacks stay error-free")
    scenarios=scenarios+1
end
do
    local PC,state=setup()
    local point=assert(PC.Waypoints:Add(37,.3,.4,"Persistent"))
    PC:SetSetting("enableProfessions",false)
    PC:SetSetting("showMinimapButton",false)
    local saved=PahnsCodexDB
    saved.settings.enabled=false
    local PM2,state2,_,flush=setup(saved)
    equal(PM2.db.enabled,nil,"an old account-wide opt-out is retired on load")
    check(not PM2:SetSetting("enabled",false),"the retired setting cannot be written again")
    check(PM2:IsFeatureEnabled("enableQuests") and #PM2.Quests:List()==3,"previously enabled quests work after upgrade")
    check(not PM2:IsFeatureEnabled("enableProfessions") and #PM2.Professions:List()==0,"the saved profession opt-out survives")
    check(PM2.db.showMinimapButton==false and not (PM2.Launcher.button and PM2.Launcher.button:IsShown()),"the saved launcher preference survives")
    PM2.UI:ShowMain();PM2.UI:SetTab("settings");flush()
    local general=PM2.UI.settingsCategories[1]
    check(general.id=="general" and #general.keys==5 and not PM2.UI.checks.enabled,"General offers only the five feature checkboxes")
    check(PM2.UI.checks.enableQuests:GetChecked() and not PM2.UI.checks.enableProfessions:GetChecked(),"the checkboxes match the saved feature settings")
    equal(#PM2.Waypoints:List(),1,"destinations survive reload")
    equal(PM2.Waypoints:List()[1].id,point.id,"stable ID survives reload")
    equal(PM2.Waypoints:GetActive(),nil,"reload does not hijack tracking")
    equal(state2.calls,0,"no navigation restored without click")
    scenarios=scenarios+1
end

do
    local PC,state,event,flush=setup()
    state.inside=true;state.instanceID=389;state.mapID=213;state.allowDungeonPositionReads=true
    local bounds=PC.DungeonData.floors[213].world
    state.worldPosition={north=bounds[3]-.4*(bounds[3]-bounds[1]),west=bounds[4]-.3*(bounds[4]-bounds[2]),instanceID=389}
    check(PC.Dungeons:Open(),"current dungeon opens with public position and fixed boss markers")
    flush()
    check(PC.Dungeons.positionRecord~=nil,"full TOC links the public dungeon-position module")
    equal(PC.Dungeons.positionRecord.floorID,213,"live position uses confirmed actual dungeon floor")
    local player=PC.Dungeons.playerFrame
    check(player and player:IsShown()and player.parent==PC.Dungeons.canvas,"live player appears in boss-map canvas")
    local bosses=0
    for _,marker in ipairs(PC.Dungeons.markers)do
        if marker:IsShown()and marker.category=="boss"then bosses=bosses+1;check(marker.parent==player.parent,"boss and player have common coordinate space")end
    end
    equal(bosses,4,"all sourced boss positions and portraits remain visible on the owned dungeon map")
    local reads=state.locationReads
    equal(PC:GetPlayerPosition(),nil,"outdoor position helper still refuses instance coordinates")
    PC.Minimap:Update()
    equal(state.locationReads,reads,"outdoor minimap/navigation guards are not broadened by dungeon support")
    PC:SetSetting("showDungeonPlayer",false);flush()
    check(not player:IsShown(),"individual player toggle hides live symbol")
    reads=state.worldPositionReads+state.locationReads
    PC.Dungeons:UpdatePlayer(.5,true)
    equal(state.worldPositionReads+state.locationReads,reads,"disabled player display performs no regular position queries")
    PC:SetSetting("showDungeonPlayer",true);flush()
    PC.Dungeons:UpdatePlayer(.2,true)
    check(player:IsShown(),"player display can be independently restored")
    PC:SetSetting("showDungeonBosses",false);flush()
    check(player:IsShown(),"boss toggle does not disable player positioning")
    for _,marker in ipairs(PC.Dungeons.markers)do if marker.category=="boss"then check(not marker:IsShown(),"boss overlay independently hidden")end end
    PC:SetSetting("enableDungeons",false);flush()
    check(not PC.Dungeons.frame:IsShown()and not player:IsShown(),"module off closes both player and boss view")
    equal(#state.errors,0,"dungeon player/boss workflow stays error-free")
    scenarios=scenarios+1
end

do
    local PC,state,event,flush=setup()
    check(PC.DungeonMap~=nil,"full manifest includes optional world-map dungeon host")
    local native=CreateFrame("Frame","WorldMapFrame",UIParent)
    native:SetSize(1024,768);native:SetFrameLevel(10);native:SetFrameStrata("MEDIUM")
    native.ScrollContainer=CreateFrame("Frame",nil,native);native.ScrollContainer:SetSize(900,600)
    local nativeShows,nativeSetCalls=0,0
    local displayed=37
    native:SetScript("OnShow",function()nativeShows=nativeShows+1 end)
    function native:GetMapID()return displayed end
    function native:SetMapID(id)nativeSetCalls=nativeSetCalls+1;displayed=id end
    local oldHook=hooksecurefunc
    hooksecurefunc=function(target,method,callback)
        if type(target)~="table"then return end
        local original=target[method]
        target[method]=function(...)local result={original(...)};callback(...);return unpack(result)end
    end
    PC.DungeonMap:TryAttach(native)
    native:Hide();native:Show()
    equal(nativeShows,1,"original native map scripts survive the addon host")
    equal(native:GetMapID(),37,"ordinary world map opens with its existing map ID")
    check(not PC.DungeonMap:IsEmbedded(),"opening the normal map does not force dungeon content")
    state.inside=true;state.instanceID=389;state.mapID=213;state.allowDungeonPositionReads=true
    local bounds=PC.DungeonData.floors[213].world
    state.worldPosition={north=bounds[3]-.4*(bounds[3]-bounds[1]),west=bounds[4]-.3*(bounds[4]-bounds[2]),instanceID=389}
    check(PC.DungeonMap:Embed(native),"explicit map button can show full dungeon map in native map window")
    check(PC.DungeonMap:IsEmbedded(),"dungeon view is embedded after explicit action")
    equal(PC.Dungeons.frame:GetWidth(),900,"embedded view fills the actual map viewport width")
    equal(PC.Dungeons.frame:GetHeight(),600,"embedded view fills the actual map viewport height")
    equal(PC.Dungeons.viewport:GetHeight(),564,"native filter strip remains outside the dungeon map body")
    equal(PC.Dungeons.frame:GetScale(),1,"embedded art is fitted without shrinking nested window controls")
    check(not PC.Dungeons.windowChrome:IsShown(),"embedded map has no inner standalone window border")
    check(not PC.Dungeons.dungeonList:IsShown(),"embedded map hides standalone catalogue")
    check(not PC.Dungeons.details:IsShown(),"embedded map hides standalone detail footer")
    local sharedCanvas=PC.Dungeons.canvas
    PC.Dungeons:Render()
    check(PC.Dungeons.canvas==sharedCanvas,"compact layout keeps the same player and boss canvas")
    check(not PC.Dungeons.details:IsShown(),"rendering does not reveal hidden compact-layout footer")
    equal(nativeSetCalls,0,"embedding never sets or overwrites native world-map selection")
    equal(native:GetMapID(),37,"native map remains available under owned dungeon overlay")
    check(PC.Dungeons.playerFrame:IsShown(),"embedded dungeon map contains current player")
    check(PC.Dungeons.frame:GetParent()==PC.DungeonMap.overlay,"owned dungeon window hosted by own overlay")
    check(PC.DungeonMap.overlay:GetParent()==native,"owned overlay is attached to existing native map window")
    native:SetMapID(47)
    check(not PC.DungeonMap:IsEmbedded(),"native map navigation returns to native content")
    equal(native:GetMapID(),47,"native map selection is preserved when overlay closes")
    check(PC.Dungeons.frame:GetParent()==UIParent,"standalone parent restored after native map navigation")
    equal(PC.Dungeons.frame:GetWidth(),1000,"detach restores full standalone catalogue width")
    equal(PC.Dungeons.frame:GetHeight(),700,"detach restores full standalone catalogue height")
    check(PC.Dungeons.dungeonList:IsShown(),"detach restores standalone catalogue visibility")
    check(PC.DungeonMap:Embed(native),"dungeon overlay can be opened again explicitly")
    PC:SetSetting("dungeonMapButton",false);flush()
    check(not PC.DungeonMap:IsEmbedded(),"world-map integration is independently optional")
    equal(native:GetMapID(),47,"integration disable does not rewrite native map ID")
    PC:SetSetting("dungeonMapButton",true);flush()
    check(not PC.DungeonMap:IsEmbedded(),"reenabling map button does not automatically open dungeon overlay")
    check(PC.DungeonMap:Embed(native),"integration can resume through explicit action")
    native:Hide()
    check(not PC.DungeonMap:IsEmbedded(),"closing native map also hides owned dungeon view")
    check(PC.Dungeons.frame:GetParent()==UIParent,"closing map restores standalone dungeon frame")
    native:Show();check(PC.DungeonMap:Embed(native),"dungeon overlay is available before opening settings")
    if PC.UI.frame and PC.UI.frame:IsShown() then PC.UI.frame:Hide() end
    PC:Open();PC.UI:SetTab("settings");flush()
    check(PC.UI.frame:IsShown(),"settings is visible after opening from an embedded map")
    check(not PC.Dungeons.frame:IsShown() and not PC.DungeonMap:IsEmbedded(),"settings closes the owned dungeon map without overlap")
    check(not native:IsShown(),"former dungeon host no longer covers the settings window")
    equal(native:GetMapID(),47,"closing the dungeon host does not replace the native map selection")
    native:Show();check(PC.DungeonMap:Embed(native),"explicit dungeon map action can follow settings")
    check(not PC.UI.frame:IsShown(),"opening the dungeon map closes the settings window in the reverse direction")
    native:Hide()
    hooksecurefunc=oldHook
    equal(#state.errors,0,"optional native-map integration stays error-free")
    scenarios=scenarios+1
end

do
    local PC,state,event,flush=setup()
    state.inside,state.instanceID,state.mapID,state.allowDungeonPositionReads=true,129,nil,true
    state.worldPosition=nil
    local originalMapInfo=C_Map.GetMapInfo
    C_Map.GetMapInfo=function(id)if id==300 then return nil end;return originalMapInfo(id)end
    local originalMapPosition=C_Map.GetPlayerMapPosition
    C_Map.GetPlayerMapPosition=function(id)
        if id==300 then state.locationReads=state.locationReads+1;return nil end
        return originalMapPosition(id)
    end
    state.gpsTime,state.gpsMode,state.gpsWrites,state.gpsReads,state.gpsClears=0,"idle",0,0,0
    state.selectedQuest,state.userTracking=0,false
    local anchors={}
    for _,anchor in ipairs(PC.Data.NavigationAnchors)do anchors[anchor.nodeID]=anchor end
    local bounds=PC.DungeonData.floors[300].world
    state.survey={north=bounds[3]-.45*(bounds[3]-bounds[1]),west=bounds[4]-.4*(bounds[4]-bounds[2]),z=75}
    GetTime=function()return state.gpsTime end
    Enum={SuperTrackingMapPinType={TaxiNode=2,AreaPOI=0},SuperTrackingType={Quest=0,UserWaypoint=1,MapPin=6}}
    C_SuperTrack.IsSuperTrackingAnything=function()return state.gpsMode~="idle"end
    C_SuperTrack.IsSuperTrackingMapPin=function()return state.gpsMode=="taxi"end
    C_SuperTrack.GetHighestPrioritySuperTrackingType=function()
        if state.gpsMode=="idle"then return nil end
        return state.gpsMode=="taxi" and 6 or state.gpsMode=="quest" and 0 or 1
    end
    C_SuperTrack.GetSuperTrackedMapPin=function()if state.gpsMode=="taxi"then return state.gpsType,state.gpsNode end end
    C_SuperTrack.IsSuperTrackingQuest=function()return state.gpsMode=="quest"end
    C_SuperTrack.IsSuperTrackingUserWaypoint=function()return state.gpsMode=="waypoint"end
    C_SuperTrack.IsSuperTrackingContent=function()return false end
    C_SuperTrack.IsSuperTrackingCorpse=function()return false end
    C_SuperTrack.GetSuperTrackedQuestID=function()return state.gpsMode=="quest"and state.selectedQuest or 0 end
    C_SuperTrack.GetSuperTrackedVignette=function()return nil end
    C_SuperTrack.GetSuperTrackedContent=function()return nil,nil end
    C_SuperTrack.SetSuperTrackedMapPin=function(kind,id)
        if id==state.missingPin then return end
        check(kind==2 and anchors[id] or kind==0 and state.landmarks[id],"known public pin")
        state.gpsType=kind
        state.gpsWrites=state.gpsWrites+1;state.calls=state.calls+1
        state.gpsMode,state.gpsNode,state.userTracking="taxi",id,false
        event("SUPER_TRACKING_CHANGED")
    end
    C_SuperTrack.ClearSuperTrackedMapPin=function()
        state.gpsClears=state.gpsClears+1;state.calls=state.calls+1
        if state.gpsMode=="taxi"then state.gpsMode,state.gpsNode="idle",nil end
        event("SUPER_TRACKING_CHANGED")
    end
    C_SuperTrack.SetSuperTrackedQuestID=function(id)
        state.calls=state.calls+1;state.selectedQuest,state.userTracking=id,false
        state.gpsMode=id and id>0 and"quest"or"idle"
        event("SUPER_TRACKING_CHANGED")
    end
    C_SuperTrack.SetSuperTrackedUserWaypoint=function(value)
        state.calls=state.calls+1;state.userTracking=value
        state.gpsMode=value and"waypoint"or"idle"
        event("SUPER_TRACKING_CHANGED")
    end
    C_Navigation={GetFrame=function()return nil end,GetDistance=function()
        state.gpsReads=state.gpsReads+1
        error("no dungeon range queries")
    end}
    local oldHook=hooksecurefunc
    hooksecurefunc=function(target,method,callback)
        local original=target[method]
        target[method]=function(...)local result={original(...)};callback(...);return unpack(result)end
    end
    local function step(frames,seconds)
        seconds=seconds or 1/60
        for _=1,frames do
            state.gpsTime=state.gpsTime+seconds
            PC.Dungeons.viewport.scripts.OnUpdate(PC.Dungeons.viewport,seconds)
        end
        flush()
    end
    check(PC.Dungeons:Open(),"RFD replica opens when UnitPosition, best map and native map metadata are unavailable")
    equal(PC.Dungeons.selectedID,"razorfendowns","native instance ID alone chooses correct RFD static map")
    equal(PC.Dungeons.positionRecord,nil,"missing normal coordinate APIs stay visibly unavailable")
    step(60)
    equal(state.gpsWrites+state.gpsReads,0,"original GPS is off in default configuration")
    -- End of the marker fixture.
    check(not PC:SetSetting("dungeonDistancePosition",true),"removed distance setting cannot be enabled")
    PC:SetSetting("dungeonMarkerPosition",true)
    PC.Dungeons:FocusPlayer();step(45)
    equal(state.gpsWrites,0,"missing projection APIs cause no tracking writes")
    equal(state.gpsReads,0,"retired distance API remains unused")
    equal(PC.Dungeons.positionRecord,nil,"a known room or floor is never an exact coordinate")
    local bosses=0
    for _,marker in ipairs(PC.Dungeons.markers)do
        if marker:IsShown() and marker.category=="boss"then bosses=bosses+1 end
    end
    equal(bosses,6,"all RFD boss pins visible without a player position")
    hooksecurefunc=oldHook
    equal(#state.errors,0,"complete original GPS, projection and boss UI workflow stays error-free")
    scenarios=scenarios+1
end

do
    local PC,state,event,flush=setup()
    PC.db.showSources=false -- Explicit user choice remains independent of recipe filters.
    local p=PC.Professions
    local recipes={}
    local specifications={
        {id=990001,item=991001,name="Mode Ready",skill=50,known=false},
        {id=990002,item=991002,name="Mode High skill",skill=125,known=false},
        {id=990003,item=991003,name="Mode Requirement unknown",known=false},
        {id=990004,item=991004,name="Mode Known",skill=50,known=true},
        {id=990005,item=991005,name="Mode Knowledge unknown",skill=50},
        {id=990006,item=991006,name="Mode High level",skill=50,level=40,known=false},
    }
    local observed={id="vendor:995000",kind="vendor",npcID=995000,mapID=37,x=.7,y=.7,
        label="Observed mode vendor",offers={}}
    for index,spec in ipairs(specifications)do
        local npcID=994000+index
        recipes[spec.id]={id=spec.id,itemID=spec.item,professionID=171,requiredSkill=spec.skill,requiredLevel=spec.level,
            names={enUS=spec.name,deDE=spec.name},sources={{kind="vendor",sourceID=npcID,confirmed=true}}}
        p.data.sources["npc:"..npcID]={name=spec.name.." vendor",faction="Alliance",locations={{mapID=37,x=.1+index*.08,y=.2}}}
        if spec.known~=nil then state.recipeInfo[spec.id]={recipeID=spec.id,learned=spec.known}end
        observed.offers[tostring(spec.item)]={itemID=spec.item,professionID=171,name=spec.name}
    end
    p.data.recipes=recipes;p.recipeItemIndex=nil
    PC.Sources.store.records[observed.id]=observed
    event("TRADE_SKILL_SHOW");flush()
    PC:SetSetting("recipeDisplayMode","missing");flush()
    PC:Open();flush();local ui=PC.UI;ui:SetTab("recipes");flush()
    equal(#ui.entries,5,"normal view hides only the positively learned recipe")
    check(ui.summary:GetText():find("Missing · 5 of 6 recipes shown · 1 learned.",1,true),"the Missing count matches its visible rows")
    equal(ui.recipeButtons.missing.text,"Missing","main missing recipe mode has clear label")
    equal(ui.recipeButtons.skill,nil,"no skill filter can hide otherwise unlearned recipes")
    equal(ui.recipeButtons.all.text,"All","all own recipes remain an explicit option")
    local calls,quest=state.calls,state.selectedQuest
    local function catalogPins()
        local count=0
        for _,pin in ipairs(p:GetEntries(37))do if pin.npcID and pin.npcID>994000 and pin.npcID<995000 then count=count+1 end end
        return count
    end
    equal(catalogPins(),5,"source pins include an actual source whose personal knowledge is unknown")
    equal(#PC.Sources:RelevantOffers(observed),5,"observed vendor follows normal recipe visibility")
    for _,entry in ipairs(ui.entries)do check(entry.id~=990004,"learned recipe is the only excluded catalog row") end
    local unknown
    for _,entry in ipairs(ui.entries)do if entry.id==990005 then unknown=entry end end
    check(unknown and unknown.known==nil,"unknown learned state stays explicitly unknown")
    equal(unknown.learnable,nil,"visible catalog recipe does not promise current availability")
    local native=CreateFrame("Frame","WorldMapFrame",UIParent)
    native.ScrollContainer=CreateFrame("Frame",nil,native)
    PC.MapFilters:TryAttach();PC.MapFilters:Open();PC.MapFilters:SetTab("recipes")
    local filters=PC.MapFilters
    filters.recipeButtons.all.scripts.OnClick();flush()
    equal(PC.db.recipeDisplayMode,"all","native map recipe choice commits shared setting")
    equal(#ui.entries,6,"explicit All includes known and unknown catalog recipes")
    check(ui.summary:GetText():find("All · 6 of 6 recipes shown · 1 learned.",1,true),"All counts all personal recipes")
    ui.search:SetText("Mode Known");ui:Refresh()
    equal(#ui.entries,1,"a learned recipe is searchable in All")
    equal(ui.rows[1].entry.id,990004,"the learned recipe row is bound to the visible list")
    check(ui.summary:GetText():find("All · 1 of 6 recipes shown · 1 learned.",1,true),"search counts matching rows")
    ui.recipeButtons.missing:GetScript("OnClick")(ui.recipeButtons.missing);flush()
    equal(#ui.entries,0,"the same learned recipe is absent after clicking Missing")
    check(not ui.rows[1]:IsShown(),"filtering to no matches hides the previous row")
    check(ui.summary:GetText():find("Missing · 0 of 6 recipes shown · 1 learned.",1,true),"zero search results show zero visible recipes")
    ui.search:SetText("")
    ui.recipeButtons.all:GetScript("OnClick")(ui.recipeButtons.all);flush()
    equal(catalogPins(),6,"All source view retains the six confirmed actual vendor positions")
    equal(#PC.Sources:RelevantOffers(observed),6,"all mode includes observed known and unknown recipe sources")
    check(not ui.recipeButtons.all.enabled and not filters.recipeButtons.all.enabled,"both views select same current mode")
    equal(#p:GetNPCOffers(994004),0,"all mode does not badge already known recipe")
    equal(#p:GetNPCOffers(994005),0,"all mode does not badge unknown recipe knowledge")
    ui.scroll:SetVerticalScroll(160)
    filters.recipeButtons.missing.scripts.OnClick();flush()
    equal(ui.scroll:GetVerticalScroll(),0,"map filter change resets the main recipe list")
    equal(PC.db.recipeDisplayMode,"missing","main filter changes propagate back to map")
    check(not filters.recipeButtons.missing.enabled,"native map mode follows main choice")
    equal(#ui.entries,5,"normal choice restores unlearned and unknown recipes")
    ui:SetTab("settings");ui.settingsCategory="professions";ui:Refresh();flush()
    ui.settingsRecipeButtons.all.scripts.OnClick();flush()
    equal(PC.db.recipeDisplayMode,"all","settings category shares same persisted recipe preference")
    check(not filters.recipeButtons.all.enabled,"map filter follows category preference")
    equal(state.calls,calls,"all recipe filtering preserves navigation and runs no purchases/training")
    equal(state.selectedQuest,quest,"recipe filtering preserves native quest choice")
    check(PC.db.showSources==false,"recipe filtering never forces source layer on")
    equal(#PC.Waypoints:List(),0,"recipe filters add no saved destinations")
    state.combat=true
    equal(PC:SetSetting("recipeDisplayMode","skill"),false,"combat rejects stale shared recipe choice")
    equal(PC.db.recipeDisplayMode,"all","combat leaves current mode intact")
    state.combat=false
    local persisted=PahnsCodexDB
    local PM2,state2=setup(persisted)
    equal(PM2.db.recipeDisplayMode,"all","shared recipe preference survives reload")
    equal(state2.calls,0,"reloading a recipe filter never starts navigation")
    equal(#state.errors,0,"complete shared recipe mode workflow stays error-free")
    scenarios=scenarios+1
end

do
    local PC,state,_,flush=setup()
    PC:Open();flush()
    local ui=PC.UI
    local waypoint=assert(PC.Waypoints:Add(37,.15,.25,"Preview saved"))
    check(not ui:SetTab("waypoints"),"removed Targets tab stays unavailable during explicit map preview")
    PC:SetSetting("quietView",true);PC:SetSetting("showSources",false);flush()
    local calls,saved=state.calls,#PC.Waypoints:List()
    check(ui:ShowMap(waypoint.mapID,waypoint),"existing map preview API remains available without Targets tab");flush()
    equal(PC.Map.preview.label,"Preview saved","saved target Show delegates the exact point to map")
    equal(PC.Map.preview.x,.15,"saved point coordinates survive UI delegation")
    local marked=state.mapCanvas.acquisitions[1]
    check(marked and marked.isPreview and marked.isSelected,"explicit selected marker renders during quiet browsing")
    check(PC.db.quietView and not PC.db.showSources,"preview preserves chosen quiet/layer settings")
    equal(state.calls,calls,"explicit map preview never changes navigation")
    equal(#PC.Waypoints:List(),saved,"explicit map preview adds no destination")
    local showPoint=PC.Map.ShowPoint
    PC.Map.ShowPoint=function()return nil,"Specific marker failure"end
    ui.frame:Show();state.mapOpened=nil
    local shown,reason=ui:ShowMap(37,{mapID=37,x=.2,y=.3,label="Failed",kind="vendor"})
    check(not shown and reason=="Specific marker failure","UI returns actual map marker failure")
    equal(ui.status:GetText(),"Specific marker failure","UI presents actual failure reason")
    equal(state.mapOpened,nil,"failed point display does not silently fall back to blank map")
    PC.Map.ShowPoint=nil
    check(ui:ShowMap(47,{mapID=47,x=.3,y=.4,label="Legacy"}),"legacy map fallback only when point API absent")
    equal(state.mapOpened,47,"legacy fallback preserves supported map-opening behavior")
    PC.Map.ShowPoint=showPoint
    equal(#state.errors,0,"UI map preview success/failure workflow stays error-free")
    scenarios=scenarios+1
end

do
    local PC,state,_,flush=setup()
    PC:Open();flush()
    local ui=PC.UI
    PC:SetSetting("quietView",true);PC:SetSetting("showQuests",false)
    PC:SetSetting("enableMapTools",false);PC:SetSetting("enableWaypoints",false)
    PC:SetSetting("enableProfessions",false);PC:SetSetting("enableDungeons",false);flush()
    local foreign={uiMapID=37,position=CreateVector2D(.1,.2)}
    state.nativePoint=foreign;state.userTracking=true
    local calls,saved=state.calls,#PC.Waypoints:List()
    ui:SetTab("quests");ui.selection=THIRD;ui:Refresh()
    ui:Act("show");flush()
    local preview=PC.Map.preview
    check(preview and preview.questID==THIRD,"quest Show delegates accepted quest to common preview")
    equal(preview.mapID,47,"cross-zone quest Show opens actual destination map")
    equal(preview.x,.7,"cross-zone quest preview retains exact x")
    equal(preview.y,.6,"cross-zone quest preview retains exact y")
    equal(#state.mapCanvas.acquisitions,1,"quiet map shows only the explicitly inspected quest point")
    check(state.mapCanvas.acquisitions[1].isPreview,"quest point receives explicit preview highlight")
    check(not ui.frame:IsShown(),"successful quest Show closes the shared browser consistently")
    check(PC.db.quietView and not PC.db.showQuests,"quest inspection preserves quiet and passive layer preferences")
    equal(state.calls,calls,"quest map inspection leaves native navigation unchanged")
    check(state.nativePoint==foreign,"quest map inspection retains exact foreign waypoint")
    equal(#PC.Waypoints:List(),saved,"quest inspection adds no saved destinations")
    -- Supply the opened canvas as the attached frame, so the real settings
    -- callback runs ApplySettings through to its provider rather than TryAttach.
    function state.mapCanvas:GetScale()return 1 end
    PC.Map.frame=state.mapCanvas
    PC:SetSetting("showQuests",true);PC:SetSetting("showQuests",false);flush()
    equal(PC.Map.preview,nil,"an explicit quest display change clears the old inspected quest")
    equal(#state.mapCanvas.acquisitions,0,"quest display off leaves no preview marker behind")
    PC:SetSetting("quietView",false)
    check(PC.Map:ShowPoint(preview),"quest may be deliberately inspected again")
    PC:SetSetting("quietView",true);flush()
    equal(PC.Map.preview,nil,"enabling Browse map dismisses the current explicit preview")
    equal(#state.mapCanvas.acquisitions,0,"Browse map removes all existing own markers immediately")
    check(PC.Map:ShowPoint(preview),"a new explicit inspection is still available after the display choice")
    PC:SetSetting("enableQuests",false);flush()
    equal(PC.Map.preview,nil,"disabling quests removes the selected quest preview")
    equal(#state.mapCanvas.acquisitions,0,"disabled quest module leaves no extra marker")
    check(state.nativePoint==foreign,"disabling inspected quest preserves foreign navigation")
    PC:SetSetting("enableQuests",true);flush()
    equal(PC.Map.preview,nil,"reenabling quests does not resurrect a cleared preview")
    equal(state.calls,calls,"reenabling quests starts no navigation")
    equal(#state.errors,0,"quiet independent quest-preview workflow stays error-free")
    scenarios=scenarios+1
end

do
    local PC,state,_,flush=setup()
    PC:Open();flush()
    local ui=PC.UI
    local entry={id="source:vendor",mapID=37,x=.31,y=.48,label="Recipe vendor",kind="vendor"}
    ui:SetTab("recipes")
    ui:ChooseDestination("Recipe source",{entry});ui.selection=ui.entries[1].id;ui:Refresh()
    equal(ui.navigate:GetText(),"Navigate","source primary action is consistent with other destinations")
    check(ui.remove:IsShown(),"source choice has a return action without a separate Sources tab")
    local saved=#PC.Waypoints:List()
    ui:Act("navigate");flush()
    equal(PC.Waypoints:GetActive().label,"Recipe vendor","source list navigates directly to the chosen source")
    equal(PC.Waypoints:GetActive().x,.31,"source direct navigation retains exact x")
    equal(PC.Waypoints:GetActive().y,.48,"source direct navigation retains exact y")
    equal(#PC.Waypoints:List(),saved,"source navigation creates no saved-route entry")
    local calls=state.calls
    assert(PC.Waypoints:Add(entry.mapID,entry.x,entry.y,entry.label,{kind=entry.kind}));flush()
    equal(#PC.Waypoints:List(),saved+1,"source point can still be saved through the waypoint backend")
    equal(state.calls,calls,"saving a source does not change navigation")
    PC:SetSetting("enableWaypoints",false);flush()
    check(not PC.Waypoints:Add(entry.mapID,entry.x,entry.y,entry.label),"waypoint module switch independently disables saving")
    check(ui.navigate:IsEnabled(),"source Navigation remains available with its own parent module")
    check(ui.stop:IsEnabled(),"saved-route module switch keeps Stop available for an owned source destination")
    check(ui.activeLabel:GetText():find("Recipe vendor",1,true),"owned source destination remains visible independently of saved routes")
    ui.stop.scripts.OnClick();flush()
    equal(PC.Waypoints:GetActive(),nil,"Stop can clear an owned source while saved routes are disabled")
    ui:Act("navigate");flush()
    equal(PC.Waypoints:GetActive().kind,"vendor","source can navigate again with saved routes disabled")
    PC:SetSetting("enableProfessions",false);flush()
    check(not ui.navigate:IsEnabled(),"disabling the source parent disables source navigation")
    equal(PC.Waypoints:GetActive(),nil,"disabling source parent clears only its owned source target")
    equal(#state.errors,0,"source direct-navigation/save workflow stays error-free")
    scenarios=scenarios+1
end

do
    local PC,state,event,flush=setup()
    local native=CreateFrame("Frame","WorldMapFrame",UIParent)
    native:SetFrameStrata("MEDIUM");native:SetFrameLevel(12)
    native.ScrollContainer=CreateFrame("Frame",nil,native)
    WorldMapFrame=native
    local anchor=CreateFrame("Button",nil,native)
    local points={}
    for i=1,14 do points[i]={mapID=37,x=i/20,y=.3,label="Source "..i,kind="vendor",reference=true}end
    local calls,saved=state.calls,#PC.Waypoints:List()
    check(PC.UI:ChooseDestination("Nearby sources",points,anchor),"map cluster opens compact map-attached chooser")
    local ui=PC.UI
    check(ui.mapChooser and ui.mapChooser:IsShown(),"compact chooser is visible")
    equal(ui.frame,nil,"map chooser does not construct the full addon browser")
    equal(ui.mapChooser:GetParent(),native,"compact chooser belongs to the existing map")
    equal(ui.mapChooser:GetFrameStrata(),"DIALOG","chooser stays above medium native map")
    equal(#ui.mapChoiceRows,6,"chooser keeps a fixed six-row pool")
    equal(#ui.mapChoices,14,"paging retains every actual source")
    equal(state.calls,calls,"opening a cluster does not navigate")
    equal(ui.mapChoiceRows[1].entry.label,"Source 1","first page uses actual first source")
    local frames=state.frames
    ui.mapChoiceNext.scripts.OnClick();flush()
    equal(ui.mapChoiceRows[1].entry.label,"Source 7","next page exposes remaining actual destinations")
    ui.mapChoiceNext.scripts.OnClick();flush()
    equal(ui.mapChoiceRows[1].entry.label,"Source 13","last page retains exact remaining sources")
    check(not ui.mapChoiceRows[3]:IsShown(),"unused pooled rows are hidden on final page")
    equal(state.frames,frames,"paging creates no additional frames")
    ui.mapChoicePrevious.scripts.OnClick();flush()
    ui.mapChoiceRows[2].scripts.OnClick(ui.mapChoiceRows[2]);flush()
    equal(PC.Waypoints:GetActive().label,"Source 8","explicit compact-row click navigates to the chosen actual source")
    equal(PC.Waypoints:GetActive().x,.4,"compact chooser never navigates to a cluster centroid")
    equal(#PC.Waypoints:List(),saved,"compact source selection remains transient")
    check(not ui.mapChooser:IsShown()and ui.mapChoices==nil,"successful choice closes and clears the compact chooser")
    ui:ChooseDestination("Again",points,anchor);native:Hide()
    check(not ui.mapChooser:IsShown()and ui.mapChoices==nil,"closing native map clears the compact chooser")
    native:Show();ui:ChooseDestination("Combat",points,anchor)
    state.combat=true;event("PLAYER_REGEN_DISABLED");flush()
    check(not ui.mapChooser:IsShown(),"combat closes the compact map chooser")
    state.combat=false;event("PLAYER_REGEN_ENABLED");flush()
    ui:ChooseDestination("Disabled",points,anchor)
    PC:SetSetting("enableWaypoints",false);flush()
    check(not ui.mapChooser:IsShown()and ui.mapChoices==nil,"disabling waypoints closes and releases the compact map chooser")
    equal(#state.errors,0,"paged map-choice lifecycle stays error-free")
    scenarios=scenarios+1
end

do
    local PC,state,_,flush=setup()
    local native=CreateFrame("Frame","WorldMapFrame",UIParent)
    native:SetFrameStrata("HIGH");native.ScrollContainer=CreateFrame("Frame",nil,native)
    WorldMapFrame=native
    local anchor=CreateFrame("Button",nil,native)
    local stale={mapID=37,x=.4,y=.6,label="Old quest objective",kind="quest",questID=FIRST,
        destinationID="stale:objective",stage="objective"}
    local calls=state.calls
    check(PC.UI:ChooseDestination("Quest",{stale},anchor),"quest destinations can use the compact chooser")
    local row=PC.UI.mapChoiceRows[1]
    row.scripts.OnClick(row);flush()
    check(PC.UI.mapChooser:IsShown(),"failed stale quest destination remains available for visible feedback")
    check(PC.UI.mapChoiceStatus:GetText()~="","specific stale quest error is visible in compact chooser")
    equal(state.calls,calls,"stale quest choice never changes navigation")
    PC.UI:CloseMapChooser()
    local actual=PC.Quests:GetDestinations(FIRST)[1]
    check(PC.UI:ChooseDestination("Actual quest",{actual},anchor),"current validated quest is selectable")
    PC.UI.mapChoiceRows[1].scripts.OnClick(PC.UI.mapChoiceRows[1]);flush()
    equal(PC.Waypoints:GetActive().questID,FIRST,"compact quest choice uses validated quest navigation")
    equal(PC.Waypoints:GetActive().destinationID,actual.destinationID,"compact quest choice preserves destination identity")
    equal(#PC.Waypoints:List(),0,"compact quest navigation creates no saved route")
    equal(#state.errors,0,"compact quest destination validation stays error-free")
    scenarios=scenarios+1
end

do
    local PC,state,_,flush=setup()
    PC:Open();flush()
    local ui=PC.UI
    local list=PC.Professions.List
    local reads=0
    PC.Professions.List=function(self)reads=reads+1;return list(self)end
    ui:SetTab("recipes");flush()
    check(reads>0,"visible recipe browser reads the catalogue")
    local before=reads
    ui:ScheduleRefresh();ui.frame:Hide()
    PC:SetSetting("recipeDisplayMode","all");flush()
    equal(reads,before,"queued and subsequent hidden refreshes perform no catalogue reads")
    check(ui.dirty,"hidden browser remembers that displayed data is stale")
    ui:Refresh();equal(reads,before,"direct refresh of hidden browser remains dormant")
    PC:Open();flush()
    equal(reads,before+1,"opening the browser refreshes current data once")
    check(not ui.dirty,"visible refresh clears dirty state")
    check(#ui.entries>0,"reopened browser retains the actual recipe catalog in All mode")
    ui:SetTab("settings");ui.settingsCategory="worldMap";ui:Refresh()
    check(not ui.checks.mapZoom and ui.checks.mapUnlocked:IsShown(),"retired zoom override leaves window controls available")
    equal(#state.errors,0,"dormant shared-browser lifecycle stays error-free")
    scenarios=scenarios+1
end

do
    local PC,state,_,flush=setup()
    PC:Open();flush()
    local native=CreateFrame("Frame","WorldMapFrame",UIParent)
    native:SetSize(1024,768);native:SetFrameLevel(10);native:SetFrameStrata("MEDIUM")
    native.ScrollContainer=CreateFrame("Frame",nil,native);native.ScrollContainer:SetSize(900,600)
    function native:GetMapID()return 37 end
    WorldMapFrame=native
    PC.DungeonMap:TryAttach(native)
    local ui=PC.UI
    check(ui:SetTab("dungeons"),"Dungeons opens the shared Guide catalogue")
    check(PC.DungeonGuide:Open("ragefire"),"Guide selects the requested dungeon")
    local calls=state.calls
    PC.DungeonGuide.mapButton.scripts.OnClick();flush()
    check(PC.DungeonMap:IsEmbedded(),"chosen Guide dungeon opens within the visible native map")
    equal(PC.Dungeons.selectedID,"ragefire","chosen map uses the explicitly selected dungeon")
    check(not ui.frame:IsShown(),"successful dungeon map selection closes the catalogue")
    equal(native:GetMapID(),37,"opening selected dungeon does not rewrite the native map identity")
    equal(state.calls,calls,"opening selected dungeon starts no navigation")
    PC.DungeonMap:Detach()
    PC:SetSetting("dungeonMapButton",false);flush()
    check(PC.DungeonGuide:Open("ragefire"),"Guide remains available when map integration is disabled")
    PC.DungeonGuide.mapButton.scripts.OnClick();flush()
    check(not PC.DungeonMap:IsEmbedded(),"disabled world-map integration never starts another view")
    check(not PC.Dungeons.frame:IsShown(),"disabled integration never falls back to a visible standalone map")
    check(PC.DungeonGuide.frame:IsShown(),"failed map action preserves the selected Guide page")
    equal(#state.errors,0,"shared dungeon catalogue/map integration stays error-free")
    scenarios=scenarios+1
end

do
    local PC,state,_,flush=setup()
    local launcher=PC.Launcher
    check(launcher and launcher.button and launcher.button:IsShown(),"addon launcher appears on the native minimap")
    local calls=state.calls
    launcher.button.scripts.OnClick(launcher.button,"LeftButton");flush()
    check(PC.UI.frame:IsShown(),"launcher left click opens the unified main window")
    launcher.button.scripts.OnClick(launcher.button,"RightButton");flush()
    check(PC.UI.frame:IsShown() and PC.UI.tab=="settings","launcher right click opens settings without closing a visible window")
    PC:SetSetting("showMinimapButton",false);flush()
    check(not launcher.button:IsShown(),"minimap launcher is independently optional")
    PC:SetSetting("showMinimapButton",true);flush()
    check(launcher.button:IsShown(),"launcher can be restored without reloading the UI")
    PC:SetSetting("enableMapTools",false);flush()
    check(launcher.button:IsShown(),"the settings launcher remains available with map tools disabled")
    equal(state.calls,calls,"launcher actions do not navigate or alter native tracking")
    equal(#state.errors,0,"launcher and unified settings workflow stay error-free")
    scenarios=scenarios+1
end

do
    local saved={settings={trainerBackgroundBrightness=.65,windowBackgroundBrightness=.6,trainerClassBackground=false}}
    local PC,state,event,flush=setup(saved)
    equal(PC.db.trainerBackgroundBrightness,1,"previous default darkening is replaced by actual opacity")
    equal(PC.db.windowBackgroundBrightness,1,"neutral scenes also replace default darkening with actual opacity")
    equal(PC.db.trainerClassBackground,false,"quieter presentation does not reset an artwork opt-out")
    check(PC:SetSetting("trainerBackgroundBrightness",.85),"user can still choose brighter artwork")
    PC:InitializeDatabase()
    equal(PC.db.trainerBackgroundBrightness,.85,"subsequent loads retain a deliberate brightness choice")
    check(PC:SetSetting("backgroundSaturation",5),"color strength accepts numeric setting input")
    equal(PC.db.backgroundSaturation,1,"color strength is bounded above")
    check(PC:SetSetting("backgroundSaturation",-1),"color strength accepts lower input")
    equal(PC.db.backgroundSaturation,0,"color strength is bounded below")
    check(not PC:SetSetting("backgroundSaturation",SECRET),"secret color strength is never persisted")
    equal(#state.errors,0,"presentation migration keeps initialization error-free")
    scenarios=scenarios+1
end

do
    local PC,state,event,flush=setup()
    PC.db.includeReferenceSources=true
    check(not PC:IsFeatureEnabled("includeReferenceSources"),"legacy saved preference cannot enable unconfirmed data")
    check(not PC:IsConfirmedRecord({reference=true}),"reference metadata is not confirmation")
    check(not PC:IsConfirmedRecord({confirmed=SECRET}),"restricted evidence does not establish confirmation")
    check(#PC.Professions:List()>0,"actual client recipe catalog remains visible before personal knowledge comparison")
    for _,row in ipairs(PC.Professions:ListTrainers()) do check(not row.reference,"historical trainers stay out of the actual list") end
    equal(#PC.Professions:SourceRows({id=999999,professionID=171,sources={{kind="vendor",sourceID=123,confirmed=false}}}),0,"unconfirmed recipe source is absent")
    check(PC.Fishing:GetSummary(1429):find("1–25",1,true),"reviewed Forever fishing facts remain visible")
    equal(#PC.Dungeons:GetEntries(1454),0,"native entrances have no addon replacement or fallback")
    local J=PC.DungeonGuide
    local seen,total={},0
    for _,kind in ipairs({"dungeons","raids"}) do
        for _,instance in ipairs(J:GetCatalog(kind)) do
            check(not seen[instance.id],"each dungeon or raid is listed only once")
            seen[instance.id]=true;total=total+1
        end
    end
    equal(total,43,"the Guide covers mapped instances and both new raid catalogs")
    local opened=0
    for _,instance in ipairs(PC.Dungeons:List()) do
        for _,candidate in ipairs(J:GetBosses(instance.id)) do
            check(J:Open(instance.id,candidate),"every catalogued boss can be selected in its own instance")
            equal(J.stop.id,candidate.id,"guide selection never retains the previous boss")
            local _,portrait=J:GetBossArt(J.stop,J.details)
            check(type(portrait)=="number" and portrait>0,"each currently catalogued boss has an exact current NPC or native portrait")
            local unique={}
            for _,item in ipairs(J.loot or {}) do
                check(not unique[item.itemID],"each selected encounter lists an item only once")
                check(not item.reference,"unconfirmed loot cannot reappear in another instance")
                unique[item.itemID]=true
            end
            flush();opened=opened+1
        end
    end
    check(opened>250,"all dungeon and raid encounter selections were exercised")
    equal(state.calls,0,"auditing the whole guide never creates a navigation target")
    local boss
    for _,row in ipairs(J:GetBosses("ruinsoflordaeron")) do if row.id=="ruinsoflordaeron:1:2"then boss=row;break end end
    check(boss and J:Open("ruinsoflordaeron",boss),"The Butcher example opens through the actual guide")
    local reference=J:GetReference("ruinsoflordaeron",boss)
    equal(reference.creatureID,250660,"The Butcher links to the confirmed Baron NPC in the same encounter")
    local _,display=J:GetBossArt(boss,J.details)
    equal(display,PC.Data.GuideNPCs[250660].displayID,"portrait uses the current confirmed native display ID")
    check(#J.loot>0,"The Butcher has positively observed Forever loot")
    local items={}
    for _,row in ipairs(J.loot)do
        check(not items[row.itemID],"each loot item occurs once")
        check(row.confirmed and not row.reference,"displayed supplement loot has positive evidence")
        items[row.itemID]=true
    end
    local rejected=J:GetLoot({reference={itemIDs={999999},confirmedLoot=false}})
    equal(#rejected,0,"unconfirmed loot is not added to the guide")
    equal(#state.errors,0,"confirmed-only workflows remain error-free")
    scenarios=scenarios+1
end

do
    local PC,state,event,flush=setup()
    local J=PC.DungeonGuide
    local before=#J:GetBosses("blackmawhold")
    PC:SetSetting("showDungeonBosses",false);flush()
    equal(#J:GetBosses("blackmawhold"),before,"map boss-position switch never removes the guide catalog")
    local ids={};local mopes
    for _,boss in ipairs(J:GetBosses("blackmawhold"))do
        local ref=J:GetReference("blackmawhold",boss)
        for _,id in ipairs(ref and ref.memberCreatureIDs or {})do check(not ids[id],"each Blackmaw rare has one guide entry");ids[id]=true end
        if boss.creatureID==247412 then mopes=boss end
    end
    check(ids[247412] and ids[250034] and ids[269151] and ids[269111],"new and previously skipped Blackmaw rares are included")
    check(mopes and J:Open("blackmawhold",mopes),"confirmed guide-only rare opens without a guessed floor or map point")
    check(#J.loot>0,"new rare has positively observed specific Forever drops")
    check(not PC.Dungeons:IsStopLocationConfirmed("blackmawhold",mopes),"identity confirmation is not location confirmation")
    equal(state.calls,0,"guide-only records never create a waypoint")
    local lower=J:GetBosses("lowerblackrock");local magus,lord=0,0
    for _,boss in ipairs(lower)do if boss.creatureID==9217 then magus=magus+1 elseif boss.creatureID==9218 then lord=lord+1 end end
    equal(magus,1,"Spirestone Lord Magus is listed separately once")
    equal(lord,1,"Spirestone Battle Lord is listed separately once")
    equal(#state.errors,0,"separate map and guide visibility stays error-free")
    scenarios=scenarios+1
end

do
    local PC,state,event,flush=setup()
    local previousRenderer=SetPortraitTextureFromCreatureDisplayID
    SetPortraitTextureFromCreatureDisplayID=function(texture,id)texture.displayID=id;return true end
    C_EncounterJournal=nil;EJ_GetEncounterInfo=nil
    PC.db.showDungeonBosses=true
    local D=PC.Dungeons
    local guide=PC.DungeonGuide
    local floors,shown=0,0
    for _,instance in ipairs(D:List())do
        for index,floorID in ipairs(instance.floorIDs)do
            check(D:Show(instance.id,index),"every supported floor opens without native encounter-position data")
            local expected=#D:GetBosses(instance.id,floorID)
            local count=0
            for _,marker in ipairs(D.markers)do
                if marker:IsShown()and marker.category=="boss"then
                    count=count+1
                    local art=D:GetBossPortrait(instance.id,marker.record)
                    check(art and art.displayID,"every placed boss uses its exact reviewed portrait")
                    equal(marker.Icon.displayID,art.displayID,"portrait is actually bound on the visible map marker")
                    check(marker.record.artworkPosition,"marker retains the coordinate space of its own artwork")
                    for _,other in ipairs(D.markers) do
                        if other~=marker and other:IsShown() then
                            local dx=marker.point[4]-other.point[4]
                            local dy=other.point[5]-marker.point[5]
                            local l,r,t,b=unpack(other.hitInsets)
                            check(dx<l-other.width/2 or dx>other.width/2-r or dy<t-other.height/2 or dy>other.height/2-b,
                                "another button intercepts the center of "..marker.record.id)
                        end
                    end
                    guide:Close()
                    marker.scripts.OnClick(marker)
                    check(guide.frame:IsShown() and guide.dungeonID==instance.id,"marker opens the correct Guide: "..marker.record.id)
                    equal(guide.stop.mapStopID or guide.stop.id,marker.record.id,"selected boss matches the clicked pin")
                    equal(guide.stop.mapFloorID or guide.stop.floorID,floorID,"selected boss keeps its floor")
                end
            end
            equal(count,expected,"all known positions on this floor survive a missing native journal API")
            floors=floors+1;shown=shown+count
        end
    end
    equal(floors,90,"all 90 supported dungeon and raid floors were drawn")
    check(shown>300,"the complete sourced boss-position catalog is visible")
    equal(state.calls,0,"restoring visual map markers never creates a waypoint")
    SetPortraitTextureFromCreatureDisplayID=previousRenderer
    scenarios=scenarios+1
end

do
    local PC,state,event,flush=setup()
    local D,J=PC.Dungeons,PC.DungeonGuide
    state.inside,state.instanceID,state.mapID,state.allowDungeonPositionReads=true,189,305,true
    C_EncounterJournal={
        GetInstanceForGameMap=function()return 1000 end,
        GetEncountersOnMap=function()return {{encounterID=500,mapX=.48,mapY=.25}} end,
        IsEncounterComplete=function()return true end,
    }
    EJ_GetEncounterInfoByIndex=function(index)if index==1 then return "Shared fight","",500 end end
    EJ_GetEncounterInfo=function()return "Shared fight","",500,nil,nil,1000,450 end
    check(D:Show("sm_cathedral",1))
    equal(#J:GetBosses("sm_cathedral"),3,"the Cathedral includes both bosses in encounter 450")
    for i,npc in ipairs({3976,3977}) do
        local marker=D.markers[i]
        check(marker.record.defeated and marker.Dead:IsShown(),"shared kill marks both portraits")
        marker.scripts.OnClick(marker)
        equal(J.details.reference.creatureID,npc,"native fight keeps individual identity")
        equal(J.bossTitle.text,marker.record.name,"individual name survives the journal merge")
        local loot={}
        for _,item in ipairs(J.loot) do loot[item.itemID]=true end
        equal(loot[7720]==true,npc==3977,"Whitemane keeps her own loot")
        equal(loot[7724]==true,npc==3976,"Mograine keeps his own loot")
    end
    C_EncounterJournal,EJ_GetEncounterInfo,EJ_GetEncounterInfoByIndex=nil,nil,nil
    state.inside,state.instanceID,state.mapID=false,nil,37
    check(J:Open("lowerblackrock"))
    for _,row in ipairs(J.bossRows) do
        if row.boss and row.boss.mapStopID then
            row.scripts.OnClick(row)
            local id=J.stop.id
            J.mapButton.scripts.OnClick();flush()
            equal(D:Get(D.selectedID).floorIDs[D.floorIndex],252,"Guide opens the common pin's floor")
            PC.DungeonMap.backButton.scripts.OnClick();flush()
            equal(J.stop.id,id,"return restores the individual rare")
        end
    end
    equal(#state.errors,0,"Guide handoffs remain error-free")
    scenarios=scenarios+1
end

do
    local PC,state,event,flush=setup()
    C_QuestLog.GetNumQuestLogEntries=function()return 1 end
    C_QuestLog.GetInfo=function()return {questID=93225,title="Carved Centaur Totems",isHeader=false,isHidden=false}end
    C_QuestLog.GetQuestObjectives=function()return {{text="Geschnitztes Zentaurentotem: 0/5",type="item",numRequired=5,numFulfilled=0,finished=false}}end
    C_QuestLog.IsComplete=function()return false end
    C_QuestLog.GetNextWaypoint=nil;C_QuestLog.GetNextWaypointForMap=nil;C_QuestLog.GetQuestsOnMap=nil
    PC.Quests:Refresh()
    local points=PC.Quests:GetEntries(1443)
    check(#points>100,"previously reviewed Horde totem locations are actually available when all native map APIs are absent")
    for _,point in ipairs(points)do equal(point.questID,93225,"source replacement belongs to the accepted Horde quest");check(point.confirmed and not point.reference,"reviewed quest facts are not silently discarded as offline references")end
    local zoom=1
    local canvas={GetMapID=function()return 1443 end,GetWidth=function()return 1000 end,GetHeight=function()return 668 end,GetCanvasScale=function()return zoom end}
    local markers=PC.Map:Cluster(points,canvas)
    equal(#markers,1,"Carved Centaur Totems shows one objective marker instead of a cloud of centaur spawns")
    equal(#markers[1].members,#points,"the actual totem source samples remain available behind the single marker")
    zoom=3;equal(#PC.Map:Cluster(points,canvas),1,"zooming retains the single totem objective marker")
    C_QuestLog.GetNextWaypoint=function(id)if id==93225 then return 1443,.57,.72 end end
    PC.Quests:Refresh();markers=PC.Map:Cluster(PC.Quests:GetEntries(1443),canvas)
    equal(#markers,1,"a real native quest target replaces the whole spawn cloud")
    equal(markers[1].x,.57,"the main marker uses the exact native target x")
    equal(markers[1].y,.72,"the main marker uses the exact native target y")
    equal(markers[1].nativeMethod,"GetNextWaypoint","native target remains identified independently of recorded source coverage")
    C_QuestLog.GetNextWaypoint=nil
    C_QuestLog.IsComplete=function()return true end
    PC.Quests:Refresh();points=PC.Quests:GetEntries(1443)
    equal(#points,2,"both reviewed samples of the same Horde finisher remain actual locations")
    local pins=PC.Map:Cluster(points,{GetMapID=function()return 1443 end,GetWidth=function()return 1000 end,GetHeight=function()return 668 end,GetCanvasScale=function()return 1 end})
    equal(#pins,1,"nearby samples of the same turn-in NPC produce one visible map marker")
    equal(points[1].npcID,5412,"Horde and Alliance turn-in NPCs are not mixed")
    equal(state.calls,0,"loading and drawing replacement quest data never navigates")
    scenarios=scenarios+1
end

do
    local PC,state,event,flush=setup()
    local foreign={uiMapID=47,position=CreateVector2D(.8,.9)}
    state.nativePoint,state.userTracking=foreign,true
    local calls=state.calls
    local opened={}
    QuestMapFrame_OpenToQuestDetails=function(id)opened[#opened+1]=id end
    PC.Waypoints.NavigatePoint=function()error("normal quest clicks must not navigate to source coordinates")end
    PC.Waypoints.Add=function()error("normal quest clicks must not save a map pin")end
    C_Map.SetUserWaypoint=function()error("normal quest clicks must not set a native user waypoint")end
    local record={kind="quest",questID=FIRST,label="Quest",details={},questArea=true,
        members={{questID=FIRST,label="Quest"},{questID=FIRST,label="Quest"}}}
    local lines={}
    GameTooltip={SetOwner=function()end,SetText=function()end,Show=function()end,Hide=function()end,
        AddLine=function(_,line)lines[#lines+1]=line end,IsOwned=function()return false end}
    PahnsCodexMapPinMixin.OnMouseEnter({record=record})
    for _,line in ipairs(lines)do
        check(not line:find("Click to",1,true),"quest tooltip contains no navigation or pin instruction")
        check(not line:find("recorded source",1,true),"quest tooltips omit recorded-source instructions")
    end
    PahnsCodexMapPinMixin.OnMouseClickAction({record=record},"LeftButton");flush()
    check(not PC.UI.frame or not PC.UI.frame:IsShown(),"a whole source area leaves the addon closed")
    equal(#opened,0,"ordinary addon quest clicks never write native quest focus")
    equal(PC.Quests.explicitQuestID,FIRST,"ordinary marker click records the quest selection")
    equal(state.calls,calls,"quest selection writes no user waypoint or tracking override")
    check(state.nativePoint==foreign,"an existing user waypoint is preserved")
    PC.Minimap:Click({kind="quest",questID=SECOND});flush()
    equal(opened[2],nil,"removed own minimap quest fragments have no stale click action")
    equal(state.calls,calls,"minimap quest selection creates no map pin")
    GameTooltip=nil
    QuestMapFrame_OpenToQuestDetails=nil;OpenQuestLog=nil
    check(PC.UI:ShowQuestDetails(FIRST),"own quest view remains usable without native detail UI")
    equal(PC.UI.tab,"quests","fallback opens the quest tab instead of source destinations")
    equal(PC.UI.selection,FIRST,"fallback focuses the selected quest")
    equal(state.calls,calls,"fallback quest details create no waypoint")
    state.combat=true
    check(not PC.UI:ShowQuestDetails(SECOND),"combat prevents a new quest-detail action")
    equal(PC.Quests.explicitQuestID,FIRST,"combat leaves the previous selection intact")
    scenarios=scenarios+1
end

do
    local PC,state,event,flush=setup()
    local native=CreateFrame("Frame","WorldMapFrame",UIParent)
    native.ScrollContainer=CreateFrame("Frame",nil,native);WorldMapFrame=native
    local opened
    QuestMapFrame_OpenToQuestDetails=function(id)opened=id end
    local first={kind="quest",questID=FIRST,mapID=37,x=.2,y=.3,label="First quest",details={}}
    local second={kind="quest",questID=SECOND,mapID=37,x=.2,y=.3,label="Second quest",details={}}
    local record={kind="quest",questID=FIRST,label="Two quests",members={first,first,second}}
    local calls=state.calls
    PC.Waypoints.NavigatePoint=function()error("choosing a quest is not coordinate navigation")end
    PahnsCodexMapPinMixin.OnMouseClickAction({record=record},"LeftButton")
    equal(PC.UI.mapChoiceAction,"quest","overlapping quests use a quest-selection action")
    equal(#PC.UI.mapChoices,2,"many sources of one quest appear once in the selection")
    equal(opened,nil,"overlapping markers do not silently select the first quest")
    local row=PC.UI.mapChoiceRows[2];row.scripts.OnClick(row);flush()
    equal(PC.Quests.explicitQuestID,SECOND,"the chosen quest is highlighted locally")
    check(not PC.UI.frame,"chooser rows do not open the addon")
    equal(opened,nil,"the chooser never enters native Lua quest details")
    equal(state.calls,calls,"choosing among quests creates no map pin")
    equal(PC.UI.mapChoiceAction,nil,"closing the quest chooser clears its action")
    check(PC.UI:ChooseDestination("Sources",{{kind="vendor",mapID=37,x=.3,y=.4,label="Vendor"}},native),"ordinary source selection remains available")
    equal(PC.UI.mapChoiceAction,nil,"a reused source chooser does not inherit quest-selection mode")
    scenarios=scenarios+1
end

do
    local PC,state,_,flush=setup(nil,nil,"enUS")
    local p,ui=PC.Professions,PC.UI
    local professions={}
    for _,recipe in pairs(p.data.recipes) do
        for _,id in ipairs(recipe.professionIDs) do professions[id]=true end
    end
    C_SkillInfo.GetSkillLineInfoByID=function(id)
        if professions[id] then return {skillID=id,rank=285,name="Profession "..id} end
    end
    p:RefreshProfessions()
    PC:Open();ui:SetTab("recipes");flush()
    local missing=0
    for id,record in pairs(p.data.recipes) do if p:OwnProfession(record) and p:GetKnown(id)~=true then missing=missing+1 end end
    for _,mode in ipairs({"missing","all"}) do
        ui:SetRecipeMode(mode);flush()
        equal(#ui.entries,mode=="all" and 1980 or missing,"recipe rows respect the known filter in every profession")
        local display=PC.RecipeList.display
        local seen,count={},0
        for start=1,#display,7 do
            ui.scroll:SetVerticalScroll((start-1)*PC.RecipeList.height)
            for i=1,math.min(7,#display-start+1) do
                local row=ui.rows[i]
                local entry=display[start+i-1]
                equal(row.entry,entry,"scrolling binds the current recipe or section")
                if not entry.heading then
                    check(not seen[entry.id],"no recipe appears in two sections")
                    seen[entry.id]=true;count=count+1
                    check(row.label.text~="" and row.label.text==entry.name,"every recipe has a visible title")
                    local icon=p.data.recipeIcons[entry.id]
                    check(type(icon)=="number" and icon>0 and icon~=136235 and icon~=134400,"every recipe has specific artwork")
                    check(row.icon:IsShown(),"recipe artwork is visible before item and spell data load")
                    equal(row.icon.texture,icon,"the bound row displays that recipe's verified texture")
                    check(not entry.name:find("^Spell %d+$"),"every remaining recipe has a name")
                end
            end
        end
        equal(count,#ui.entries,"section headers do not hide any recipes")
    end
    local expectedProductIcons={
        [12081]=133131, [7934]=134437, [1263082]=3622205, [1263056]=986482, [23664]=132560, [23665]=135044,
        [1301541]=7758826, [1301465]=7758823, [1301468]=7758825, [1301469]=7758819, [1301463]=7758822,
    }
    C_Spell={GetSpellTexture=function()return 136235 end}
    for id,icon in pairs(expectedProductIcons) do
        equal(ui:GetRecipeTexture(p.data.recipes[id]),icon,"actual equipment, consumable or device icon, recipe "..id)
    end
    local entry=p.data.recipes[1301541]
    C_Item={GetItemIconByID=function(id)if id==entry.craftedItemID then return 123456 end end}
    C_Spell.GetSpellTexture=function()return 132149 end
    equal(ui:GetRecipeTexture(entry),123456,"the current client product icon takes precedence over generic crafting art")
    C_Item.GetItemInfoInstant=function(id)return id,"","",nil,123457 end
    for _,placeholder in ipairs({0,"0",134400,"136235","Interface\\Icons\\Temp.blp","INTERFACE/ICONS/INV_MISC_QUESTIONMARK",SECRET}) do
        C_Item.GetItemIconByID=function()return placeholder end
        equal(ui:GetRecipeTexture(entry),123457,"the instant item lookup replaces a placeholder or an unavailable icon")
    end
    C_Item.GetItemIconByID=function()error("item not loaded")end
    C_Item.GetItemInfoInstant=function()return 1,"","",nil,123457 end
    equal(ui:GetRecipeTexture(entry),7758826,"only the matching item can override its verified default appearance")
    local unknown={id=99999999,professionID=197,itemIcon=134940}
    equal(ui:GetRecipeTexture(unknown),132149,"an uncatalogued ability can still use its live spell texture")
    C_Spell.GetSpellTexture=function()return "Interface/Icons/Temp.blp" end
    ui.spellTextures=nil
    equal(ui:GetRecipeTexture(unknown),134940,"a placeholder spell lets the recipe use its teaching item artwork")
    equal(#state.errors,0,"all profession rows render without errors")
    scenarios=scenarios+1
end

do
    local PC,state,event,flush=setup(nil,nil,"frFR")
    local p,ui=PC.Professions,PC.UI
    local requests=0
    C_Item={RequestLoadItemDataByID=function() requests=requests+1 end}
    C_Spell={GetSpellInfo=function(id) if id==11447 then return {name="Recette localisée"} end end}
    for _,id in ipairs(PC.professionIDs) do p.own[id]=300 end
    PC.db.recipeDisplayMode="all";p:Changed()
    PC:Open();ui:SetTab("recipes");flush()
    ui.search:SetText("Recette localisée");ui:Refresh()
    equal(#ui.entries,1,"localized client names are searchable")
    equal(ui.entries[1].id,11447,"localized lookup retains the verified spell")
    event("ITEM_DATA_LOAD_RESULT",251748,true);flush()
    ui.search:SetText("Adaptive Bracers");ui:Refresh()
    equal(#ui.entries,0,"client-only patterns never reappear after an item update")
    equal(requests,0,"the list never requests excluded teaching item names")
    local de=setup(nil,nil,"deDE")
    equal(de.Professions:GetName(de.ProfessionData.recipes[11447]),"Trunk des Wasserwandelns","verified recipes retain German names")
    equal(#state.errors,0,"localized recipe filters stay error-free")
    scenarios=scenarios+1
end

do
    for _,sample in ipairs({
        {"enUS","The Drowned City","Dungeon entrance","Level 35–40"},
        {"deDE","Die Versunkene Stadt","Dungeoneingang","Stufe 35–40"},
    }) do
        local PC,state,_,flush=setup(nil,nil,sample[1])
        OpenWorldMap(1434);flush();PC.Map:RefreshPins()
        local found=false
        for _,button in ipairs(PC.Map.buttons) do
            if button:IsShown() and button.record and button.record.dungeonID=="drownedcity" then
                button:GetScript("OnEnter")(button)
                equal(GameTooltip:GetText(),sample[2],"the existing entrance name is the tooltip title")
                equal(state.tooltipLines[1],sample[3],"the second line still identifies the entrance")
                equal(state.tooltipLines[2],sample[4],"the level range is directly below Dungeon entrance")
                equal(#state.tooltipLines,2,"the map tooltip contains exactly three lines including the title")
                found=true
            end
        end
        check(found,"the real map provider displays the Drowned City entrance")
    end
    scenarios=scenarios+1
end

print(string.format("integration: %d scenarios, %d assertions passed",scenarios,assertions))
