local _, PC = ...
local T = PC.Translate or function(text) return text end

-- PahnsCodex' own display choices, rendered by Blizzard's menu framework where
-- available. Native filters, map providers and navigation targets are untouched.
local Filters = {tab="display"}
PC:RegisterModule("MapFilters", Filters)
local U = PC.Util
local WIDTH,ROW_HEIGHT=280,22

local Read = PC.Util.Read
local function Usable(frame)
    if not U.IsPublic(frame) or not frame then return false end
    if type(frame.IsForbidden)=="function" then
        local ok,value=Read(frame.IsForbidden,frame)
        if not ok or not U.IsPublic(value) or value~=false then return false end
    end
    return true
end
local function Enabled()
    if type(PC.IsFeatureEnabled)=="function" then return PC:IsFeatureEnabled("mapFilterButton") end
    return PC.db and PC.db.mapFilterButton~=false
end
local function Hide(frame)
    if Usable(frame) and type(frame.Hide)=="function" then frame:Hide() end
end
local function OverlayLevel(frame,offset)
    local ok,value=Read(U.MapOverlayLevel,frame,offset)
    if ok and U.IsPublic(value) and type(value)=="number" and value==value and value~=math.huge and value~=-math.huge then return value end
    return frame:GetFrameLevel()+offset
end
local function ShowTitle()
    if U.IsPublic(WORLD_MAP_FILTER_LABEL_SHOW) and type(WORLD_MAP_FILTER_LABEL_SHOW)=="string" then return WORLD_MAP_FILTER_LABEL_SHOW end
    return "Show:"
end

local display={
    {"showQuests",T("Quest objectives")},
    {"showAvailableQuests",T("Available quests")},
    {"showPins",T("Saved destinations")},
    {"showInns",T("Inns")},
    {"showFlightPoints",T("Flight points")},
    {"showPinCounts",T("Map group counts")},
    {"showSources",T("Profession sources")},
    {"showDungeonBosses",T("Boss positions")},
    {"showMinimapPins",T("Extra minimap markers")},
    {"showLevels",T("Zone level range")},
    {"showFishing",T("Fishing skill")},
    {"showBiomes",T("Biomes")},
    {"showBiomeItems",T("Biome item bonuses")},
    {"revealFog",T("Unexplored map areas")},
    {"quietView",T("Browse map")},
}
local sources={
    {"showVendorSources",T("Recipe vendors")},
    {"showTrainerSources",T("Trainers")},
    {"showDropSources",T("Drop sources")},
    {"showQuestSources",T("Quests as sources")},
    {"showObjectSources",T("Objects and containers")},
}
local groups={
    {id="quests",label=T("Quest display")},
    {id="sources",label=T("Source types")},
    {id="recipes",label=T("Recipe display")},
    {id="professions",label=T("My professions")},
}
local skillChecks={
    {"trainerSkill",T("Filter trainers by skill")},
    {"vendorSkill",T("Filter vendors by skill")},
}
local function ProfessionKey(key)
    return type(key)=="number" or key=="trainerSkill" or key=="vendorSkill"
end
local function Checked(key)
    if ProfessionKey(key) then
        return PC.Professions and PC.Professions:MapFilter(key) or false
    end
    return PC.db[key]==true
