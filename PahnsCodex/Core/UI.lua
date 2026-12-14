local addonName, PC = ...
local T = PC.Translate or function(text) return text end
local U = PC.Util
local UI = {tab = "quests", rows = {}}
PC:RegisterModule("UI", UI)

local S = {
    professionRanks = T("Profession ranks"), professionCooldowns=T("Profession cooldowns"), rankDungeonMap=T("Open dungeon map"),
    factions = T("Factions"), biomes = T("Biomes"), quests = T("Quests"), sources = T("Sources"), recipes = T("Recipes"), trainers = T("Trainers"), dungeons = T("Dungeons"), settings = T("Settings"),
    quiet = T("Browse map"), quietHint = T("Temporarily hide PahnsCodex markers. Your selections stay saved."),
    quietNote = T("PahnsCodex markers are hidden."),
    map = T("Open map"),
    label = T("Destination"), navigate = T("Navigate"), show = T("Show on map"), remove = T("Remove"),
    stop = T("Stop navigation"),
    track = T("Track"), untrack = T("Untrack"), clearSelection = T("Clear selection"),
    noQuests = T("Your quest log is empty."),
    active = T("Active destination: "),
    combat = T("Changes are available again after combat."),
    mapScale = T("Map size"), mapMove = T("Unlock map window movement"),
    showCoordinates = T("Show coordinates"), showLevels = T("Show zone level range"),
    showPins = T("Show saved destinations"), showSources = T("Show matching profession sources"),
    showQuests = T("Show quest destinations"), showPinCounts = T("Map group counts"), showSourceTooltips = T("Show profession sources in NPC tooltips"),
    modeActive = T("Active quests"), modeWatched = T("Tracked quests"), modeSelected = T("Selection only"),
    currentZone = T("Passive quest targets only in the current zone"),
    questHint = T("Quest objectives stay visible while browsing other areas. Available quests for your level appear in your current zone when their requirements are known."),
    showAvailableQuests = T("Show available quests on the viewed map"), availableQuest = T("available"),
    showNormalQuests=T("Normal quests"), showRepeatableQuests=T("Repeatable quests"),
    showDailyQuests=T("Daily quests"), showWeeklyQuests=T("Weekly quests"),
    showQuestOverview=T("Available quests on overview maps"), showTurninOverview=T("Quest turn-ins on overview maps"),
    nativeHint = T("Mouse wheel: zoom · Drag: pan · Nearby markers are grouped."),
    watched = T("tracked"), complete = T("ready to turn in"),
    details = T("Details"), debug = T("Copy diagnostics"),
    copyHint = T("Select the text and press Ctrl+C to copy."),
    mapUnavailable = T("The map is currently unavailable."),
    noMatches = T("No matching entries."), missing = T("Missing"), allRecipes = T("All"),
    known = T("Known"), notKnown = T("Not learned"), noLocation = T("No source location is known for this destination yet."),
    choose = T("Choose source"), back = T("Back"),
    showNavigation = T("Enable destination displays"), showWorldMarker = T("In-world destination diamond"), showDirectionArrow = T("Separate direction arrow"), navigationLocked = T("Lock direction arrow"), autoAdvance = T("Advance saved route on arrival"),
    showDungeonJournal = T("Use Dungeon Guide"), trainerClassBackground = T("Show class background for trainers"), trainerBackgroundBrightness = T("Class background brightness"), fog = T("Unexplored areas"), fogOpacity = T("Unexplored area darkness"),
    hideSquareQuestAreas = T("Hide quest areas on square minimaps (/reload)"),
    minimapPreview = T("Enable minimap panning (Ctrl + drag)"),
    showMinimapButton = T("Show minimap button"), showMinimapPins = T("Extra minimap markers"), showNPCIcons = T("Hint above matching NPCs"),
    revealFog = T("Reveal unexplored map areas"), showFishing = T("Show fishing requirements"),
    navigationScale = T("Navigation size"), pinScale = T("Marker size"), maxPins = T("Maximum markers"),
    missingSpells = T("Missing spells"), allSpells = T("All spells"), trainerLocations = T("Trainer locations"), chooseTrainer = T("Choose trainer"),
    general = T("General"), worldMap = T("World map"), markers = T("Markers"), navigation = T("Navigation"),
    enableMapTools = T("Enable map tools"), enableWaypoints = T("Enable saved destinations and routes"),
    enableQuests = T("Enable quest features"), enableProfessions = T("Enable profession and trainer info"), enableDungeons = T("Enable dungeon overview"),
    questClickSelection = T("Use explicit quest-log selections"), observeSources = T("Remember visited vendor and trainer offers"),
    showDungeonBosses = T("Show boss markers"),
    pulseRareBosses = T("Pulse the ring around visible rare bosses"),
    showRareWindow = T("Show rare boss window"),
    showDungeonRoutes = T("Show dungeon routes"), showDungeonPlayer = T("Show own dungeon position where available"),
    dungeonFollowPlayer = T("Follow my dungeon floor"), dungeonMapButton = T("Dungeon maps"),
    dungeonPosition = T("Dungeon position"),
    dungeonMarkerPosition = T("Use navigation for my position"),
    mapFilterButton = T("Show filters directly on the world map"),
    featureOff = T("This feature is disabled. You can enable it under Settings → General."),
    showVendorSources=T("Show recipe vendors"),showTrainerSources=T("Show trainers as sources"),showDropSources=T("Show drop sources"),
    showQuestSources=T("Show quests as recipe or training sources"),showObjectSources=T("Show objects and containers as sources"),
}

S.appearance=T("Backgrounds")
S.windowBackgrounds=T("Show window backgrounds")
S.windowBackgroundBrightness=T("Window background brightness")
S.backgroundSaturation=T("Color strength of all backgrounds")
S.backgroundOpacity=T("Opacity of all background images")
S.showCooldownWindow=T("Show profession cooldown window")
local symbolSliders={
    {"questAvailablePinScale",T("Available quests (!)")},
    {"questTurninPinScale",T("Quest turn-ins (?)")},
    {"questObjectivePinScale",T("Quest objectives")},
    {"waypointPinScale",T("Saved destinations")},
    {"innPinScale",T("Inns")},
    {"flightPinScale",T("Flight points")},
    {"trainerPinScale",T("Trainers")},
    {"vendorPinScale",T("Recipe vendors")},
    {"dropPinScale",T("Drop sources")},
    {"objectPinScale",T("Objects and containers")},
    {"entrancePinScale",T("Dungeon entrance")},
    {"bossPinScale",T("Boss positions")},
}
for _,option in ipairs(symbolSliders)do S[option[1]]=option[2]end

local MAIN_TABS={quests=true,recipes=true,trainers=true,dungeons=true,factions=true,biomes=true,settings=true}
local function ReturnTab(tab)
    return MAIN_TABS[tab] and tab~="dungeons" and tab or "quests"
end

local function Read(fn,...)
    if type(fn)~="function" then return nil end
    local ok,a,b,c=pcall(fn,...)
    if ok then return a,b,c end
end

local function Button(parent, text, width, callback)
    local button = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
    button:SetSize(width, 24)
    button:SetText(text)
    button:SetScript("OnClick", callback)
    return button
end

local function Label(parent, text, template)
    local label = parent:CreateFontString(nil, "OVERLAY", template or "GameFontNormal")
    label:SetText(text)
    label:SetJustifyH("LEFT")
    return label
end

local function Input(parent, width)
    local edit = CreateFrame("EditBox", nil, parent, "InputBoxTemplate")
    edit:SetAutoFocus(false)
    edit:SetSize(width, 24)
    edit:SetMaxLetters(160)
    edit:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
    return edit
end

function UI:SetStatus(message, failed)
    if not self.frame then return end
    self.status:SetText(U.Text(message))
    if PC.Factions and PC.Factions.active and PC.Factions.hint then PC.Factions.hint:SetShown(U.Text(message)=="") end
    if failed then self.status:SetTextColor(1, 0.35, 0.25) else self.status:SetTextColor(0.9, 0.85, 0.65) end
end

local function UsableFrame(frame)
    if not U.IsPublic(frame) or not frame then return false end
    if type(frame.IsForbidden)=="function" then
        local ok,forbidden=pcall(frame.IsForbidden,frame)
        if not ok or not U.IsPublic(forbidden) or forbidden~=false then return false end
    end
    return true
end

local function VisibleWorldMap()
    local frame=WorldMapFrame
    if not UsableFrame(frame) or type(frame.IsShown)~="function" then return end
    local ok,shown=pcall(frame.IsShown,frame)
    if ok and U.IsPublic(shown) and shown==true then return frame end
end

function UI:IsDestinationEnabled(entry)
    if not PC:IsFeatureEnabled() or not U.IsPublic(entry) or type(entry)~="table" then return false end
    if U.IsPublic(entry.waypointID) and entry.waypointID and entry.waypointID~=0 then return PC:IsFeatureEnabled("enableWaypoints") end
    local waypoints=PC.Waypoints
    if not waypoints or type(waypoints.IsEntryEnabled)~="function" then return false end
    -- Chooser row IDs belong to the UI. The navigation layer classifies an
    -- unsaved destination with id=0, independently of saved-route settings.
    local probe={id=0,kind=U.Text(entry.kind),questID=U.IsInteger(entry.questID) and entry.questID or nil,
        destinationID=U.IsInteger(entry.destinationID) and entry.destinationID or U.Text(entry.destinationID),stage=U.Text(entry.stage)}
    local allowed=Read(waypoints.IsEntryEnabled,waypoints,probe)
    return U.IsPublic(allowed) and allowed==true
end

function UI:NavigateDestination(entry)
    if PC:IsCombat() then return nil,S.combat end
    if not PC:IsFeatureEnabled() then return nil,S.featureOff end
    if not U.IsPublic(entry) or type(entry)~="table" then return nil,S.noLocation end
    if not self:IsDestinationEnabled(entry) then return nil,S.featureOff end
    if entry.rankID and PC.ProfessionRanks and not PC.ProfessionRanks:IsRankNeeded(entry.rankID) then
        return nil,S.noLocation
    end
    if PC.Availability and not PC.Availability:IsAvailable(entry.npcID) then
        return nil,PC.Availability:Reason(entry.npcID)
    end
    if U.IsPublic(entry.waypointID) and entry.waypointID and PC.Waypoints then
        return PC.Waypoints:Activate(entry.waypointID)
    end
    if U.IsInteger(entry.questID) and U.Text(entry.destinationID)~="" and U.Text(entry.stage)~="" and PC.Quests then
        return PC.Quests:Navigate(entry.questID,entry)
    end
    if PC.Waypoints and type(PC.Waypoints.NavigatePoint)=="function" then
        return PC.Waypoints:NavigatePoint(entry.mapID,entry.x,entry.y,entry.label or entry.name,{kind=entry.kind,sourceID=entry.sourceID})
    end
    return nil,S.noLocation
end

