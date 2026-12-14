local addonName, PC = ...
local T = PC.Translate or function(text) return text end

-- Embed the dungeon view without changing the world map's providers or key bindings.
local DungeonMap = {}
PC:RegisterModule("DungeonMap", DungeonMap)
local U = PC.Util
local unpack = unpack or table.unpack

local PARCHMENT = "Interface\\EncounterJournal\\UI-EJ-JournalBG"

local Read = U.Read
local Public = U.IsPublic
local Number = U.IsNumber
local function Usable(frame)
    if not Public(frame) or not frame then return false end
    if type(frame.IsForbidden) == "function" then
        local ok, forbidden = Read(frame.IsForbidden, frame)
        if not ok or not Public(forbidden) or forbidden ~= false then return false end
    end
    return true
end
local function Enabled()
    if type(PC.IsFeatureEnabled) == "function" then
        return PC:IsFeatureEnabled("enableDungeons") and PC:IsFeatureEnabled("dungeonMapButton")
    end
    return PC.db and PC.db.enableDungeons ~= false and PC.db.dungeonMapButton ~= false
end
local function SafeHide(frame)
    if not Usable(frame) or type(frame.Hide) ~= "function" then return end
    if PC:IsCombat() and type(frame.IsProtected) == "function" then
        local ok, protected = Read(frame.IsProtected, frame)
        if not ok or not Public(protected) or protected ~= false then return end
    end
    frame:Hide()
end
local function MapID(frame)
    local ok, value = Read(frame and frame.GetMapID, frame)
    return ok and Number(value) and value > 0 and value % 1 == 0 and value or nil
end
local function RefreshWorldTools()
    if PC.Map and type(PC.Map.ApplySettings) == "function" then PC.Map:ApplySettings() end
    if PC.MapFilters and type(PC.MapFilters.ApplySettings) == "function" then PC.MapFilters:ApplySettings() end
end
local function OverlayLevel(frame, offset)
    local ok, level = Read(U.MapOverlayLevel, frame, offset)
    if ok and Number(level) and level >= 0 then return level end
    return frame:GetFrameLevel() + offset
end

function DungeonMap:IsEmbedding() return self.embedding == true end
function DungeonMap:IsEmbedded() return self.active == true and not self.pendingDetach end
function DungeonMap:IsAvailable() return Enabled() end
function DungeonMap:CancelPendingOpen() self.pendingOpen,self.pendingInstanceView=nil,nil end

function DungeonMap:HideForWindow()
    if PC:IsCombat() then return false end
    self:CancelPendingOpen()
    local worldMap=self:IsEmbedded() and self.worldMap or nil
    if worldMap then self:Detach() end
    SafeHide(PC.Dungeons and PC.Dungeons.frame)
    local ok,shown=Read(worldMap and worldMap.IsShown,worldMap)
    if ok and Public(shown) and shown==true then
        if type(HideUIPanel)=="function" then HideUIPanel(worldMap) else SafeHide(worldMap) end
    end
    return true
end

function DungeonMap:RefreshReturnButton()
    if not Usable(self.button) then return end
    local shown=Enabled() and self:IsEmbedded() and Usable(self.worldMap) and self.worldMap:IsShown()
    self.button:SetShown(shown and true or false)
    self.button:SetEnabled(shown and not PC:IsCombat())
    if self.backButton then
        local target=self.backTarget
        local canReturn=shown and not self.choosing and target~=nil
            and (target.chooser or PC:IsFeatureEnabled("showDungeonJournal"))
        self.backButton:SetShown(canReturn)
        self.backButton:SetEnabled(canReturn and not PC:IsCombat())
        if canReturn then self.backButton:SetText(target.chooser and T("Back to dungeon list") or T("Back")) end
        self.backButton:SetFrameStrata(self.worldMap:GetFrameStrata())
        self.backButton:SetFrameLevel(OverlayLevel(self.worldMap,40))
    end
    if Usable(self.worldMap) then
        self.button:SetFrameStrata(self.worldMap:GetFrameStrata())
        self.button:SetFrameLevel(OverlayLevel(self.worldMap,40))
    end