end
local function OwnedProfessions()
    local rows={}
    local professions=PC.Professions
    for id,skill in pairs(professions and professions.own or {}) do
        if U.IsNumber(skill) and skill>0 then
            rows[#rows+1]={id,professions:GetProfessionName(id) or tostring(id)}
        end
    end
    table.sort(rows,function(a,b)return a[2]<b[2]end)
    return rows
end
local questModes={
    {"active",T("Active quests")},
    {"watched",T("Tracked quests")},
    {"selected",T("Selection only")},
}
local recipeModes={
    {"missing",T("Missing")},
    {"all",T("All")},
}
local zoneLabel=T("Only in the current zone")
local questOptions={
    {"showQuestOverview",T("Available quests on overview maps")},
    {"showTurninOverview",T("Quest turn-ins on overview maps")},
    {"showNormalQuests",T("Normal quests")},
    {"showRepeatableQuests",T("Repeatable quests")},
    {"showDailyQuests",T("Daily quests")},
    {"showWeeklyQuests",T("Weekly quests")},
}
local settingsLabel=T("PahnsCodex settings")
local positionLabel=T("My position")

function Filters:IsDungeonView()
    local ok,embedded=Read(PC.DungeonMap and PC.DungeonMap.IsEmbedded,PC.DungeonMap)
    return ok and U.IsPublic(embedded) and embedded==true
end

function Filters:Actions()
    return self:IsDungeonView() and not (PC.DungeonMap and PC.DungeonMap.choosing) and {"dungeon","position","settings"} or {"dungeon","settings"}
end

function Filters:DungeonViewLabel()
    return self:IsDungeonView()
        and T("Map view: World map")
        or T("Map view: Dungeon map")
end

function Filters:CanRunAction(action)
    if not Enabled() or PC:IsCombat() or not Usable(self.worldMap) then return false end
    local ok,shown=Read(self.worldMap.IsShown,self.worldMap)
    if not ok or not U.IsPublic(shown) or shown~=true then return false end
    if action=="dungeon" or action=="position" then
        local module=PC.DungeonMap
        local got,available=Read(module and module.IsAvailable,module)
        if not got or not U.IsPublic(available) or available~=true then return false end
        if action=="position" then
            return self:IsDungeonView() and not module.choosing and PC.db.showDungeonPlayer~=false and PC.Dungeons and type(PC.Dungeons.FocusPlayer)=="function" or false
        end
        return type(module.ToggleView)=="function"
    end
    return action=="settings" and PC.UI and type(PC.UI.SetTab)=="function" and type(PC.Open)=="function" or false
end

function Filters:RunAction(action)
    -- Recheck stale native responders as well as disabled fallback rows. Close
    -- only our own menu; a shared Blizzard filter is never claimed by us.
    if not self:CanRunAction(action) then return false end
    local anchor=self:IsOpen() and self.anchor or self.button
    self:Close()
    if action=="dungeon" then return PC.DungeonMap:ToggleView(anchor) end
    if action=="position" then
        local ok,reason=PC.Dungeons:FocusPlayer()
        if not ok and type(PC.DungeonMap.ShowFailure)=="function" then
            PC.DungeonMap:ShowFailure(reason or PC.Dungeons.statusMessage,anchor)
        end
        return ok,reason
    end
    local frame=PC.UI.frame
    local ok,shown=Read(frame and frame.IsShown,frame)
    if not (ok and U.IsPublic(shown) and shown==true) then
        if not Read(PC.Open,PC) then return false end
    end
    return Read(PC.UI.SetTab,PC.UI,"settings")
end

function Filters:CloseSubmenus()
    for _,frame in pairs(self.submenus or{}) do Hide(frame) end
    self.openSubmenu=nil
end

function Filters:Close()
    -- Menu proxies are pooled. Close only the menu we opened, then release the
    -- reference synchronously; a later foreign menu may reuse that same frame.
    local menu=self.nativeMenu
    if menu then
        self.nativeMenu=nil
        if self.frame==menu then self.frame=self.fallbackFrame end
        Read(menu.Close,menu)
    end
    Hide(self.fallbackFrame)
    self:CloseSubmenus()
    if GameTooltip and Usable(self.button) and GameTooltip:IsOwned(self.button) then GameTooltip:Hide() end
end

function Filters:IsOpen()
    if self.nativeMenu then return true end
    return self.fallbackFrame and self.fallbackFrame:IsShown() or false
end

function Filters:SetOption(key,value)
    if not Enabled() or PC:IsCombat() then self:Refresh();return false end
    self.committing=true
    local ok,result
    if ProfessionKey(key) and PC.Professions then
        ok,result=pcall(PC.Professions.SetMapFilter,PC.Professions,key,value)
    else
        ok,result=pcall(PC.SetSetting,PC,key,value)
    end
    self.committing=nil
    if not ok then error(result,0) end
    if not self.nativeInput then self:Refresh() end
    return result
end

function Filters:UpdateLayer()
    if not Enabled() or not Usable(self.worldMap) then return end
    local strata=self.worldMap:GetFrameStrata()
    if self.button then
        self.button:SetFrameStrata(strata)
        self.button:SetFrameLevel(OverlayLevel(self.worldMap,40))
    end
    local order={BACKGROUND=1,LOW=2,MEDIUM=3,HIGH=4,DIALOG=5,FULLSCREEN=6,FULLSCREEN_DIALOG=7,TOOLTIP=8}
    -- Real native menus manage their own FULLSCREEN_DIALOG stack, child menu
    -- levels and pooled NineSlice resources. Only position our fallback UI.
    for _,frame in ipairs({self.fallbackFrame or false}) do
        if frame then
            frame:SetFrameStrata((order[strata] or 0)>(order.DIALOG) and strata or "DIALOG")
            frame:SetFrameLevel(OverlayLevel(self.worldMap,60))
        end
    end
    for _,frame in pairs(self.submenus or{}) do
        frame:SetFrameStrata((order[strata] or 0)>(order.DIALOG) and strata or "DIALOG")
        frame:SetFrameLevel(OverlayLevel(self.worldMap,70))
    end
end

function Filters:Refresh()
    if self.refreshing then return end
    if self.nativeMenu then Read(self.nativeMenu.ReinitializeAll,self.nativeMenu);return end
    if not self.fallbackFrame or not Enabled() then return end
    self.refreshing=true
    local combat=PC:IsCombat()
    for key,check in pairs(self.checks) do
        check:SetChecked(Checked(key))
        check:SetEnabled(not combat)
    end
    for value,button in pairs(self.modeButtons) do
        button:SetChecked(PC.db.questDisplayMode==value)
        button:SetEnabled(not combat and PC.db.questDisplayMode~=value)
    end
    for value,button in pairs(self.recipeButtons) do
        local selected=(PC.db.recipeDisplayMode or "missing")==value
        button:SetChecked(selected);button:SetEnabled(not combat and not selected)
    end
    if self.actionButtons then
        self.actionButtons.dungeon.Label:SetText(self:DungeonViewLabel())
        self.actionButtons.position:Hide()
        local actions=self:Actions()
        self.fallbackFrame:SetHeight(34+(#display+#groups+#actions)*ROW_HEIGHT)
        for index,action in ipairs(actions) do
            local button=self.actionButtons[action]
            button:ClearAllPoints();button:SetPoint("TOPLEFT",10,-27-(#display+#groups+index-1)*ROW_HEIGHT)
            button:SetEnabled(self:CanRunAction(action));button:Show()
        end
    end
    self.refreshing=nil
end

local function NativeResponse(description)
    if MenuResponse and MenuResponse.Refresh and type(description.SetResponse)=="function" then description:SetResponse(MenuResponse.Refresh) end
end

function Filters:PopulateMenu(root)
    if type(root.SetTag)=="function" then root:SetTag("MENU_PAHNSCODEX_MAP_FILTERS") end
    root:CreateTitle(ShowTitle())
    local function Change(key,value)
        self.nativeInput=true
        local ok,result=pcall(self.SetOption,self,key,value)
        self.nativeInput=nil
        if not ok then error(result,0) end
        return result
    end
    local function Checkbox(parent,key,label)
        local item=parent:CreateCheckbox(label,function()return Checked(key) end,
            function()Change(key,not Checked(key))end)
        if type(item.SetEnabled)=="function" then item:SetEnabled(not PC:IsCombat()) end
        NativeResponse(item)
        return item
    end
    local function Radio(parent,key,value,label)
        local item=parent:CreateRadio(label,function()return PC.db[key]==value end,function()Change(key,value)end)
        if type(item.SetEnabled)=="function" then item:SetEnabled(not PC:IsCombat()) end
        NativeResponse(item)
        return item
    end
    for _,option in ipairs(display) do Checkbox(root,option[1],option[2]) end
    local quest=root:CreateButton(groups[1].label)
    Checkbox(quest,"questCurrentZoneOnly",zoneLabel)
    for _,option in ipairs(questModes) do Radio(quest,"questDisplayMode",option[1],option[2]) end
    for _,option in ipairs(questOptions)do Checkbox(quest,option[1],option[2])end
    local source=root:CreateButton(groups[2].label)
    for _,option in ipairs(sources) do Checkbox(source,option[1],option[2]) end
    local recipe=root:CreateButton(groups[3].label)
    for _,option in ipairs(recipeModes) do
        Radio(recipe,"recipeDisplayMode",option[1],option[2])
    end
    local professions=root:CreateButton(groups[4].label)
    for _,option in ipairs(skillChecks) do Checkbox(professions,option[1],option[2]) end
    if type(professions.CreateDivider)=="function" then professions:CreateDivider() end
    local rows=OwnedProfessions()
    if #rows==0 then professions:CreateTitle(T("No own professions detected.")) end
    for _,row in ipairs(rows) do Checkbox(professions,row[1],row[2]) end
    if type(root.CreateDivider)=="function" then root:CreateDivider() end
    for _,action in ipairs(self:Actions()) do
        local id=action
        local label=id=="dungeon" and self:DungeonViewLabel() or id=="position" and positionLabel or settingsLabel
        local item=root:CreateButton(label,function()self:RunAction(id)end)
        if type(item.SetEnabled)=="function" then item:SetEnabled(self:CanRunAction(id)) end
    end
end

function Filters:OpenNative(anchor)
    if not MenuUtil then return false end
    local ok,menu
    if type(MenuUtil.CreateRootMenuDescription)=="function" and Menu and type(Menu.GetManager)=="function"
        and MenuVariants and type(MenuVariants.GetDefaultMenuMixin)=="function" and AnchorUtil and type(AnchorUtil.CreateAnchor)=="function" then
        ok,menu=pcall(function()
            local root=MenuUtil.CreateRootMenuDescription(MenuVariants.GetDefaultMenuMixin())
            self:PopulateMenu(root)
            return Menu.GetManager():OpenMenu(anchor,root,AnchorUtil.CreateAnchor("BOTTOMLEFT",anchor,"TOPLEFT",0,4))
        end)
    elseif type(MenuUtil.CreateContextMenu)=="function" then
        ok,menu=pcall(MenuUtil.CreateContextMenu,anchor,function(_,root)self:PopulateMenu(root)end)
    end
    if not ok or not Usable(menu) or type(menu.Close)~="function" or type(menu.SetClosedCallback)~="function" then
        if ok and Usable(menu) then Read(menu.Close,menu) end
        return false
    end
    self:CloseSubmenus();Hide(self.fallbackFrame)
    self.nativeMenu,self.frame=menu,menu
    menu:SetClosedCallback(function(closed)
        if self.nativeMenu==closed then
            self.nativeMenu=nil
            if self.frame==closed then self.frame=self.fallbackFrame end
        end
    end)
    self:UpdateLayer()
    return true
end

local function Label(parent,text,x,y,width,font)
    local label=parent:CreateFontString(nil,"OVERLAY",font or "GameFontHighlight")
    label:SetPoint("TOPLEFT",x,y);label:SetWidth(width);label:SetWordWrap(false);label:SetJustifyH("LEFT");label:SetText(text)
    return label
end

function Filters:BuildFallback()
    if self.fallbackFrame then return end
    local function Panel(name,parent,height)
        local frame=CreateFrame("Frame",name,parent,"BackdropTemplate")
        frame:SetSize(WIDTH,height);frame:SetClampedToScreen(true);frame:EnableMouse(true)
        frame:SetBackdrop({bgFile="Interface\\Tooltips\\UI-Tooltip-Background",edgeFile="Interface\\Tooltips\\UI-Tooltip-Border",
            tile=true,tileSize=16,edgeSize=12,insets={left=3,right=3,top=3,bottom=3}})
        frame:SetBackdropColor(0,0,0,.88);Read(frame.SetBackdropBorderColor,frame,.55,.55,.55,.95)
        frame:Hide()
        return frame
    end
    local frame=Panel("PahnsCodexMapFilters",self.worldMap,34+(#display+#groups+2)*ROW_HEIGHT)
    self.fallbackFrame,self.frame=frame,frame
    self.checks,self.modeButtons,self.recipeButtons,self.submenus,self.submenuButtons={},{},{},{},{}
    self.title=Label(frame,ShowTitle(),12,-9,WIDTH-24,"GameFontNormal")
    if type(UISpecialFrames)=="table" then table.insert(UISpecialFrames,"PahnsCodexMapFilters") end
    frame:SetScript("OnHide",function()self:CloseSubmenus()end)
    local function Choice(parent,key,text,y,mode)
        local radio=mode~=nil
        local button=CreateFrame("CheckButton",nil,parent,radio and "UIRadioButtonTemplate" or "UICheckButtonTemplate")
        button:SetSize(16,16);button:SetPoint("TOPLEFT",10,y)
        local label=button.Text or button.text
        if not label or type(label.SetText)~="function" then label=button:CreateFontString(nil,"OVERLAY","GameFontHighlight") end
        label:ClearAllPoints();label:SetPoint("LEFT",button,"RIGHT",5,0)
        label:SetWidth(WIDTH-50);label:SetWordWrap(false);label:SetJustifyH("LEFT");label:SetText(text)
        button.Label,button.labelText=label,text
        if type(button.SetHitRectInsets)=="function" then button:SetHitRectInsets(0,-(WIDTH-34),-3,-3) end
        button:SetScript("OnClick",function(widget)self:SetOption(key,radio and mode or(widget:GetChecked()and true or false))end)
        if not radio then self.checks[key]=button end
        return button
    end
    for index,option in ipairs(display) do Choice(frame,option[1],option[2],-30-(index-1)*ROW_HEIGHT) end
    for index,group in ipairs(groups) do
        local id=group.id
        local panel=Panel(nil,frame,id=="quests" and 38+(1+#questModes+#questOptions)*ROW_HEIGHT or(id=="sources" and 166 or 112))
        self.submenus[id]=panel
        Label(panel,group.label,12,-9,WIDTH-24,"GameFontNormal")
        local button=CreateFrame("Button",nil,frame)
        button:SetSize(WIDTH-20,ROW_HEIGHT);button:SetPoint("TOPLEFT",10,-27-(#display+index-1)*ROW_HEIGHT)
        button.Label=Label(button,group.label,20,-2,WIDTH-65)
        Label(button,">",WIDTH-37,-2,12,"GameFontNormal")
        button:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight","ADD")
        button:SetScript("OnClick",function()self:SetTab(id)end)
        button:SetScript("OnEnter",function()self:SetTab(id)end)
        self.submenuButtons[id]=button
    end
    self.actionButtons={}
    for index,action in ipairs({"dungeon","position","settings"}) do
        local id=action
        local button=CreateFrame("Button",nil,frame)
        button:SetSize(WIDTH-20,ROW_HEIGHT);button:SetPoint("TOPLEFT",10,-27-(#display+#groups+index-1)*ROW_HEIGHT)
        button.Label=Label(button,id=="dungeon" and self:DungeonViewLabel() or id=="position" and positionLabel or settingsLabel,4,-2,WIDTH-32)
        button:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight","ADD")
        button:SetScript("OnClick",function()self:RunAction(id)end)
        button:SetScript("OnEnter",function()self:CloseSubmenus()end)
        self.actionButtons[id]=button
    end
    Choice(self.submenus.quests,"questCurrentZoneOnly",zoneLabel,-30)
    for index,option in ipairs(questModes) do
        self.modeButtons[option[1]]=Choice(self.submenus.quests,"questDisplayMode",option[2],-30-index*ROW_HEIGHT,option[1])
    end
    for index,option in ipairs(questOptions)do
        Choice(self.submenus.quests,option[1],option[2],-30-(#questModes+index)*ROW_HEIGHT)
    end
    for index,option in ipairs(sources) do Choice(self.submenus.sources,option[1],option[2],-30-(index-1)*ROW_HEIGHT) end
    for index,option in ipairs(recipeModes) do
        local button=Choice(self.submenus.recipes,"recipeDisplayMode",option[2],-30-(index-1)*ROW_HEIGHT,option[1])
        self.recipeButtons[option[1]]=button
    end
    local professions=self.submenus.professions
    for index,option in ipairs(skillChecks) do Choice(professions,option[1],option[2],-30-(index-1)*ROW_HEIGHT) end
    local top=38+#skillChecks*ROW_HEIGHT
    local empty=Label(professions,T("No own professions detected."),12,-top,WIDTH-24)
    -- Create a checkbox only once per learned profession. Reopening this
    -- submenu also picks up professions learned or abandoned this session.
    self.fitProfessions=function()
        for key,button in pairs(self.checks) do if type(key)=="number" then button:Hide() end end
        local rows=OwnedProfessions()
        empty:SetShown(#rows==0)
        for index,row in ipairs(rows) do
            local y=-top-(index-1)*ROW_HEIGHT
            local button=self.checks[row[1]] or Choice(professions,row[1],row[2],y)
            button.Label:SetText(row[2])
            button:ClearAllPoints();button:SetPoint("TOPLEFT",10,y);button:Show()
        end
        professions:SetHeight(top+math.max(1,#rows)*ROW_HEIGHT+6)
    end
    self:UpdateLayer();self:Refresh()
end

-- Kept as a small compatibility entry point for callers selecting a group.
-- It opens an adjoining submenu; the main menu never becomes a tabbed window.
function Filters:SetTab(tab)
    if not Enabled() or PC:IsCombat() then return false end
    local id=tab=="display" and "quests" or tab
    if id~="quests" and id~="sources" and id~="recipes" and id~="professions" then return false end
    self.tab=tab
    if not self.fallbackFrame then return false end
    self:CloseSubmenus()
    if id=="professions" then self.fitProfessions() end
    local frame,button=self.submenus[id],self.submenuButtons[id]
    frame:ClearAllPoints();frame:SetPoint("TOPLEFT",button,"TOPRIGHT",3,5)
    frame:Show();self.openSubmenu=id;self:Refresh()
    return true
end

function Filters:Open(anchor)
    if not Enabled() then return nil,T("Map filters are disabled in settings.") end
    if PC:IsCombat() then return nil,T("Please try again after combat.") end
    self:TryAttach()
    if not Usable(self.worldMap) or not self.worldMap:IsShown() then return nil,T("Open the world map first.") end
    if PC.UI and type(PC.UI.CloseMapChooser)=="function" then PC.UI:CloseMapChooser() end
    anchor=Usable(anchor) and anchor or self.button
    if not Usable(anchor) then return nil,T("Map filters are unavailable.") end
    self.anchor=anchor
    if self:OpenNative(anchor) then return true end
    self:BuildFallback();self:CloseSubmenus()
    self.frame=self.fallbackFrame
    self.frame:ClearAllPoints();self.frame:SetPoint("BOTTOMLEFT",anchor,"TOPLEFT",0,4)
    self:UpdateLayer();self:Refresh();self.frame:Show()
    return true
end

local function SetIcon(texture,pressed)
    if not texture then return end
    for _,atlas in ipairs({pressed and "Map-Filter-Button-down" or "Map-Filter-Button",pressed and "common-dropdown-a-button-pressed" or "common-dropdown-a-button"}) do
        local available=true
        if C_Texture and type(C_Texture.GetAtlasInfo)=="function" then
            local ok,info=Read(C_Texture.GetAtlasInfo,atlas)
            available=ok and U.IsPublic(info) and type(info)=="table"
        end
        if available and type(texture.SetAtlas)=="function" and Read(texture.SetAtlas,texture,atlas) then return end
    end
    texture:SetTexture("Interface\\Minimap\\Tracking\\None")
end

function Filters:RefreshButton()
    if not Enabled() then Hide(self.button);return end
    local shown=Usable(self.worldMap) and self.worldMap:IsShown()
    if not self.button then self:CreateAccessButton() end
    if not Usable(self.button) then return end
    self:UpdateLayer()
    self.button:SetShown(shown)
    self.button:SetEnabled(not PC:IsCombat())
end

function Filters:CreateAccessButton()
    if self.button or not Usable(self.worldMap) then return end
    local worldMap,container=self.worldMap,self.worldMap.ScrollContainer
    local button=CreateFrame("Button",nil,worldMap)
    self.button=button
    button:EnableMouse(true)
    if type(button.RegisterForClicks)=="function"then button:RegisterForClicks("LeftButtonUp")end
    if type(button.SetPropagateMouseClicks)=="function"then button:SetPropagateMouseClicks(false)end
    button:SetSize(32,32);button:SetPoint("BOTTOMLEFT",container,"BOTTOMLEFT",8,24)
    local bg=button:CreateTexture(nil,"BACKGROUND")
    bg:SetTexture("Interface\\Minimap\\UI-Minimap-Background");bg:SetSize(25,25);bg:SetPoint("TOPLEFT",2,-4)
    local icon=button:CreateTexture(nil,"ARTWORK")
    icon:SetSize(20,20);icon:SetPoint("TOPLEFT",7,-6);SetIcon(icon,false)
    self.icon=icon
    local border=button:CreateTexture(nil,"OVERLAY")
    border:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder");border:SetSize(54,54);border:SetPoint("TOPLEFT")
    button:SetHighlightTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight","ADD")
    button:SetScript("OnMouseDown",function()SetIcon(icon,true)end)
    button:SetScript("OnMouseUp",function()SetIcon(icon,false)end)
    button:SetScript("OnClick",function()
        if not Enabled() or PC:IsCombat() then return end
        if self:IsOpen() then self:Close() else self:Open(button) end
    end)
    button:SetScript("OnEnter",function(widget)
        if not GameTooltip then return end
        GameTooltip:SetOwner(widget,"ANCHOR_RIGHT");GameTooltip:SetText(T("Map filter"));GameTooltip:Show()
    end)
    button:SetScript("OnLeave",function()if GameTooltip then GameTooltip:Hide()end end)
end

function Filters:TryAttach()
    if not Enabled() or PC:IsCombat() then return end
    if not self.worldMap then
        local worldMap=WorldMapFrame
        local container=worldMap and worldMap.ScrollContainer
        if not Usable(worldMap) or not Usable(container) or type(worldMap.HookScript)~="function" then return end
        self.worldMap=worldMap
        worldMap:HookScript("OnShow",function()self:ApplySettings()end)
        worldMap:HookScript("OnHide",function()self:Close();self:RefreshButton()end)
    end
    -- One entry point: our lower-left control. The original Blizzard menu
    -- remains its own menu, without a second copy of the PahnsCodex controls.
    self:RefreshButton()
end

function Filters:OnOutsideClick()
    if self.nativeMenu or not Enabled() or not self.fallbackFrame or not self.fallbackFrame:IsShown() then return end
    local frames={self.fallbackFrame,self.button,self.anchor}
    for _,frame in pairs(self.submenus or{}) do if frame:IsShown() then frames[#frames+1]=frame end end
    for _,frame in ipairs(frames) do
        local ok,over=Read(MouseIsOver,frame)
        if not ok or not U.IsPublic(over) then return end
        if over~=false then return end
    end
    self:Close()
end

function Filters:ApplySettings()
    if not Enabled() then self:Close();Hide(self.button);return end
    self:TryAttach();self:RefreshButton()
    if self.committing then return end
    -- Native submenus are pooled separately; an external preference update
    -- closes our own menu rather than leaving a stale child checkmark visible.
    if self.nativeMenu then self:Close()
    elseif self.fallbackFrame and self.fallbackFrame:IsShown() then self:Refresh() end
end

function Filters:Initialize()
    PC:RegisterEvent("ADDON_LOADED",function(_,name)
        if name=="Blizzard_WorldMap" or name=="Blizzard_MapCanvas" or name=="Blizzard_Menu" then self:ApplySettings() end
    end)
    PC:RegisterEvent("PLAYER_REGEN_DISABLED",function()self:Close();self:RefreshButton()end)
    PC:RegisterEvent("PLAYER_REGEN_ENABLED",function()self:ApplySettings()end)
    PC:RegisterEvent("GLOBAL_MOUSE_DOWN",function()self:OnOutsideClick()end)
    PC:RegisterCallback("SETTINGS_CHANGED",function()self:ApplySettings()end)
    self:TryAttach()
end
