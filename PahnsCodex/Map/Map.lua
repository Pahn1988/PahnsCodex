local addonName, PC = ...
local T = PC.Translate or function(text) return text end

local Map = {}
PC.Map = Map
PC:RegisterModule("Map", Map)
Map.travelFilters = {inn="showInns", flight="showFlightPoints"}
Map.travelLabels = {inn=T("Inn"), flight=T("Flight point")}

-- The template is private. Blizzard must never acquire, release, nudge
-- or process mouse passthrough on these buttons.
PahnsCodexMapPinMixin = {}
local Pin = PahnsCodexMapPinMixin
local PIN_TEMPLATE = "PahnsCodexMapPinTemplate"

local function Public(value)
    return PC.Util.IsPublic(value)
end

local function Number(value)
    return PC.Util.IsNumber(value)
end

local function Text(value)
    return Public(value) and type(value) == "string" and value or nil
end

local Read = PC.Util.Read

local function UsableFrame(frame)
    return frame and (not frame.IsForbidden or not frame:IsForbidden())
end

local function MutationsAllowed()
    return not PC:IsCombat()
end

local function Enabled(key)
    if PC.IsFeatureEnabled then return PC:IsFeatureEnabled(key) end
    return PC.db and (not key or PC.db[key] ~= false)
end

local function GamepadActive()
    return InputUtil and InputUtil.IsGamepadUIEnabled and InputUtil.IsGamepadUIEnabled()
end

local function IsMaximized(frame)
    return frame.IsMaximized and frame:IsMaximized()
end

local icons = {
    inn = "Interface\\Minimap\\Tracking\\Innkeeper",
    flight = "Interface\\Minimap\\Tracking\\FlightMaster",
    waypoint = "Interface\\Minimap\\MinimapArrow",
    vendor = "Interface\\GossipFrame\\VendorGossipIcon",
    trainer = "Interface\\GossipFrame\\TrainerGossipIcon",
    quest = "Interface\\Icons\\INV_Misc_Note_01",
    questsource = "Interface\\Icons\\INV_Misc_Note_01",
    entrance = "Interface\\TargetingFrame\\UI-TargetingFrame-Skull",
    dungeon = "Interface\\TargetingFrame\\UI-TargetingFrame-Skull",
    boss = "Interface\\TargetingFrame\\UI-TargetingFrame-Skull",
    drop = "Interface\\Icons\\INV_Misc_Bag_10",
    object = "Interface\\Icons\\INV_Misc_EngGizmos_19",
    container = "Interface\\Icons\\INV_Misc_Bag_10",
}

local function SourcePresentation(record)
    local ok,presentation=Read(PC.Sources and PC.Sources.GetMapPresentation,PC.Sources,record)
    if ok and Public(presentation) and type(presentation)=="table" then return presentation end
end

local function ApplyAtlas(texture,atlas)
    if not texture or not texture.SetAtlas then return end
    local info
    if C_Texture and C_Texture.GetAtlasInfo then
        local ok
        ok,info=Read(C_Texture.GetAtlasInfo,atlas)
        if not ok or not Public(info) or type(info)~="table" then return end
    end
    if pcall(texture.SetAtlas,texture,atlas) then return true,info end
end

local function SetPinIcon(icon, record)
    if type(icon.SetTexCoord)=="function" then icon:SetTexCoord(0,1,0,1) end
    local presentation=(record.kind=="vendor" or record.kind=="trainer") and SourcePresentation(record)
    if presentation then
        local texture=presentation.texture
        if Text(texture) or Number(texture) and texture>0 then
            icon:SetTexture(texture)
            local coords=presentation.texCoord
            if Public(coords) and type(coords)=="table" and Number(coords[1]) and Number(coords[2]) and Number(coords[3]) and Number(coords[4])
                and type(icon.SetTexCoord)=="function" then icon:SetTexCoord(coords[1],coords[2],coords[3],coords[4]) end
            return presentation
        end
    end
    local atlas
    if record.kind == "entrance" or record.kind == "dungeon" then
        atlas = record.isRaid and "Raid" or "Dungeon"
    elseif record.kind == "waypoint" then
        atlas = record.isActive and "Waypoint-MapPin-Tracked" or "Waypoint-MapPin-Untracked"
    elseif record.kind == "quest" then
        local recurring=record.recurrence or record.groupRecurrence
        atlas = record.stage == "available" and (recurring and "QuestDaily" or "QuestNormal")
            or record.stage == "turnin" and (recurring and "QuestRepeatableTurnin" or "QuestTurnin")
            or record.questID and (record.isTracked and "Quest-In-Progress-Icon-Brown" or "Quest-In-Progress-Icon-yellow") or "QuestNormal"
    end
    if atlas then
        local drawn,info=ApplyAtlas(icon,atlas)
        if not drawn and record.kind=="quest" then
            local fallback=record.stage=="turnin" and ((record.recurrence or record.groupRecurrence)
                and "UI-QuestIcon-TurnIn-Daily" or "UI-QuestIcon-TurnIn-Normal")
                or record.stage=="available" and "QuestNormal" or record.isTracked and "Quest-In-Progress-Icon-yellow"
            if fallback then drawn,info=ApplyAtlas(icon,fallback) end
        end
        if drawn then return nil,info end
    end
    if record.kind=="quest" and (record.stage=="available" or record.stage=="turnin") then
        icon:SetTexture(record.stage=="turnin" and "Interface\\GossipFrame\\ActiveQuestIcon" or "Interface\\GossipFrame\\AvailableQuestIcon")
        return
    end
    if record.kind == "boss" and record.defeated then
        icon:SetTexture("Interface\\RaidFrame\\ReadyCheck-NotReady")
    else
        icon:SetTexture(icons[record.kind] or icons.waypoint)
    end
end

function Map:SetPinIcon(icon, record) return SetPinIcon(icon, record) end

local function KindLabel(kind)
    if Map.travelLabels[kind] then return Map.travelLabels[kind] end
    if kind == "vendor" then return T("Recipe vendor") end
    if kind == "trainer" then return T("Trainer") end
    if kind == "questsource" then return T("Recipes") end
    if kind == "quest" then return "Quest" end
    if kind == "entrance" or kind == "dungeon" then return T("Dungeon entrance") end
    if kind == "boss" then return "Boss" end
    if kind == "drop" then return T("Recipe drop") end
    if kind == "object" then return "Object" end
    if kind == "container" then return T("Container") end
    return T("Saved waypoint")
end

local function PinSize(record,scale)
    if record.kind=="quest" then
        if record.isOverview or record.stage=="turnin" or record.stage=="available" and PC.db.showQuestOverview==true then return 18*scale end
        return (record.stage=="available" and 26 or 32)*scale
    end
    if record.kind=="entrance" or record.kind=="dungeon" then return 32*scale end
    -- MapPins.xml insets the texture by two units on each side.
    if record.kind=="trainer" or record.kind=="vendor" or record.kind=="questsource" or Map.travelFilters[record.kind] then return (PC.professionIconSize or 14)*scale+4 end
    return 22*scale
end

local symbolScales={inn="innPinScale",flight="flightPinScale",trainer="trainerPinScale",vendor="vendorPinScale",
    drop="dropPinScale",object="objectPinScale",container="objectPinScale",waypoint="waypointPinScale",
    entrance="entrancePinScale",dungeon="entrancePinScale",boss="bossPinScale"}
local function PinScale(record)
    local scale=Number(PC.db.pinScale) and math.max(.65,math.min(1.75,PC.db.pinScale)) or 1
    if not record then return scale,1 end
    local key=symbolScales[record.kind]
    if record.kind=="quest" then
        key=record.stage=="available" and "questAvailablePinScale"
            or record.stage=="turnin" and "questTurninPinScale" or "questObjectivePinScale"
    end
    local value=key and PC.db[key]
    local symbolScale=Number(value) and math.max(.5,math.min(2,value)) or 1
    return scale*symbolScale,symbolScale
end

function Map:GetPinScale(record) return PinScale(record) end