end

local function CatalogDungeon(id)
    if not Public(id) or type(id) ~= "string" or id == "" then return end
    local ok, dungeon = Read(PC.Dungeons and PC.Dungeons.Get, PC.Dungeons, id)
    if ok and Public(dungeon) and type(dungeon) == "table" and dungeon.id == id then return dungeon end
end

local function CurrentInstanceID()
    local ok, _, kind, _, _, _, _, _, id = Read(GetInstanceInfo)
    if ok and Public(kind) and (kind == "party" or kind == "raid" or kind == "scenario")
        and Number(id) and id > 0 and id % 1 == 0 then return id end
end

function DungeonMap:RememberInstanceSelection(dungeonID)
    local dungeon = CatalogDungeon(dungeonID)
    local instanceID = CurrentInstanceID()
    if dungeon and instanceID and dungeon.instanceID == instanceID then
        -- This is a viewing preference for this visit, never position evidence.
        self.instanceSelection = {instanceID=instanceID, dungeonID=dungeonID}
    end
end

function DungeonMap:GetDebugState()
    local got,playerMap=Read(C_Map and C_Map.GetBestMapForUnit,"player")
    return {instanceID=CurrentInstanceID(), playerMapID=got and Number(playerMap) and playerMap or nil,
        mapID=MapID(self.worldMap), enabled=Enabled(), toggleHooked=self.instanceToggleHooked==true,
        embedded=self:IsEmbedded(), choosing=self.choosing==true,
        selection=self.instanceSelection and self.instanceSelection.dungeonID}
end

local function CurrentContext()
    local ok, id, floorIndex = Read(PC.Dungeons and PC.Dungeons.GetCurrent, PC.Dungeons)
    local dungeon = ok and CatalogDungeon(id)
    if dungeon then
        if not Number(floorIndex) or floorIndex % 1 ~= 0 or floorIndex < 1 or floorIndex > #dungeon.floorIDs then floorIndex = 1 end
        return dungeon.id, floorIndex
    end
end

-- A viewed native dungeon map is useful context only after the independent
-- static geometry check confirms its actual map/instance space. A retained
-- Retail candidate ID by itself must never select a Forever dungeon.
local function NativeContext(worldMap, requestedID)
    local mapID = MapID(worldMap)
    local data = PC.DungeonData
    if not mapID or not data or not PC.DungeonPosition or type(PC.DungeonPosition.GetNativePlacement) ~= "function" then return end
    local ok, dungeons = Read(PC.Dungeons and PC.Dungeons.List, PC.Dungeons)
    if not ok or not Public(dungeons) or type(dungeons) ~= "table" then return end
    local foundID, foundIndex
    for _, dungeon in ipairs(dungeons) do
        if not requestedID or dungeon.id == requestedID then
            for index, floorID in ipairs(dungeon.floorIDs or {}) do
                local floor = data.floors and data.floors[floorID]
                if floor and floor.nativeMapID == mapID then
                    local got, placement = Read(PC.DungeonPosition.GetNativePlacement, PC.DungeonPosition, floorID)
                    if got and Public(placement) and type(placement) == "table" and placement.mapID == mapID and placement.geometryVerified == true then
                        if foundID and (foundID ~= dungeon.id or foundIndex ~= index) then return end
                        foundID, foundIndex = dungeon.id, index
                    end
                end
            end
        end
    end
    return foundID, foundIndex
end

