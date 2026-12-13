-- Direct native-map filtering changes shared display settings only.
local scenarios, assertions=0,0
local SECRET={}
local function check(value,message)
    assertions=assertions+1
    if not value then error(message or "assertion failed",2)end
end
local function equal(actual,expected,message)
    check(actual==expected,(message or "mismatch")..": "..tostring(actual).." ~= "..tostring(expected))
end
local display={"quietView","showQuests","showAvailableQuests","showPins","showInns","showFlightPoints","showPinCounts","showSources","showDungeonBosses","showMinimapPins","showLevels","showFishing","showBiomes","showBiomeItems","revealFog","questCurrentZoneOnly","showQuestOverview","showTurninOverview","showNormalQuests","showRepeatableQuests","showDailyQuests","showWeeklyQuests"}
local sources={"showVendorSources","showTrainerSources","showDropSources","showQuestSources","showObjectSources"}

local function setup(settings,options)
    options=options or{}
    local state={combat=false,frames=0,created={},changes={},nativeReads=0,nativeReplacements=0,nativeShows=0,nativeHides=0,nativeMenus={},nativeOpens=0,nativeCloses=0,nativeRefreshes=0,globalCloses=0,modifications={},sharedOpens=0,nativeObjectives=true}
    local events,callbacks={},{}
    local methods={}
    function methods:SetScript(name,fn)
        if self.native then state.nativeReplacements=state.nativeReplacements+1 end
        self.scripts[name]=fn
    end
    function methods:GetScript(name)return self.scripts[name]end
    function methods:HookScript(name,fn)
        local old=self.scripts[name]
        self.scripts[name]=function(...)if old then old(...)end;fn(...)end
    end
    function methods:Show()local old=self.shown;self.shown=true;if not old and self.scripts.OnShow then self.scripts.OnShow(self)end end
    function methods:Hide()local old=self.shown;self.shown=false;if old and self.scripts.OnHide then self.scripts.OnHide(self)end end
    function methods:IsShown()return self.shown end
    function methods:SetShown(value)if value then self:Show()else self:Hide()end end
    function methods:SetEnabled(value)self.enabled=value end
    function methods:SetChecked(value)self.checked=value end
    function methods:GetChecked()return self.checked end
    function methods:SetSize(width,height)self.width,self.height=width,height end
    function methods:SetWidth(value)self.width=value end
    function methods:SetHeight(value)self.height=value end
    function methods:GetHeight()return self.height end
    function methods:SetPoint(...)self.point={...}end
    function methods:GetPoint()return unpack(self.point or{})end
    function methods:ClearAllPoints()self.point=nil end
    function methods:SetText(text)self.text=text end
    function methods:SetTextColor(...)self.color={...}end
    function methods:SetTexture(value)self.texture=value end
    function methods:SetAtlas(value)self.atlas=value end
    function methods:SetHighlightTexture(value)self.highlight=value end
    function methods:SetBackdrop(value)self.backdrop=value end
    function methods:SetBackdropColor(...)self.backdropColor={...}end
    function methods:SetBackdropBorderColor(...)self.borderColor={...}end
    function methods:SetHitRectInsets(...)self.hitInsets={...}end
    function methods:SetFrameLevel(level)self.level=level end
    function methods:GetFrameLevel()return self.level or 1 end
    function methods:SetFrameStrata(strata)self.strata=strata end
    function methods:GetFrameStrata()return self.strata or"HIGH"end
    function methods:IsForbidden()return self.forbidden==true end
    for _,key in ipairs({"SetClampedToScreen","EnableMouse","SetWordWrap","SetJustifyH"})do methods[key]=function()end end
    function methods:EnableMouse(value)self.mouseEnabled=value end
    function methods:RegisterForClicks(...)self.registeredClicks={...}end
    function methods:SetPropagateMouseClicks(value)self.propagateClicks=value end
    local function make(parent)
        return setmetatable({parent=parent,scripts={},shown=false},{__index=methods})
    end
    function methods:CreateFontString()return make(self)end
    function methods:CreateTexture()return make(self)end
    CreateFrame=function(kind,name,parent,template)
        state.frames=state.frames+1
        local frame=make(parent)
        frame.kind,frame.template=kind,template
        state.created[#state.created+1]=frame
        if template=="BasicFrameTemplateWithInset"then frame.TitleText=make(frame)end
        if template=="UIRadioButtonTemplate"then frame.text=make(frame)end
        if template=="UICheckButtonTemplate"then frame.Text=make(frame)end
        if name then _G[name]=frame end
        return frame
    end
    UIParent=make();UISpecialFrames={}
    GameTooltip=make()
    function GameTooltip:IsOwned(owner)return self.owner==owner end
    function GameTooltip:SetOwner(owner)self.owner=owner end
    function GameTooltip:AddLine(text)self.line=text end
    C_Texture={GetAtlasInfo=function(atlas)
        if options.noAtlas or options.camelotAtlas and atlas:find("Map-Filter",1,true)then return nil end
        return {}
    end}
    WORLD_MAP_FILTER_LABEL_SHOW=nil
    MenuUtil,Menu,MenuVariants,AnchorUtil=nil,nil,nil,nil
    MenuResponse={Refresh=2}
    if options.nativeMenu then
        local function description(kind,text,selected,callback)
            local item={kind=kind,text=text,selected=selected,callback=callback,children={}}
            function item:SetTag(tag)self.tag=tag end
            function item:SetEnabled(enabled)self.enabled=enabled end
            function item:SetResponse(response)self.response=response end
            function item:SetTooltip(fn)self.tooltip=fn end
            function item:CreateTitle(text)local d=description("title",text);self.children[#self.children+1]=d;return d end
            function item:CreateButton(text,callback)local d=description("button",text,nil,callback);self.children[#self.children+1]=d;return d end
            function item:CreateCheckbox(text,selected,callback)local d=description("checkbox",text,selected,callback);self.children[#self.children+1]=d;return d end
            function item:CreateRadio(text,selected,callback)local d=description("radio",text,selected,callback);self.children[#self.children+1]=d;return d end
            return item
        end
        local function open(owner,root,anchor)
            state.nativeOpens=state.nativeOpens+1
            local menu=make(owner);menu.shown=true;menu.root,menu.anchor=root,anchor
            menu.level=(owner:GetFrameLevel()or 1)+501;menu.strata="FULLSCREEN_DIALOG"
            function menu:SetClosedCallback(fn)self.closed=fn end
            function menu:Close()
                state.nativeCloses=state.nativeCloses+1;self.shown=false
                if self.closed then self.closed(self,"explicit")end
            end
            function menu:ReinitializeAll()state.nativeRefreshes=state.nativeRefreshes+1 end
            state.nativeMenus[#state.nativeMenus+1]=menu
            return menu
        end
        MenuUtil={CreateContextMenu=function(owner,generator)
            local root=description("root")
            generator(owner,root)
            return open(owner,root,{context=true})
        end}
        if not options.contextOnly then
            MenuUtil.CreateRootMenuDescription=function(mixin)
                equal(mixin,"native-default","client chooses its own installed menu style")
                if options.brokenNative then error("native unavailable")end
                return description("root")
            end
            MenuVariants={GetDefaultMenuMixin=function()return "native-default"end}
            AnchorUtil={CreateAnchor=function(...)return {...}end}
            local manager={}
            function manager:OpenMenu(owner,root,anchor)return open(owner,root,anchor)end
            function manager:CloseMenus()state.globalCloses=state.globalCloses+1;error("never close unrelated menus")end
            Menu={GetManager=function()return manager end}
            if options.nativeShared and not options.noModifier then
                Menu.ModifyMenu=function(tag,callback)
                    state.modifications[#state.modifications+1]={tag=tag,callback=callback}
                    return {}
                end
            end
        end
    end
    GetLocale=function()return options.locale or "deDE"end
    local native=make(UIParent)
    native:SetScript("OnShow",function()state.nativeShows=state.nativeShows+1 end)
    native:SetScript("OnHide",function()state.nativeHides=state.nativeHides+1 end)
    native.native=true
    native.ScrollContainer=make(native)
    if options.nativeShared then
        local shared=make(native)
        shared.shown=not options.sharedHidden
        function shared:OpenMenu()
            if self.menu then return end
            state.sharedOpens=state.sharedOpens+1
            local root=MenuUtil.CreateRootMenuDescription("native-default")
            root:CreateTitle("Native Show:")
            root:CreateCheckbox("Native objectives",function()return state.nativeObjectives end,function()state.nativeObjectives=not state.nativeObjectives end)
            for _,entry in ipairs(state.modifications)do
                equal(entry.tag,"MENU_WORLD_MAP_TRACKING","only documented native world-map tag is extended")
                entry.callback(self,root)
            end
            local menu=Menu.GetManager():OpenMenu(self,root,{native=true})
            self.menu=menu
            menu:SetClosedCallback(function(closed)if self.menu==closed then self.menu=nil end end)
            state.sharedRoot=root
        end
        function shared:IsMenuOpen()return self.menu~=nil end
        shared.native=true
        native.WorldMapTrackingOptionsButton=shared
    end
    if options.late then WorldMapFrame=nil else WorldMapFrame=native end
    if options.noMouseAPI then MouseIsOver=nil
    else
        MouseIsOver=function(frame)
            if frame==state.over then return true end
            if frame==state.secretOver then return SECRET end
            return false
        end
    end
    local function forbidden()state.nativeReads=state.nativeReads+1;error("map filter must not query or change native game state")end
    C_Map={GetPlayerMapPosition=forbidden,SetUserWaypoint=forbidden,ClearUserWaypoint=forbidden}
    C_QuestLog={SetSelectedQuest=forbidden,SetMapForQuestPOIs=forbidden,GetNumQuestLogEntries=forbidden}
    C_SuperTrack={SetSuperTrackedQuestID=forbidden,SetSuperTrackedUserWaypoint=forbidden}
    C_TradeSkillUI={SetRecipeItemNameFilter=forbidden,SetOnlyShowMakeableRecipes=forbidden}
    ToggleWorldMap,OpenWorldMap,SendChatMessage,SetCVar=forbidden,forbidden,forbidden,forbidden
    native.GetMapID,native.SetMapID,native.AddDataProvider,native.RemoveAllPinsByTemplate=forbidden,forbidden,forbidden,forbidden
    local PC={db={mapFilterButton=true,enableMapTools=false,questDisplayMode="active",recipeDisplayMode="missing"},Util={},
        char={waypoints={{id=1,label="Keep"}},sources={offer="Keep"},selectedQuest=55}}
    for _,key in ipairs(display)do PC.db[key]=key~="quietView"and key~="showSources"end
    for _,key in ipairs(sources)do PC.db[key]=true end
    for key,value in pairs(settings or{})do PC.db[key]=value end
    assert(loadfile("tests/core_fixture.lua"))(PC)
    function PC.Util.IsPublic(value)return value~=SECRET end
    if options.highPins then
        function PC.Util.MapOverlayLevel(frame,offset)
            equal(frame,native,"shared overlay layer uses the attached map")
            return options.secretLayer and SECRET or 2000+offset
        end
    end
    function PC:IsCombat()return state.combat end
    function PC:IsFeatureEnabled(key)return (not key or self.db[key]~=false)end
    function PC:RegisterModule(name,module)self[name]=module end
    function PC:RegisterEvent(name,fn)
        if name=="GLOBAL_MOUSE_DOWN"and options.outsideUnsupported then return false end
        events[name]=fn;return true
    end
    function PC:RegisterCallback(name,fn)callbacks[name]=fn end
    function PC:SetSetting(key,value)
        if state.combat or self.db[key]==nil then return false end
        if key=="questDisplayMode"then
            if value~="active"and value~="watched"and value~="selected"then return false end
        elseif key=="recipeDisplayMode"then
            if value~="missing"and value~="skill"and value~="all"then return false end
        elseif type(value)~="boolean"then return false end
        state.changes[#state.changes+1]={key=key,value=value}
        self.db[key]=value
        if callbacks.SETTINGS_CHANGED then callbacks.SETTINGS_CHANGED(key,value)end
        return true
    end
    PC.DungeonMap={}
    function PC.DungeonMap:IsAvailable()
        return PC:IsFeatureEnabled("enableDungeons") and PC:IsFeatureEnabled("dungeonMapButton")
    end
    function PC.DungeonMap:IsEmbedded()return state.embedded==true end
    function PC.DungeonMap:ToggleView(anchor)
        state.dungeonToggles=(state.dungeonToggles or 0)+1
        state.toggleAnchor=anchor;state.embedded=not state.embedded
        return true
    end
    PC.Dungeons={}
    function PC.Dungeons:FocusPlayer()state.focusCalls=(state.focusCalls or 0)+1;return true end
    PC.UI={frame=make(UIParent)}
    function PC.UI:SetTab(tab)state.uiTab=tab end
    function PC:Open()
        state.uiOpens=(state.uiOpens or 0)+1
        self.UI.frame:SetShown(not self.UI.frame:IsShown())
    end
    assert(loadfile("PahnsCodex/Map/MapFilters.lua"))("PahnsCodex",PC)
    PC.MapFilters:Initialize()
    return PC,state,native,events,callbacks
end

local function find(root,text)
    for _,item in ipairs(root.children)do if item.text==text then return item end end
end

-- Native UI remains intact; the only eager resources are our small icon button.
do
    local PC,state,native=setup()
    equal(PC.MapFilters.frame,nil,"popup remains lazy")
    check(not PC.MapFilters.button:IsShown(),"closed map hides filter access")
    native:Show()
    check(PC.MapFilters.button:IsShown(),"normal map has optional independent access")
    check(not PC.db.enableMapTools,"attaching menu does not enable other map tools")
    equal(PC.MapFilters.button.width,32,"access is a small round icon, not a text panel button")
    check(PC.MapFilters.button.mouseEnabled,"visible filter explicitly receives its own mouse input")
    equal(PC.MapFilters.button.registeredClicks[1],"LeftButtonUp","left click is explicitly registered for the filter")
    equal(PC.MapFilters.button.propagateClicks,false,"filter clicks cannot be passed to map destinations underneath")
    equal(PC.MapFilters.icon.atlas,"Map-Filter-Button","available native Retail filter glyph is preferred")
    equal(PC.MapFilters.button.template,nil,"button does not inherit native tracking actions")
    PC.MapFilters.button.scripts.OnEnter(PC.MapFilters.button)
    equal(GameTooltip.text,"Map filter","button identifies the map filter on hover")
    PC.MapFilters.button.scripts.OnMouseDown()
    equal(PC.MapFilters.icon.atlas,"Map-Filter-Button-down","native pressed glyph")
    PC.MapFilters.button.scripts.OnMouseUp()
    equal(PC.MapFilters.icon.atlas,"Map-Filter-Button","mouse up restores native filter glyph")
    equal(state.nativeShows,1,"native map script is preserved")
    equal(state.nativeReplacements,0,"no native script replacement")
    equal(state.nativeReads,0,"access performs no character or navigation query")
    scenarios=scenarios+1
end

-- Missing native menu capabilities get the same simple checkbox presentation.
do
    local PC,state,native=setup()
    native:Show();check(PC.MapFilters:Open(),"fallback opens explicitly")
    local F=PC.MapFilters
    equal(F.frame.template,"BackdropTemplate","fallback uses native tooltip textures")
    equal(F.title.text,"Show:","gold menu header matches the reference")
    equal(F.frame.width,280,"fallback stays narrow")
    equal(F.frame.height,496,"fifteen layers, four submenus and two deliberate actions fit")
    equal(F.frame.backdropColor[1],0,"dark backdrop")
    check(F.frame.backdropColor[4]<1,"background remains slightly translucent")
    equal(F.tabButtons,nil,"there are no window-page tabs")
    equal(F.closeButton,nil,"there is no window close chrome")
    equal(F.frame.TitleText,nil,"there is no window title bar")
    equal(F.submenuButtons.recipes.Label.text,"Recipe display","extra modes live behind a small submenu row")
    F:SetTab("recipes")
    check(F.frame:IsShown()and F.submenus.recipes:IsShown(),"submenu opens beside the still-visible main menu")
    check(not F.submenus.sources:IsShown(),"only one adjoining submenu is visible")
    equal(F.frame.height,496,"submenu choice never turns main menu into a new page")
    F:SetTab("sources")
    check(F.submenus.sources:IsShown()and not F.submenus.recipes:IsShown(),"moving groups switches adjoining submenus")
    equal(F:SetTab("invalid"),false,"invalid group preserves state")
    equal(#UISpecialFrames,1,"one native Escape target")
    _G[UISpecialFrames[1]]:Hide()
    check(not F.frame:IsShown()and not F.submenus.sources:IsShown(),"Escape hides root and its child menu")
    equal(#state.changes,0,"browsing groups changes no preferences")
    equal(state.nativeReads,0,"menu layout does not read gameplay state")
    scenarios=scenarios+1
end

-- All display/source toggles use the same preferences and never force modules.
do
    local PC,state,native=setup({enableQuests=false,enableProfessions=false,enableDungeons=false,enableWaypoints=false})
    native:Show();PC.MapFilters:Open()
    local F=PC.MapFilters
    for _,key in ipairs(display)do
        local widget=F.checks[key]
        check(widget~=nil,"existing and new map option remains available: "..key)
        local old=PC.db[key];widget:SetChecked(not old);widget.scripts.OnClick(widget)
        equal(PC.db[key],not old,"map checkbox changes shared preference: "..key)
        equal(state.changes[#state.changes].key,key,"validated setter used: "..key)
        equal(widget:GetChecked(),not old,"visual check follows preference: "..key)
        check(widget.hitInsets[2]<0,"whole text row is clickable")
    end
    for _,key in ipairs(sources)do
        local widget=F.checks[key];widget:SetChecked(false);widget.scripts.OnClick(widget)
        equal(PC.db[key],false,"source toggle remains shared: "..key)
    end
    check(not PC.db.enableQuests and not PC.db.enableProfessions and not PC.db.enableDungeons and not PC.db.enableWaypoints,"preferences never force a disabled module on")
    equal(PC.char.waypoints[1].label,"Keep","saved routes survive filter changes")
    equal(PC.char.sources.offer,"Keep","source evidence is retained")
    equal(PC.char.selectedQuest,55,"selection is retained")
    equal(state.nativeReads,0,"display choices never change native navigation or filters")
    scenarios=scenarios+1
end

-- Radio groups and external changes remain shared; native font fields survive.
do
    local PC,state,native,_,callbacks=setup()
    native:Show();PC.MapFilters:Open();local F=PC.MapFilters
    for _,mode in ipairs({"watched","selected","active"})do
        F.modeButtons[mode].scripts.OnClick()
        equal(PC.db.questDisplayMode,mode,"quest mode commits shared enum")
        for value,button in pairs(F.modeButtons)do
            equal(button:GetChecked(),value==mode,"quest radio checked state")
            equal(button.enabled,value~=mode,"current quest choice is already selected")
        end
    end
    for _,mode in ipairs({"all","missing"})do
        F.recipeButtons[mode].scripts.OnClick()
        equal(PC.db.recipeDisplayMode,mode,"recipe choice commits shared enum")
        for value,button in pairs(F.recipeButtons)do
            equal(button:GetChecked(),value==mode,"recipe radio checked state")
            equal(button.enabled,value~=mode,"current recipe choice is selected")
            equal(button.Label,button.text,"native radio FontString is reused, not overwritten")
        end
    end
    check(F.recipeButtons.skill==nil,"recipe filter cannot hide unknown or above-skill recipes")
    equal(F:SetOption("recipeDisplayMode","learnable"),false,"invalid old enum rejected")
    PC.db.recipeDisplayMode="all";callbacks.SETTINGS_CHANGED("recipeDisplayMode","all")
    check(F.recipeButtons.all:GetChecked()and not F.recipeButtons.all.enabled,"external preferences update checked state")
    local E,_,english=setup(nil,{locale="enUS"})
    english:Show();E.MapFilters:Open()
    equal(E.MapFilters.title.text,"Show:","English native header")
    equal(E.MapFilters.recipeButtons.missing.labelText,"Missing","English recipe choice remains clear")
    scenarios=scenarios+1
end

-- The full native framework owns the actual black menu, checkmarks and submenus.
do
    local PC,state,native=setup(nil,{nativeMenu=true,highPins=true})
    native:Show();check(PC.MapFilters:Open(),"anchored native menu opens")
    local F=PC.MapFilters;local menu=F.nativeMenu;local root=menu.root
    equal(F.fallbackFrame,nil,"real client does not create fallback windows")
    equal(state.nativeOpens,1,"one native menu created")
    equal(root.tag,"MENU_PAHNSCODEX_MAP_FILTERS","only our own menu tag")
    equal(root.children[1].kind,"title","header is native gold title")
    equal(root.children[1].text,"Show:","title matches reference")
    local count=0
    for _,row in ipairs(root.children)do if row.kind=="checkbox"then count=count+1 end end
    equal(count,15,"native main view includes biome and item bonus checkboxes")
    check(find(root,"Zone level range")and find(root,"Fishing skill")and find(root,"Unexplored map areas"),"the root menu lists zone levels, fishing skill and unexplored areas")
    local recipes=find(root,"Recipe display")
    equal(recipes.kind,"button","recipe submenu is a native description, not a window tab")
    equal(#recipes.children,2,"native child menu has the two supported recipe modes")
    equal(menu.anchor[1],"BOTTOMLEFT","native menu opens above the lower-left button")
    check(menu.anchor[2]==F.button,"native menu is anchored to our own control")
    equal(menu.anchor[3],"TOPLEFT","menu rises above the selected control")
    equal(F.button.level,2040,"round control remains above the native pin stack")
    equal(menu.level,2541,"native framework retains its own NineSlice-safe menu stack")
    equal(menu.strata,"FULLSCREEN_DIALOG","native menu style and strata remain framework-controlled")
    equal(state.nativeReads,0,"native menu generation reads preferences only")
    scenarios=scenarios+1
end

-- Native checkbox/radio responders keep the menu open and remain navigation-free.
do
    local PC,state,native=setup({enableQuests=false,enableProfessions=false,showInns=false,showFlightPoints=false},{nativeMenu=true})
    native:Show();PC.MapFilters:Open();local F=PC.MapFilters;local menu=F.nativeMenu
    local quest=find(menu.root,"Quest objectives")
    local inns,flights=find(menu.root,"Inns"),find(menu.root,"Flight points")
    inns.callback()
    check(inns.selected() and not flights.selected(),"native menu toggles inns independently")
    flights.callback()
    check(inns.selected() and flights.selected(),"native menu can show both travel layers")
    local old=PC.db.showQuests;quest.callback()
    equal(PC.db.showQuests,not old,"native checkbox uses shared setter")
    equal(quest.selected(),not old,"native selection getter follows value")
    equal(quest.response,2,"checkbox selection refreshes rather than closing")
    check(F.nativeMenu==menu,"own selection callback does not close native parent")
    local recipe=find(menu.root,"Recipe display")
    local skill=find(recipe,"All")
    skill.callback()
    equal(PC.db.recipeDisplayMode,"all","native recipe mode is shared")
    check(skill.selected(),"native radio reflects committed recipe mode")
    equal(skill.response,2,"radio keeps its native submenu open")
    check(find(recipe,"Skill fits")==nil,"normal recipe choices do not hide unknown or above-skill recipes")
    find(find(menu.root,"Quest display"),"Tracked quests").callback()
    equal(PC.db.questDisplayMode,"watched","native quest mode is independent")
    for _,pair in ipairs({{"Normal","showNormalQuests"},{"Repeatable","showRepeatableQuests"},
        {"Daily","showDailyQuests"},{"Weekly","showWeeklyQuests"}}) do
        local option=find(find(menu.root,"Quest display"),pair[1].." quests")
        check(option.selected(),"each quest type starts visible")
        option.callback()
        check(not option.selected() and PC.db[pair[2]]==false,"native menu toggles only the matching type")
        equal(PC.db.questDisplayMode,"watched","type filters preserve tracking mode")
    end
    find(find(menu.root,"Source types"),"Recipe vendors").callback()
    equal(PC.db.showVendorSources,false,"native source checkbox updates shared filter")
    check(not PC.db.enableQuests and not PC.db.enableProfessions,"native choices do not enable parent features")
    equal(state.nativeReads,0,"native responders make no gameplay/API changes")
    scenarios=scenarios+1
end

-- Pooled native menu references are released before another menu can reuse them.
do
    local PC,state,native,_,callbacks=setup(nil,{nativeMenu=true})
    native:Show();PC.MapFilters:Open();local F=PC.MapFilters;local old=F.nativeMenu
    old:Close()
    equal(F.nativeMenu,nil,"native close callback relinquishes pooled menu")
    equal(F.frame,nil,"no stale active frame retained")
    old.foreign=true;F:Close()
    equal(state.nativeCloses,1,"cleanup cannot close a later foreign reuse")
    F:Open();local own=F.nativeMenu
    PC.db.showPins=false;callbacks.SETTINGS_CHANGED("showPins",false)
    equal(F.nativeMenu,nil,"external update closes stale native child checkmarks")
    check(not own:IsShown(),"only our owned native menu closes")
    F:Open();PC.db.mapFilterButton=false;callbacks.SETTINGS_CHANGED("mapFilterButton",false)
    check(not F.button:IsShown()and not F:IsOpen(),"feature off removes own access/menu")
    equal(state.globalCloses,0,"no global menu close ever used")
    equal(state.nativeReads,0,"menu lifetime requires no map/quest data")
    scenarios=scenarios+1
end

-- Combat closes both presentation paths and never reopens automatically.
do
    for _,nativeMenu in ipairs({false,true})do
        local PC,state,native,events=setup(nil,{nativeMenu=nativeMenu})
        native:Show();PC.MapFilters:Open();local F=PC.MapFilters
        local before=PC.db.showQuests;state.combat=true;events.PLAYER_REGEN_DISABLED()
        check(not F:IsOpen(),"combat closes owned menu")
        check(not F.button.enabled,"combat disables own filter access")
        equal(F:Open(),nil,"combat cannot reopen menu")
        equal(F:SetOption("showQuests",not before),false,"stale combat action is rejected")
        equal(PC.db.showQuests,before,"combat action changes no preference")
        state.combat=false;events.PLAYER_REGEN_ENABLED()
        check(F.button.enabled and not F:IsOpen(),"combat end restores access only")
    end
    scenarios=scenarios+1
end

-- Clicking a fallback submenu is inside the owned menu family, not an outside click.
do
    local PC,state,native,events=setup()
    native:Show();PC.MapFilters:Open();local F=PC.MapFilters
    F:SetTab("sources");state.over=F.submenus.sources;events.GLOBAL_MOUSE_DOWN()
    check(F:IsOpen(),"submenu interaction leaves root open")
    state.over=F.button;events.GLOBAL_MOUSE_DOWN();check(F:IsOpen(),"toggle mousedown is not an outside click")
    state.over=nil;state.secretOver=F.frame;events.GLOBAL_MOUSE_DOWN()
    check(F:IsOpen(),"unknown/secret mouse evidence does not close menu")
    state.secretOver=nil;events.GLOBAL_MOUSE_DOWN();check(not F:IsOpen(),"real outside click closes menu family")
    F:Open();F:SetTab("recipes");native:Hide()
    check(not F:IsOpen()and not F.submenus.recipes:IsShown(),"map close hides own root and submenu")
    native:Show();check(not F:IsOpen(),"map reopening never restores menus automatically")
    scenarios=scenarios+1
end

-- Explicit anchors, full-screen strata and late loading retain the usual lifecycle.
do
    local PC,state,native,events=setup(nil,{late=true,highPins=true})
    equal(PC.MapFilters.button,nil,"map is never force-loaded")
    WorldMapFrame=native;events.ADDON_LOADED("ADDON_LOADED","Blizzard_WorldMap")
    native:SetFrameStrata("FULLSCREEN");native:Show();local F=PC.MapFilters
    local anchor=CreateFrame("Button",nil,native)
    F:Open(anchor)
    equal(F.frame.point[2],anchor,"fallback anchors to deliberate custom owner")
    equal(F.frame.strata,"FULLSCREEN","owned menu follows full-screen map strata")
    equal(F.frame.level,2060,"fallback respects native pin-stack depth")
    state.over=anchor;events.GLOBAL_MOUSE_DOWN();check(F:IsOpen(),"custom anchor remains part of own menu family")
    local count=state.frames;F:Close();F:Open()
    equal(state.frames,count,"fallback frames are reused")
    equal(#UISpecialFrames,1,"Escape registration is not duplicated")
    local Q,_,map=setup(nil,{highPins=true,secretLayer=true})
    map:Show();Q.MapFilters:Open()
    equal(Q.MapFilters.frame.level,map:GetFrameLevel()+60,"unusable layer result never enters frame math")
    scenarios=scenarios+1
end

-- Disabled start is dormant; parent map comfort is not a requirement.
do
    local PC,state,native,_,callbacks=setup({mapFilterButton=false})
    native:Show();equal(state.frames,0,"disabled startup creates no owned UI")
    equal(PC.MapFilters:Open(),nil,"disabled access remains dormant")
    PC.db.mapFilterButton=true;callbacks.SETTINGS_CHANGED("mapFilterButton",true)
    check(PC.MapFilters.button:IsShown(),"reenabling exposes optional icon")
    equal(PC.MapFilters.frame,nil,"reenabling does not open menu")
    PC.MapFilters:Open();PC.db.mapFilterButton=false;callbacks.SETTINGS_CHANGED("mapFilterButton",false)
    check(not PC.MapFilters:IsOpen()and not PC.MapFilters.button:IsShown(),"disable hides only own UI")
    equal(PC.MapFilters:SetTab("sources"),false,"disabled stale submenu action rejected")
    scenarios=scenarios+1
end

-- Capability fallbacks do not force-load or modify missing native components.
do
    local PC,state,native=setup(nil,{nativeMenu=true,brokenNative=true})
    native:Show();check(PC.MapFilters:Open(),"broken native factory falls back to owned tooltip")
    check(PC.MapFilters.fallbackFrame~=nil and not PC.MapFilters.nativeMenu,"unsupported factory does not leave half-native state")
    local P,s,map=setup(nil,{nativeMenu=true,contextOnly=true})
    map:Show();P.MapFilters:Open()
    check(P.MapFilters.nativeMenu.anchor.context,"older context API remains supported when anchor API is absent")
    P.MapFilters:Close();equal(s.nativeCloses,1,"context capability is still closed via owned proxy only")
    local Q,_,m=setup(nil,{camelotAtlas=true})
    m:Show();equal(Q.MapFilters.icon.atlas,"common-dropdown-a-button","installed Camelot glyph is the verified fallback")
    scenarios=scenarios+1
end

-- The native filter has no duplicate PahnsCodex extension.
do
    local PC,state,native=setup(nil,{nativeMenu=true,nativeShared=true,locale="enUS"})
    local F=PC.MapFilters;native:Show()
    check(F.button and F.button:IsShown(),"one owned lower-left filter remains available")
    equal(next(state.modifications),nil,"native filter has no PahnsCodex menu modification")
    local stock=native.WorldMapTrackingOptionsButton
    stock:OpenMenu()
    check(not find(state.sharedRoot,"PahnsCodex"),"native filter never repeats the owned menu")
    F.button.scripts.OnClick()
    check(find(F.nativeMenu.root,"Quest objectives"),"owned button opens display controls directly")
    check(not find(F.nativeMenu.root,"Reference sources"),"unconfirmed sources cannot be enabled")
    F:Close();check(stock:IsMenuOpen(),"closing owned controls preserves the native menu")
    equal(state.nativeReplacements,0,"no native click script is replaced")
    scenarios=scenarios+1
end

-- Former toolbar actions live inside the filter and remain deliberate and lazy.
do
    local PC,state,native=setup()
    equal(state.frames,1,"only the existing optional round filter control is eager")
    native:Show();PC.MapFilters:Open();local F=PC.MapFilters
    equal(F.actionButtons.dungeon.Label.text,"Map view: Dungeon map","contextual action names the next map view")
    equal(F.actionButtons.settings.Label.text,"PahnsCodex settings","unified settings replace the removed footer entry")
    F.actionButtons.dungeon.scripts.OnClick()
    equal(state.dungeonToggles,1,"explicit fallback row delegates to owned view action")
    equal(state.toggleAnchor,F.button,"failure feedback can use the existing filter anchor")
    check(not F:IsOpen(),"deliberate navigation closes only the owned fallback menu")
    F:Open()
    equal(F.actionButtons.dungeon.Label.text,"Map view: World map","reopening reflects the hosted view")
    check(F.actionButtons.position:IsShown()and F.actionButtons.position.enabled,"hosted position control remains reachable without a toolbar")
    F.actionButtons.position.scripts.OnClick()
    equal(state.focusCalls,1,"explicit filter position action delegates to the existing controller")
    F:Open()
    F.actionButtons.dungeon.scripts.OnClick()
    check(not state.embedded,"same contextual action returns to the world map")
    F:Open();check(not F.actionButtons.position:IsShown(),"world-map browsing omits irrelevant dungeon focus row")
    equal(F.frame.height,496,"irrelevant focus row leaves no empty filter gap")
    F:Open();F.actionButtons.settings.scripts.OnClick()
    check(PC.UI.frame:IsShown(),"settings action shows the existing unified window")
    equal(state.uiTab,"settings","settings action selects the unified settings tab")
    equal(state.uiOpens,1,"hidden settings window is opened once")
    F:Open();F.actionButtons.settings.scripts.OnClick()
    check(PC.UI.frame:IsShown(),"reusing visible settings never toggles the main window closed")
    equal(state.uiOpens,1,"visible settings do not call the window toggle")
    equal(#state.changes,0,"navigation actions never modify preferences")
    equal(state.nativeReads,0,"action dispatch leaves native navigation and filters alone")
    scenarios=scenarios+1
end

-- Disabled parents, closed maps and combat reject even stale native responders.
do
    for _,nativeMenu in ipairs({false,true})do
        local PC,state,native=setup(nil,{nativeMenu=nativeMenu})
        native:Show();PC.MapFilters:Open();local F=PC.MapFilters
        local dungeon,settings
        if nativeMenu then
            dungeon=find(F.nativeMenu.root,"Map view: Dungeon map").callback
            settings=find(F.nativeMenu.root,"PahnsCodex settings").callback
        else
            dungeon=F.actionButtons.dungeon.scripts.OnClick
            settings=F.actionButtons.settings.scripts.OnClick
        end
        for _,key in ipairs({"mapFilterButton","enableDungeons","dungeonMapButton"})do
            PC.db[key]=false;dungeon()
            equal(state.dungeonToggles,nil,"stale dungeon action honors "..key)
            PC.db[key]=true
        end
        state.combat=true;dungeon();settings()
        equal(state.dungeonToggles,nil,"combat action does not change map view")
        equal(state.uiOpens,nil,"combat action does not create a settings window")
        state.combat=false;native:Hide();dungeon();settings()
        equal(state.dungeonToggles,nil,"hidden-map action cannot open a view")
        equal(state.uiOpens,nil,"hidden-map stale settings action is ignored")
        native:Show()
        PC.db.mapFilterButton=false;settings()
        equal(state.uiOpens,nil,"stale settings action respects the map filter button setting")
        PC.db.mapFilterButton=true
        PC.db.enableDungeons=false;F:Open()
        if not nativeMenu then check(not F.actionButtons.dungeon.enabled,"disabled dungeon integration disables its own row")end
        check(F:RunAction("settings"),"settings stay reachable when only dungeon support is disabled")
        equal(state.uiTab,"settings","independent settings access remains usable")
        equal(state.nativeReads,0,"blocked actions never touch native gameplay state")
    end
    scenarios=scenarios+1
end


-- The same lower-left control remains accessible in the embedded dungeon map.
do
    local PC,state,native=setup(nil,{nativeMenu=true,nativeShared=true,locale="enUS",highPins=true})
    local F=PC.MapFilters;native:Show();state.embedded=true;F:ApplySettings()
    check(F.button:IsShown(),"dungeon overlay retains the single owned control")
    equal(F.button.point[1],"BOTTOMLEFT","filter is clear of upper entrance controls")
    equal(F.button.point[5],24,"filter remains above coordinates")
    F.button.scripts.OnClick()
    check(find(F.nativeMenu.root,"Map view: World map"),"view action reflects the embedded map")
    equal(next(state.modifications),nil,"embedded view never appends a native duplicate")
    scenarios=scenarios+1
end

do
    local PC,state,native=setup({showPinCounts=false,showSources=true},{nativeMenu=true,nativeShared=true,locale="enUS",highPins=true})
    native:Show()
    local F=PC.MapFilters
    local chooserCloses=0
    PC.UI.CloseMapChooser=function()chooserCloses=chooserCloses+1 end
    check(F.button:IsShown(),"native filter presence never hides direct PahnsCodex access")
    F.button.scripts.OnClick()
    equal(chooserCloses,1,"opening filters dismisses the previous own destination chooser")
    local menu=F.nativeMenu
    check(menu and find(menu.root,"Quest objectives"),"clicking the filter icon opens the root menu")
    equal(state.sharedOpens,0,"direct click does not redirect into Blizzard's submenu")
    find(menu.root,"Quest objectives").callback()
    equal(PC.db.showQuests,false,"direct quest checkbox hides the own quest layer")
    find(menu.root,"Map group counts").callback()
    equal(PC.db.showPinCounts,true,"group numbers can be explicitly enabled")
    find(menu.root,"Browse map").callback()
    equal(PC.db.quietView,true,"Browse map enables the temporary quiet view")
    check(not PC.db.showQuests and PC.db.showPinCounts,"quiet browsing preserves the individual layer choices")
    find(menu.root,"Browse map").callback()
    equal(PC.db.quietView,false,"Browse map can restore the same layer choices")
    find(find(menu.root,"Source types"),"Drop sources").callback()
    equal(PC.db.showDropSources,false,"bag-shaped recipe drop markers have a direct source toggle")
    find(menu.root,"Profession sources").callback()
    equal(PC.db.showSources,false,"all additional recipe sources can also be hidden together")
    check(F.button:IsShown(),"changing filters leaves their access visible")
    F.button.scripts.OnClick()
    check(not F:IsOpen(),"clicking the icon again closes its own menu")
    equal(state.nativeReads,0,"display filters add no game-state queries or navigation mutations")
    equal(PC.char.selectedQuest,55,"filtering preserves quest selection")
    scenarios=scenarios+1
end

do
    local PC,_,native=setup(nil,{nativeMenu=false})
    local F=PC.MapFilters
    native:Show()
    F.button.scripts.OnLeave(F.button)
    F:Open()
    for id,button in pairs(F.submenuButtons) do
        button.scripts.OnEnter(button)
        equal(F.openSubmenu,id,"hover opens matching submenu")
        F.actionButtons.dungeon.scripts.OnEnter()
        equal(F.openSubmenu,nil,"hovering an action closes submenus")
        button.scripts.OnClick(button)
        equal(F.openSubmenu,id,"click opens matching submenu")
    end
    F:Close()
    scenarios=scenarios+1
end
do
    local PC,state,native=setup(nil,{nativeMenu=true})
    PC.Util.IsNumber=function(value)return type(value)=="number" end
    local values={[185]=true,[356]=true}
    PC.Professions={
        own={[185]=214,[356]=60},
        GetProfessionName=function(_,id)return id==185 and "Cooking" or "Fishing" end,
        MapFilter=function(_,key)return values[key]==true end,
        SetMapFilter=function(_,key,value)values[key]=value;return true end,
    }
    native:Show();PC.MapFilters:Open()
    local group=find(PC.MapFilters.nativeMenu.root,"My professions")
    local cooking,fishing=find(group,"Cooking"),find(group,"Fishing")
    check(cooking.selected() and fishing.selected(),"both learned professions appear in the native menu")
    cooking.callback()
    check(not cooking.selected() and fishing.selected(),"native profession choices are independent")
    find(group,"Filter vendors by skill").callback()
    check(values.vendorSkill and not values.trainerSkill,"native skill checks remain independent")
    check(not find(group,"Alchemy"),"no unlearned profession is offered")
    state.combat=true;fishing.callback()
    check(fishing.selected(),"stale native action is blocked during combat")
    scenarios=scenarios+1
end
print(string.format("MapFilters: %d scenarios, %d assertions passed",scenarios,assertions))