function UI:ShowMap(mapID,entry)
    if PC:IsCombat() then self:SetStatus(S.combat, true) return false end
    if not U.IsInteger(mapID) or mapID <= 0 then return false end
    if PC.Map and type(PC.Map.ShowPoint)=="function" then
        if not U.IsPublic(entry) or type(entry)~="table" or not U.IsPublic(entry.mapID) or entry.mapID~=mapID
            or not U.IsNumber(entry.x) or not U.IsNumber(entry.y) or entry.x<0 or entry.x>1 or entry.y<0 or entry.y>1 then
            self:SetStatus(S.noLocation,true);return false,S.noLocation
        end
        local shown,reason=PC.Map:ShowPoint(entry)
        if not shown then self:SetStatus(reason or S.mapUnavailable,true) end
        return shown and true or false,reason
    end
    local ok
    local open=C_Map and C_Map.OpenWorldMap or OpenWorldMap
    if type(open)=="function" then ok=pcall(open,mapID) end
    if not ok then self:SetStatus(S.mapUnavailable, true) end
    return ok and true or false
end

function UI:Selected()
    if not self.selection then return end
    for _, entry in ipairs(self.entries or {}) do
        if entry.id == self.selection then return entry end
    end
end

function UI:ReturnFromSource()
    local state=self.returnRecipeState;self.returnRecipeState=nil
    self:SetTab(ReturnTab(self.returnTab))
    if state and self.tab=="recipes" then
        self.selection=state.selection
        if self.search then self.search:SetText(state.query)end
        if self.scroll then self.scroll:SetVerticalScroll(state.scroll)end
        self:Refresh()
    end
end

local function HasMapPosition(point)
    return U.IsInteger(point.mapID) and point.mapID>0 and U.IsNumber(point.x) and U.IsNumber(point.y)
        and point.x>=0 and point.x<=1 and point.y>=0 and point.y<=1
end

-- Keep at most one expanded recipe while the list is visible. The same
-- snapshot serves hover, button state and the source chooser.
function UI:RecipeSources(entry)
    local p=PC.Professions
    if not p or not p.GetRecipeSources then return entry.sources or {} end
    if not p.listCache or self.sourceEntry~=entry or self.sourceFaction~=p.faction then
        self.sourceEntry,self.sourceFaction=entry,p.faction
        self.sourceChoices=p:GetRecipeSources(entry.id)
    end
    return self.sourceChoices
end