function DungeonMap:ResolveContext(worldMap, requestedID, requestedFloorID)
    local dungeon
    if requestedID ~= nil then
        dungeon = CatalogDungeon(requestedID)
        if not dungeon then return nil, T("Unknown dungeon.") end
        if Number(requestedFloorID) then
            for index, id in ipairs(dungeon.floorIDs) do
                if id == requestedFloorID then return dungeon.id, index end
            end
        end
    end
    local currentID, currentIndex = CurrentContext()
    if dungeon then
        if dungeon.id == currentID then return currentID, currentIndex end
        local nativeID, nativeIndex = NativeContext(worldMap, dungeon.id)
        return nativeID or dungeon.id, nativeIndex or 1
    end
    if currentID then return currentID, currentIndex end
    local selection = self.instanceSelection
    if selection and selection.instanceID == CurrentInstanceID() then
        local dungeon = CatalogDungeon(selection.dungeonID)
        if dungeon and dungeon.instanceID == selection.instanceID then
            local dungeons = PC.Dungeons
            local index = dungeons.selectedID == dungeon.id and dungeons.floorIndex or 1
            if not Number(index) or index < 1 or index > #dungeon.floorIDs or index % 1 ~= 0 then index = 1 end
            return dungeon.id, index
        end
    end
    local nativeID, nativeIndex = NativeContext(worldMap)
    if nativeID then return nativeID, nativeIndex end
    return nil, T("Choose a dungeon first.")
end