-- Copy only the fields this provider displays. These records never originate
-- from native map pins or private coordinate/distance APIs.
local function PinRecord(entry, mapID, waypoint)
    if not Public(entry) or type(entry) ~= "table" then return end
    if not Public(entry.confirmed) or not Public(entry.reference) then return end
    local overviewSource=Text(entry.kind)=="quest" and Number(entry.questID) and entry.questID>0
        and Public(entry.overviewSource) and entry.overviewSource==true and Enabled("enableQuests")
        and (Text(entry.stage)=="available" and PC.db.showQuestOverview==true
            or Text(entry.stage)=="turnin" and Public(entry.isComplete) and entry.isComplete==true
                and Public(entry.isOverview) and (not entry.isOverview or PC.db.showTurninOverview==true))
    if not waypoint and not overviewSource and entry.confirmed~=true and (entry.reference==true or entry.confirmed==false) then return end
    if not Number(entry.mapID) or entry.mapID ~= mapID then return end
    if not Number(entry.x) or not Number(entry.y) then return end
    if entry.x < 0 or entry.x > 1 or entry.y < 0 or entry.y > 1 then return end
    local kind = Text(entry.kind)
    -- Recipe rewards carry a sourceID, not a quest-log state. Keep them
    -- separate for the icon, filters, hit testing and navigation.
    if kind=="quest" and not Number(entry.questID) and not Text(entry.stage) then kind="questsource" end
    if not icons[kind] then kind = "waypoint" end
    local travelFilter = Map.travelFilters[kind]
    if travelFilter and (PC.db[travelFilter] ~= true or PC.db.quietView or not Enabled("enableMapTools")) then return end
    local result = {
        mapID = mapID, x = entry.x, y = entry.y,
        label = Text(entry.label) or "Waypoint",
        kind = kind,
        defeated = kind == "boss" and Public(entry.defeated) and entry.defeated == true or nil,
        isRaid = Public(entry.isRaid) and entry.isRaid == true or Text(entry.dungeonType) == "raid",
        isActive = Public(entry.isActive) and entry.isActive == true or false,
        isSelected = kind == "quest" and Public(entry.isSelected) and entry.isSelected == true or false,
        details = {},
        isOverview=Public(entry.isOverview) and entry.isOverview==true or false,
        overviewSource=overviewSource and true or false,
    }
    if Number(entry.questID) and entry.questID > 0 then result.questID = entry.questID end
    if travelFilter or kind=="quest" then
        if Number(entry.nodeID) then result.nodeID = entry.nodeID end
        if Public(entry.zoneDestination) and type(entry.zoneDestination) == "table" then result.zoneDestination = entry.zoneDestination end
    end
    for _, key in ipairs({"destinationID", "objectiveType", "stage", "recurrence", "dungeonID", "targetLabel", "nativeMethod", "rankID"}) do
        local value = Text(entry[key])
        if value then result[key] = value end
    end
    if Number(entry.objectiveID) then result.objectiveID = entry.objectiveID end
    if Number(entry.objectiveIndex) then result.objectiveIndex = entry.objectiveIndex end
    if Public(entry.isApproximate) then result.isApproximate = entry.isApproximate == true end
    if Public(entry.approximate) and entry.approximate == true then result.isApproximate = true end
    for _,key in ipairs({"npcID","sourceID","itemID","recipeID","classID","professionID"})do if Number(entry[key])then result[key]=entry[key]end end
    for _,key in ipairs({"serviceType","serviceLabel","classToken"})do result[key]=Text(entry[key])end
    if Public(entry.professionIDs) and type(entry.professionIDs)=="table" then
        result.professionIDs={}
        for _,id in ipairs(entry.professionIDs)do if Number(id) and id>0 then result.professionIDs[#result.professionIDs+1]=id end end
    end
    if Public(entry.reference) then result.reference = entry.confirmed~=true and entry.reference == true end
    if waypoint and Public(entry.id) and (type(entry.id) == "string" or Number(entry.id)) then
        result.waypointID = entry.id
    end
    if Public(entry.details) and type(entry.details) == "table" then
        for _, detail in ipairs(entry.details) do
            local line = Text(detail)
            if line then result.details[#result.details + 1] = line end
            if #result.details >= 8 then break end
        end
    end
    return result
end

local pendingQuests

function Pin:OnAcquired(record)
    if pendingQuests and pendingQuests.pin==self then pendingQuests=nil end
    self.record = record
    -- Display-only entrance icons leave clicks to the original map. Reused
    -- trainer/quest pins must regain their own normal click handling.
    if type(self.SetMouseClickEnabled)=="function"then
        self:SetMouseClickEnabled(record.kind~="entrance" and record.kind~="dungeon")
    end
    -- DEFAULT sits below the native exploration textures. Use the registered
    -- semantic pin levels so discovered AND revealed areas show our markers.
    local level="PIN_FRAME_LEVEL_TRACKED_CONTENT"
    if record.isPreview then level="PIN_FRAME_LEVEL_SUPER_TRACKED_QUEST"
    elseif record.kind=="quest" then
        level=record.stage=="available" and "PIN_FRAME_LEVEL_QUEST_OFFER"
            or record.isTracked and "PIN_FRAME_LEVEL_SUPER_TRACKED_QUEST" or "PIN_FRAME_LEVEL_ACTIVE_QUEST"
    elseif record.kind=="entrance" or record.kind=="dungeon" then level="PIN_FRAME_LEVEL_DUNGEON_ENTRANCE"
    elseif record.kind=="boss" then level="PIN_FRAME_LEVEL_ENCOUNTER"
    elseif record.kind=="flight" then level="PIN_FRAME_LEVEL_FLIGHT_POINT"
    elseif record.kind=="inn" then level="PIN_FRAME_LEVEL_GOSSIP"
    elseif record.kind=="trainer" or record.kind=="vendor" or record.kind=="drop"
        or record.kind=="object" or record.kind=="container" or record.kind=="questsource" then level="PIN_FRAME_LEVEL_GOSSIP" end
    self.levelType=level
    Map.pins[self] = true
    local scale,symbolScale=PinScale(record)
    local size=PinSize(record,scale)
    local symbolInset=(record.kind=="trainer" or record.kind=="vendor" or Map.travelFilters[record.kind]) and 2 or 2*symbolScale
    local _,glyph=SetPinIcon(self.Icon,record)
    local objective=record.kind=="quest" and record.stage~="available" and record.stage~="turnin"
    -- A selected objective keeps its position when it shares a click target.
    -- Show the hand-in first, then any available offer to its right.
    local badge=record.turninBadge or record.offerBadge
    if badge and self.CreateTexture then
        self.QuestBadge=self.QuestBadge or self:CreateTexture(nil,"OVERLAY")
        self.QuestBadge:ClearAllPoints()
        self.QuestBadge:SetPoint("RIGHT",self,"RIGHT",size*.16,0)
        self.QuestBadge:SetSize(size*.62,size*.62)
        SetPinIcon(self.QuestBadge,badge)
        self.QuestBadge:Show()
    elseif self.QuestBadge then self.QuestBadge:Hide() end
    local weekly=record.recurrence=="weekly" or record.groupRecurrence=="weekly"
        or record.offerBadge and record.offerBadge.recurrence=="weekly"
        or record.turninBadge and record.turninBadge.recurrence=="weekly"
    if weekly and self.CreateFontString then
        if not self.WeeklyBadge then
            self.WeeklyBadge=self:CreateFontString(nil,"OVERLAY","GameFontNormalSmall")
            self.WeeklyBadge:SetPoint("RIGHT",self,"CENTER",-3,0)
            self.WeeklyBadge:SetTextColor(.87,.60,1)
            self.WeeklyBadge:SetText("W")
        end
        if self.WeeklyBadge.SetFont and STANDARD_TEXT_FONT then
            self.WeeklyBadge:SetFont(STANDARD_TEXT_FONT,math.max(8,math.floor(10*scale+.5)),"THICKOUTLINE")
        end
        self.WeeklyBadge:Show()
    elseif self.WeeklyBadge then self.WeeklyBadge:Hide() end
    local ring
    if self.QuestBackground then
        local drawn
        if objective then
            local atlas=record.isTracked and "UI-QuestPoi-QuestNumber-SuperTracked" or "UI-QuestPoi-QuestNumber"
            drawn,ring=ApplyAtlas(self.QuestBackground,atlas)
        end
        self.QuestBackground:SetShown(drawn==true)
    end
    -- Match the client's glyph-to-ring ratio. Restore the ordinary inset
    -- on reuse, including when the atlas metadata isn't available.
    if glyph and ring and Number(ring.width) and ring.width>0 and Number(glyph.width)
        and glyph.width>0 and Number(glyph.height) and glyph.height>0 then
        self.Icon:ClearAllPoints()
        self.Icon:SetPoint("CENTER")
        self.Icon:SetSize(size*glyph.width/ring.width,size*glyph.height/ring.width)
        self.centeredGlyph=true
    elseif self.centeredGlyph or self.symbolInset or symbolInset~=2 then
        self.Icon:ClearAllPoints()
        self.Icon:SetPoint("TOPLEFT",symbolInset,-symbolInset)
        self.Icon:SetPoint("BOTTOMRIGHT",-symbolInset,symbolInset)
        self.centeredGlyph=nil
        self.symbolInset=symbolInset~=2 and symbolInset or nil
    end
    -- A shared quest button can show the profession behind the circle.
    -- Keep its full size and leave the quest glyph unobstructed.
    if record.secondary and self.CreateTexture then
        if not self.ServiceBadge then
            self.ServiceBadge=self:CreateTexture(nil,"BACKGROUND",nil,-1)
            self.ServiceBadge:SetPoint("BOTTOMRIGHT",self,"BOTTOMRIGHT",1,-1)
        end
        local badge=PinSize(record.secondary,PinScale(record.secondary))-4
        self.ServiceBadge:SetSize(badge,badge)
        SetPinIcon(self.ServiceBadge,record.secondary)
        self.ServiceBadge:Show()
    elseif self.ServiceBadge then self.ServiceBadge:Hide() end
    if self.Background then self.Background:Hide() end
    if self.Selected then
        if self.Selected.SetVertexColor then
            if record.kind=="quest" then self.Selected:SetVertexColor(1,1,1)
            else self.Selected:SetVertexColor(1,.82,0) end
        end
        if record.kind=="quest" then
            local glow=objective and record.isTracked and ApplyAtlas(self.Selected,"UI-QuestPoi-OuterGlow")
            self.Selected:SetShown(glow==true)
        else
            if type(self.Selected.SetTexture)=="function" then self.Selected:SetTexture("Interface\\Buttons\\UI-ActionButton-Border") end
            self.Selected:SetShown(record.isSelected)
        end
    end
    if self.Count then
        local count=record.choiceCount or record.questCount or (record.members and #record.members) or 1
        local showCount=PC.db.showPinCounts==true and count>1
        self.Count:SetText(showCount and tostring(count) or "")
        self.Count:SetShown(showCount)
    end
    if self.SetSize then self:SetSize(size,size) end
    if self.Selected and self.Selected.SetSize then self.Selected:SetSize(38*scale,38*scale) end
    if self.SetHitRectInsets then
        local inset=record.kind=="quest" and size*.12 or 2
        self:SetHitRectInsets(inset,inset,inset,inset)
    end
end

function Pin:OnReleased()
    if pendingQuests and pendingQuests.pin==self then pendingQuests=nil end
    Map.pins[self] = nil
    self.record = nil
    if self.QuestBadge then self.QuestBadge:Hide() end
    if self.WeeklyBadge then self.WeeklyBadge:Hide() end
    if GameTooltip and GameTooltip:IsOwned(self) then GameTooltip:Hide() end
end

local function QuestLabel(point)
    if point.recurrence and PC.Quests and PC.Quests.RecurrenceLabel then
        return PC.Quests:RecurrenceLabel(point.recurrence)
    end
end

-- Resolve only the quests shown in this tooltip. A grouped pin shows at most five members.
local function QuestTooltip(pin,point)
    local id=point.questID
    if point.kind~="quest" or not Number(id) or id<=0 or not C_QuestLog then return point.label end
    local title=point.label
    if point.stage=="available" then
        local ok,value=Read(C_QuestLog.GetTitleForQuestID,id)
        if ok and Text(value) and value~="" then
            title=value
        elseif ok and Public(value) and C_QuestLog.RequestLoadQuestByID then
            if not pendingQuests or pendingQuests.pin~=pin then pendingQuests={pin=pin} end
            if pendingQuests[id]==nil then
                pendingQuests[id]=true
                Read(C_QuestLog.RequestLoadQuestByID,id)
            end
        end
    end
    local ok,info=Read(C_QuestLog.GetQuestTagInfo,id)
    local tag=ok and Public(info) and type(info)=="table" and Text(info.tagName)
    if tag and tag~="" then return title,tag end
    local quest=PC.Data and PC.Data.Quests and PC.Data.Quests[id]
    if quest and quest.isDungeon then return title,TRACKER_HEADER_DUNGEON or "Dungeon" end
    return title
end

function Pin:OnMouseEnter()
    if not MutationsAllowed() or not self.record or not GameTooltip then return end
    local record = self.record
    if record.serviceType=="profession-rank" and record.rankID and PC.ProfessionRanks
        and not PC.ProfessionRanks:IsRankNeeded(record.rankID) then return end
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    local single=not record.questCount or record.questCount==1 or record.isSelected or record.isTracked
    local title,tag=record.label
    if single then title,tag=QuestTooltip(self,record) end
    GameTooltip:SetText(title, 1, .82, 0)
    local kind=record.isTracked and T("Tracked quest") or record.isPreview and T("Selected destination")
        or record.isSelected and T("Selected quest") or Text(record.serviceLabel)
        or (SourcePresentation(record) or {}).label
    if tag then kind=kind and (kind.." · "..tag) or tag end
    GameTooltip:AddLine(kind or KindLabel(record.kind), .75, .75, .75)
    if single then
        local category=QuestLabel(record)
        if category then GameTooltip:AddLine(category,.77,.82,1) end
        for _, line in ipairs(record.details) do GameTooltip:AddLine(line, 1, 1, 1, true) end
    end
    if record.members and not record.questArea and (record.mixed or record.questCount~=1) then
        if not record.questCount then
            GameTooltip:AddLine(string.format(T("%d destinations in this area."), #record.members), 1, 1, 1, true)
        end
        local seen = {[record.label]=true}
        if record.questID and (record.isTracked or record.isSelected) then seen[record.questID]=true end
        local shown = 0
        for _, member in ipairs(record.members) do
            local key=member.questID or member.label
            if not seen[key] and (record.label~=member.label or record.questCount and record.questCount>1) then
                seen[key] = true
                shown = shown + 1
                local label,memberTag=QuestTooltip(self,member)
                if member.serviceLabel then label=label.." · "..member.serviceLabel end
                if memberTag then label=label.." · "..memberTag end
                if member.questID then
                    local category=QuestLabel(member)
                    local mark=member.stage=="turnin" and "? " or member.stage=="available" and "! " or ""
                    label=mark..label..(category and " · "..category or "")
                end
                GameTooltip:AddLine(label, .85, .85, .85, true)
                if shown == 5 then break end
            end
        end
    end
    if record.mixed then
        GameTooltip:AddLine(T("Left-click: Open"),.4,1,.4)
    elseif record.kind~="quest" and record.kind~="entrance" and record.kind~="dungeon" then
        local hint = record.members and T("Left-click: Open")
            or T("Click to set a waypoint.")
        GameTooltip:AddLine(hint, .4, 1, .4)
    end
    GameTooltip:Show()
end

function Pin:OnMouseLeave()
    if pendingQuests and pendingQuests.pin==self then pendingQuests=nil end
    if GameTooltip and GameTooltip:IsOwned(self) then GameTooltip:Hide() end
end

function Pin:OnMouseClickAction(button)
    if not MutationsAllowed() or not self.record then return end
    local record = self.record
    if record.serviceType=="profession-rank" and record.rankID and PC.ProfessionRanks
        and not PC.ProfessionRanks:IsRankNeeded(record.rankID) then return end
    if record.kind=="entrance" or record.kind=="dungeon"then return end
    if button == "RightButton" and record.dungeonID and not record.members and PC.DungeonMap and PC.DungeonMap.OpenDungeon then
        local ok, reason = PC.DungeonMap:OpenDungeon(record.dungeonID)
        if not ok then Map:ShowActionFailure(self, reason) end
        return
    end
    if button ~= "LeftButton" then return end
    if not record.members then record = record.zoneDestination or record end
    if record.kind=="quest" or record.mixed then
        local ids,choices={},{}
        for _,point in ipairs(record.members or {record}) do
            if Number(point.questID) and point.questID>0 and point.questID%1==0 and not ids[point.questID] then
                ids[point.questID]=true;choices[#choices+1]=point
            elseif record.mixed and not point.questID then
                choices[#choices+1]=point
            end
        end
        local ok,reason
        if record.mixed and PC.UI and PC.UI.OpenMapChooser then
            ok=PC.UI:OpenMapChooser(T("Quests").." · "..T("Sources"),choices,self,"mixed")
        elseif #choices>1 and PC.UI and type(PC.UI.ChooseQuest)=="function" then
            ok,reason=PC.UI:ChooseQuest(record.label,choices,self)
        elseif #choices==1 and PC.Quests then
            ok,reason=PC.Quests:Select(choices[1].questID)
        end
        if not ok then Map:ShowActionFailure(self,reason) end
        return
    end
    if PC.Availability and not PC.Availability:IsAvailable(record.npcID) then
        Map:ShowActionFailure(self,PC.Availability:Reason(record.npcID));return
    end
    local ok, reason
    if record.members and PC.UI and PC.UI.ChooseDestination then
        PC.UI:ChooseDestination(record.label, record.members, self)
        return
    elseif record.waypointID and PC.Waypoints then
        ok, reason = PC.Waypoints:Activate(record.waypointID)
    elseif PC.Waypoints and PC.Waypoints.NavigatePoint then
        ok, reason = PC.Waypoints:NavigatePoint(record.mapID, record.x, record.y, record.label, {kind=record.kind,sourceID=record.sourceID})
    elseif PC.Waypoints then
        local added
        added, reason = PC.Waypoints:Add(record.mapID, record.x, record.y, record.label, {
            kind = record.kind, questID = record.questID,
        })
        if added then ok, reason = PC.Waypoints:Activate(added.id) end
    end
    if not ok then Map:ShowActionFailure(self, reason) end
end

function Map:ShowActionFailure(owner, reason)
    if not MutationsAllowed() then return end
    local message = Text(reason) or T("This destination is currently unavailable.")
    if PC.UI and PC.UI.frame and PC.UI.SetStatus then PC.UI:SetStatus(message, true) end
    if GameTooltip and UsableFrame(owner) then
        GameTooltip:SetOwner(owner, "ANCHOR_RIGHT")
        GameTooltip:SetText(PC.name or "PahnsCodex", 1, .82, 0)
        GameTooltip:AddLine(message, 1, .35, .25, true)
        GameTooltip:Show()
    end
end

-- Dropping the records also releases large lists of quest spawns when
-- the map is closed. The small button pool can be reused on the next map.
function Map:ReleasePins()
    for pin in pairs(self.pins) do
        if UsableFrame(pin) then
            Pin.OnReleased(pin)
            pin:Hide()
        end
    end
end

function Map:HideOwnPins()
    for pin in pairs(self.pins) do
        if UsableFrame(pin) then pin:Hide() end
    end
end

-- WorldMap can minimize before SetMapID has created its zoom levels. Check
-- public accessors instead of reading or fabricating the native zoom table.
function Map:IsCanvasReady(canvas)
    if not Public(canvas) or not UsableFrame(canvas) then return false end
    local mapOK,mapID=Read(canvas.GetMapID,canvas)
    if not mapOK or not Number(mapID) or mapID<=0 then return false end
    local container=canvas.ScrollContainer
    if not Public(container) or not UsableFrame(container) then return false end
    if type(container.HasZoomLevels)=="function" then
        local ok,ready=Read(container.HasZoomLevels,container)
        if not ok or not Public(ready) or ready~=true then return false end
    end
    local ok,minimum=Read(container.GetScaleForMinZoom,container)
    if not ok or not Number(minimum) or minimum<=0 then return false end
    if type(container.GetScaleForMaxZoom)=="function" then
        local got,maximum=Read(container.GetScaleForMaxZoom,container)
        if not got or not Number(maximum) or maximum<minimum then return false end
    end
    if type(canvas.GetCanvasZoomPercent)=="function" then
        local got,percent=Read(canvas.GetCanvasZoomPercent,canvas)
        if not got or not Number(percent) then return false end
    end
    return true
end

function Map:RefreshPins()
    local function obsolete(record)
        return record and record.serviceType=="profession-rank" and record.rankID and PC.ProfessionRanks
            and not PC.ProfessionRanks:IsRankNeeded(record.rankID)
    end
    if obsolete(self.preview) then self.preview,self.previewFeature=nil,nil end
    if self.pendingPreview and obsolete(self.pendingPreview.record) then self.pendingPreview=nil end
    if not self.provider then return end
    if self.frame and self.frame.IsShown and not self.frame:IsShown() then self.refreshPending=true;return end
    self.provider:RefreshAllData()
end

function Map:ApplyPendingPreview()
    local pending=self.pendingPreview
    local frame=self.frame
    if not frame and self.provider then local ok,value=Read(self.provider.GetMap,self.provider);if ok then frame=value end end
    if not pending or not frame then return end
    local ok,mapID=Read(frame.GetMapID,frame)
    if ok and mapID==pending.record.mapID then
        self.preview,self.previewFeature=pending.record,pending.feature
        self.pendingPreview=nil
    end
end

local function PreviewFeature(record)
    if Map.travelFilters[record.kind] then return Map.travelFilters[record.kind] end
    if record.kind == "quest" and record.questID then return "enableQuests" end
    if record.kind == "trainer" or record.kind == "vendor" or record.kind == "drop"
        or record.kind == "object" or record.kind == "container" or record.kind == "questsource" or record.kind == "quest" then
        return "enableProfessions"
    end
    if record.kind == "entrance" or record.kind == "dungeon" or record.kind == "boss" then return "enableDungeons" end
    return "enableWaypoints"
end

-- A deliberate "show on map" action needs one visible destination even when
-- automatic layers are hidden. This owns no native tracking or saved waypoint.
function Map:ShowPoint(entry)
    if not MutationsAllowed() then return nil,T("Please try again after combat.") end
    if not Public(entry) or type(entry) ~= "table" then return nil,T("No location is available.") end
    local record = PinRecord(entry,entry.mapID)
    if not record then return nil,T("No location is available.") end
    record.label = Text(entry.label) or Text(entry.name) or record.label
    local feature = PreviewFeature(record)
    if not Enabled(feature) then return nil,T("This feature is disabled.") end
    if C_Map and type(C_Map.GetMapInfo)=="function" then
        local ok,info=pcall(C_Map.GetMapInfo,record.mapID)
        if not ok or not Public(info) or type(info)~="table" or not Number(info.mapID) or info.mapID~=record.mapID then
            return nil,T("The map is unavailable.")
        end
    end
    if PC.DungeonMap and type(PC.DungeonMap.CancelPendingOpen)=="function" then PC.DungeonMap:CancelPendingOpen() end
    record.isSelected,record.isPreview=true,true
    self.pendingPreview={record=record,feature=feature}
    local open=C_Map and C_Map.OpenWorldMap or OpenWorldMap
    local ok=type(open)=="function" and pcall(open,record.mapID)
    if not ok then self.pendingPreview=nil;return nil,T("The map is unavailable.") end
    if PC.DungeonMap and PC.DungeonMap.IsEmbedded and PC.DungeonMap:IsEmbedded() then PC.DungeonMap:Detach() end
    if not self.provider then self:TryAttach() end
    -- WORLD_MAP_OPEN may load/show the map after this click has returned.
    -- Keep the exact selection until its requested map and provider are ready.
    self:ApplyPendingPreview()
    if not self.provider then return true end
    self:RefreshPins()
    return true
end

-- Read visible UI positions only to avoid painting a second entrance over an
-- existing Blizzard/addon marker. They never become navigation destinations.
function Map:OccupiedPins(canvas)
    local result = {}
    if type(canvas.ExecuteOnAllPins) ~= "function" then return result end
    pcall(canvas.ExecuteOnAllPins, canvas, function(pin)
        if not Public(pin) or not pin or Map.pins[pin] or Text(pin.pinTemplate) == PIN_TEMPLATE then return end
        if type(pin.IsForbidden) == "function" then
            local ok, forbidden = pcall(pin.IsForbidden, pin)
            if not ok or not Public(forbidden) or forbidden ~= false then return end
        end
        local visibility=type(pin.IsVisible)=="function" and pin.IsVisible or pin.IsShown
        if type(visibility) ~= "function" then return end
        local shownOK, shown = pcall(visibility, pin)
        if not shownOK or not Public(shown) or shown ~= true or type(pin.GetPosition) ~= "function" then return end
        local ok, x, y, inset = pcall(pin.GetPosition, pin)
        if not ok or not Number(x) or not Number(y) or not Public(inset) or inset ~= nil
            or x < 0 or x > 1 or y < 0 or y > 1 then return end
        local template=Text(pin.pinTemplate)
        local texture=pin.Texture or pin.Icon
        local atlasOK,atlas=Read(texture and texture.GetAtlas,texture)
        local entranceAtlas=atlasOK and Text(atlas) and (atlas=="Dungeon" or atlas=="Raid" or atlas:find("DungeonEntrance",1,true))
        local questID
        if template and template:find("Quest",1,true) then
            local id
            if type(pin.GetQuestID)=="function" then
                local got,value=Read(pin.GetQuestID,pin)
                if got then id=value end
            else
                id=pin.questID
            end
            if Number(id) and id>0 and id%1==0 then questID=id end
        end
        local poi = template=="FlightPointPinTemplate" and pin.poiInfo
        local nodeID = Public(poi) and type(poi)=="table" and Number(poi.nodeID) and poi.nodeID or nil
        result[#result+1] = {x=x,y=y,template=template,questID=questID,nodeID=nodeID,isEntrance=entranceAtlas and true or false}
    end)
    return result
end

-- Pin positions use the art canvas, whose width excludes the quest side pane.
local function CanvasSize(canvas)
    local ok,art=Read(canvas.GetCanvas,canvas)
    if not ok or not Public(art) or not UsableFrame(art) then art=canvas end
    local widthOK,width=Read(art.GetWidth,art)
    if not widthOK or not Number(width) or width<=0 then width=1000 end
    local heightOK,height=Read(art.GetHeight,art)
    if not heightOK or not Number(height) or height<=0 then height=width*2/3 end
    return width,height,art
end

-- Screen offsets are stored separately from the map coordinates. Keep
-- their length constant even between zoom notifications and a full redraw.
local function DisplaySize(canvas,occupied)
    if occupied and occupied.width then return occupied.width,occupied.height,occupied.zoom,occupied.pixels end
    local width,height,art=CanvasSize(canvas)
    local ok,zoom=Read(canvas.GetCanvasScale,canvas)
    if not ok or not Number(zoom) or zoom<=0 then zoom=1 end
    local got,pixels=Read(canvas.GetEffectiveScale,canvas)
    if not got or not Number(pixels) or pixels<=0 then pixels=1 end
    if art~=canvas then
        local valid,effective=Read(art.GetEffectiveScale,art)
        if valid and Number(effective) and effective>0 then pixels=effective/zoom end
    end
    -- Effective scale is in UI units. Convert to real screen pixels
    -- before applying the same offset limit at every resolution.
    local valid,unit=Read(PixelUtil and PixelUtil.GetPixelToUIUnitFactor)
    if valid and Number(unit) and unit>0 then
        pixels=pixels/unit
    else
        local sized,_,screenHeight=Read(GetPhysicalScreenSize)
        if sized and Number(screenHeight) and screenHeight>0 then pixels=pixels*screenHeight/768 end
    end
    width,height=width*zoom,height*zoom
    if occupied then occupied.width,occupied.height,occupied.zoom,occupied.pixels=width,height,zoom,pixels end
    return width,height,zoom,pixels
end

local function PlaceButton(button,art,width,height,zoom,pixels)
    local p=button.record
    button:SetScale(1/zoom)
    button:ClearAllPoints()
    button:SetPoint("CENTER",art,"TOPLEFT",width*p.x+(p.offsetX or 0)/pixels,-height*p.y-(p.offsetY or 0)/pixels)
end

function Map:RenderPins(canvas,records,occupied)
    if not MutationsAllowed() or #records==0 then return end
    local ok,art=Read(canvas.GetCanvas,canvas)
    if not ok or not Public(art) or not UsableFrame(art) then return end
    local width,height,zoom,pixels=DisplaySize(canvas,occupied)
    local _,levels=Read(canvas.GetPinFrameLevelsManager,canvas)
    for i,record in ipairs(records) do
        local button=self.buttons[i]
        if not button then
            button=CreateFrame("Button",nil,art,PIN_TEMPLATE)
            button:SetScript("OnEnter",Pin.OnMouseEnter)
            button:SetScript("OnLeave",Pin.OnMouseLeave)
            button:SetScript("OnClick",Pin.OnMouseClickAction)
            if button.RegisterForClicks then button:RegisterForClicks("LeftButtonUp","RightButtonUp") end
            self.buttons[i]=button
        elseif button:GetParent()~=art then button:SetParent(art) end
        Pin.OnAcquired(button,record)
        local valid,level=Read(levels and levels.GetValidFrameLevel,levels,button.levelType)
        if valid and Number(level) then button:SetFrameLevel(level) end
        PlaceButton(button,art,width,height,zoom,pixels)
        button:Show()
    end
end

function Map:IsOccupied(record, occupied, canvas)
    if #occupied==0 then return false end
    local entrance = record.kind == "entrance" or record.kind == "dungeon"
    local width,height=DisplaySize(canvas,occupied)
    for _, pin in ipairs(occupied) do
        -- Native quest markers represent the quest, not every individual spawn
        -- sample. Their public ID is used only for display deduplication.
        local handIn=record.kind=="quest" and record.stage=="turnin"
        if record.kind=="quest" and record.questID and pin.questID==record.questID then
            -- A previous objective or travel pin can still carry the same ID.
            if not handIn or ((pin.x-record.x)*width)^2+((pin.y-record.y)*height)^2<=36 then return true end
        end
        -- A native pin at the reward location already owns its click target.
        if record.kind=="questsource" and not record.isPreview
            and (pin.questID or pin.template=="QuestPinTemplate" or pin.template=="QuestOfferPinTemplate")
            and ((pin.x-record.x)*width)^2+((pin.y-record.y)*height)^2<=36 then return true end
        if record.kind=="flight" and record.nodeID and record.nodeID==pin.nodeID then return true end
        local nativeFlight=record.kind=="flight" and pin.template=="FlightPointPinTemplate" and (not pin.nodeID or not record.nodeID)
        local nativeQuest=record.kind=="quest" and not handIn and record.stage~="available" and not pin.questID
            and (pin.template=="QuestPinTemplate" or pin.template=="QuestPOIPinTemplate")
        local nativeEntrance=entrance and (pin.isEntrance or pin.template and pin.template:find("Entrance",1,true))
        if nativeEntrance or nativeQuest or nativeFlight or not entrance and not handIn and pin.template == "WaypointLocationPinTemplate" then
            local dx,dy=(pin.x-record.x)*width,(pin.y-record.y)*height
            -- With no readable quest ID, keep our button off the native
            -- click target even when the two providers round differently.
            if nativeQuest then
                local half=16*PinScale()
                if math.abs(dx)<=half and math.abs(dy)<=half then return true end
            end
            local radius = entrance and 20 or 3
            if dx*dx+dy*dy <= radius*radius then return true end
        end
    end
    return false
end

-- Spawn samples remain useful navigation choices, but are not individual world
-- map objectives. Prefer actual native POIs. Otherwise keep one large marker per
-- quest/objective/map, using an actual source point near its sample centre.
function Map:QuestObjectivePins(entries)
    local native,groups,ordered={},{},{}
    for _,record in ipairs(entries) do
        if record.kind=="quest" and record.questID and record.nativeMethod and record.stage~="turnin" then
            native[record.questID]=true
        end
    end
    for _,record in ipairs(entries) do
        local quest=record.kind=="quest" and record.questID
        if not quest or record.isActive or record.isPreview or not native[quest] or record.nativeMethod then
            local objective=record.objectiveIndex or record.objectiveID or ""
            if record.stage=="available" or record.stage=="turnin" then objective=record.npcID or record.sourceID or "" end
            local key=quest and not record.nativeMethod and not record.isActive and not record.isPreview
                and table.concat({quest,record.zoneDestination and record.zoneDestination.mapID or record.mapID,
                    record.stage or "",record.objectiveType or "",objective},":")
            if record.stage=="available" and record.npcID and not record.isPreview and not record.isActive then
                key=table.concat({"offer",record.zoneDestination and record.zoneDestination.mapID or record.mapID,record.npcID},":")
            end
            local group=key and groups[key]
            if group then group[#group+1]=record
            else group={record};ordered[#ordered+1]=group;if key then groups[key]=group end end
        end
    end
    local result={}
    for _,group in ipairs(ordered) do
        if #group==1 then result[#result+1]=group[1]
        else
            local x,y=0,0
            for _,point in ipairs(group) do x,y=x+point.x,y+point.y end
            x,y=x/#group,y/#group
            local representative,best=group[1]
            for _,point in ipairs(group) do
                local distance=(point.x-x)^2+(point.y-y)^2
                if not best or distance<best-0.000000000001 then representative,best=point,distance end
            end
            local record={};for key,value in pairs(representative) do record[key]=value end
            local sameQuest=true
            for _,point in ipairs(group) do if point.questID~=record.questID then sameQuest=false;break end end
            record.members,record.questArea=group,sameQuest
            result[#result+1]=record
        end
    end
    return result
end

-- A cluster always keeps its actual source points. Its representative is one
-- real destination, never an average coordinate used for navigation. At lower
-- zoom levels we combine nearby symbols; selecting one opens an explicit list.
function Map:Cluster(entries, canvas, occupied)
    entries=self:QuestObjectivePins(entries)
    local limit = Number(PC.db.maxPins) and math.max(30, math.min(250, math.floor(PC.db.maxPins))) or 100
    local width=DisplaySize(canvas,occupied)
    local fullGrid=math.max(1,math.floor(width/(30*PinScale())))
    local grid,keepTurnins=fullGrid,true
    local result
    local function Group(cells, detailed)
        local groups, ordered = {}, {}
        for _, record in ipairs(entries) do
            local semantic = record.kind .. (record.isTracked and ":tracked" or "") .. (record.isSelected and ":selected" or "") .. (record.isActive and ":active" or "")
            if record.kind=="quest" and record.stage=="available"then semantic=semantic..":offer"end
            if record.kind=="quest" and record.stage=="turnin" then semantic=semantic..":turnin" end
            if record.questID and (detailed or keepTurnins and record.stage=="turnin") then
                semantic=semantic..":"..record.questID..":"..tostring(record.objectiveIndex or record.objectiveID or record.stage or "")
            end
            if detailed and record.professionID and (record.kind=="trainer" or record.kind=="vendor") then
                semantic=semantic..":"..record.professionID
            end
            -- A quest's repeated spawn references describe a source area. Give
            -- them more room than independent trainers/other destination pins.
            local divisions=record.kind=="quest" and record.stage~="turnin" and math.max(1,math.floor(cells/3)) or cells
            local key = semantic .. ":" .. math.min(divisions-1, math.floor(record.x*divisions)) .. ":" .. math.min(divisions-1, math.floor(record.y*divisions))
            local group = groups[key]
            if not group then
                group = {record}
                groups[key] = group
                ordered[#ordered+1] = group
                -- Once over budget this pass cannot fit, even if all later
                -- entries merge. Avoid allocating the remaining groups.
                if #ordered>limit and (cells>1 or detailed or keepTurnins) then return ordered end
            else group[#group+1] = record end
        end
        return ordered
    end
    local detailed = true
    while true do
        result = Group(grid, detailed)
        if #result <= limit then break end
        if grid > 1 then grid = math.max(1, math.floor(grid*.7))
        -- Retry at full resolution when merging by area. Otherwise one
        -- crowded zone collapses all hand-ins on a continent into one pin.
        elseif detailed then detailed=false;grid=fullGrid
        elseif keepTurnins then keepTurnins=false;grid=fullGrid
        else break end
    end
    local pins = {}
    local expandedCount=#result
    for _, group in ipairs(result) do
        local source=group[1].kind=="trainer" or group[1].kind=="vendor"
        if #group == 1 then pins[#pins+1] = group[1]
        elseif source and expandedCount+#group-1<=limit then
            -- Start at the real locations. The final layout separates only
            -- icons whose footprints actually overlap.
            expandedCount=expandedCount+#group-1
            for _,member in ipairs(group) do pins[#pins+1]=member end
        else
            local representative = group[1]
            local cluster = {}
            for key,value in pairs(representative) do cluster[key] = value end
            cluster.members = {}
            for _,member in ipairs(group) do
                for _,point in ipairs(member.members or {member}) do cluster.members[#cluster.members+1]=point.zoneDestination or point end
            end
            local questArea=representative.kind=="quest" and representative.questID~=nil
            for _,member in ipairs(group) do
                if member.questID~=representative.questID or member.stage~=representative.stage
                    or member.objectiveType~=representative.objectiveType or member.objectiveID~=representative.objectiveID
                    or member.objectiveIndex~=representative.objectiveIndex then questArea=false;break end
            end
            cluster.questArea=questArea
            cluster.label = questArea and representative.label or string.format(T("%d destinations"), #group)
            pins[#pins+1] = cluster
        end
    end
    return pins
end

local function AddMembers(group,pin)
    if not group.members then
        local first={}
        for key,value in pairs(group) do first[key]=value end
        group.members={first.zoneDestination or first}
    end
    for _,member in ipairs(pin.members or {pin}) do group.members[#group.members+1]=member.zoneDestination or member end
    group.questArea=false
end

-- Chooser and badges use distinct quests, never the number of sampled
-- spawns. At a shared quest/vendor location keep the primary quest title.
local function LabelGroup(pin)
    if not pin.members then return end
    if pin.questArea then pin.questCount=1;return end
    local seen,quests,sources={},0,0
    local travelBadge
    for _,p in ipairs(pin.members) do
        if p.kind=="quest" and p.questID then
            if not seen[p.questID] then seen[p.questID]=true;quests=quests+1 end
            if p.stage==pin.stage and p.recurrence and pin.groupRecurrence~="weekly" then
                pin.groupRecurrence=p.recurrence
            elseif pin.kind=="quest" and p.stage~=pin.stage and (p.stage=="turnin" or p.stage=="available") then
                local key=p.stage=="turnin" and "turninBadge" or "offerBadge"
                if not pin[key] or p.recurrence and pin[key].recurrence~="weekly" then pin[key]=p end
            end
        else
            sources=sources+1
            if pin.kind=="quest" and not pin.secondary and p.professionID
                and (p.kind=="vendor" or p.kind=="trainer") then pin.secondary=p end
            if not travelBadge and Map.travelFilters[p.kind] and p.kind~=pin.kind then travelBadge=p end
        end
    end
    pin.secondary=pin.secondary or travelBadge
    if quests>0 then
        pin.questCount=quests
        pin.mixed=sources>0
        pin.choiceCount=quests+sources
        pin.label=quests>1 and not pin.isSelected and not pin.isTracked and (T("Quests").." ("..quests..")") or pin.members[1].label
    elseif pin.kind=="trainer" or pin.kind=="vendor" or pin.kind=="questsource" or Map.travelFilters[pin.kind] then
        pin.label=string.format(T("%d destinations"),sources)
    end
end

local function LayoutPriority(p)
    if p.isPreview then return 0 end
    if p.kind=="quest" and p.questID then
        if p.stage=="available" then return 5 end
        if p.isTracked then return 1 end
        if p.isSelected or p.isActive then return 2 end
        return p.stage=="turnin" and 3 or 4
    end
    if p.kind=="trainer" or p.kind=="vendor" or p.kind=="questsource" or Map.travelFilters[p.kind] then return 6 end
    return 0
end

-- The visible quest circle occupies about three quarters of the atlas.
-- The profession texture is inset by two units on each side.
local function Footprint(pin,size)
    if pin.kind=="quest" then return .38*size end
    return size*.5-1.5
end

local MAX_OFFSET=4 -- screen pixels, independent of marker size and zoom

-- Work in physical pixels. A move on one axis consumes part of the
-- same circular budget on the other axis, even after multiple passes.
local function Room(spot,axis,sign,extent)
    if not spot.movable then return 0 end
    local cross=axis==1 and 2 or 1
    local delta=spot[cross]-spot[cross+2]
    local radius=math.sqrt(math.max(0,MAX_OFFSET^2-delta^2))
    local edge=math.max(0,math.min(extent,spot[axis+2]+sign*radius))
    return math.max(0,(edge-spot[axis])*sign)
end

local function Separate(a,b,width,height)
    local dx,dy=b[1]-a[1],b[2]-a[2]
    local axis=math.abs(dx)>=math.abs(dy) and 1 or 2
    local distance=b[axis]-a[axis]
    local needed=a.radius+b.radius+.5-math.abs(distance)
    if needed<=0 then return end
    local sign=distance>=0 and 1 or -1
    local extent=axis==1 and width or height
    local ra,rb=Room(a,axis,-sign,extent),Room(b,axis,sign,extent)
    -- A colocated pair will use the chooser. Do not push the visible
    -- representative off its own location on behalf of a hidden member.
    if a.choice and b.choice and needed>ra+rb+1.5 then return end
    local share=math.min(ra,math.max(needed-rb,needed*.5))
    a[axis]=a[axis]-sign*share
    b[axis]=b[axis]+sign*math.min(rb,needed-share)
end

function Map:LayoutPins(pins,occupied,canvas)
    if #pins==0 then return pins end
    local w,h,_,pixels=DisplaySize(canvas,occupied)
    local width,height=w*pixels,h*pixels
    local spots={}
    for _,pin in ipairs(occupied) do
        if pin.questID or pin.template=="QuestPinTemplate" or pin.template=="QuestPOIPinTemplate" then
            spots[#spots+1]={pin.x*width,pin.y*height,radius=12*pixels}
        end
    end
    local fixed=#spots
    for priority=0,6 do
        for _,pin in ipairs(pins) do
            if LayoutPriority(pin)==priority then
                local x,y=pin.x*width,pin.y*height
                local size=PinSize(pin,PinScale(pin))
                local r=Footprint(pin,size)*pixels
                local choice=pin.kind=="vendor" or pin.kind=="trainer" or pin.kind=="questsource" or Map.travelFilters[pin.kind] or pin.kind=="quest" and pin.questID
                local spot={x,y,x,y,pin=pin,radius=r,movable=priority>0,choice=choice}
                spots[#spots+1]=spot
            end
        end
    end
    for pass=1,2 do
        for i=fixed+1,#spots do
            local b=spots[i]
            if b.movable then
                for j=1,i-1 do
                    local a=spots[j]
                    if math.abs(a[1]-b[1])<a.radius+b.radius+1 then Separate(a,b,width,height) end
                end
            end
        end
    end
    for i=fixed+1,#spots do
        local b=spots[i]
        if b.movable then
            local best,nearest
            for j=fixed+1,i-1 do
                local a=spots[j]
                if a.choice and not a.pin.merged then
                    local d=math.max(math.abs(a[1]-b[1]),math.abs(a[2]-b[2]))
                    if d<a.radius+b.radius-1 and (not nearest or d<nearest) then best,nearest=a,d end
                end
            end
            if best then
                AddMembers(best.pin,b.pin)
                b.pin.merged=true
            else
                b.pin.offsetX,b.pin.offsetY=b[1]-b[3],b[2]-b[4]
            end
        end
    end
    for i=#pins,1,-1 do
        if pins[i].merged then table.remove(pins,i) else LabelGroup(pins[i]) end
    end
    return pins
end

function Map:CreateProvider()
    local provider = CreateFromMixins(MapCanvasDataProviderMixin)

    local function LayoutValues(self)
        local canvas=self:GetMap()
        if not UsableFrame(canvas) then return nil end
        local ok,scale=Read(canvas.GetCanvasScale,canvas)
        if not ok or not Number(scale) or scale<=0 then scale=nil end
        local width,height=CanvasSize(canvas)
        return canvas:GetMapID(),scale,width,height
    end

    local function LayoutChanged(self)
        local mapID,scale,width,height=LayoutValues(self)
        return not scale or self.layoutMapID~=mapID or self.layoutScale~=scale
            or self.layoutWidth~=width or self.layoutHeight~=height
    end

    function provider:RemoveAllData()
        if not MutationsAllowed() then
            Map:HideOwnPins()
            Map.refreshPending = true
            return
        end
        Map:ReleasePins()
    end

    local function Refresh(provider)
        if not MutationsAllowed() or not Map:IsCanvasReady(provider:GetMap()) then
            Map.refreshPending=true
            Map:HideOwnPins()
            return
        end
        provider:RemoveAllData()
        if not MutationsAllowed() then return end
        Map.refreshPending = nil
        if not Enabled() then Map.preview,Map.previewFeature=nil,nil;return end
        local canvas = provider:GetMap()
        if not UsableFrame(canvas) then return end
        if canvas.IsShown and not canvas:IsShown() then Map.refreshPending=true;return end
        local mapID = canvas:GetMapID()
        if not Number(mapID) or mapID <= 0 then return end

        local records,recordIndex = {},{}
        local function Append(record)
            -- A temporary quest waypoint carries the destination ID but may
            -- lack the NPC ID. Its canonical entry supplies the tooltip.
            local source=record.questID and record.destinationID or record.npcID or record.sourceID
            local key=table.concat({record.kind,record.questID or "",record.dungeonID or "",source or "",
                record.objectiveType or "",record.objectiveID or "",record.stage or "",
                string.format("%.17g:%.17g",record.x,record.y)},":")
            local index=recordIndex[key]
            local old=index and records[index]
            if old then
                record.isActive=record.isActive or old.isActive;record.isSelected=record.isSelected or old.isSelected
                record.waypointID=record.waypointID or old.waypointID
                records[index]=record
            else
                records[#records+1]=record
                if not index then recordIndex[key]=#records end
            end
        end
        local occupied = Map:OccupiedPins(canvas)
        Map:ApplyPendingPreview()
        local preview = Map.preview and PinRecord(Map.preview,mapID)
        if Map.preview and (not preview or not Enabled(Map.previewFeature)
            or preview.kind=="quest" and preview.stage=="available" and PC.Quests and PC.Quests.IsVisibleQuest
                and not PC.Quests:IsVisibleQuest(preview.questID,mapID,"available")) then
            Map.preview,Map.previewFeature=nil,nil;preview=nil
        end
        if preview then
            preview.isSelected,preview.isPreview=true,true
            if preview.kind=="trainer" or preview.kind=="vendor" or not Map:IsOccupied(preview,occupied,canvas)then Append(preview) end
        end
        local function SamePoint(a,b)
            return a and b and a.kind==b.kind and a.x==b.x and a.y==b.y and a.questID==b.questID
        end
        local activeRecord
        if not PC.db.quietView and PC.db.showPins ~= false and PC.Waypoints and PC.Waypoints.PeekActive then
            local active
            if type(PC.Waypoints.GetActive)=="function" then active=PC.Waypoints:GetActive()
            else active=PC.Waypoints:PeekActive() end
            if active and (not PC.Waypoints.IsEntryEnabled or PC.Waypoints:IsEntryEnabled(active)) then
                activeRecord=PinRecord(active,mapID,true)
                if activeRecord and activeRecord.kind=="quest" and activeRecord.questID and activeRecord.stage~="available" and PC.db.showQuests==false then activeRecord=nil end
                if activeRecord and activeRecord.kind=="quest" and activeRecord.questID and PC.Quests and type(PC.Quests.IsVisibleQuest)=="function"
                    and not PC.Quests:IsVisibleQuest(activeRecord.questID,mapID,activeRecord.stage) then activeRecord=nil end
                if activeRecord then
                    activeRecord.isActive=true
                    if SamePoint(preview,activeRecord) then preview.isActive=true
                    elseif not Map.travelFilters[activeRecord.kind] and not Map:IsOccupied(activeRecord,occupied,canvas) then Append(activeRecord) end
                end
            end
        end
        local function AddEntries(entries, waypoint, questLayer)
            if not Public(entries) or type(entries) ~= "table" then return end
            for _, entry in ipairs(entries) do
                local record = PinRecord(entry, mapID, waypoint)
                local quest=record and record.kind=="quest" and (questLayer or waypoint and record.questID)
                if quest and record.stage~="available" and PC.db.showQuests==false then record=nil end
                if quest and record and record.stage=="available" and PC.db.showAvailableQuests==false then record=nil end
                if record and waypoint and record.kind=="quest" and record.questID and PC.Quests and type(PC.Quests.IsVisibleQuest)=="function"
                    and not PC.Quests:IsVisibleQuest(record.questID,mapID,record.stage) then record=nil end
                if SamePoint(record,activeRecord) then record.isActive=true end
                local rankPreviewDuplicate=record and preview and (preview.kind=="trainer" or preview.kind=="vendor")
                    and (record.npcID or record.sourceID) and (record.npcID or record.sourceID)==(preview.npcID or preview.sourceID)
                    and (record.kind=="trainer" or record.kind=="vendor")
                if record and not Map:IsOccupied(record,occupied,canvas)
                    and not rankPreviewDuplicate
                    and not SamePoint(preview,record) then
                    Append(record)
                end
            end
        end
        if not PC.db.quietView and Enabled("enableWaypoints") and PC.db.showPins ~= false and PC.Waypoints and PC.Waypoints.List then
            AddEntries(PC.Waypoints:List(), true)
        end
        if not PC.db.quietView and Enabled("enableProfessions") and PC.db.showSources and PC.Sources and PC.Sources.GetEntries then
            AddEntries(PC.Sources:GetEntries(mapID))
        end
        if not PC.db.quietView and Enabled("enableQuests") and (PC.db.showQuests~=false or PC.db.showAvailableQuests~=false) and PC.Quests and PC.Quests.GetEntries then
            AddEntries(PC.Quests:GetEntries(mapID),false,true)
        end
        if not PC.db.quietView and Enabled("enableMapTools") and (PC.db.showInns or PC.db.showFlightPoints) then
            AddEntries(Map:GetTravelEntries(mapID))
        end
        if Enabled("enableDungeons") and PC.Dungeons and PC.Dungeons.GetEntranceEntries then
            AddEntries(PC.Dungeons:GetEntranceEntries(mapID))
        end
        if not PC.db.quietView and Enabled("enableDungeons") and PC.db.showDungeonBosses ~= false and PC.Dungeons and PC.Dungeons.GetEntries then
            AddEntries(PC.Dungeons:GetEntries(mapID))
        end
        local target=PC.Quests and PC.Quests.GetTrackedTargetID and PC.Quests:GetTrackedTargetID()
        for _,record in ipairs(records) do
            if record.kind=="quest" then
                record.isTracked=record.questID~=nil and (record.questID==target or (not target and record.isActive))
            end
        end
        local pins=Map:Cluster(records,canvas,occupied)
        Map:RenderPins(canvas,Map:LayoutPins(pins,occupied,canvas),occupied)
        provider.layoutMapID,provider.layoutScale,provider.layoutWidth,provider.layoutHeight=LayoutValues(provider)
        local got,playerMapID=Read(C_Map and C_Map.GetBestMapForUnit,"player")
        Map.pinPlayerMapID=got and Number(playerMapID) and playerMapID>0 and playerMapID or nil
    end

    function provider:RefreshAllData()
        -- A dirty quest getter can refresh its cache and emit QUESTS_CHANGED.
        -- Its returned data is already current; prevent that callback from
        -- removing/rebuilding our pool in the middle of this same refresh.
        if self.refreshing then return end
        self.refreshing = true
        local ok, reason = pcall(Refresh, self)
        self.refreshing = nil
        if not ok then error(reason, 0) end
    end

    function provider:OnMapChanged()
        if not MutationsAllowed() then Map.refreshPending=true;return end
        if PC.UI and PC.UI.CloseMapChooser then PC.UI:CloseMapChooser() end
        if Map.preview and Map.preview.mapID~=self:GetMap():GetMapID() then Map.preview,Map.previewFeature=nil,nil end
        Map.levelMapID,Map.captionViewMapID=nil,nil
        Map:ApplyPendingPreview()
        self:RefreshAllData()
        Map:UpdateInfo()
        -- Other providers may still be placing their pins on the new map.
        Map:ScheduleRefresh(.1)
    end

    function provider:OnShow()
        if not MutationsAllowed() then Map.refreshPending=true;return end
        Map:ApplyPendingPreview()
        self:RefreshAllData()
    end

    -- Observe the client zoom without forwarding any wheel gestures. Even
    -- outside combat a scripted zoom leaves scroll targets tainted for the
    -- next native quest refresh on map show or quest details close.
    function provider:OnCanvasScaleChanged()
        if not Enabled() or not MutationsAllowed() or not self.zoomPending and not LayoutChanged(self) then return end
        local canvas=self:GetMap()
        if not Map:IsCanvasReady(canvas) then Map:HideOwnPins();Map.refreshPending=true;return end
        local width,height,zoom,pixels=DisplaySize(canvas)
        for pin in pairs(Map.pins) do
            if pin.record and UsableFrame(pin) then PlaceButton(pin,pin:GetParent(),width,height,zoom,pixels) end
        end
        if self.zoomPending then return end
        self.zoomPending = true
        local function RefreshZoom()
            self.zoomPending = nil
            if not MutationsAllowed() then Map.refreshPending=true;return end
            if LayoutChanged(self) then self:RefreshAllData() end
        end
        if C_Timer and C_Timer.After then C_Timer.After(.15, RefreshZoom) else RefreshZoom() end
    end

    provider.OnCanvasSizeChanged=provider.OnCanvasScaleChanged
    return provider
end

-- Keep numeric ranges cached; their colours depend on the current character.
function Map:LevelNumber(level)
    local plain=tostring(level)
    local levelOK,player=Read(UnitEffectiveLevel or UnitLevel,"player")
    if not levelOK or not Number(player) or player<=0 then return plain end
    local ok,color=Read(GetQuestDifficultyColor,level)
    if not ok or not Public(color) or type(color)~="table" then return plain end
    local r,g,b=color.r,color.g,color.b
    if not Number(r) or not Number(g) or not Number(b) or r<0 or r>1 or g<0 or g>1 or b<0 or b>1 then return plain end
    return string.format("|cff%02x%02x%02x%s|r",math.floor(r*255+.5),math.floor(g*255+.5),math.floor(b*255+.5),plain)
end

function Map:GetLevelText(mapID)
    if not Number(mapID) or mapID<=0 or mapID%1~=0 then return nil end
    if self.levelMapID~=mapID then
        self.levelMapID,self.levelRanges,self.levelSource=mapID,{},nil
        local ok,minimum,maximum=Read(C_Map and C_Map.GetMapLevels,mapID)
        if ok and Number(minimum) and Number(maximum) and minimum>0 and maximum>=minimum then
            self.levelRanges[1]={minimum,maximum};self.levelSource="client"
        else
            local data=PC.Data
            local catalog=data and data.ZoneLevelCatalog
            local ranges=data and data.ZoneLevels and data.ZoneLevels[mapID]
            if Public(catalog) and type(catalog)=="table" and catalog.sourceVerified==true and catalog.flavor=="Forever"
                and Public(ranges) and type(ranges)=="table" then
                for _,range in ipairs(ranges) do
                    if Public(range) and type(range)=="table" and Number(range[1]) and Number(range[2])
                        and range[1]>0 and range[2]>=range[1] then self.levelRanges[#self.levelRanges+1]={range[1],range[2]} end
                end
                if #self.levelRanges>0 then self.levelSource="Forever-source" end
            end
        end
    end
    local parts={}
    for _,range in ipairs(self.levelRanges or {}) do
        local lower=self:LevelNumber(range[1])
        parts[#parts+1]=range[1]==range[2] and lower or lower.."–"..self:LevelNumber(range[2])
    end
    if #parts>0 then return T(("Level "))..table.concat(parts,", ") end
end

local function PlainAreaName(name)
    name=Text(name)
    if not name then return end
    -- The stock AreaLabel adds colour-coded ASCII level ranges to AREA_NAME.
    -- Keep a plain source name for the independently switchable level option.
    return name:gsub("|c%x%x%x%x%x%x%x%x",""):gsub("|r","")
        :gsub(" %(%d+%-%d+%)$",""):gsub(" %(%d+%)$","")
end

function Map:GetFishingCaption(mapID)
    local fishing=PC.Fishing
    if not fishing then return end
    -- The map subtitle contains only a published zone range. A scoped catch
    -- observation is not a complete range and must not replace one.
    if type(fishing.GetInfo)=="function" then
        local ok,info=Read(fishing.GetInfo,fishing,mapID,true)
        if ok and Public(info) and type(info)=="table" then
            local verified=Public(info.verifiedForever) and info.verifiedForever==true
                or Public(info.sourceVerified) and info.sourceVerified==true
            if verified and Number(info.min) and Number(info.full) and info.min>=0 and info.full>=info.min then
                return string.format(T("Fishing %d–%d"),info.min,info.full)
            end
        end
    elseif type(fishing.GetSummary)=="function" then
        local ok,summary=Read(fishing.GetSummary,fishing,mapID)
        local firstLine=ok and Text(summary) and summary:match("[^\n]+")
        if firstLine then
            local prefix=T("Fishing ")
            local low,high=firstLine:match("^"..prefix.."(%d+)–(%d+)$")
            if not low then low,high=firstLine:match("^"..prefix.."(%d+)%-(%d+)$") end
            if low and tonumber(high)>=tonumber(low)then
                return string.format(prefix.."%d–%d",tonumber(low),tonumber(high))
            end
        end
    end
end

function Map:GetCaptionMapType(mapID)
    if self.captionViewMapID==mapID then return self.captionViewMapType end
    local ok,info=Read(C_Map and C_Map.GetMapInfo,mapID)
    if ok and Public(info) and type(info)=="table" and Number(info.mapID) and info.mapID==mapID and Number(info.mapType) then
        self.captionViewMapID,self.captionViewMapType=mapID,info.mapType
        return info.mapType
    end
end

function Map:CaptionActive()
    if not Enabled("enableMapTools") or not MutationsAllowed() or GamepadActive() then return false end
    if PC.DungeonMap and PC.DungeonMap.IsEmbedded and PC.DungeonMap:IsEmbedded() then return false end
    local ok,shown=Read(self.frame and self.frame.IsShown,self.frame)
    return ok and Public(shown) and shown==true
end

function Map:RestoreCaption(state)
    if not state or not MutationsAllowed() then return end
    if state.biomeRow then state.biomeRow:Hide() end
    local label=state.label
    for _,entry in ipairs({{label.Name,"appliedName","nativeName"},{label.Description,"appliedDescription","nativeDescription"}}) do
        local font,applied,native=entry[1],entry[2],entry[3]
        local ok,current=Read(font and font.GetText,font)
        if state[applied]~=nil and ok and Public(current) and current==state[applied] then
            Read(font.SetText,font,state[native])
        end
        state[applied]=nil
    end
end

function Map:RestoreCaptions()
    for _,state in pairs(self.captionStates or {}) do self:RestoreCaption(state) end
    if self.captionFallback then self.captionFallback:Hide() end
end

local function FormatBiomeCaption(cache)
    if not cache.biomeMapID then return end
    local icons=PC.Biomes:WorldCaption(cache.biomeMapID)
    local payload,subtitle=cache.payload,cache.subtitle
    payload.icons=icons
    payload.prefix=icons and subtitle and (subtitle.." |cffffd21a|||r ") or nil
    payload.fishing=payload.prefix and payload.prefix..icons or icons or subtitle
end

function Map:CaptionPayload(state, sourceName)
    local ok,mapID=Read(self.frame and self.frame.GetMapID,self.frame)
    if not ok or not Number(mapID) or mapID<=0 then return end
    local clockOK,clock=Read(GetTime)
    if not clockOK or not Number(clock) then clock=self.captionClock or 0 end
    local levels,fishing=PC.db.showLevels==true,PC.db.showFishing==true
    local biomes=PC.Biomes and PC.Biomes:Enabled()
    local revision=biomes and PC.db.showBiomeItems and PC.Biomes.gearVersion
    local cache=state.captionCache
    if cache and cache.mapID==mapID and cache.sourceName==sourceName and cache.levels==levels and cache.fishing==fishing
        and cache.revision==revision and clock<cache.nextRead then return cache.payload or nil end
    if cache and cache.sourceName~=sourceName then self.levelMapID=nil end
    cache={mapID=mapID,sourceName=sourceName,levels=levels,fishing=fishing,revision=revision,nextRead=clock+.3}
    state.captionCache=cache
    local types=Enum and Enum.UIMapType
    local continent=Public(types) and type(types)=="table" and types.Continent
    local zone=Public(types) and type(types)=="table" and types.Zone
    local overview=Number(continent) and Number(zone) and self:GetCaptionMapType(mapID)==continent
    if not overview or not levels and not fishing and not biomes then
        if sourceName then cache.payload={name=PlainAreaName(sourceName)} end
        return cache.payload
    end
    local focusOK,focused=Read(self.frame.IsCanvasMouseFocus,self.frame)
    if type(self.frame.IsCanvasMouseFocus)~="function" then
        local container=self.frame.ScrollContainer
        focusOK,focused=Read(container and container.IsMouseOver,container)
    end
    if not focusOK or not Public(focused) or focused~=true then return end
    local cursorOK,x,y=Read(self.frame.GetNormalizedCursorPosition,self.frame)
    if not cursorOK or not Number(x) or not Number(y) or x<0 or x>1 or y<0 or y>1 then return end
    local infoOK,info=Read(C_Map and C_Map.GetMapInfoAtPosition,mapID,x,y)
    if not infoOK or not Public(info) or type(info)~="table" or not Number(info.mapID) or info.mapID<=0 or not Text(info.name) then return end
    if not Number(info.mapType) or info.mapType~=zone or info.mapID==mapID then
        if sourceName then cache.payload={name=PlainAreaName(sourceName)} end
        return cache.payload
    end
    local name=info.mapID==mapID and PlainAreaName(sourceName) or info.name
    name=name or info.name
    if levels then
        local range=self:GetLevelText(info.mapID)
        if range then
            range=range:gsub("^Level ",""):gsub("^Stufe ","")
            name=name.." ("..range..")"
        end
    end
    local subtitle=fishing and self:GetFishingCaption(info.mapID) or nil
    cache.payload={name=name,fishing=subtitle}
    if biomes then
        cache.biomeMapID,cache.subtitle=info.mapID,subtitle
        FormatBiomeCaption(cache)
    end
    return cache.payload
end

function Map:UpdateAreaCaption(label)
    local state=self.captionStates and self.captionStates[label]
    if not state or label~=self.captionLabel then return end
    if not self:CaptionActive() then self:RestoreCaption(state);return end
    local visibleOK,visible=Read(label.IsShown,label)
    if not visibleOK or not Public(visible) or visible~=true then self:RestoreCaption(state);return end
    local areaType=MAP_AREA_LABEL_TYPE and MAP_AREA_LABEL_TYPE.AREA_NAME
    local info=Number(areaType) and type(label.labelInfoByType)=="table" and label.labelInfoByType[areaType]
    local ok,highest=Read(label.GetHighestPriorityLabelInfo,label)
    if not Public(info) or type(info)~="table" or not ok or not Public(highest) or highest~=info or not Text(info.name) then
        -- Native EvaluateLabels just chose a POI/banner or cleared its text.
        -- Never restore an old area caption over that higher-priority result.
        if state.biomeRow then state.biomeRow:Hide() end
        state.appliedName,state.appliedDescription=nil,nil
        return
    end
    local nameOK,currentName=Read(label.Name.GetText,label.Name)
    local descOK,currentDescription=Read(label.Description.GetText,label.Description)
    if not nameOK or not descOK or not Public(currentName) or not Public(currentDescription) then return end
    if currentName~=info.name and currentName~=state.appliedName then
        self:RestoreCaption(state)
        return -- A later addon owns this text now; do not fight its caption.
    end
    local nativeDescription
    if currentDescription==state.appliedDescription and state.appliedDescription~=nil then nativeDescription=state.nativeDescription
    else nativeDescription=Text(currentDescription) end
    if type(info.description)~="function" and currentDescription~=state.appliedDescription
        and currentDescription~=(Text(info.description) or "") and currentDescription~=nil then
        self:RestoreCaption(state)
        return
    end
    local payload=self:CaptionPayload(state,info.name)
    if not payload then self:RestoreCaption(state);return end
    local description=payload.fishing
    if PC.Biomes then description=PC.Biomes:PositionCaption(state,payload) end
    if Text(nativeDescription) and nativeDescription~="" then
        if description and(nativeDescription==description or nativeDescription:sub(1,#description+1)==description.."\n")then description=nativeDescription
        else description=(description and description.."\n" or "")..nativeDescription end
    end
    description=description or ""
    state.nativeName,state.nativeDescription=info.name,nativeDescription
    if currentName~=payload.name then label.Name:SetText(payload.name) end
    if currentDescription~=description then label.Description:SetText(description) end
    state.appliedName,state.appliedDescription=payload.name,description
end

function Map:BindCaptionProvider(provider)
    if not Public(provider) or type(provider)~="table" then return false end
    local label=provider.Label
    if not Public(label) or not label or not Public(label.Name) or not Public(label.Description) or not label.Name or not label.Description
        or not Public(label.dataProvider) or label.dataProvider~=provider
        or type(label.labelInfoByType)~="table" or type(label.EvaluateLabels)~="function"
        or type(label.GetHighestPriorityLabelInfo)~="function" or type(label.Name.GetText)~="function"
        or type(label.Description.GetText)~="function" then return false end
    if self.captionLabel~=label then
        self:RestoreCaptions()
        self.captionLabel,self.captionProvider=label,provider
    end
    self.captionStates=self.captionStates or {}
    local state=self.captionStates[label]
    if not state then state={label=label};self.captionStates[label]=state end
    if not state.hooked and type(hooksecurefunc)=="function" then
        local ok=pcall(hooksecurefunc,label,"EvaluateLabels",function()self:UpdateAreaCaption(label)end)
        state.hooked=ok and true or false
    end
    if self.captionFallback then self.captionFallback:Hide() end
    return true
end

function Map:RefreshCaptions()
    if not self.captionAttachReady then return false end
    if self.captionLabel then
        local state=self.captionStates[self.captionLabel]
        if state and state.hooked then self:UpdateAreaCaption(self.captionLabel);return true end
        return false
    end
    for provider,included in pairs(self.frame.dataProviders or {}) do
        if included and self:BindCaptionProvider(provider) then return self:RefreshCaptions() end
    end
    if not self:CaptionActive() or (not PC.db.showLevels and not PC.db.showFishing and not (PC.Biomes and PC.Biomes:Enabled())) then
        if self.captionFallback then self.captionFallback:Hide() end
        return false
    end
    if not self.captionFallback then
        local container=self.frame.ScrollContainer or self.frame
        local frame=CreateFrame("Frame",nil,self.frame)
        frame:SetSize(700,110);frame:SetPoint("TOP",container,"TOP",0,-10)
        frame:SetScale(.695);frame:EnableMouse(false)
        if PC.Util.MapOverlayLevel and frame.SetFrameLevel then frame:SetFrameLevel(PC.Util.MapOverlayLevel(self.frame,10)) end
        frame.Name=frame:CreateFontString(nil,"OVERLAY",WorldMapTextFont and "WorldMapTextFont" or "GameFontNormalLarge")
        frame.Name:SetPoint("TOP",0,-20)
        frame.Name:SetWidth(900);frame.Name:SetWordWrap(true)
        frame.Description=frame:CreateFontString(nil,"OVERLAY",SubZoneTextFont and "SubZoneTextFont" or "GameFontHighlight")
        frame.Description:SetPoint("TOP",frame.Name,"BOTTOM",0,-10)
        frame.Description:SetWidth(900);frame.Description:SetWordWrap(true)
        self.captionFallback,self.captionFallbackState=frame,{label=frame}
    end
    local payload=self:CaptionPayload(self.captionFallbackState,nil)
    self.captionFallback:SetShown(payload~=nil)
    if payload then
        local description=payload.fishing
        if PC.Biomes then description=PC.Biomes:PositionCaption(self.captionFallbackState,payload) end
        self.captionFallback.Name:SetText(payload.name)
        self.captionFallback.Description:SetText(description or "")
    end
    return true
end

function Map:UpdateInfo()
    self:RefreshCaptions()
    -- Only a small coordinate fallback is owned by PahnsCodex. Native coordinate
    -- labels take priority; there is no footer panel or unavailable-position text.
    if not self.coordinates or not self.frame or not MutationsAllowed() then return end
    local text=""
    if Enabled("enableMapTools") and PC.db.showCoordinates and self.frame:IsShown() and not GamepadActive()
        and not (PC.DungeonMap and PC.DungeonMap.IsEmbedded and PC.DungeonMap:IsEmbedded()) then
        local native=false
        local overlays=self.frame.overlayFrames
        if Public(overlays) and type(overlays)=="table" then
            for _,panel in ipairs(overlays) do
                if Public(panel) and panel and Public(panel.CursorCoords) and Public(panel.PlayerCoords)
                    and panel.CursorCoords and panel.PlayerCoords and Public(panel.CursorCoords.Label) and Public(panel.PlayerCoords.Label)
                    and panel.CursorCoords.Label and panel.PlayerCoords.Label then native=true;break end
            end
        end
        if not native then
            local mapID=self.frame:GetMapID()
            local playerMapID,x,y=PC:GetPlayerPosition()
            if Number(mapID) and Number(playerMapID) and playerMapID==mapID and Number(x) and Number(y) then
                text=string.format("%.1f, %.1f",x*100,y*100)
            end
        end
    end
    self.coordinates:SetText(text)
end

function Map:SavePosition()
    if not self.frame or not MutationsAllowed() then return end
    local point, relativeTo, relativePoint, x, y = self.frame:GetPoint(1)
    if (not relativeTo or relativeTo == UIParent) and Text(point) and Text(relativePoint) and Number(x) and Number(y) then
        PC.db.mapPosition = { point = point, relativePoint = relativePoint, x = x, y = y }
        self.positionApplied = PC.db.mapPosition
    end
end

function Map:RestoreNativeLayout()
    local frame = self.frame
    if not UsableFrame(frame) or not MutationsAllowed() then return end
    local scale=frame:GetScale()
    if self.lastAppliedScale and Number(scale) and math.abs(scale-self.lastAppliedScale)<.0001 then frame:SetScale(self.originalScale) end
    self.scaleApplied, self.lastAppliedScale = nil, nil
    if self.movableApplied then frame:SetMovable(self.originalMovable);self.movableApplied = nil end
    local applied = self.positionApplied
    if applied and self.originalPoints then
        local point, relative, relativePoint, x, y = frame:GetPoint(1)
        if point == applied.point and (not relative or relative == UIParent) and relativePoint == applied.relativePoint
            and x == applied.x and y == applied.y then
            frame:ClearAllPoints()
            for _, anchor in ipairs(self.originalPoints) do frame:SetPoint(unpack(anchor)) end
        end
    end
    self.positionApplied = nil
end

function Map:ScheduleRefresh(delay)
    if self.pinRefreshScheduled or not self.frame or not self.frame.IsShown or not self.frame:IsShown() or not Enabled() then return end
    if not C_Timer or type(C_Timer.After)~="function" then self.refreshPending=true;return end
    self.pinRefreshScheduled=true
    C_Timer.After(delay or 0,function()self.pinRefreshScheduled=nil;self:RefreshPins()end)
end

function Map:CreateMapControls()
    local frame=self.frame
    local container=frame.ScrollContainer or frame
    -- Invisible title-bar drag target; it exists only while movement is unlocked.
    local drag=CreateFrame("Button",nil,frame)
    local title=frame.BorderFrame and frame.BorderFrame.TitleContainer
    if UsableFrame(title) then drag:SetAllPoints(title)
    else
        drag:SetPoint("TOPLEFT",frame,"TOPLEFT",100,-8)
        drag:SetPoint("TOPRIGHT",frame,"TOPRIGHT",-100,-8)
        drag:SetHeight(20)
    end
    drag:RegisterForDrag("LeftButton")
    drag:SetScript("OnDragStart",function()
        if not MutationsAllowed() or not PC.db.mapUnlocked or GamepadActive() or IsMaximized(frame) then return end
        if not UsableFrame(frame) then return end
        frame:StartMoving();self.dragging=true
    end)
    drag:SetScript("OnDragStop",function()
        if not self.dragging or not MutationsAllowed() then return end
        frame:StopMovingOrSizing();self.dragging=nil;self:SavePosition()
    end)
    self.drag=drag
    local driver=CreateFrame("Frame",nil,frame)
    driver:SetScript("OnUpdate",function(_,elapsed)
        self.captionClock=(self.captionClock or 0)+elapsed
        self.infoElapsed=(self.infoElapsed or 0)+elapsed
        if self.infoElapsed>=.3 then self.infoElapsed=0;self:UpdateInfo() end
    end)
    self.captionDriver=driver
    self.coordinates=frame:CreateFontString(nil,"OVERLAY","GameFontNormalSmall")
    self.coordinates:SetPoint("BOTTOMLEFT",container,"BOTTOMLEFT",12,6)
    self.coordinates:SetText("")
end

function Map:ApplySettings()
    if not self.frame then self:TryAttach(); return end
    if not MutationsAllowed() then self.settingsPending = true; return end
    local frame = self.frame
    if not UsableFrame(frame) then return end
    self.settingsPending = nil
    local canCustomize = Enabled("enableMapTools") and not GamepadActive() and not IsMaximized(frame)
    local embedded = PC.DungeonMap and PC.DungeonMap.IsEmbedded and PC.DungeonMap:IsEmbedded()
    local showTools = Enabled("enableMapTools") and not GamepadActive() and not embedded
    if self.captionDriver then self.captionDriver:SetShown(showTools) end
    if canCustomize then
        local scale = PC.db.mapScale
        if not Number(scale) then scale = 1 end
        scale = math.max(.65, math.min(1.5, scale))
        if scale ~= 1 or self.scaleApplied then
            frame:SetScale(self.originalScale * scale)
            self.scaleApplied = scale ~= 1
            self.lastAppliedScale = scale ~= 1 and self.originalScale * scale or nil
        end
        if PC.db.mapUnlocked or self.movableApplied then
            frame:SetMovable(PC.db.mapUnlocked or self.originalMovable)
            self.movableApplied = PC.db.mapUnlocked and true or nil
        end
        local position = PC.db.mapPosition
        if Public(position) and type(position) == "table" and Text(position.point) and Text(position.relativePoint)
            and Number(position.x) and Number(position.y) then
            local valid = { TOPLEFT=true, TOP=true, TOPRIGHT=true, LEFT=true, CENTER=true, RIGHT=true,
                BOTTOMLEFT=true, BOTTOM=true, BOTTOMRIGHT=true }
            if valid[position.point] and valid[position.relativePoint] then
                frame:ClearAllPoints()
                frame:SetPoint(position.point, UIParent, position.relativePoint, position.x, position.y)
                self.positionApplied = position
            end
        end
    else
        self:RestoreNativeLayout()
    end
    if self.drag then self.drag:SetShown(canCustomize and PC.db.mapUnlocked) end
    self.levelMapID = nil
    self:UpdateInfo()
    self:RefreshPins()
    if self.refreshPending then self:ScheduleRefresh() end
end

function Map:TryAttach()
    if self.frame or not MutationsAllowed() or not Enabled() then return end
    local frame = WorldMapFrame
    if not UsableFrame(frame) or not frame.AddDataProvider or not frame.GetMapID
        or not MapCanvasDataProviderMixin or not CreateFromMixins then return end
    self.frame = frame
    self.captionAttachReady=true
    self.originalScale = frame:GetScale()
    self.originalMovable = frame:IsMovable()
    self.originalPoints = {}
    local count = frame.GetNumPoints and frame:GetNumPoints() or 1
    for index=1,count do self.originalPoints[index] = {frame:GetPoint(index)} end
    self:CreateMapControls()
    self.provider = self:CreateProvider()
    frame:AddDataProvider(self.provider)
    frame:HookScript("OnShow", function() self:ApplySettings() end)
    frame:HookScript("OnHide", function()
        if MutationsAllowed() then self:ReleasePins() end
        self:RestoreCaptions()
        self.preview,self.previewFeature,self.pendingPreview=nil,nil,nil
        if self.dragging and MutationsAllowed() then
            frame:StopMovingOrSizing()
            self.dragging = nil
            self:SavePosition()
        end
    end)
    if hooksecurefunc then
        if type(frame.AddDataProvider)=="function" then
            hooksecurefunc(frame,"AddDataProvider",function(_,provider)self:BindCaptionProvider(provider)end)
        end
        if type(frame.RemoveDataProvider)=="function" then
            hooksecurefunc(frame,"RemoveDataProvider",function(_,provider)
                if provider~=self.captionProvider then return end
                self:RestoreCaptions()
                self.captionProvider,self.captionLabel=nil,nil
            end)
        end
        for _, method in ipairs({"Minimize", "Maximize"}) do
            if type(frame[method]) == "function" then
                hooksecurefunc(frame, method, function()
                    self:ApplySettings()
                    if self.refreshPending then self:ScheduleRefresh() end
                end)
            end
        end
    end
    self:ApplySettings()
end

function Map:OnPlayerAreaChanged(contextOnly)
    local got,playerMapID=Read(C_Map and C_Map.GetBestMapForUnit,"player")
    playerMapID=got and Number(playerMapID) and playerMapID>0 and playerMapID or nil
    if PC.Biomes then PC.Biomes:OnAreaChanged(playerMapID) end
    -- An inn/subzone change can alter minimap geometry without changing the
    -- zone or any destination. Keep current pins; ordinary quest events still
    -- refresh them when progress or their public target actually changes.
    if contextOnly and playerMapID and self.pinPlayerMapID==playerMapID then
        self:UpdateInfo();return
    end
    self.pinPlayerMapID=playerMapID
    self.levelMapID=nil
    for _,state in pairs(self.captionStates or {}) do state.captionCache=nil end
    if self.captionFallbackState then self.captionFallbackState.captionCache=nil end
    self:RefreshPins()
    self:UpdateInfo()
end

function Map:Initialize()
    PC:RegisterEvent("QUEST_DATA_LOAD_RESULT",function(_,id,success)
        if not pendingQuests or not Number(id) or not pendingQuests[id] then return end
        local pin=pendingQuests.pin
        pendingQuests[id]=false
        if Public(success) and success==true and GameTooltip and GameTooltip:IsOwned(pin) then
            Pin.OnMouseEnter(pin)
        end
    end)
    self.pins,self.buttons = {},{}
    PC:RegisterEvent("ADDON_LOADED", function(_, name)
        if name == "Blizzard_WorldMap" or name == "Blizzard_MapCanvas" then self:TryAttach() end
    end)
    PC:RegisterEvent("PLAYER_REGEN_DISABLED", function()
        self:RestoreCaptions()
        self:HideOwnPins()
        if self.captionDriver then self.captionDriver:Hide() end
        if self.coordinates then self.coordinates:SetText("") end
        if self.drag then self.drag:Hide() end
        self.settingsPending, self.refreshPending = true, true
    end)
    PC:RegisterEvent("PLAYER_REGEN_ENABLED", function()
        self:TryAttach()
        if self.dragging and UsableFrame(self.frame) then
            self.frame:StopMovingOrSizing()
            self.dragging = nil
            self:SavePosition()
        end
        self:ApplySettings()
    end)
    -- Read the completed native layout after POI changes. No shared pool
    -- methods are hooked or called. Bursts of notifications coalesce.
    local function pinsChanged() if MutationsAllowed() then self:ScheduleRefresh(.1) end end
    for _,event in ipairs({"QUEST_POI_UPDATE","QUEST_WATCH_LIST_CHANGED","SUPER_TRACKING_CHANGED","USER_WAYPOINT_UPDATED","AREA_POIS_UPDATED","TAXI_NODE_STATUS_CHANGED","UI_SCALE_CHANGED","DISPLAY_SIZE_CHANGED"}) do
        PC:RegisterEvent(event,pinsChanged)
    end
    PC:RegisterEvent("INPUT_DEVICE_INTERFACE_TRANSITION", function() self:ApplySettings() end)
    for _, event in ipairs({"PLAYER_ENTERING_WORLD", "PLAYER_LEVEL_UP", "ZONE_CHANGED", "ZONE_CHANGED_NEW_AREA", "ZONE_CHANGED_INDOORS"}) do
        local contextOnly=event=="ZONE_CHANGED" or event=="ZONE_CHANGED_INDOORS"
        PC:RegisterEvent(event, function()self:OnPlayerAreaChanged(contextOnly)end)
    end
    PC:RegisterCallback("BIOME_LAYOUT_CHANGED",function(key,_,world)
        if not world then return end
        local state=self.captionLabel and self.captionStates[self.captionLabel] or self.captionFallbackState
        if state and state.captionCache and (key=="worldBiomeIconSize" or key=="worldBiomeGap") then
            FormatBiomeCaption(state.captionCache)
        end
        self:RefreshCaptions()
    end)
    PC:RegisterCallback("SETTINGS_CHANGED", function(key)
        -- An explicit display change also dismisses the inspected point. A
        -- later ShowPoint action may still deliberately show one new preview.
        if key=="showBiomes" or key=="showBiomeItems" then
            for _,state in pairs(self.captionStates or {}) do state.captionCache=nil end
            if self.captionFallbackState then self.captionFallbackState.captionCache=nil end
            self:RefreshCaptions()
            return
        end
        if key=="biomeTooltip"
            or key=="showMinimapBiomes" or key=="showMinimapBiomeItems" then return end
        local browse=key=="quietView" and PC.db.quietView
        local preview=self.preview or self.pendingPreview and self.pendingPreview.record
        local feature=self.previewFeature or self.pendingPreview and self.pendingPreview.feature
        local quest=preview and preview.kind=="quest" and feature~="enableProfessions"
        local questFilter=key=="questDisplayMode" or key=="questCurrentZoneOnly" or key=="showNormalQuests"
            or key=="showRepeatableQuests" or key=="showWeeklyQuests" or key=="showDailyQuests"
            or key=="showQuestOverview" or key=="showTurninOverview"
        local hideQuest=quest and (questFilter
            or key=="showQuests" and PC.db.showQuests==false and preview.stage~="available"
            or key=="showAvailableQuests" and PC.db.showAvailableQuests==false and preview.stage=="available")
        local source=preview and (feature=="enableProfessions" or preview.kind=="vendor" or preview.kind=="trainer"
            or preview.kind=="drop" or preview.kind=="object" or preview.kind=="container")
        local sourceKey=preview and ({vendor="showVendorSources",trainer="showTrainerSources",drop="showDropSources",
            quest="showQuestSources",questsource="showQuestSources",object="showObjectSources",container="showObjectSources"})[preview.kind]
        local hideSource=source and (key=="showSources" and PC.db.showSources==false or key=="recipeDisplayMode"
            or key=="mapProfessionFilters" and (preview.kind=="trainer" or preview.kind=="vendor")
            or key==sourceKey and PC.db[key]==false)
        local hideOther=preview and (key=="showPins" and PC.db.showPins==false and (feature=="enableWaypoints" or preview.kind=="waypoint")
            or Map.travelFilters[preview.kind] and (key==Map.travelFilters[preview.kind] or key=="enableMapTools") and PC.db[key]==false
            or key=="showDungeonBosses" and PC.db.showDungeonBosses==false and preview.kind=="boss")
        local dismiss=browse or hideQuest or hideSource or hideOther
        if dismiss then
            self.preview,self.previewFeature,self.pendingPreview=nil,nil,nil
        end
        local chooserFilter=questFilter or key=="recipeDisplayMode" or key=="mapProfessionFilters"
            or (key=="showQuests" or key=="showAvailableQuests" or key=="showSources" or key=="showPins" or key=="showDungeonBosses"
                or key=="showInns" or key=="showFlightPoints" or key=="enableMapTools"
                or key=="showVendorSources" or key=="showTrainerSources" or key=="showDropSources" or key=="showQuestSources" or key=="showObjectSources") and PC.db[key]==false
        if (dismiss or chooserFilter) and PC.UI and type(PC.UI.CloseMapChooser)=="function" then PC.UI:CloseMapChooser() end
        if key=="mapProfessionFilters" or questFilter or key=="showQuestSources" then self:RefreshPins();return end
        if key=="showLevels" or key=="showFishing" or key=="enableMapTools" then
            for _,state in pairs(self.captionStates or {}) do state.captionCache=nil end
            if self.captionFallbackState then self.captionFallbackState.captionCache=nil end
        end
        self:ApplySettings()
    end)
    for _, topic in ipairs({"WAYPOINTS_CHANGED", "SOURCES_CHANGED", "QUESTS_CHANGED"}) do
        PC:RegisterCallback(topic, function() self:RefreshPins() end)
    end
    PC:RegisterCallback("FISHING_CHANGED",function()
        for _,state in pairs(self.captionStates or {}) do state.captionCache=nil end
        if self.captionFallbackState then self.captionFallbackState.captionCache=nil end
        self:UpdateInfo()
    end)
    self:TryAttach()
end