function UI:Act(action)
    if PC:IsCombat() then self:SetStatus(S.combat, true) return end
    if self.tab=="recipes" and self.recipeView=="cooldowns" then return end
    if self.tab=="points" and action=="remove"then self:ReturnFromSource();return end
    local entry = self:Selected()
    if not entry then return end
    local ok, reason
    if self.tab == "quests" then
        if action == "navigate" then ok, reason = PC.Quests:Navigate(entry.id)
        elseif action == "show" then
            if PC.Quests.ShowOnMap then ok, reason = PC.Quests:ShowOnMap(entry.id)
            else ok, reason = PC.Quests:Navigate(entry.id) end
        elseif action == "remove" then
            if entry.isWatched then ok, reason = PC.Quests:Untrack(entry.id)
            else ok, reason = PC.Quests:Track(entry.id) end
        end
    elseif self.tab == "points" then
        if entry.sourceInfoOnly then return end
        if action == "show" then
            if entry.professionRankSource and PC.ProfessionRanks then ok,reason=PC.ProfessionRanks:ShowSource(entry)
            else ok,reason=self:ShowMap(entry.mapID,entry)end
        elseif action == "navigate" then
            if entry.professionRankSource and PC.ProfessionRanks and not PC.ProfessionRanks:CanNavigateSource(entry)then return end
            ok,reason=self:NavigateDestination(entry)
        end
    elseif self.tab == "recipes" and entry.kind=="professionRank" and PC.ProfessionRanks then
        local choices=PC.ProfessionRanks:GetSources(entry.id)
        if #choices==0 then self:SetStatus(S.noLocation,false);return end
        if action=="show"then
            local mapped={};for _,source in ipairs(choices)do if PC.ProfessionRanks:CanShowSource(source)then mapped[#mapped+1]=source end end
            if #mapped==0 then self:SetStatus(S.noLocation,false);return end
            if #mapped==1 then
                local shown,why=PC.ProfessionRanks:ShowSource(mapped[1])
                if shown then self.frame:Hide()elseif why then self:SetStatus(why,true)end
                return shown,why
            end
            choices=mapped
        end
        self:ChooseDestination(entry.label,choices);return
    elseif self.tab == "recipes" then
        local choices=self:RecipeSources(entry)
        if #choices==0 then self:SetStatus(choices.hint or S.noLocation,false);return end
        -- The source list also covers drops and teachers without a waypoint.
        if action=="navigate" and #choices>1 then
            self:ChooseDestination(entry.name or entry.label,choices);return
        end
        local mapped={}
        for _,point in ipairs(choices) do if HasMapPosition(point) then mapped[#mapped+1]=point end end
        if #mapped==0 then self:SetStatus(choices[1].summary or choices[1].label or S.noLocation,false);return end
        if action=="show" and #mapped==1 then
            local shown,reason=self:ShowMap(mapped[1].mapID,mapped[1])
            if shown then self.frame:Hide() end
            return shown,reason
        end
        self:ChooseDestination(entry.name or entry.label,mapped);return
    elseif self.tab == "trainers" then
        if entry.kind=="training" then
            local choices=PC.Professions:GetTrainingSources(entry.id)
            if #choices==0 and entry.questHint then
                if not PC:IsSourceEnabled("quest") then self:SetStatus(S.featureOff,true);return end
                choices=PC.Professions:GetClassQuestSources(entry.questHint)
            end
            if #choices==0 then self:SetStatus(S.noLocation,true);return end
            if action=="show" and #choices==1 then
                local shown,why=self:ShowMap(choices[1].mapID,choices[1])
                if shown then self.frame:Hide() end
                return shown,why
            end
            self:ChooseDestination(entry.name or entry.label,choices);return
        elseif action=="show" then ok,reason=self:ShowMap(entry.mapID,entry)
        elseif action=="navigate" then ok,reason=PC.Waypoints:NavigatePoint(entry.mapID,entry.x,entry.y,entry.label or entry.name,{kind="trainer"})end
    end
    if not ok and reason then self:SetStatus(reason, true) end
    if ok and action == "show" then self.frame:Hide() end
    self:Refresh()
end

function UI:ChooseDestination(title,points,anchor)
    if PC:IsCombat() then return end
    if not PC:IsFeatureEnabled()then return nil,S.featureOff end
    if anchor~=nil and self:OpenMapChooser(title,points,anchor) then return true end
    self:CloseMapChooser()
    if not self.frame then self:Build() end
    if self.tab=="recipes" then
        self.returnRecipeState={selection=self.selection,query=self.search and self.search:GetText()or"",scroll=self.scroll and self.scroll:GetVerticalScroll()or 0}
    elseif self.tab~="points"then self.returnRecipeState=nil end
    self.returnTab=ReturnTab(self.tab~="points" and self.tab or self.returnTab)
    self.tempPoints={}
    for index,source in ipairs(points or{})do
        if type(source)=="table"then
            local point={};for key,value in pairs(source)do point[key]=value end
            -- Source IDs can identify one NPC with several actual locations.
            -- UI row identity must remain unique without changing quest IDs.
            point.sourceEntryID=point.id
            point.id="location:"..index
            point.label=point.label or point.name or point.npcName or title
            if self.tab=="recipes" and not point.professionRankSource and not HasMapPosition(point) then
                point.sourceInfoOnly=true
                point.label=point.summary or point.label
            end
            self.tempPoints[#self.tempPoints+1]=point
        end
    end
    self.choiceTitle=U.Text(title,S.choose)
    self:SetTab("points")
    self.frame:Show()
end

local MAP_CHOOSER_ROWS=6

function UI:ShowQuestDetails(questID)
    if PC:IsCombat() then return nil,S.combat end
    if not PC:IsFeatureEnabled("enableQuests") then return nil,S.featureOff end
    self:ShowMain()
    self:SetTab("quests")
    self.selection=questID
    self:Refresh()
    return true
end

function UI:ChooseQuest(title,points,anchor)
    if PC:IsCombat() then return nil,S.combat end
    if not PC:IsFeatureEnabled("enableQuests") then return nil,S.featureOff end
    if not U.IsPublic(points) or type(points)~="table" then return nil,S.noQuests end
    local choices,seen={},{}
    for _,point in ipairs(points or {}) do
        local id=U.IsPublic(point) and type(point)=="table" and point.questID
        if U.IsInteger(id) and id>0 and not seen[id] and PC.Quests
            and (PC.Quests:Get(id) or PC.Quests:GetAvailable(id)) then
            choices[#choices+1]=point;seen[id]=true
        end
    end
    if #choices==0 then return nil,S.noQuests end
    if #choices==1 then return PC.Quests:Select(choices[1].questID) end
    if anchor and self:OpenMapChooser(title,choices,anchor,"quest") then return true end
    return nil,S.noLocation
end

function UI:CloseMapChooser()
    if self.mapChooser then self.mapChooser:Hide() end
    self.mapChoices,self.mapChoiceAction=nil,nil
    for _,row in ipairs(self.mapChoiceRows or{})do row.entry=nil end
end

function UI:RefreshMapChooser()
    local points=self.mapChoices or{}
    local pages=math.max(1,math.ceil(#points/MAP_CHOOSER_ROWS))
    self.mapChoicePage=math.max(1,math.min(pages,self.mapChoicePage or 1))
    local offset=(self.mapChoicePage-1)*MAP_CHOOSER_ROWS
    for index,row in ipairs(self.mapChoiceRows)do
        local entry=points[offset+index]
        row.entry=entry
        row:SetShown(entry~=nil)
        if entry then
            local mixed=self.mapChoiceAction=="mixed"
            local quest=self.mapChoiceAction=="quest" or mixed and entry.kind=="quest" and entry.questID
            row.label:SetText(U.Text(quest and entry.label or entry.targetLabel or entry.label or entry.name,S.label))
            local suffix=entry.reference and T(" · Reference")or""
            local coordinate=U.IsNumber(entry.x) and U.IsNumber(entry.y) and string.format(" · %.1f, %.1f",entry.x*100,entry.y*100) or ""
            local category=quest and (entry.stage=="available" and S.availableQuest or entry.stage=="turnin" and S.complete or S.quests)
                or entry.serviceLabel or PC:GetMapName(entry.mapID)
            if quest and entry.recurrence then category=category.." · "..PC.Quests:RecurrenceLabel(entry.recurrence) end
            row.sub:SetText(category..coordinate..suffix)
        end
    end
    self.mapChoicePrevious:SetEnabled(self.mapChoicePage>1)
    self.mapChoiceNext:SetEnabled(self.mapChoicePage<pages)
    self.mapChoicePageLabel:SetText(string.format("%d / %d",self.mapChoicePage,pages))
    self.mapChoiceStatus:SetText("")
    self.mapChooser:SetHeight(110+math.min(MAP_CHOOSER_ROWS,#points)*40)
end

function UI:BuildMapChooser(worldMap)
    if self.mapChooser then
        self.mapChooser:SetParent(worldMap)
        return
    end
    local frame=CreateFrame("Frame","PahnsCodexMapChooser",worldMap,"TooltipBackdropTemplate")
    self.mapChooser=frame
    frame:SetSize(330,350)
    frame:SetClampedToScreen(true)
    frame:EnableMouse(true)
    frame:SetBackdropColor(.035,.035,.045,.96)
    local title=Label(frame,"","GameFontNormal")
    title:SetPoint("TOPLEFT",12,-12);title:SetWidth(270);title:SetWordWrap(false)
    self.mapChoiceTitle=title
    local close=Button(frame,"X",22,function()UI:CloseMapChooser()end)
    close:SetPoint("TOPRIGHT",-7,-6)
    self.mapChoiceRows={}
    for index=1,MAP_CHOOSER_ROWS do
        local row=CreateFrame("Button",nil,frame)
        row:SetSize(306,38);row:SetPoint("TOPLEFT",12,-42-(index-1)*40)
        row:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight","ADD")
        row.label=Label(row,"","GameFontHighlight")
        row.label:SetPoint("TOPLEFT",4,-3);row.label:SetWidth(295);row.label:SetWordWrap(false)
        row.sub=Label(row,"","GameFontHighlightSmall")
        row.sub:SetPoint("TOPLEFT",4,-21);row.sub:SetWidth(295);row.sub:SetWordWrap(false)
        row:SetScript("OnClick",function(button)
            if not button.entry then return end
            local ok,reason
            if UI.mapChoiceAction=="quest" or UI.mapChoiceAction=="mixed" and button.entry.kind=="quest" and button.entry.questID then
                ok,reason=PC.Quests:Select(button.entry.questID)
            else ok,reason=UI:NavigateDestination(button.entry) end
            if ok then UI:CloseMapChooser()
            else UI.mapChoiceStatus:SetText(reason or S.noLocation) end
        end)
        row:SetScript("OnEnter",function(button)
            if not button.entry or not GameTooltip then return end
            GameTooltip:SetOwner(button,"ANCHOR_RIGHT")
            GameTooltip:AddLine(U.Text(button.entry.label or button.entry.name,S.label),1,.82,0,true)
            for _,line in ipairs(button.entry.details or{})do
                if U.IsPublic(line)and type(line)=="string"then GameTooltip:AddLine(line,1,1,1,true)end
            end
            GameTooltip:Show()
        end)
        row:SetScript("OnLeave",function()if GameTooltip then GameTooltip:Hide()end end)
        self.mapChoiceRows[index]=row
    end
    self.mapChoiceStatus=Label(frame,"","GameFontHighlightSmall")
    self.mapChoiceStatus:SetPoint("BOTTOMLEFT",12,40)
    self.mapChoiceStatus:SetSize(306,24);self.mapChoiceStatus:SetWordWrap(true)
    self.mapChoiceStatus:SetTextColor(1,.4,.25)
    self.mapChoicePrevious=Button(frame,"<",35,function()
        UI.mapChoicePage=(UI.mapChoicePage or 1)-1;UI:RefreshMapChooser()
    end)
    self.mapChoicePrevious:SetPoint("BOTTOMLEFT",12,10)
    self.mapChoiceNext=Button(frame,">",35,function()
        UI.mapChoicePage=(UI.mapChoicePage or 1)+1;UI:RefreshMapChooser()
    end)
    self.mapChoiceNext:SetPoint("BOTTOMRIGHT",-12,10)
    self.mapChoicePageLabel=Label(frame,"")
    self.mapChoicePageLabel:SetPoint("BOTTOM",0,14)
    frame:SetScript("OnHide",function()
        UI.mapChoices,UI.mapChoiceAction=nil,nil
        for _,row in ipairs(UI.mapChoiceRows)do row.entry=nil end
        if GameTooltip then
            for _,row in ipairs(UI.mapChoiceRows)do
                if GameTooltip:IsOwned(row)then GameTooltip:Hide();break end
            end
        end
    end)
    if type(UISpecialFrames)=="table"then table.insert(UISpecialFrames,"PahnsCodexMapChooser")end
    frame:Hide()
end

function UI:OpenMapChooser(title,points,anchor,action)
    local worldMap=VisibleWorldMap()
    if not worldMap or not UsableFrame(anchor) or not PC:IsFeatureEnabled() or PC:IsCombat()
        or not U.IsPublic(points) or type(points)~="table" then return false end
    local valid={}
    for _,entry in ipairs(points)do
        if U.IsPublic(entry) and type(entry)=="table" and U.IsInteger(entry.mapID) and entry.mapID>0
            and U.IsNumber(entry.x)and U.IsNumber(entry.y)and entry.x>=0 and entry.x<=1 and entry.y>=0 and entry.y<=1 then
            valid[#valid+1]=entry
        end
    end
    if #valid==0 then return false end
    self:BuildMapChooser(worldMap)
    local frame=self.mapChooser
    self.mapChoices,self.mapChoicePage=valid,1
    self.mapChoiceAction=(action=="quest" or action=="mixed") and action or nil
    self.mapChoiceTitle:SetText(U.Text(title,S.choose))
    frame:ClearAllPoints()
    frame:SetPoint("TOPRIGHT",worldMap.ScrollContainer or worldMap,"TOPRIGHT",-8,-32)
    local strata=type(worldMap.GetFrameStrata)=="function"and worldMap:GetFrameStrata()or"HIGH"
    frame:SetFrameStrata((strata=="BACKGROUND"or strata=="LOW"or strata=="MEDIUM")and"DIALOG"or strata)
    local level=type(worldMap.GetFrameLevel)=="function"and worldMap:GetFrameLevel()or 0
    frame:SetFrameLevel(type(U.MapOverlayLevel)=="function"and U.MapOverlayLevel(worldMap,60)or level+60)
    if self.mapChooserMap~=worldMap then
        self.mapChooserMap=worldMap
        worldMap:HookScript("OnHide",function()
            if UI.mapChooserMap==worldMap then UI:CloseMapChooser()end
        end)
    end
    self:RefreshMapChooser()
    frame:Show()
    return true
end

function UI:ShowEntryTooltip(row)
    local entry = row.entry
    if not entry or entry.heading or not GameTooltip then return end
    GameTooltip:SetOwner(row, "ANCHOR_RIGHT")
    GameTooltip:AddLine(U.Text(entry.label or entry.title or entry.name, S.details), 1, 0.82, 0, true)
    if entry.kind=="professionCooldown" then
        GameTooltip:AddLine(PC.ProfessionCooldowns:Status(entry),1,1,1,true)
        if entry.readyAt>0 and type(date)=="function" then GameTooltip:AddLine(T("Ready at ")..date("%Y-%m-%d %H:%M",entry.readyAt),.8,.8,.8,true) end
    elseif self.tab == "quests" then
        for _, line in ipairs(entry.objectives or {}) do GameTooltip:AddLine(U.Text(line), 1, 1, 1, true) end
    elseif self.tab=="trainers" or self.tab=="points" then
        for _, line in ipairs(entry.details or {}) do
            if type(line) == "string" then GameTooltip:AddLine(line, 1, 1, 1, true) end
        end
    elseif self.tab=="recipes" then
        if entry.professionName then GameTooltip:AddLine(entry.professionName,1,1,1,true) end
        local state=entry.known==true and S.known or (entry.known==false and S.notKnown or nil)
        if state then GameTooltip:AddLine(state,1,1,1,true) end
        if U.IsNumber(entry.skillRequired) then GameTooltip:AddLine(T("Skill ")..entry.skillRequired,.8,.8,.8)end
        for _,line in ipairs(entry.details or {})do if type(line)=="string"then GameTooltip:AddLine(line,1,1,1,true)end end
        if not entry.kind then
            if PC.RecipeList and PC.RecipeList.active then
                GameTooltip:AddLine(T("Hover over the icon for a preview."),.6,1,.6,true)
            end
            local sources=self:RecipeSources(entry)
            local unique,seen={},{}
            for _,source in ipairs(sources)do
                local key=U.Text(source.kind)..":"..tostring(source.sourceID or source.id)
                if not seen[key]then unique[#unique+1]=source;seen[key]=true end
            end
            if sources.origin then GameTooltip:AddLine(U.Text(sources.origin),1,1,1,true) end
            if sources.item then GameTooltip:AddLine(U.Text(sources.item),1,1,1,true) end
            if sources.hint then GameTooltip:AddLine(U.Text(sources.hint),1,.82,0,true) end
            if #unique>0 then GameTooltip:AddLine(S.sources.." ("..#unique..")",1,.82,0,true)end
            for i=1,math.min(4,#unique)do
                local source=unique[i]
                GameTooltip:AddLine(U.Text(source.summary or source.label),1,1,1,true)
                if source.requirement then GameTooltip:AddLine(U.Text(source.requirement),.8,.8,.8,true) end
                if source.seasonal then GameTooltip:AddLine(U.Text(source.seasonal),.8,.8,.8,true) end
            end
        end
    elseif U.IsNumber(entry.x) and U.IsNumber(entry.y) then
        GameTooltip:AddLine(PC:GetMapName(entry.mapID), 1, 1, 1)
        GameTooltip:AddLine(string.format("%.2f, %.2f", entry.x * 100, entry.y * 100), 0.8, 0.8, 0.8)
    end
    GameTooltip:Show()
end

function UI:UpdateBackground()
    local backgrounds=PC.Backgrounds
    local page=self.tab=="points" and ReturnTab(self.returnTab) or self.tab
    local path,brightness
    if page=="trainers" then
        if PC.db.trainerClassBackground~=false and PC:IsFeatureEnabled("enableProfessions") then
            path=backgrounds:ClassFile(PC.Professions and PC.Professions.classToken)
            brightness=U.IsNumber(PC.db.trainerBackgroundBrightness) and PC.db.trainerBackgroundBrightness or 1
        end
    elseif PC.db.windowBackgrounds~=false then
        local feature=page=="quests" and "enableQuests" or page=="recipes" and "enableProfessions" or nil
        if PC:IsFeatureEnabled(feature) then path=backgrounds:WindowFile(page=="factions" and "quests" or page) end
        brightness=PC.db.windowBackgroundBrightness
    end
    return backgrounds:Show(self.windowBackground,self.frame,path,brightness,8,28)
end

local function ValidTexture(value)
    if U.IsPublic(value) and (U.IsInteger(value) and value > 0 or type(value) == "string" and value ~= "") then return value end
end

function UI:GetSpellTexture(spellID)
    if not U.IsInteger(spellID) or spellID<=0 then return nil end
    self.spellTextures=self.spellTextures or {}
    local texture=self.spellTextures[spellID]
    if texture~=nil then return texture or nil end
    local api=C_Spell and C_Spell.GetSpellTexture or GetSpellTexture
    texture=ValidTexture(Read(api,spellID))
    self.spellTextures[spellID]=texture or false
    return texture
end

local function RecipeArt(value)
    local icon = ValidTexture(value)
    if type(icon) == "string" then
        local file = icon:lower():gsub("%.blp$", ""):match("([^/\\]+)$")
        if file == "temp" or file == "inv_misc_questionmark" then return end
        icon = ValidTexture(tonumber(icon) or icon)
    end
    if icon ~= 134400 and icon ~= 136235 then return icon end
end

local function ItemIcon(id)
    if not U.IsInteger(id) or id <= 0 then return end
    local texture = RecipeArt(Read(C_Item and C_Item.GetItemIconByID or GetItemIcon, id))
    if texture then return texture end
    local instant = C_Item and C_Item.GetItemInfoInstant or GetItemInfoInstant
    if type(instant) == "function" then
        local ok, itemID, _, _, _, icon = pcall(instant, id)
        if ok and U.IsInteger(itemID) and itemID == id then return RecipeArt(icon) end
    end
end

function UI:GetRecipeTexture(entry)
    local catalog = PC.ProfessionData and PC.ProfessionData.recipeIcons
    -- Many craft spells use the same trade icon or the gold WoW placeholder.
    -- The catalog covers the actual product even before its item data is cached.
    return ItemIcon(entry.craftedItemID) or (catalog and catalog[entry.id])
        or RecipeArt(self:GetSpellTexture(entry.id)) or ItemIcon(entry.itemID) or RecipeArt(entry.itemIcon)
        or (PC.Sources and PC.Sources.GetProfessionIcon and RecipeArt(PC.Sources:GetProfessionIcon(entry.professionID)))
end

function UI:RenderRows(scrolling)
    if not self.entries or not self.scroll then return end
    local recipes=PC.RecipeList and PC.RecipeList.active and PC.RecipeList.display
    local stride=recipes and PC.RecipeList.height or 40
    local data=recipes or self.entries
    local offset=math.floor((self.scroll:GetVerticalScroll() or 0)/stride)
    -- The scroll frame moves the child smoothly. Only rebind the
    -- visible rows when scrolling crosses a row boundary. Data updates and
    -- the cooldown timer still redraw at the current offset.
    if scrolling and (self.refreshing or offset==self.rowOffset) then return end
    self.rowOffset=offset
    local pool=recipes and math.ceil(PC.RecipeList.viewport/stride)+1 or 7
    local shown=math.min(pool,math.max(0,#data-offset))
    for index=1,shown do
        local dataIndex=offset+index
        local entry=data[dataIndex]
        local row=self:GetRow(index)
        row:ClearAllPoints();row:SetPoint("TOPLEFT",0,-(dataIndex-1)*stride)
        if row.entry~=entry and row.preview and GameTooltip and GameTooltip.IsOwned
            and (GameTooltip:IsOwned(row.preview) or GameTooltip:IsOwned(row)) then GameTooltip:Hide() end
        row.entry=entry
        if recipes then PC.RecipeList:Bind(row,entry,dataIndex,self)
        else self:BindRow(row,entry) end
        row:Show()
    end
    for index=shown+1,#self.rows do
        local row=self.rows[index]
        row:Hide();row.entry=nil;row.icon:SetTexture(nil);row.icon:Hide()
    end
end

function UI:BindRow(row,entry)
    if row.stripe then
        row.preview:Hide();row.stripe:Hide();row.method:Hide();row.methodIcon:Hide()
        row:SetHeight(38);row.icon:SetSize(32,32);row.label:SetTextColor(1,1,1)
    end
    local icon
    if entry.kind=="professionCooldown" then
        icon=entry.icon or entry.spellID and self:GetSpellTexture(entry.spellID)
    elseif entry.kind=="professionRank"then
        icon=self:GetSpellTexture(entry.spellID)
        if not icon and PC.Sources and PC.Sources.GetMapPresentation then
            local presentation=PC.Sources:GetMapPresentation({kind="trainer",professionID=entry.professionID,serviceType="profession-rank"})
            icon=presentation and presentation.texture
        end
    elseif self.tab=="recipes" then icon=self:GetRecipeTexture(entry)
    elseif self.tab=="trainers" and entry.kind=="training" then icon=self:GetSpellTexture(entry.id) end
    row.icon:SetTexture(icon)
    row.icon:SetShown(icon~=nil)
    row.label:ClearAllPoints();row.label:SetPoint("TOPLEFT",icon and 44 or 6,-4);row.label:SetWidth(icon and 510 or 550)
    row.sub:ClearAllPoints();row.sub:SetPoint("TOPLEFT",icon and 44 or 6,-21);row.sub:SetWidth(icon and 510 or 550)
    row.label:SetText(U.Text(entry.label or entry.title or entry.name))
    if self.tab=="quests" then
        local parts={}
        if U.IsNumber(entry.level)then parts[#parts+1]=T("Level ")..entry.level end
        if entry.recurrence then parts[#parts+1]=PC.Quests:RecurrenceLabel(entry.recurrence) end
        if entry.isComplete then parts[#parts+1]=S.complete end
        if entry.isWatched then parts[#parts+1]=S.watched end
        if entry.isAvailable then parts[#parts+1]=S.availableQuest end
        row.sub:SetText(table.concat(parts," · "))
    elseif entry.kind=="professionCooldown" then row.sub:SetText(PC.ProfessionCooldowns:Status(entry))
    elseif entry.kind=="professionRank" then row.sub:SetText(U.Text(entry.description))
    elseif entry.sourceInfoOnly then
        row.sub:SetText(entry.seasonal or entry.requirement or T("No confirmed map position"))
    elseif self.tab=="points" and entry.professionRankSource then
        row.sub:SetText(U.Text(entry.zoneName)~=""and U.Text(entry.zoneName)or PC:GetMapName(entry.mapID))
    elseif self.tab=="recipes" then
        local known=entry.known==true and S.known or(entry.known==false and S.notKnown or nil)
        row.sub:SetText(U.Text(entry.professionName)..(entry.skillRequired and(T(" · Skill ")..entry.skillRequired)or"")..(known and " · "..known or ""))
    elseif self.tab=="trainers" and entry.kind=="training"then
        local parts={}
        if U.IsNumber(entry.requiredLevel)then parts[#parts+1]=T("Level ")..entry.requiredLevel end
        if entry.known==true then parts[#parts+1]=S.known elseif entry.known==false then parts[#parts+1]=S.notKnown end
        if U.IsPublic(entry.costText) and type(entry.costText)=="string" then parts[#parts+1]=entry.costText end
        row.sub:SetText(table.concat(parts," · "))
    elseif U.IsNumber(entry.x)and U.IsNumber(entry.y)then
        row.sub:SetText(PC:GetMapName(entry.mapID)..string.format(" · %.1f, %.1f",entry.x*100,entry.y*100))
    else row.sub:SetText("")end
    row.selected:SetShown(self.selection==entry.id)
end

function UI:GetRow(index)
    if self.rows[index] then return self.rows[index] end
    local row = CreateFrame("Button", nil, self.scrollChild)
    row:SetSize(570, 38)
    row:SetPoint("TOPLEFT", 0, -(index - 1) * 40)
    row:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")
    row.selected = row:CreateTexture(nil, "BACKGROUND")
    row.selected:SetAllPoints()
    row.selected:SetColorTexture(1, 0.82, 0, 0.12)
    row.icon=row:CreateTexture(nil,"ARTWORK")
    row.icon:SetSize(32,32);row.icon:SetPoint("LEFT",5,0);row.icon:Hide()
    row.label = Label(row, "", "GameFontHighlight")
    row.label:SetPoint("TOPLEFT", 6, -4)
    row.label:SetWidth(550)
    row.label:SetWordWrap(false)
    row.sub = Label(row, "", "GameFontHighlightSmall")
    row.sub:SetPoint("TOPLEFT", 6, -21)
    row.sub:SetWidth(550)
    row.sub:SetWordWrap(false)
    row:SetScript("OnClick", function(self)
        if not self.entry then return end
        if self.entry.heading then
            if PC:IsCombat() then return end
            local folded=PC.RecipeList.collapsed
            folded[self.entry.heading]=not folded[self.entry.heading] or nil
            PC.RecipeList.display=nil
            UI.selection=nil;UI:Refresh();return
        end
        if UI.tab=="recipes" and PC.RecipeList and PC.RecipeList.active
            and PC.ItemFilters:ModifiedClick(self.entry.craftedItemID or self.entry.itemID,nil,self.entry.id) then return end
        UI.selection = self.entry.id
        if UI.tab == "quests" and PC.Quests.Select then
            local ok, reason = PC.Quests:Select(self.entry.id)
            if not ok and reason then UI:SetStatus(reason, true) end
        end
        UI:Refresh()
    end)
    row:SetScript("OnEnter", function(self) UI:ShowEntryTooltip(self) end)
    row:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
    self.rows[index] = row
    return row
end

function UI:ScheduleRefresh()
    if not self.frame or not self.frame:IsShown() then self.dirty=true;return end
    if self.pending or self.refreshing then return end
    local token={}
    self.pending = token
    if C_Timer and type(C_Timer.After) == "function" then
        C_Timer.After(0, function()
            if self.pending~=token then return end
            self.pending = nil
            if self.frame and self.frame:IsShown()then self:Refresh()else self.dirty=true end
        end)
    else
        self.pending = nil
        if not self.refreshing then self:Refresh() end
    end
end

function UI:Refresh()
    if not self.frame or self.refreshing then return end
    if not self.frame:IsShown()then self.dirty=true;return end
    self.pending=nil
    self.dirty=nil
    if self.tab~="recipes" then self.sourceEntry,self.sourceChoices=nil,nil end
    self.refreshing = true
    if self.recipeStatus and self.status:GetText()==self.recipeStatus then self:SetStatus("") end
    self.recipeStatus=nil
    local combat = PC:IsCombat()
    local rankView=self.tab=="recipes" and self.recipeView=="ranks" and PC.ProfessionRanks~=nil
    local cooldownView=self.tab=="recipes" and self.recipeView=="cooldowns" and PC.ProfessionCooldowns~=nil
    self.frame:SetScript("OnUpdate",cooldownView and self.cooldownTick or nil)
    if not cooldownView then self.cooldownElapsed=nil end
    self.quiet:SetChecked(PC.db.quietView)
    self.quiet:SetEnabled(not combat)
    for name, tab in pairs(self.tabButtons) do tab:SetEnabled(not combat and self.tab ~= name) end
    local biomes=self.tab=="biomes"
    local factions=self.tab=="factions"
    local listView=not biomes and not factions and self.tab~="settings"
    if PC.Factions then PC.Factions:Layout(self,factions) end
    if PC.BiomePanel then PC.BiomePanel:Layout(self,biomes,combat) end
    self.quiet:SetShown(not biomes and not factions)
    self.mapButton:SetShown(not biomes and not factions)
    self.settingsPanel:SetShown(self.tab == "settings")
    self.scroll:SetShown(listView)
    self.actions:SetShown(listView and not cooldownView)
    self.cooldownWindowCheck:SetShown(cooldownView == true)
    if cooldownView then
        self.cooldownWindowCheck:SetChecked(PC.db.showCooldownWindow)
        self.cooldownWindowCheck:SetEnabled(not combat and PC:IsFeatureEnabled("enableProfessions"))
    end
    self.modePanel:SetShown(self.tab == "quests")
    self.summary:SetShown(self.tab=="points" or self.tab=="recipes" or self.tab=="trainers")
    self.search:SetShown(listView)
    self.recipePanel:SetShown(self.tab=="recipes")
    self.trainerPanel:SetShown(self.tab=="trainers")
    local tableView=PC.RecipeList and self.tab=="recipes" and not rankView and not cooldownView
    if PC.RecipeList then PC.RecipeList:Layout(self,tableView) end
    self:UpdateBackground()
    if biomes or factions then
        self.entries=nil
        self.activeLabel:Hide();self.stop:Hide()
        self.refreshing=nil
        return
    end
    local active
    local waypoints=PC.Waypoints
    local peek=waypoints and type(waypoints.PeekActive)=="function"and waypoints:PeekActive()
    if peek and(type(waypoints.IsEntryEnabled)=="function"and waypoints:IsEntryEnabled(peek)
        or type(waypoints.IsEntryEnabled)~="function"and PC:IsFeatureEnabled("enableWaypoints"))then
        active=waypoints:GetActive()
    end
    local questNavigation = PC.Quests and PC.Quests.GetNavigationTarget and PC.Quests:GetNavigationTarget()
    local hasActive=active~=nil or questNavigation~=nil
    self.activeLabel:SetText(active and (S.active .. U.Text(active.label)) or (questNavigation and (S.active .. U.Text(questNavigation.title or questNavigation.label)) or ""))
    self.activeLabel:SetShown(hasActive and self.tab~="settings")
    self.stop:SetShown(hasActive and self.tab~="settings")
    if self.tab == "settings" then
        self:ShowSettingsCategory()
        for key, check in pairs(self.checks) do
            check:SetChecked(PC.db[key])
            check:SetEnabled(not combat)
        end
        self.updating = true
        for key,data in pairs(self.sliders)do
            local value=U.IsNumber(PC.db[key]) and PC.db[key] or 1
            data.slider:SetEnabled(not combat);data.slider:SetValue(value)
            data.label:SetText(key=="maxPins" and tostring(math.floor(value))or string.format("%d%%",value*100+.5))
        end
        self.updating = nil
    else
        local entries={}
        if self.tab == "quests" then entries = PC.Quests.ListForDisplay and PC.Quests:ListForDisplay() or PC.Quests:List()
        elseif self.tab=="points"then entries=self.tempPoints or{}
        elseif self.tab=="recipes"then
            if rankView then entries=PC.ProfessionRanks:List()
            elseif cooldownView then entries=PC.ProfessionCooldowns:List()
            else entries=PC.Professions and PC.Professions:List(false)or{}end
        elseif self.tab=="trainers"then
            if self.trainerMode=="locations"then entries=PC.Professions and PC.Professions.ListTrainers and PC.Professions:ListTrainers()or{}
            else entries=PC.Professions and PC.Professions.ListTraining and PC.Professions:ListTraining(true)or{}end
        end
        local recipeRows=self.tab=="recipes"and not rankView and not cooldownView and entries or nil
        local query=self.search:GetText():lower()
        if tableView then
            entries,recipeRows=PC.RecipeList:Filter(self,recipeRows,query,combat)
        else
            local filtered={}
            for _,entry in ipairs(entries)do
                local label=rankView and U.Text(entry.searchText,entry.label)or U.Text(entry.label or entry.title or entry.name)
                local recipeOK=self.tab~="recipes" or rankView or cooldownView or (PC.Professions and type(PC.Professions.MatchesRecipe)=="function"
                    and PC.Professions:MatchesRecipe(entry))
                local trainingOK=self.tab~="trainers"or self.trainerMode=="locations"or self.trainerMode=="all"or entry.known==false
                local rankSourceOK=self.tab~="points"or not entry.professionRankSource
                    or PC.ProfessionRanks and PC.ProfessionRanks:IsRankNeeded(entry.rankID)
                if recipeOK and trainingOK and rankSourceOK and(query==""or label:lower():find(query,1,true))then filtered[#filtered+1]=entry end
            end
            entries=filtered
        end
        self.entries=entries
        local height=tableView and #PC.RecipeList.display*PC.RecipeList.height or #entries*40
        self.scrollChild:SetHeight(math.max(1,height))
        if tableView and self.scroll:GetVerticalScroll()>math.max(0,height-PC.RecipeList.viewport) then
            self.scroll:SetVerticalScroll(math.max(0,height-PC.RecipeList.viewport))
        end
        self:RenderRows()
        local selected = self:Selected()
        local features={quests="enableQuests",recipes="enableProfessions",trainers="enableProfessions"}
        local featureOff=not PC:IsFeatureEnabled() or features[self.tab] and not PC:IsFeatureEnabled(features[self.tab])
            or self.tab=="points" and selected~=nil and not self:IsDestinationEnabled(selected)
        local emptyMessage=self.tab=="quests" and query=="" and S.noQuests or S.noMatches
        if cooldownView and query=="" then
            emptyMessage=T("Open each character's profession window once to record learned cooldowns.")
        elseif self.tab=="recipes" and not rankView and query=="" and PC.Professions then
            if #recipeRows==0 then emptyMessage=PC.Professions:GetSummary(recipeRows)
            elseif (PC.db.recipeDisplayMode or "all")~="all" and not (tableView and PC.RecipeList.filters:Active()) then
                emptyMessage=T("All recipes in this filter are already learned.")
            end
        end
        self.empty:SetText(featureOff and S.featureOff or emptyMessage)
        self.empty:SetShown(#entries == 0)
        local questSpell=self.tab=="trainers" and selected and selected.questHint
        self.navigate:SetText((self.tab=="recipes" or questSpell) and S.choose or
            (self.tab=="trainers" and self.trainerMode~="locations" and S.chooseTrainer or S.navigate))
        self.show:SetText(S.show)
        self.remove:SetText(self.tab=="points"and S.back or(self.tab == "quests" and (selected and selected.isWatched and S.untrack or S.track) or S.remove))
        self.navigate:SetEnabled(selected ~= nil and not combat and not featureOff)
        self.show:SetEnabled(selected ~= nil and not combat and not featureOff)
        if rankView then
            local sources=selected and PC.ProfessionRanks:GetSources(selected.id)or{}
            local show=false
            for _,source in ipairs(sources)do if PC.ProfessionRanks:CanShowSource(source)then show=true;break end end
            self.navigate:SetEnabled(selected~=nil and #sources>0 and not combat and not featureOff)
            self.show:SetEnabled(selected~=nil and show and not combat and not featureOff)
            if selected and #sources==0 then self:SetStatus(S.noLocation,false)
            elseif self.status:GetText()==S.noLocation then self:SetStatus("")end
        elseif self.tab=="recipes" and not cooldownView then
            local sources=selected and self:RecipeSources(selected) or {}
            local mapped=false
            for _,point in ipairs(sources) do
                if HasMapPosition(point) then mapped=true;break end
            end
            self.navigate:SetEnabled(selected~=nil and (mapped or #sources>1) and not combat and not featureOff)
            self.show:SetEnabled(selected~=nil and mapped and not combat and not featureOff)
            if selected and not mapped and not combat and not featureOff then
                self.recipeStatus=sources.hint or sources[1] and (sources[1].summary or sources[1].label) or S.noLocation
                self:SetStatus(self.recipeStatus,false)
            elseif self.status:GetText()==S.noLocation then self:SetStatus("") end
        end
        if self.tab=="points" and selected and selected.sourceInfoOnly then
            self.navigate:SetEnabled(false)
            self.show:SetEnabled(false)
        elseif self.tab=="points" and selected and selected.professionRankSource and PC.ProfessionRanks then
            self.navigate:SetEnabled(not combat and not featureOff and PC.ProfessionRanks:CanNavigateSource(selected))
            self.show:SetEnabled(not combat and not featureOff and PC.ProfessionRanks:CanShowSource(selected))
            if selected.dungeonID then self.show:SetText(S.rankDungeonMap)end
        end
        self.remove:SetShown(self.tab=="quests"or self.tab=="points")
        self.remove:SetEnabled(not combat and (self.tab=="points" or selected~=nil and not selected.isAvailable and not featureOff))
        self.clearQuest:SetShown(self.tab == "quests")
        self.clearQuest:SetEnabled(not combat)
        if self.tab=="points"then self.summary:SetText(self.choiceTitle or S.choose)
        elseif tableView and PC.RecipeList.filters:Active() and #recipeRows>0 then
            self.summary:SetText(PC.RecipeList.filters:Summary(#entries,#recipeRows))
        elseif self.tab=="recipes"then
            self.summary:SetText(cooldownView and T("Account-wide cooldowns · Open each character's profession window once.")
                or rankView and PC.ProfessionRanks:GetSummary()or #recipeRows==0 and query=="" and emptyMessage or PC.Professions and PC.Professions:GetSummary(recipeRows,#entries)or"")
        elseif self.tab=="trainers"then self.summary:SetText(S.trainers)
        end
        if self.tab == "quests" then
            for mode, button in pairs(self.modeButtons) do
                button:SetEnabled(not combat and PC.db.questDisplayMode ~= mode)
            end
        end
        if self.tab=="recipes"then
            for mode,button in pairs(self.recipeButtons)do
                button:SetEnabled(not combat and not featureOff and (rankView or cooldownView or (PC.db.recipeDisplayMode or "all")~=mode))
            end
        end
        if self.professionRanksButton then
            self.professionRanksButton:SetShown(self.tab=="recipes" and PC.ProfessionRanks~=nil)
            self.professionRanksButton:SetEnabled(not combat and not featureOff and not rankView)
        end
        if self.professionCooldownsButton then
            self.professionCooldownsButton:SetShown(self.tab=="recipes" and PC.ProfessionCooldowns~=nil)
            self.professionCooldownsButton:SetEnabled(not combat and not featureOff and not cooldownView)
        end
        if self.tab=="trainers"then
            for mode,button in pairs(self.trainerButtons)do button:SetEnabled(not combat and(self.trainerMode or"missing")~=mode)end
        end
    end
    self.stop:SetEnabled(not combat and hasActive)
    self.refreshing = nil
end

function UI:OpenDungeonGuide()
    if PC:IsCombat() then self:SetStatus(S.combat,true);return nil,S.combat end
    local guide=PC.DungeonGuide
    if not guide or type(guide.OpenCatalog)~="function" then self:SetStatus(S.mapUnavailable,true);return nil,S.mapUnavailable end
    local ok,reason=guide:OpenCatalog()
    if ok then
        if self.frame then self.frame:Hide() end
        return true
    end
    self:SetStatus(reason or S.featureOff,true)
    return nil,reason or S.featureOff
end

function UI:ShowMain()
    if PC:IsCombat() then return nil,S.combat end
    self:CloseMapChooser()
    if not self.frame then self:Build() end
    if not MAIN_TABS[self.tab] and not(self.tab=="points" and self.tempPoints) or self.tab=="dungeons" then self.tab="quests" end
    if PC.DungeonGuide and type(PC.DungeonGuide.Close)=="function" then PC.DungeonGuide:Close() end
    local wasShown=self.frame:IsShown()
    self.frame:Show()
    if wasShown then self:Refresh() end
    return true
end

function UI:SetTab(tab)
    if tab=="dungeons" then return self:OpenDungeonGuide() end
    if not MAIN_TABS[tab] and not(tab=="points" and self.tempPoints) then
        return nil,T("This view is unavailable.")
    end
    if self.tab=="points" and tab~="points" then
        self.tempPoints,self.choiceTitle,self.returnTab,self.returnRecipeState=nil,nil,nil,nil
    end
    self.tab, self.selection = tab, nil
    if self.search then self.search:SetText("")end
    if self.scroll then self.scroll:SetVerticalScroll(0) end
    self:Refresh()
    self:SetStatus("")
    return true
end

function UI:SetRecipeMode(mode)
    if PC:IsCombat()then return false end
    local ranks=self.recipeView=="ranks" or self.recipeView=="cooldowns"
    if PC:SetSetting("recipeDisplayMode",mode)then
        self.recipeView="recipes";self.selection=nil;self.returnRecipeState=nil
        if ranks and self.search then self.search:SetText("")end
        if self.scroll then self.scroll:SetVerticalScroll(0)end
        self:Refresh();return true
    end
    return false
end

function UI:ShowProfessionRanks()
    if PC:IsCombat()or not PC:IsFeatureEnabled("enableProfessions")or not PC.ProfessionRanks then return false end
    self.recipeView="ranks";self.selection=nil
    if self.search then self.search:SetText("")end
    if self.scroll then self.scroll:SetVerticalScroll(0)end
    self:SetStatus("");self:Refresh();return true
end

function UI:ShowProfessionCooldowns()
    if PC:IsCombat() or not PC:IsFeatureEnabled("enableProfessions") or not PC.ProfessionCooldowns then return false end
    self.recipeView="cooldowns"; self.selection=nil; self.returnRecipeState=nil
    if self.search then self.search:SetText("") end
    if self.scroll then self.scroll:SetVerticalScroll(0) end
    self:SetStatus(""); self:Refresh(); return true
end

function UI:BuildSettings()
    local panel = CreateFrame("Frame", nil, self.frame)
    panel:SetPoint("TOPLEFT", 18, -92)
    panel:SetSize(610, 355)
    self.settingsPanel, self.checks, self.categoryButtons = panel, {}, {}
    local dungeonKeys={"showDungeonBosses","pulseRareBosses","showRareWindow","dungeonMapButton","showDungeonJournal"}
    if PC.Dungeons and type(PC.Dungeons.GetConfirmedRouteCount)=="function" and PC.Dungeons:GetConfirmedRouteCount()>0 then
        table.insert(dungeonKeys,2,"showDungeonRoutes")
    end
    local positionKeys={"showDungeonPlayer","dungeonFollowPlayer","dungeonMarkerPosition"}
    local symbolKeys={}
    for _,option in ipairs(symbolSliders)do symbolKeys[#symbolKeys+1]=option[1]end
    self.settingsCategories={
        {id="general",title=S.general,keys={"enableMapTools","enableWaypoints","enableQuests","enableProfessions","enableDungeons"},
            hint=T("Turn each feature on or off independently. Saved destinations and settings stay stored.")},
        {id="infotext",title=T("Infotext"),keys={},brokerModes=true,
            hint=T("Choose what your infotext shows here. Its placement stays the same.")},
        {id="worldMap",title=S.worldMap,keys={"mapUnlocked","showCoordinates","showLevels","showFishing","mapFilterButton","minimapPreview"},sliders={"mapScale"},hint=S.nativeHint},
        {id="markers",title=S.markers,keys={"showPins","showQuests","showPinCounts","showSources","showMinimapPins","showMinimapButton"},sliders={"pinScale","maxPins"},
            hint=T("Nearby destinations are grouped. Click a group to choose a source. Browse map temporarily hides extra markers.")},
        {id="symbolSizes",title=T("Symbol sizes"),keys={},sliders=symbolKeys,sliderColumns=2,
            hint=T("Adjust each symbol type independently. These sizes multiply the Marker size setting.")},
        {id="quests",title=S.quests,keys={"questCurrentZoneOnly","questClickSelection","showAvailableQuests","showQuestOverview","showTurninOverview","hideSquareQuestAreas"},modes=true,hint=S.questHint},
        {id="questTypes",title=T("Quest types"),keys={"showNormalQuests","showRepeatableQuests","showDailyQuests","showWeeklyQuests"},
            hint=T("These filters apply to the map and quest list. Normal quests have yellow markers. Repeatable and daily quests have blue markers. Weekly quests also show a purple W.")},
        {id="appearance",title=S.appearance,keys={"windowBackgrounds","trainerClassBackground"},sliders={"backgroundOpacity","windowBackgroundBrightness","trainerBackgroundBrightness","backgroundSaturation"},
            hint=T("Opacity makes only the images transparent. Text and controls remain fully visible.")},
        {id="professions",title=S.recipes.." / "..S.trainers,keys={"observeSources","showSourceTooltips","showNPCIcons"},recipeModes=true,
            hint=T("The normal view hides only learned recipes. Open your profession to compare learned recipes.")},
        {id="sources",title=S.sources,keys={"showVendorSources","showTrainerSources","showDropSources","showQuestSources","showObjectSources"},
            hint=T("Choose which source types to include. These filters apply to source lists, the map and NPC hints.")},
        {id="navigation",title=S.navigation,keys={"showNavigation","showWorldMarker","showDirectionArrow","navigationLocked","autoAdvance"},sliders={"navigationScale"},
            hint=T("Use the destination diamond and direction arrow independently. Automatic progression applies only to your saved route.")},
        {id="dungeons",title=S.dungeons,keys=dungeonKeys,
            hint=T("Own position is displayed where the game client supports it. Missing map data stays clearly identified.")},
        {id="dungeonPosition",title=S.dungeonPosition,keys=positionKeys,
            hint=T("While the map is open, quest guidance pauses briefly. Waypoints take priority. Turn the camera if no marker appears.")},
        {id="fog",title=S.fog,keys={"revealFog"},sliders={"fogOpacity"},
            hint=T("Unexplored areas remain visible using their original textures. Darkness distinguishes them from explored areas.")},
    }
    self.settingsContent=CreateFrame("Frame",nil,panel)
    self.settingsContent:SetPoint("TOPLEFT",154,0);self.settingsContent:SetSize(450,350)
    self.settingsTitle=Label(self.settingsContent,"","GameFontNormalLarge")
    self.settingsTitle:SetPoint("TOPLEFT",0,0)
    self.settingsHint=Label(self.settingsContent,"","GameFontHighlightSmall")
    self.settingsHint:SetPoint("TOPLEFT",0,-304);self.settingsHint:SetWidth(430);self.settingsHint:SetWordWrap(true)
    local aliases={mapUnlocked=S.mapMove,questCurrentZoneOnly=S.currentZone}
    for index,category in ipairs(self.settingsCategories)do
        local id=category.id
        local button=Button(panel,category.title,138,function()UI.settingsCategory=id;UI:Refresh()end)
        button:SetPoint("TOPLEFT",0,-(index-1)*28);self.categoryButtons[id]=button
        for _,key in ipairs(category.keys)do
            if not self.checks[key]then
                local check=CreateFrame("CheckButton",nil,self.settingsContent,"UICheckButtonTemplate")
                check:SetSize(24,24)
                local text=Label(check,aliases[key]or S[key],"GameFontHighlightSmall")
                text:SetPoint("LEFT",check,"RIGHT",2,0);text:SetWidth(398);text:SetWordWrap(true)
                check:SetScript("OnClick",function(self)PC:SetSetting(key,self:GetChecked()and true or false)end)
                self.checks[key]=check
            end
        end
    end
    self.sliders={}
    local sliderInfo={{"mapScale",.65,1.5,.05},{"navigationScale",.65,1.5,.05},{"pinScale",.65,1.75,.05},{"maxPins",30,250,10},{"fogOpacity",0,.8,.05},{"trainerBackgroundBrightness",.35,1,.05},{"windowBackgroundBrightness",.35,1,.05},{"backgroundSaturation",0,1,.05},{"backgroundOpacity",0,1,.05}}
    for _,option in ipairs(symbolSliders)do sliderInfo[#sliderInfo+1]={option[1],.5,2,.05}end
    for index,info in ipairs(sliderInfo)do
        local key,low,high,step=unpack(info)
        local label=Label(self.settingsContent,S[key],"GameFontHighlightSmall")
        local slider=CreateFrame("Slider",nil,self.settingsContent,"OptionsSliderTemplate")
        slider:SetSize(315,16)
        slider:SetMinMaxValues(low,high);slider:SetValueStep(step)
        if slider.SetObeyStepOnDrag then slider:SetObeyStepOnDrag(true)end
        if slider.Low then slider.Low:SetText("")end;if slider.High then slider.High:SetText("")end
        slider:SetScript("OnValueChanged",function(_,value)if not UI.updating and U.IsNumber(value)then PC:SetSetting(key,value)end end)
        local value=Label(self.settingsContent,"","GameFontHighlightSmall");value:SetPoint("LEFT",slider,"RIGHT",15,0)
        self.sliders[key]={slider=slider,label=value,title=label}
    end
    self.settingsModes=CreateFrame("Frame",nil,self.settingsContent)
    self.settingsModes:SetPoint("TOPLEFT",0,-112);self.settingsModes:SetSize(430,80)
    self.settingsModeButtons={}
    local modeNames={active=S.modeActive,watched=S.modeWatched,selected=S.modeSelected}
    for index,mode in ipairs({"active","watched","selected"})do
        local button=Button(self.settingsModes,modeNames[mode],200,function()PC:SetSetting("questDisplayMode",mode)end)
        button:SetPoint("TOPLEFT",0,-(index-1)*27);self.settingsModeButtons[mode]=button
    end
    self.settingsBrokerModes=CreateFrame("Frame",nil,self.settingsContent)
    self.settingsBrokerModes:SetPoint("TOPLEFT",0,-30);self.settingsBrokerModes:SetSize(430,80)
    self.settingsBrokerButtons={}
    for index,mode in ipairs({"quests","cooldowns"})do
        local value=mode
        local label=mode=="quests" and S.quests or S.professionCooldowns
        local button=Button(self.settingsBrokerModes,label,240,function()PC:SetSetting("infotextDisplay",value)end)
        button:SetPoint("TOPLEFT",0,-(index-1)*30);self.settingsBrokerButtons[mode]=button
    end
    self.settingsRecipeModes=CreateFrame("Frame",nil,self.settingsContent)
    self.settingsRecipeModes:SetPoint("TOPLEFT",0,-206);self.settingsRecipeModes:SetSize(430,80)
    self.settingsRecipeButtons={}
    local recipeNames={missing=S.missing,all=S.allRecipes}
    for index,mode in ipairs({"missing","all"})do
        local value=mode
        local button=Button(self.settingsRecipeModes,recipeNames[mode],200,function()UI:SetRecipeMode(value)end)
        button:SetPoint("TOPLEFT",0,-(index-1)*27);self.settingsRecipeButtons[mode]=button
    end
end

function UI:ShowSettingsCategory()
    local category=self.settingsCategories[1]
    for _,candidate in ipairs(self.settingsCategories)do if candidate.id==self.settingsCategory then category=candidate end end
    self.settingsTitle:SetText(category.title);self.settingsHint:SetText(category.hint)
    for key,button in pairs(self.categoryButtons)do button:SetEnabled(key~=category.id)end
    for _,check in pairs(self.checks)do check:Hide()end
    local y=30
    for _,key in ipairs(category.keys)do
        local check=self.checks[key];check:ClearAllPoints();check:SetPoint("TOPLEFT",0,-y);check:Show();y=y+32
    end
    for _,data in pairs(self.sliders)do data.slider:Hide();data.label:Hide();data.title:Hide()end
    local columns=category.sliderColumns or 1
    for index,key in ipairs(category.sliders or{})do
        local data=self.sliders[key]
        local x=(index-1)%columns*225
        local top=y+math.floor((index-1)/columns)*48
        data.title:ClearAllPoints();data.title:SetPoint("TOPLEFT",x+4,-top)
        data.title:SetWidth(columns==2 and 205 or 410);data.title:SetWordWrap(true);data.title:Show()
        data.slider:SetWidth(columns==2 and 150 or 315)
        data.slider:ClearAllPoints();data.slider:SetPoint("TOPLEFT",x+8,-top-17);data.slider:Show()
        data.label:ClearAllPoints();data.label:SetPoint("LEFT",data.slider,"RIGHT",10,0);data.label:Show()
    end
    y=y+math.ceil(#(category.sliders or{})/columns)*48
    self.settingsHint:ClearAllPoints();self.settingsHint:SetPoint("TOPLEFT",0,-math.max(304,y+8))
    self.settingsBrokerModes:SetShown(category.brokerModes==true)
    for mode,button in pairs(self.settingsBrokerButtons)do
        button:SetEnabled(not PC:IsCombat()and PC.db.infotextDisplay~=mode)
    end
    self.settingsModes:SetShown(category.modes==true)
    if category.modes then self.settingsModes:ClearAllPoints();self.settingsModes:SetPoint("TOPLEFT",0,-y-8) end
    for mode,button in pairs(self.settingsModeButtons)do button:SetEnabled(not PC:IsCombat()and PC.db.questDisplayMode~=mode)end
    self.settingsRecipeModes:SetShown(category.recipeModes==true)
    for mode,button in pairs(self.settingsRecipeButtons)do
        button:SetEnabled(not PC:IsCombat()and(PC.db.recipeDisplayMode or "missing")~=mode)
    end
end

local function CreateWindowBackground(frame)
    if frame.Bg then frame.Bg:Hide() end
    if frame.Inset and frame.Inset.Bg then frame.Inset.Bg:Hide() end
    if frame.Inset and frame.Inset.Hide then frame.Inset:Hide() end
    if frame.InsetBg and frame.InsetBg.Hide then frame.InsetBg:Hide() end
    local background=frame:CreateTexture(nil,"BACKGROUND",nil,-7)
    background:SetPoint("TOPLEFT",4,-24);background:SetPoint("BOTTOMRIGHT",-4,4)
    background:SetColorTexture(.035,.035,.035,.98)
    return background, PC.Backgrounds:Create(frame,4,-24,-4,4)
end

function UI:Build()
    local frame = CreateFrame("Frame", "PahnsCodexWindow", UIParent, "BasicFrameTemplateWithInset")
    self.frame = frame
    frame:SetSize(650, 560)
    frame:SetPoint("CENTER")
    frame:SetFrameStrata("DIALOG")
    self.background, self.windowBackground = CreateWindowBackground(frame)
    if frame.TitleText then frame.TitleText:SetText(PC.title) end
    frame:SetMovable(true)
    frame:SetClampedToScreen(true)
    frame:EnableMouse(true)
    frame:RegisterForDrag("LeftButton")
    frame:SetScript("OnDragStart", function(self) if not PC:IsCombat() then self:StartMoving() end end)
    frame:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        local point, _, relativePoint, x, y = self:GetPoint()
        if not PC:IsCombat() then PC.db.windowPosition = {point = point, relativePoint = relativePoint, x = x, y = y} end
    end)
    local saved = PC.db.windowPosition
    if type(saved) == "table" and U.IsNumber(saved.x) and U.IsNumber(saved.y)
        and type(saved.point) == "string" and type(saved.relativePoint) == "string" then
        pcall(function() frame:ClearAllPoints(); frame:SetPoint(saved.point, UIParent, saved.relativePoint, saved.x, saved.y) end)
    end
    if type(UISpecialFrames) == "table" then table.insert(UISpecialFrames, "PahnsCodexWindow") end
    self.tabButtons = {}
    local tabs = {"quests", "recipes", "trainers", "dungeons", "factions", "biomes", "settings"}
    local widths={75,82,76,90,94,67,104}
    local left=19
    for index, tab in ipairs(tabs) do
        local button = Button(frame, S[tab], widths[index], function() UI:SetTab(tab) end)
        button:SetPoint("TOPLEFT", left, -35)
        left=left+widths[index]+4
        if button.GetFontString then
            local font=button:GetFontString()
            if font and font.GetUnboundedStringWidth and font:GetUnboundedStringWidth()>widths[index]-10 then
                font:SetFontObject("GameFontNormalSmall")
            end
        end
        self.tabButtons[tab] = button
    end
    self.quiet = CreateFrame("CheckButton", nil, frame, "UICheckButtonTemplate")
    self.quiet:SetSize(24, 24)
    self.quiet:SetPoint("TOPLEFT", 14, -65)
    local quietLabel = Label(self.quiet, S.quiet, "GameFontHighlight")
    quietLabel:SetPoint("LEFT", self.quiet, "RIGHT", 2, 0)
    self.quiet:SetScript("OnClick", function(self)
        PC:SetSetting("quietView", self:GetChecked() and true or false)
        UI:SetStatus(PC.db.quietView and S.quietNote or "")
    end)
    self.quiet:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT"); GameTooltip:AddLine(S.quietHint, 1, 1, 1, true); GameTooltip:Show()
    end)
    self.quiet:SetScript("OnLeave", function() GameTooltip:Hide() end)
    local mapButton = Button(frame, S.map, 120, function()
        local open = C_Map and C_Map.OpenWorldMap or OpenWorldMap or ToggleWorldMap
        if not PC:IsCombat() and type(open) == "function" then open() end
    end)
    self.mapButton=mapButton
    mapButton:SetPoint("TOPRIGHT", -18, -65)
    self.modePanel = CreateFrame("Frame", nil, frame)
    self.modePanel:SetPoint("TOPLEFT", 20, -103)
    self.modePanel:SetSize(610, 90)
    self.modeButtons = {}
    for index, mode in ipairs({"active", "watched", "selected"}) do
        local labels = {active = S.modeActive, watched = S.modeWatched, selected = S.modeSelected}
        local button = Button(self.modePanel, labels[mode], 160, function() PC:SetSetting("questDisplayMode", mode) end)
        button:SetPoint("TOPLEFT", (index - 1) * 170, 0)
        self.modeButtons[mode] = button
    end
    local hint = Label(self.modePanel, S.questHint, "GameFontHighlightSmall")
    hint:SetPoint("TOPLEFT", 0, -35)
    hint:SetWidth(600)
    hint:SetWordWrap(true)
    self.summary = Label(frame, "", "GameFontHighlight")
    self.summary:SetPoint("TOPLEFT", 22, -110)
    self.summary:SetWidth(600)
    self.summary:SetWordWrap(true)
    self.recipePanel=CreateFrame("Frame",nil,frame)
    self.recipePanel:SetPoint("TOPLEFT",20,-135);self.recipePanel:SetSize(600,30)
    self.recipeButtons={}
    for index,mode in ipairs({"missing","all"})do
        local value=mode
        local names={missing=S.missing,all=S.allRecipes}
        local button=Button(self.recipePanel,names[mode],110,function()UI:SetRecipeMode(value)end)
        button:SetPoint("TOPLEFT",(index-1)*120,0);self.recipeButtons[mode]=button
    end
    self.professionRanksButton=Button(self.recipePanel,S.professionRanks,165,function()UI:ShowProfessionRanks()end)
    self.professionRanksButton:SetPoint("TOPLEFT",240,0)
    self.professionRanksButton:SetShown(PC.ProfessionRanks~=nil)
    self.professionCooldownsButton=Button(self.recipePanel,S.professionCooldowns,185,function()UI:ShowProfessionCooldowns()end)
    self.professionCooldownsButton:SetPoint("TOPLEFT",415,0)
    self.professionCooldownsButton:SetShown(PC.ProfessionCooldowns~=nil)
    self.trainerPanel=CreateFrame("Frame",nil,frame)
    self.trainerPanel:SetPoint("TOPLEFT",20,-135);self.trainerPanel:SetSize(600,30)
    self.trainerButtons={}
    for index,mode in ipairs({"missing","all","locations"})do
        local names={missing=S.missingSpells,all=S.allSpells,locations=S.trainerLocations}
        local button=Button(self.trainerPanel,names[mode],180,function()
            UI.trainerMode=mode;UI.selection=nil;UI.scroll:SetVerticalScroll(0);UI:Refresh()
        end)
        button:SetPoint("TOPLEFT",(index-1)*190,0);self.trainerButtons[mode]=button
    end
    self.search=Input(frame,575)
    self.search:SetPoint("TOPLEFT",26,-173)
    self.search:SetScript("OnTextChanged",function()
        if UI.scroll then UI.scroll:SetVerticalScroll(0)end
        UI:ScheduleRefresh()
    end)
    self.scroll = CreateFrame("ScrollFrame", "PahnsCodexListScroll", frame, "UIPanelScrollFrameTemplate")
    self.scroll:SetPoint("TOPLEFT", 22, -201)
    self.scroll:SetSize(580, 220)
    self.scrollChild = CreateFrame("Frame", nil, self.scroll)
    self.scrollChild:SetSize(570, 1)
    self.scroll:SetScrollChild(self.scrollChild)
    self.scroll:HookScript("OnVerticalScroll",function()UI:RenderRows(true)end)
    self.empty = Label(self.scrollChild, "", "GameFontHighlight")
    self.empty:SetPoint("TOPLEFT", 6, -15)
    self.empty:SetWidth(540)
    self.empty:SetWordWrap(true)
    self.actions = CreateFrame("Frame", nil, frame)
    self.actions:SetPoint("TOPLEFT", 20, -434)
    self.actions:SetSize(610, 30)
    local cooldownCheck = CreateFrame("CheckButton", nil, frame, "UICheckButtonTemplate")
    cooldownCheck:SetSize(24, 24)
    cooldownCheck:SetPoint("TOPLEFT", 18, -434)
    cooldownCheck:SetHitRectInsets(0, -240, 0, 0)
    Label(cooldownCheck, S.showCooldownWindow, "GameFontHighlight"):SetPoint("LEFT", cooldownCheck, "RIGHT", 2, 0)
    cooldownCheck:SetScript("OnClick", function(button)
        PC:SetSetting("showCooldownWindow", button:GetChecked() and true or false)
    end)
    cooldownCheck:Hide()
    self.cooldownWindowCheck = cooldownCheck
    self.navigate = Button(self.actions, S.navigate, 135, function() UI:Act("navigate") end)
    self.navigate:SetPoint("LEFT")
    self.show = Button(self.actions, S.show, 105, function() UI:Act("show") end)
    self.show:SetPoint("LEFT", self.navigate, "RIGHT", 6, 0)
    self.remove = Button(self.actions, S.remove, 120, function() UI:Act("remove") end)
    self.remove:SetPoint("LEFT", self.show, "RIGHT", 6, 0)
    self.clearQuest = Button(self.actions, S.clearSelection, 140, function()
        if PC.Quests.ClearSelection then PC.Quests:ClearSelection() end
        UI.selection = nil; UI:Refresh()
    end)
    self.clearQuest:SetPoint("LEFT", self.remove, "RIGHT", 6, 0)
    self:BuildSettings()
    self.activeLabel = Label(frame, "", "GameFontHighlightSmall")
    self.activeLabel:SetPoint("BOTTOMLEFT", 22, 70)
    self.activeLabel:SetWidth(420)
    self.activeLabel:SetWordWrap(false)
    self.stop = Button(frame, S.stop, 165, function()
        local ok, reason = PC:StopOwnNavigation()
        if not ok then UI:SetStatus(reason, true) end
        UI:Refresh()
    end)
    self.stop:SetPoint("BOTTOMRIGHT", -20, 62)
    self.status = Label(frame, "", "GameFontHighlightSmall")
    self.status:SetPoint("BOTTOMLEFT", 22, 20)
    self.status:SetWidth(595)
    self.status:SetHeight(32)
    self.status:SetWordWrap(true)
    frame:SetScript("OnShow", function()
        if PC.DungeonMap and type(PC.DungeonMap.HideForWindow)=="function" then PC.DungeonMap:HideForWindow() end
        UI:Refresh()
    end)
    frame:SetScript("OnHide", function() UI.sourceEntry,UI.sourceChoices=nil,nil;PC.Backgrounds:Clear(UI.windowBackground) end)
    self.cooldownTick=function(_,elapsed)
        if UI.tab~="recipes" or UI.recipeView~="cooldowns" then UI.cooldownElapsed=nil; return end
        UI.cooldownElapsed=(UI.cooldownElapsed or 0)+elapsed
        if UI.cooldownElapsed<1 then return end
        UI.cooldownElapsed=0
        UI:RenderRows()
    end
    frame:SetScript("OnSizeChanged", function() UI:UpdateBackground() end)
    frame:Hide()
end

function UI:ShowDebug(text)
    if PC:IsCombat() then return end
    if not self.debugFrame then
        local frame = CreateFrame("Frame", "PahnsCodexDebugWindow", UIParent, "BasicFrameTemplateWithInset")
        frame:SetSize(570, 380)
        frame:SetPoint("CENTER")
        frame:SetFrameStrata("FULLSCREEN_DIALOG")
        if frame.TitleText then frame.TitleText:SetText(PC.name .. " — " .. S.debug) end
        local hint = Label(frame, S.copyHint, "GameFontHighlightSmall")
        hint:SetPoint("TOPLEFT", 20, -35)
        local scroll = CreateFrame("ScrollFrame", "PahnsCodexDebugScroll", frame, "UIPanelScrollFrameTemplate")
        scroll:SetPoint("TOPLEFT", 20, -60)
        scroll:SetSize(500, 290)
        local edit = CreateFrame("EditBox", nil, scroll)
        edit:SetMultiLine(true)
        edit:SetFontObject(ChatFontNormal)
        edit:SetWidth(490)
        edit:SetAutoFocus(false)
        edit:SetScript("OnEscapePressed", function() frame:Hide() end)
        scroll:SetScrollChild(edit)
        frame.edit = edit
        if type(UISpecialFrames) == "table" then table.insert(UISpecialFrames, "PahnsCodexDebugWindow") end
        self.debugFrame = frame
    end
    self.debugFrame:Show()
    self.debugFrame.edit:SetText(text)
    self.debugFrame.edit:HighlightText()
    self.debugFrame.edit:SetFocus()
end

local function UpdateCommandHintBackground(frame)
    local path = PC.db.windowBackgrounds and PC.Backgrounds:WindowFile("quests")
    PC.Backgrounds:Show(frame.scene, frame, path, PC.db.windowBackgroundBrightness, 8, 28)
end

local function PrintCommandHintTo(frame, message)
    if not UsableFrame(frame) or type(frame.AddMessage) ~= "function" then return end
    local visible = Read(frame.IsVisible or frame.IsShown, frame)
    if U.IsPublic(visible) and visible == true then return Read(PC.Print, PC, message, frame) end
end

function UI:ScheduleCommandPrint()
    if not self.waitingForCommandChat or self.commandPrintScheduled then return end
    self.commandPrintScheduled = true
    local attempts = 0
    local message = T("Type /pcodex in chat to open PahnsCodex.")
    local function deliver()
        local selected = SELECTED_CHAT_FRAME
        if PrintCommandHintTo(selected, message) or
            (selected ~= DEFAULT_CHAT_FRAME and PrintCommandHintTo(DEFAULT_CHAT_FRAME, message)) then
            PahnsCodexDB.commandHintPrinted[PC.version] = true
            self.waitingForCommandChat = nil
        else
            attempts = attempts + 1
            -- Chat addons can restore their tabs after world entry.
            -- Later window updates can retry if the chat is still hidden.
            if attempts < 4 then C_Timer.After(1, deliver); return end
        end
        self.commandPrintScheduled = nil
    end
    C_Timer.After(1, deliver)
end

function UI:ShowCommandHint()
    if not PC.initialized then return end
    local saved = PahnsCodexDB
    local printed = saved.commandHintPrinted[PC.version] == true
    if saved.commandHintVersion == PC.version and printed then return end
    if PC:IsCombat() then self.commandHintPending = true; return end
    self.commandHintPending = nil
    if not printed then
        self.waitingForCommandChat = true
        self:ScheduleCommandPrint()
    end
    if saved.commandHintVersion == PC.version then return end
    if not self.commandHint then
        local frame = CreateFrame("Frame", "PahnsCodexCommandHint", UIParent, "BasicFrameTemplateWithInset")
        frame:SetSize(336, 140)
        frame:SetPoint("TOP", UIParent, "TOP", 0, -110)
        frame:SetFrameStrata("DIALOG")
        frame:SetClampedToScreen(true)
        if frame.TitleText then frame.TitleText:SetText(PC.title) end
        local _, scene = CreateWindowBackground(frame)
        frame.scene = scene
        local command = Label(frame, "/pcodex", "GameFontNormalLarge")
        command:SetPoint("TOP", 0, -38)
        command:SetJustifyH("CENTER")
        local text = Label(frame, T("Enter this command in chat to open PahnsCodex."), "GameFontHighlight")
        text:SetPoint("TOP", command, "BOTTOM", 0, -4)
        text:SetWidth(frame:GetWidth() - 36)
        text:SetJustifyH("CENTER")
        text:SetWordWrap(true)
        frame:SetHeight(math.max(140, 90 + math.ceil(command:GetStringHeight() + text:GetStringHeight())))
        Button(frame, OKAY or "OK", 96, function() frame:Hide() end):SetPoint("BOTTOM", 0, 12)
        frame:Hide()
        frame:SetScript("OnShow", UpdateCommandHintBackground)
        frame:SetScript("OnHide", function()
            PC.Backgrounds:Clear(scene)
            self:ScheduleCommandPrint()
        end)
        if UISpecialFrames then table.insert(UISpecialFrames, "PahnsCodexCommandHint") end
        self.commandHint = frame
    end
    self.commandHint:Show()
    saved.commandHintVersion = PC.version
end

function UI:Initialize()
    PC:RegisterEvent("PLAYER_ENTERING_WORLD", function() self:ShowCommandHint() end)
    PC:RegisterEvent("PLAYER_REGEN_ENABLED", function() if self.commandHintPending then self:ShowCommandHint() end end)
    PC:RegisterEvent("UPDATE_CHAT_WINDOWS", function() self:ScheduleCommandPrint() end)
    for _, topic in ipairs({"WAYPOINTS_CHANGED", "NAVIGATION_CHANGED", "QUESTS_CHANGED", "SOURCES_CHANGED", "PROFESSIONS_CHANGED", "PROFESSION_CATALOG_CHANGED", "PROFESSION_COOLDOWNS_CHANGED"}) do
        local affectsSources=topic=="SOURCES_CHANGED" or topic=="PROFESSIONS_CHANGED" or topic=="PROFESSION_CATALOG_CHANGED" or topic=="QUESTS_CHANGED"
        PC:RegisterCallback(topic, function()
            if affectsSources then self.sourceEntry,self.sourceChoices=nil,nil end
            self:ScheduleRefresh()
        end)
    end
    PC:RegisterCallback("SETTINGS_CHANGED",function(key)
        self:CloseMapChooser()
        self.sourceEntry,self.sourceChoices=nil,nil
        if self.commandHint and self.commandHint:IsShown() then UpdateCommandHintBackground(self.commandHint) end
        if key=="recipeDisplayMode"and self.scroll and self.tab=="recipes"then self.scroll:SetVerticalScroll(0)end
        self:ScheduleRefresh()
    end)
    PC:RegisterEvent("PLAYER_REGEN_DISABLED", function() self:CloseMapChooser();self:ScheduleRefresh() end)
    PC:RegisterEvent("PLAYER_REGEN_ENABLED", function() self:ScheduleRefresh() end)
    for _,event in ipairs({"SPELLS_CHANGED","SPELL_DATA_LOAD_RESULT","PLAYER_ENTERING_WORLD"})do
        local worldEntry=event=="PLAYER_ENTERING_WORLD"
        PC:RegisterEvent(event,function()
            self.spellTextures=nil
            if worldEntry then PC.Backgrounds:Clear(self.windowBackground) end
            self:ScheduleRefresh()
        end)
    end
end

function PC:Open()
    if self:IsCombat() then return end
    UI:CloseMapChooser()
    if not UI.frame then UI:Build() end
    if not MAIN_TABS[UI.tab] and UI.tab~="points" or UI.tab=="dungeons" then UI.tab="quests" end
    if UI.tab=="points" then UI.returnTab=ReturnTab(UI.returnTab) end
    if UI.frame:IsShown() then UI.frame:Hide() else UI:ShowMain() end
end