function DungeonMap:OpenChooser(instanceID)
    if not Enabled() then return nil, T("Dungeon maps are disabled in settings.") end
    if PC:IsCombat() then return nil, T("Please try again after combat.") end
    self:CancelPendingOpen()
    self:TryAttach()
    if not Usable(self.worldMap) or not self.worldMap:IsShown() then return nil,T("Open the world map first.") end
    if self.saved then self:Detach() end
    if not self:EnsureOverlay() then return nil,T("The dungeon selection is unavailable.") end
    if not self.selector then
        local panel=CreateFrame("Frame",nil,self.overlay)
        panel:SetAllPoints(self.overlay)
        local title=panel:CreateFontString(nil,"OVERLAY","GameFontNormalLarge")
        title:SetPoint("TOPLEFT",48,-14);title:SetText(T("Dungeon maps"))
        local scroll=CreateFrame("ScrollFrame",nil,panel,"UIPanelScrollFrameTemplate")
        scroll:SetPoint("TOPLEFT",14,-44);scroll:SetPoint("BOTTOMRIGHT",-34,44)
        local content=CreateFrame("Frame",nil,scroll);scroll:SetScrollChild(content)
        self.selector,self.selectorScroll,self.selectorContent,self.choiceButtons=panel,scroll,content,{}
    end
    local ok,list=Read(PC.Dungeons and PC.Dungeons.List,PC.Dungeons)
    if not ok or not Public(list) or type(list)~="table" then return nil,T("The dungeon selection is unavailable.") end
    self.choices={}
    self.chooserInstanceID=instanceID
    for _,dungeon in ipairs(list) do
        if CatalogDungeon(dungeon.id) and (not instanceID or dungeon.instanceID==instanceID) then
            self.choices[#self.choices+1]=dungeon
        end
    end
    SafeHide(PC.UI and PC.UI.frame)
    if PC.DungeonGuide and type(PC.DungeonGuide.Close)=="function" then PC.DungeonGuide:Close() end
    self.choosing,self.active,self.embeddedMapID=true,true,MapID(self.worldMap)
    self.overlay:Show();self.selector:Show()
    self:Fit();self.selectorScroll:SetVerticalScroll(self.chooserScroll or 0);RefreshWorldTools()
    return true
end

function DungeonMap:FitChooser()
    local width,height=self.container:GetWidth(),self.container:GetHeight()
    if not Number(width) or not Number(height) or width<100 then return end
    local rowWidth=(width-70)/2
    self.selectorContent:SetSize(width-52,math.max(1,math.ceil(#self.choices/2)*32))
    for index,dungeon in ipairs(self.choices) do
        local button=self.choiceButtons[index]
        if not button then
            button=CreateFrame("Button",nil,self.selectorContent,"UIPanelButtonTemplate")
            button:SetScript("OnClick",function(row)
                if PC:IsCombat() or not self.choosing or not row.dungeon then return end
                self.chooserScroll=self.selectorScroll:GetVerticalScroll()
                local ok,reason=self:OpenDungeon(row.dungeon.id,{chooser=true,instanceID=self.chooserInstanceID})
                if not ok then self:ShowFailure(reason,self.worldMap) end
            end)
            self.choiceButtons[index]=button
        end
        button.dungeon=dungeon;button:SetSize(rowWidth,26);button:ClearAllPoints()
        button:SetPoint("TOPLEFT",((index-1)%2)*(rowWidth+12),-math.floor((index-1)/2)*32)
        local name=type(U.LocalizedName)=="function" and U.LocalizedName(dungeon) or U.Text(dungeon.name,dungeon.id)
        button:SetText(name);button:Show()
    end
    for index=#self.choices+1,#self.choiceButtons do self.choiceButtons[index]:Hide();self.choiceButtons[index].dungeon=nil end
    self:RefreshReturnButton()
end

function DungeonMap:OpenDungeon(dungeonID, backTarget)
    if not Enabled() then return nil, T("Dungeon maps are disabled in settings.") end
    if PC:IsCombat() then return nil, T("Please try again after combat.") end
    local dungeon=CatalogDungeon(dungeonID)
    if not dungeon then return nil, T("Unknown dungeon.") end
    if #dungeon.floorIDs==0 then return nil,T("No map image is available for this floor.") end
    self:CancelPendingOpen()
    self:TryAttach()
    if Usable(self.worldMap) and self.worldMap:IsShown() then return self:Embed(self.worldMap,dungeonID,backTarget) end
    local entrance=dungeon.entrances and dungeon.entrances[1]
    local mapID=entrance and entrance.mapID or MapID(self.worldMap)
    if not Number(mapID) or mapID<1 or mapID%1~=0 then mapID=nil end
    local request={dungeonID=dungeonID,mapID=mapID,backTarget=backTarget}
    self.pendingOpen=request
    -- Let the native request load/show the world map. Retain the selected
    -- dungeon until OnShow/SetMapID finishes; never open a second map window.
    local ok,result=Read(C_Map and C_Map.OpenWorldMap or OpenWorldMap,mapID)
    if not ok or Public(result) and result==false then
        if self.pendingOpen==request then self.pendingOpen=nil end
        return nil,T("The world map could not be opened.")
    end
    self:ApplyPendingOpen()
    if request.completed then return request.opened,request.reason end
    return true
end

function DungeonMap:ApplyPendingOpen()
    local request=self.pendingOpen
    if not request or not Enabled() or PC:IsCombat() then return end
    self:TryAttach()
    if not Usable(self.worldMap) or not self.worldMap:IsShown() then return end
    -- OnShow may temporarily display the player's zone before Blizzard
    -- applies the requested zone. Embed only after that native change.
    if request.mapID and MapID(self.worldMap)~=request.mapID then return end
    self.pendingOpen=nil
    request.completed=true
    request.opened,request.reason=self:Embed(self.worldMap,request.dungeonID,request.backTarget)
    if not request.opened then self:ShowFailure(request.reason,self.worldMap) end
    return request.opened,request.reason
end

function DungeonMap:ShowFailure(reason, anchor)
    local text = U.Text(reason, T("The dungeon map is unavailable."))
    self.lastError = text
    if GameTooltip and Usable(anchor) then
        GameTooltip:SetOwner(anchor, "ANCHOR_BOTTOM")
        GameTooltip:SetText(PC.name or "PahnsCodex", 1, .82, 0)
        GameTooltip:AddLine(text, 1, .35, .25, true)
        GameTooltip:Show()
    end
end

-- Both visible header access and the native filter use this deliberate action.
-- A retained catalogue selection is never treated as current instance context.
function DungeonMap:ToggleView(anchor)
    if not Enabled() then return nil, T("Dungeon maps are disabled in settings.") end
    if PC:IsCombat() then return nil, T("Please try again after combat.") end
    self:CancelPendingOpen()
    if self:IsEmbedded() then self:Detach(); return true end
    self:TryAttach()
    if not Usable(self.worldMap) or not self.worldMap:IsShown() then
        return nil, T("Open the world map first.")
    end
    local contextID = self:ResolveContext(self.worldMap)
    local ok, reason
    if contextID then ok, reason = self:Embed(self.worldMap)
    else ok, reason = self:OpenChooser() end
    if not ok then self:ShowFailure(reason, anchor) end
    return ok, reason
end

-- The native M action has finished its own show/map selection before this
-- observer runs. Explicit quest, recipe and Guide opens keep their own target.
function DungeonMap:ScheduleInstanceView()
    if not Enabled() or PC:IsCombat() or self:IsEmbedded() or self.pendingOpen then return end
    local request={}
    self.pendingInstanceView=request
    local function apply()
        if self.pendingInstanceView~=request then return end
        self.pendingInstanceView=nil
        if not Enabled() or PC:IsCombat() or self:IsEmbedded() or self.pendingOpen then return end
        if PC.Map and PC.Map.pendingPreview then return end
        self:TryAttach()
        if not Usable(self.worldMap) or not self.worldMap:IsShown() then return end
        local instanceID=CurrentInstanceID()
        if not instanceID then return end
        local ok,list=Read(PC.Dungeons and PC.Dungeons.List,PC.Dungeons)
        if not ok or not Public(list) or type(list)~="table" then return end
        local supported=false
        for _,dungeon in ipairs(list) do
            if dungeon.instanceID==instanceID then supported=true;break end
        end
        if not supported then return end
        local id=self:ResolveContext(self.worldMap)
        local dungeon=CatalogDungeon(id)
        local opened,reason
        if dungeon and dungeon.instanceID==instanceID then opened,reason=self:Embed(self.worldMap)
        else opened,reason=self:OpenChooser(instanceID) end
        if not opened then self:ShowFailure(reason,self.worldMap) end
    end
    if C_Timer and type(C_Timer.After)=="function" then C_Timer.After(0,apply) else apply() end
end

function DungeonMap:Fit()
    if not self:IsEmbedded() or PC:IsCombat() then return end
    if self.choosing then self:FitChooser();return end
    if not self.saved then return end
    if not Usable(self.container) or not Usable(self.overlay) or not Usable(self.embeddedFrame) then return end
    local width, height = self.container:GetWidth(), self.container:GetHeight()
    if not Number(width) or not Number(height) or width <= 32 or height <= 60 then return end
    self.overlay:SetFrameStrata(self.worldMap:GetFrameStrata())
    self.overlay:SetFrameLevel(OverlayLevel(self.worldMap, 15))
    self.embeddedFrame:SetFrameLevel(self.overlay:GetFrameLevel() + 1)
    self:RefreshReturnButton()
    if PC.MapFilters and type(PC.MapFilters.UpdateLayer) == "function" then PC.MapFilters:UpdateLayer() end
    -- The owned renderer fills the native map viewport directly. Coordinates
    -- are fitted by its shared art/pin/player transform, not by shrinking an
    -- entire nested standalone window.
    local dungeons = PC.Dungeons
    if dungeons and type(dungeons.SetEmbeddedViewport) == "function" then
        local ok, fitted = Read(dungeons.SetEmbeddedViewport, dungeons, width, height)
        if ok and fitted then
            self.embeddedFrame:SetScale(1)
            self.embeddedFrame:ClearAllPoints()
            self.embeddedFrame:SetPoint("TOPLEFT", self.overlay, "TOPLEFT", 0, 0)
            return
        end
    end
    local contentWidth, contentHeight = self.embeddedFrame:GetWidth(), self.embeddedFrame:GetHeight()
    if not Number(contentWidth) or not Number(contentHeight) or contentWidth <= 0 or contentHeight <= 0 then return end
    local scale = math.min((width - 16) / contentWidth, (height - 44) / contentHeight)
    if not Number(scale) or scale <= 0 then return end
    self.embeddedFrame:SetScale(scale)
    self.embeddedFrame:ClearAllPoints()
    self.embeddedFrame:SetPoint("CENTER", self.overlay, "CENTER", 0, -14)
end

function DungeonMap:Restore()
    local saved, frame = self.saved, self.embeddedFrame
    if not saved or not Usable(frame) then return end
    if PC.Dungeons and PC.Dungeons.frame == frame and type(PC.Dungeons.SetEmbeddedLayout) == "function" then
        PC.Dungeons:SetEmbeddedLayout(false)
    end
    frame:SetParent(saved.parent)
    frame:SetSize(saved.width, saved.height)
    frame:SetScale(saved.scale)
    frame:SetFrameStrata(saved.strata)
    frame:SetFrameLevel(saved.level)
    frame:SetMovable(saved.movable)
    frame:SetScript("OnDragStart", saved.dragStart)
    frame:SetScript("OnDragStop", saved.dragStop)
    frame:ClearAllPoints()
    for _, anchor in ipairs(saved.points) do frame:SetPoint(unpack(anchor, 1, 5)) end
end

function DungeonMap:Detach()
    if self.detaching then return end
    self:CancelPendingOpen()
    self.backTarget=nil
    SafeHide(self.selector);self.choosing,self.chooserInstanceID=nil,nil
    if not self.saved then
        local wasActive = self.active or self.pendingDetach
        self.active = nil
        SafeHide(self.overlay)
        self:RefreshReturnButton()
        if wasActive then RefreshWorldTools() end
        return
    end
    self.detaching = true
    SafeHide(self.embeddedFrame)
    SafeHide(self.overlay)
    -- Reparenting/anchoring waits for combat end; hiding owned unprotected
    -- content still restores access to the native map immediately.
    if PC:IsCombat() then
        self.pendingDetach = true
    else
        self:Restore()
        self.saved, self.embeddedFrame, self.active, self.pendingDetach = nil, nil, nil, nil
    end
    self.detaching = nil
    self:RefreshReturnButton()
    RefreshWorldTools()
end

function DungeonMap:EnsureOverlay()
    if self.overlay then return true end
    if PC:IsCombat() or not Usable(self.worldMap) or not Usable(self.container) then return false end
    local overlay = CreateFrame("Frame", nil, self.worldMap)
    overlay:SetAllPoints(self.container)
    overlay:SetFrameStrata(self.worldMap:GetFrameStrata())
    overlay:SetFrameLevel(OverlayLevel(self.worldMap, 15))
    overlay:EnableMouse(true)
    -- Cover the complete underlying native artwork, including its header.
    -- Our header controls sit above this owned backdrop; stock UI is untouched.
    overlay:SetHitRectInsets(0, 0, 0, 0)
    local background = overlay:CreateTexture(nil, "BACKGROUND")
    background:SetAllPoints(overlay)
    background:SetTexture(PARCHMENT)
    background:SetTexCoord(.02, .35, .05, .80)
    self.background = background
    overlay:Hide()
    self.overlay = overlay
    -- The map filter opens this view. The return button belongs to the overlay.
    local button=CreateFrame("Button","PahnsCodexDungeonMapReturnButton",overlay,"UIPanelButtonTemplate")
    button:SetSize(92,20)
    button:SetPoint("BOTTOMRIGHT",overlay,"BOTTOMRIGHT",-12,12)
    button:SetText(T("World map"))
    button:SetScript("OnClick",function()
        if self:IsEmbedded() then self:ToggleView(button) end
    end)
    button:SetScript("OnEnter",function()
        if not self:IsEmbedded() or not Enabled() or not GameTooltip then return end
        GameTooltip:SetOwner(button,"ANCHOR_TOP")
        GameTooltip:SetText(T("Return to the world map"),1,.82,0)
        GameTooltip:Show()
    end)
    button:SetScript("OnLeave",function()if GameTooltip and GameTooltip:IsOwned(button)then GameTooltip:Hide()end end)
    button:Hide();self.button=button
    local back=CreateFrame("Button","PahnsCodexDungeonMapBackButton",overlay,"UIPanelButtonTemplate")
    back:SetSize(174,20)
    back:SetPoint("BOTTOMLEFT",overlay,"BOTTOMLEFT",50,12)
    back:SetScript("OnClick",function()
        local target=self.backTarget
        if not target or not self:IsEmbedded() or PC:IsCombat() then return end
        if target.chooser then self:OpenChooser(target.instanceID);return end
        local guide=PC.DungeonGuide
        local opened,reason=guide:Open(target.dungeonID,target.boss)
        if not opened then self:ShowFailure(reason,back);return end
        self:HideForWindow()
        if target.allBosses then guide:ToggleAll() end
        guide.bossScroll:SetVerticalScroll(target.bossScroll or 0)
        guide.contentScroll:SetVerticalScroll(target.lootScroll or 0)
    end)
    back:Hide();self.backButton=back
    return true
end

function DungeonMap:Embed(worldMap, dungeonID, backTarget)
    if not Enabled() then return nil, T("Dungeon maps are disabled in settings.") end
    if PC:IsCombat() then return nil, T("Please try again after combat.") end
    if self.choosing then self:Detach() end
    if self.pendingDetach then self:Detach() end
    self:TryAttach(worldMap)
    if not Usable(self.worldMap) or not self.worldMap:IsShown() then
        return nil, T("Open the world map first.")
    end
    -- Only a Guide handoff requests the selected boss's floor.
    local boss = backTarget and backTarget.dungeonID == dungeonID and backTarget.boss
    local floorID = Public(boss) and type(boss) == "table" and (boss.floorID or boss.mapFloorID)
    local selectedID, floorIndex = self:ResolveContext(self.worldMap, dungeonID, floorID)
    if not selectedID then return nil, floorIndex end
    local dungeons = PC.Dungeons
    if not dungeons or type(dungeons.Show) ~= "function" then return nil, T("The dungeon map is unavailable.") end
    local embedded = self:IsEmbedded()
    if not embedded and not self:EnsureOverlay() then return nil, T("The dungeon map is unavailable.") end
    self.embedding = true
    local success, opened, reason
    success, opened, reason = pcall(dungeons.Show, dungeons, selectedID, floorIndex, dungeonID ~= nil)
    self.embedding = nil
    if not success then
        if PC.ReportError then PC:ReportError("DungeonMap", opened) end
        return nil, T("The dungeon map could not be opened.")
    end
    if not opened then return nil, reason end
    self.backTarget=backTarget
    if embedded then
        self:RememberInstanceSelection(selectedID)
        self:Fit(); RefreshWorldTools(); return true
    end
    local frame = dungeons.frame
    if not Usable(frame) then return nil, T("The dungeon map is unavailable.") end
    local points = {}
    local count = type(frame.GetNumPoints) == "function" and frame:GetNumPoints() or 1
    for index = 1, count do points[#points + 1] = {frame:GetPoint(index)} end
    self.saved = {parent=frame:GetParent(), width=frame:GetWidth(), height=frame:GetHeight(),
        scale=frame:GetScale(), strata=frame:GetFrameStrata(), level=frame:GetFrameLevel(),
        movable=frame:IsMovable(), points=points,
        dragStart=frame:GetScript("OnDragStart"), dragStop=frame:GetScript("OnDragStop")}
    self.embeddedFrame = frame
    if not self.watchedFrames then self.watchedFrames = {} end
    if not self.watchedFrames[frame] then
        frame:HookScript("OnHide", function()
            if self.embeddedFrame == frame and self.saved and not self.detaching then self:Detach() end
        end)
        self.watchedFrames[frame] = true
    end
    self.overlay:Show()
    frame:SetParent(self.overlay)
    frame:SetFrameStrata(self.worldMap:GetFrameStrata())
    frame:SetFrameLevel(self.overlay:GetFrameLevel() + 1)
    frame:SetMovable(false)
    -- These are our own standalone window's scripts, not Blizzard scripts.
    frame:SetScript("OnDragStart", nil)
    frame:SetScript("OnDragStop", nil)
    if type(dungeons.SetEmbeddedLayout) == "function" then dungeons:SetEmbeddedLayout(true) end
    self.active, self.embeddedMapID = true, MapID(self.worldMap)
    self:Fit()
    frame:Show()
    self:RememberInstanceSelection(selectedID)
    RefreshWorldTools()
    return true
end

function DungeonMap:OnNativeMapChanged()
    self:ApplyPendingOpen()
    local mapID = self:IsEmbedded() and MapID(self.worldMap) or nil
    if self:IsEmbedded() and (not mapID or mapID ~= self.embeddedMapID) then self:Detach() end
end

function DungeonMap:TryAttach(worldMap)
    if self.worldMap then return end
    if not Enabled() or PC:IsCombat() then return end
    local frame = worldMap or WorldMapFrame
    local container = frame and frame.ScrollContainer
    if not Usable(frame) or not Usable(container) or type(frame.HookScript) ~= "function"
        or type(container.HookScript) ~= "function"
        or type(frame.GetMapID) ~= "function" or type(container.GetWidth) ~= "function"
        or type(container.GetHeight) ~= "function" then return end
    self.worldMap, self.container = frame, container
    -- Map view is exposed by the existing map filter only. Attaching this host
    -- must not create another control over the native map.
    frame:HookScript("OnHide", function() self:Detach() end)
    frame:HookScript("OnShow", function() self:ApplyPendingOpen() end)
    frame:HookScript("OnSizeChanged", function() self:Fit() end)
    container:HookScript("OnSizeChanged", function() self:Fit() end)
    if type(hooksecurefunc) == "function" then
        if type(frame.HandleUserActionToggleSelf) == "function" then
            hooksecurefunc(frame,"HandleUserActionToggleSelf",function()self:ScheduleInstanceView()end)
            self.instanceToggleHooked=true
        end
        if type(frame.SetMapID) == "function" then hooksecurefunc(frame, "SetMapID", function() self:OnNativeMapChanged() end) end
        for _, method in ipairs({"Minimize", "Maximize"}) do
            if type(frame[method]) == "function" then hooksecurefunc(frame, method, function() self:Fit() end) end
        end
    end
end

function DungeonMap:ApplySettings()
    if not Enabled() then self:Detach() else self:TryAttach() end
    self:ApplyPendingOpen()
    self:RefreshReturnButton()
end

function DungeonMap:Initialize()
    PC:RegisterEvent("ADDON_LOADED", function(_, name)
        if name == "Blizzard_WorldMap" or name == "Blizzard_MapCanvas" then self:ApplySettings() end
    end)
    PC:RegisterEvent("WORLD_MAP_OPEN",function()self:ApplyPendingOpen()end)
    PC:RegisterEvent("PLAYER_ENTERING_WORLD",function()
        self.instanceSelection=nil
        self.pendingInstanceView=nil
    end)
    PC:RegisterEvent("ZONE_CHANGED_NEW_AREA",function()
        local selection=self.instanceSelection
        if selection and selection.instanceID~=CurrentInstanceID() then self.instanceSelection=nil end
    end)
    PC:RegisterEvent("PLAYER_REGEN_ENABLED", function()
        if self.pendingDetach then self:Detach() end
        self:ApplySettings()
        self:Fit()
    end)
    PC:RegisterEvent("PLAYER_REGEN_DISABLED",function()self:RefreshReturnButton()end)
    PC:RegisterCallback("SETTINGS_CHANGED", function() self:ApplySettings() end)
    self:TryAttach()
end
