local addonName, PC = ...
local T = PC.Translate or function(text) return text end

local Professions = {}
PC:RegisterModule("Professions", Professions)
local U = PC.Util
local unpack = unpack or table.unpack

local L = {
    known = T("Known"), missing = T("Not learned"),
    reference = T("Classic reference; not confirmed on Forever."), captured = T("Source observed on Forever; not current stock."),
    approximate = T("Approximate location from an NPC encounter."), spawn = T("One recorded spawn on this map."),
    trainer = T("Trainer"), vendor = T("Vendor"), quest = T("Quest reward"), container = T("Container"), drop = T("Drop"),
    object = T("Object"), worldDrop = T("World drop"),
    noPosition = T("No confirmed map position"), requires = T("Requires %s %d"),
    learnable = T("Learnable at the currently open trainer"), unavailable = T("Not yet learnable at the currently open trainer"),
    more = T("%d more recipes"),
    summary = T("%d recipes for your professions · %d learned."),
    shown = T("%d of %d recipes shown · %d learned."),
    empty = T("No own professions detected."), compare = T("Open your profession window to compare learned recipes."),
    disabled = T("Profession features are disabled."),
    auto = T("Learned with the profession"), rank = T("Profession rank"), level = T("Level %d"), cost = T("Price on the recorded visit"),
    baseCost=T("Base price before reputation discount"), currentCost=T("Price at the open trainer"),
    questSpell = T("Learned from a class quest"),
    skillOnly = T("Skill comparison; check other conditions and the current offer when learning."),
}

local function publicTable(value) return U.IsPublic(value) and type(value) == "table" and value or nil end
local function text(value) return U.IsPublic(value) and type(value) == "string" and value or nil end
local function call(fn, ...)
    if type(fn) ~= "function" then return nil end
    local ok,a,b,c,d,e,f,g,h = pcall(fn,...)
    if ok then return a,b,c,d,e,f,g,h end
end
local function integer(value) return U.IsInteger(value) and value > 0 and value or nil end
local function skillCap(value,rank)
    return integer(value) and U.IsNumber(rank) and rank>0 and value>=rank and value or nil
end
local function clean(value, fallback) return U.CleanLabel(value, fallback) end
local function isTrue(value) return U.IsPublic(value) and value == true end
local function isFalse(value) return U.IsPublic(value) and value == false end
local function IsOwnTradeWindow()
    local api = C_TradeSkillUI
    if api and type(api.IsDataSourceChanging) == "function" then
        local ok, changing = pcall(api.IsDataSourceChanging)
        if not ok or not U.IsPublic(changing) or changing then return false end
    end
    local native = _G.Professions
    if native and type(native.InLocalCraftingMode) == "function" then
        return isTrue(call(native.InLocalCraftingMode))
    end
    return api and isFalse(call(api.IsTradeSkillLinked or IsTradeSkillLinked))
        and isFalse(call(api.IsTradeSkillGuild or IsTradeSkillGuild))
        and isFalse(call(api.IsNPCCrafting))
        and (type(api.IsTradeSkillGuildMember) ~= "function" or isFalse(call(api.IsTradeSkillGuildMember)))
end
local function blocked() return PC:IsCombat() or PC:IsInInstance() end
local function enabled(key)
    if type(PC.IsFeatureEnabled)=="function" then return PC:IsFeatureEnabled(key) end
    return not PC.db or PC.db[key]~=false
end
function Professions:IsEnabled() return enabled("enableProfessions") end
local function sourceKey(kind,id) return (kind == "container" and "item:" or kind == "quest" and "quest:" or kind == "object" and "object:" or "npc:") .. id end

function Professions:Changed()
    self.listCache = nil
    PC:Fire("PROFESSIONS_CHANGED")
    PC:Fire("PROFESSION_CATALOG_CHANGED")
    PC:Fire("SOURCES_CHANGED")
end

function Professions:RefreshProfessions()
    if not self:IsEnabled() then return false end
    local own, names, icons, removed, caps = {}, {}, {}, {}, {}
    local function updateCap(id,rank,value)
        local cap=skillCap(value,rank)
        if cap then caps[id]=cap
        elseif caps[id] and caps[id]<rank or self.own and U.IsNumber(self.own[id]) and rank<self.own[id] then caps[id]=nil end
    end
    -- Login APIs can briefly return no data. Retain the last positive character
    -- snapshot until an exact skill-ID response explicitly establishes rank 0.
    for id,row in pairs(self.store and self.store.professions or {}) do
        if integer(id) and publicTable(row) and U.IsNumber(row.rank) and row.rank>0 then
            own[id]=row.rank;names[id]=clean(row.name,tostring(id));icons[id]=row.icon
            caps[id]=skillCap(row.maxRank,row.rank)
        end
    end
    if C_SkillInfo then
        for _,id in ipairs(PC.professionIDs) do
            local info = publicTable(call(C_SkillInfo.GetSkillLineInfoByID,id))
            if info and integer(info.skillID)==id and U.IsNumber(info.rank) and info.rank>=0 then
                if info.rank>0 then own[id]=info.rank;names[id]=clean(info.name,tostring(id));updateCap(id,info.rank,info.maxRank)
                else own[id],names[id],icons[id],caps[id]=nil,nil,nil,nil;removed[id]=true end
            end
        end
    end
    for _,index in pairs({call(GetProfessions)}) do
        if U.IsNumber(index) then
            local name,icon,rank,maxRank,_,_,id = call(GetProfessionInfo,index)
            if integer(id) and U.IsNumber(rank) and rank>0 then
                own[id]=rank;names[id]=clean(name,tostring(id));removed[id]=nil
                updateCap(id,rank,maxRank)
                if integer(icon) or text(icon) then icons[id]=icon end
            end
        end
    end
    local api = C_TradeSkillUI
    local ownWindow=self.tradeOpen and IsOwnTradeWindow()
    local current=ownWindow and not self.craftOpen and api and publicTable(call(api.GetBaseProfessionInfo))
    if current and integer(current.professionID) and U.IsNumber(current.skillLevel) and current.skillLevel>0 then
        local id=current.professionID
        own[id]=current.skillLevel;names[id]=clean(current.professionName,tostring(id));removed[id]=nil
        updateCap(id,current.skillLevel,current.maxSkillLevel)
    end
    local changed=false
    for id,rank in pairs(own) do if not self.own or self.own[id]~=rank or not self.professionNames or names[id]~=self.professionNames[id] then changed=true end end
    for id in pairs(self.own or {}) do if not own[id] then changed=true end end
    for id,cap in pairs(caps) do if not self.skillCaps or self.skillCaps[id]~=cap then changed=true end end
    for id in pairs(self.skillCaps or {}) do if not caps[id] then changed=true end end
    self.own,self.professionNames,self.professionIcons,self.skillCaps=own,names,icons,caps
    if self.store then
        local snapshot={}
        for id,rank in pairs(own) do snapshot[id]={rank=rank,name=names[id],icon=icons[id],maxRank=caps[id]} end
        self.store.professions=snapshot
        for spell,evidence in pairs(self.store.knowledge) do
            if removed[evidence.professionID] then self.store.knowledge[spell]=nil;changed=true end
        end
    end
    if changed then self.listCache=nil end
    return changed,current,ownWindow
end

function Professions:GetSkillCap(professionID)
    if not self:IsEnabled() or not integer(professionID) or not self.own or not U.IsNumber(self.own[professionID]) or self.own[professionID]<=0 then return end
    return skillCap(self.skillCaps and self.skillCaps[professionID],self.own[professionID])
end

function Professions:OwnProfession(record)
    if not self:IsEnabled() or not publicTable(record) then return nil end
    if record.requiredFaction and self.faction and record.requiredFaction~=self.faction then return end
    for _,id in ipairs(publicTable(record.professionIDs) or {record.professionID}) do
        if integer(id) and self.own and U.IsNumber(self.own[id]) and self.own[id]>0 then return id end
    end
end

function Professions:GetSkillReady(record,owned)
    if not self:IsEnabled() or not publicTable(record) or not (owned or self:OwnProfession(record)) then return nil end
    local required=record.requiredSkill
    if record.borrowed and record.borrowed.requiredSkill or record.requiredSkillProvenance and record.requiredSkillProvenance.reference then required=nil end
    local ready
    if U.IsInteger(required) and required>=0 then
        ready=false
        for _,id in ipairs(publicTable(record.professionIDs) or {record.professionID}) do
            local rank=integer(id) and self.own and self.own[id]
            if U.IsNumber(rank) and rank>=required then ready=true;break end
        end
    end
    if not U.IsPublic(record.requiredLevel) then if ready==false then return false end;return nil end
    if record.requiredLevel~=nil then
        local level=call(UnitLevel,"player")
        if U.IsInteger(record.requiredLevel) and record.requiredLevel>=0 and U.IsNumber(level) then
            if level<record.requiredLevel then return false end
        elseif ready~=false then return nil end
    end
    return ready
end

-- Only automatic trainer and vendor pins use these character preferences.
-- The recipe browser, deliberate previews and zone fishing levels stay intact.
function Professions:MapFilter(key)
    local filters=PC.char and publicTable(PC.char.mapProfessionFilters)
    if type(key)=="number" then return not filters or filters[key]~=false end
    return filters and filters[key]==true or false
end

function Professions:SetMapFilter(key,value)
    if not PC.char or PC:IsCombat() or not U.IsPublic(key) or not U.IsPublic(value) or type(value)~="boolean" then return false end
    if key~="trainerSkill" and key~="vendorSkill" and not (integer(key) and self.own and self.own[key]) then return false end
    local filters=publicTable(PC.char.mapProfessionFilters) or {}
    PC.char.mapProfessionFilters=filters
    filters[key]=value
    PC:Fire("SETTINGS_CHANGED","mapProfessionFilters")
    return true
end

function Professions:CanMarkOffer(kind,professionID,recipe,offer)
    if (kind~="trainer" and kind~="vendor") or not professionID then return true end
    if not self:MapFilter(professionID) then return false end
    if not self:MapFilter(kind=="trainer" and "trainerSkill" or "vendorSkill") then return true end
    -- Only a documented shortfall hides a source. Unknown requirements do
    -- not prove an offer is out of reach. A skill check does not prove stock.
    if recipe and self:GetSkillReady(recipe)==false then return false end
    if offer then
        local skill=self.own and self.own[professionID]
        if U.IsNumber(offer.requiredRank) and U.IsNumber(skill) and skill<offer.requiredRank then return false end
        local level=offer.requiredLevel and call(UnitLevel,"player")
        if U.IsNumber(level) and U.IsNumber(offer.requiredLevel) and level<offer.requiredLevel then return false end
    end
    return true
end

-- This tests display relevance, not current purchasability or trainability.
-- Unknown knowledge is not "missing"; skill readiness is a separate tri-state.
function Professions:MatchesRecipe(recordOrRow,known)
    if not self:IsEnabled() then return false end
    local row=publicTable(recordOrRow)
    if not row then return false end
    local canonical=integer(row.id) and self.data and self.data.recipes[row.id]
    local record=canonical or row
    local owned=self:OwnProfession(record)
    if not owned then return false end
    local current
    if canonical then current=self:GetKnown(canonical.id) else current=row.known end
    if not U.IsPublic(known) or type(known)~="boolean" then known=current end
    -- A positive known result must not be downgraded by an older observation.
    if isTrue(current) then known=true end
    local mode=PC.db and text(PC.db.recipeDisplayMode)
    if mode=="all" then return true,known,owned end
    -- A client recipe is valid even before this character's profession window
    -- has supplied its learned state. Only positive knowledge hides it.
    return known~=true,known,owned
end

function Professions:BuildRecipeIndexes()
    if self.recipeItemIndex and self.recipeNPCIndex then return end
    self.recipeItemIndex,self.recipeNPCIndex={},{}
    for _,record in pairs(self.data.recipes) do
        if integer(record.itemID) then
            local rows=self.recipeItemIndex[record.itemID] or {}
            rows[#rows+1]=record;self.recipeItemIndex[record.itemID]=rows
        end
        if record.alternateItemID then
            local rows=self.recipeItemIndex[record.alternateItemID] or {}
            rows[#rows+1]=record;self.recipeItemIndex[record.alternateItemID]=rows
        end
        local seen={}
        for _,ref in ipairs(record.sources or {}) do
            if (ref.kind=="vendor" or ref.kind=="trainer") and integer(ref.sourceID) and not seen[ref.sourceID] then
                local rows=self.recipeNPCIndex[ref.sourceID] or {}
                rows[#rows+1]=record;self.recipeNPCIndex[ref.sourceID]=rows;seen[ref.sourceID]=true
            end
        end
    end
end

function Professions:GetRecipesForItem(itemID)
    if not self:IsEnabled() or not integer(itemID) then return {} end
    self:BuildRecipeIndexes()
    return self.recipeItemIndex[itemID] or {}
end

function Professions:GetRecipesForNPC(npcID)
    if not self:IsEnabled() or not integer(npcID) then return {} end
    self:BuildRecipeIndexes()
    return self.recipeNPCIndex[npcID] or {}
end

local function TeachingItemName(itemID)
    local name = call(C_Item and C_Item.GetItemNameByID or GetItemInfo, itemID)
    return clean(name)
end

function Professions:GetName(record)
    local locale = PC.locale or "enUS"
    -- GetSpellName reads the local spell table without requesting item data.
    local live = self:IsEnabled() and C_Spell and text(call(C_Spell.GetSpellName,record.id))
    if live and live~="" then return live end
    local name = record.names and text(record.names[locale])
    if name and name~="" then return name end
    local info = self:IsEnabled() and C_Spell and publicTable(call(C_Spell.GetSpellInfo,record.id))
    name = clean(info and info.name)
    if name ~= "" then return name end
    return clean(record.names and record.names.enUS, T("Spell ") .. record.id)
end

function Professions:GetProfessionName(professionID)
    local ranks=PC.Data and PC.Data.ProfessionRanks
    local profession=ranks and ranks.professions and ranks.professions[professionID]
    return self.professionNames and self.professionNames[professionID] or profession and T(profession.names[PC.locale or "enUS"] or profession.names.enUS)
end

function Professions:GetKnown(spell)
    if not self:IsEnabled() then return nil end
    local ranks=PC.ProfessionRanks
    local entry=ranks and ranks.bySpell and ranks.bySpell[spell]
    local skill=entry and self.own and self.own[entry.profession.id]
    if entry and U.IsNumber(skill) and skill>0 and not ranks:IsRankNeeded(entry.rank.id) then
        return true
    end
    local evidence = self.store and self.store.knowledge[spell]
    if evidence then return evidence.known end
end

function Professions:SetKnown(spell,known,professionID)
    if not self:IsEnabled() then return false end
    local record=integer(spell) and self.data.recipes[spell]
    if not record or not integer(professionID) or not self.own[professionID]
        or not U.IsPublic(known) or type(known)~="boolean" then return false end
    local belongs=false
    for _,id in ipairs(record.professionIDs or {record.professionID}) do if id==professionID then belongs=true;break end end
    if not belongs then return false end
    local old = self.store.knowledge[spell]
    if old and old.known == known and old.professionID == professionID then return false end
    self.store.knowledge[spell] = {known=known,professionID=professionID}
    self.listCache=nil
    return true
end

function Professions:ScanKnowledge()
    self.scanPending=nil
    if not self:IsEnabled() then return end
    if blocked() then self.refreshPending = true; return end
    self.refreshPending=nil
    local changed=self.knowledgeDirty and true or false
    if self.knowledgeDirty then self:InvalidateMissing();self.knowledgeDirty=nil end
    self:ReadCharacter()
    local updated,current,ownWindow=self:RefreshProfessions()
    changed=updated or changed
    local api = C_TradeSkillUI
    local currentID = current and integer(current.professionID)
    if ownWindow and not currentID then
        local currentName=text(call(self.craftOpen and GetCraftDisplaySkillLine or GetTradeSkillLine))
        for id,name in pairs(self.professionNames) do if currentName==name then currentID=id end end
    end
    ownWindow = ownWindow and currentID and self.own[currentID]
    for spell,record in pairs(self.data.recipes) do
        local professionID = self:OwnProfession(record)
        if professionID then
            -- Some learned recipes never appear in the spellbook.
            local bank = Enum and Enum.SpellBookSpellBank and Enum.SpellBookSpellBank.Player
            local known = C_SpellBook and call(C_SpellBook.IsSpellKnown,spell,bank)
            if U.IsPublic(known) and known==nil then known=call(IsPlayerSpell,spell) end
            if isTrue(known) then changed = self:SetKnown(spell,true,professionID) or changed end
            local belongsCurrent=professionID==currentID
            if ownWindow and not belongsCurrent and record.professionIDs and #record.professionIDs>1 then
                for _,id in ipairs(record.professionIDs) do if id==currentID then belongsCurrent=true;break end end
            end
            if ownWindow and belongsCurrent and not self.craftOpen then
                local info = api and publicTable(call(api.GetRecipeInfo,spell))
                -- A filtered list can omit learned recipes. Check the recipe itself.
                if info and integer(info.recipeID) == spell and U.IsPublic(info.learned) and type(info.learned) == "boolean" then
                    if not isTrue(known) then changed = self:SetKnown(spell,info.learned,professionID) or changed end
                    if PC.ProfessionCooldowns then PC.ProfessionCooldowns:ObserveRecipe(record,info,professionID,current and currentID) end
                end
            end
        end
    end
    if ownWindow then
        -- Legacy recipe lists contain only the currently visible learned
        -- rows. Their enchant links are positive evidence; filtered absence
        -- and a crafted-item link are never interpreted as missing/known.
        local count=call(self.craftOpen and GetNumCrafts or GetNumTradeSkills)
        if U.IsNumber(count) and count>=0 then
            for index=1,math.min(count,5000) do
                local _,subName,craftKind=call(self.craftOpen and GetCraftInfo or GetTradeSkillInfo,index)
                local kind=self.craftOpen and craftKind or subName
                if text(kind) and (kind=="optimal" or kind=="medium" or kind=="easy" or kind=="trivial") then
                    local link=text(call(self.craftOpen and GetCraftRecipeLink or GetTradeSkillRecipeLink,index))
                    local spell=link and tonumber(link:match("enchant:(%d+)"))
                    local record=spell and self.data.recipes[spell]
                    if record and self:OwnProfession(record)==currentID then changed=self:SetKnown(spell,true,currentID) or changed end
                end
            end
        end
    end
    for spell in pairs(self.pendingLearned or {}) do
        local record=self.data.recipes[spell]
        local professionID=record and self:OwnProfession(record)
        if professionID then changed=self:SetKnown(spell,true,professionID) or changed end
    end
    self.pendingLearned=nil
    if changed then self:Changed() end
    return changed
end

function Professions:InvalidateMissing()
    if not self:IsEnabled() then return end
    -- Unlearned snapshots are session-local. On any learning change they are
    -- re-read from an own open profession window, never assumed still missing.
    for spell,row in pairs(self.store.knowledge) do
        if row.known == false then self.store.knowledge[spell] = nil end
    end
    self.listCache = nil
end

function Professions:ScanObservedKnowledge()
    if not self:IsEnabled() or blocked() or not PC.Sources or not PC.Sources.store then return end
    local changed=false
    for itemID,known in pairs(PC.Sources.store.knownRecipes or {}) do
        if integer(itemID) and isTrue(known) then
            for _,record in ipairs(self:GetRecipesForItem(itemID)) do
                local professionID=self:OwnProfession(record)
                if professionID then changed=self:SetKnown(record.id,true,professionID) or changed end
            end
        end
    end
    if changed then self:Changed() end
end

function Professions:FormatCost(parts)
    if not self:IsEnabled() then return "" end
    local values={}
    for _,part in ipairs(parts or {}) do
        if part.g then
            local copper=part.g
            values[#values+1]=math.floor(copper/10000).."g "..math.floor(copper/100)%100 .."s "..copper%100 .."c"
        elseif part.c then
            local currency=C_CurrencyInfo and publicTable(call(C_CurrencyInfo.GetCurrencyInfo,part.c))
            values[#values+1]=(part.n or 0).." × "..clean(currency and currency.name,T("Currency #")..part.c)
        elseif part.i then
            local name=C_Item and call(C_Item.GetItemNameByID,part.i)
            values[#values+1]=(part.n or 0).." × "..clean(name,T("Item #")..part.i)
        end
    end
    return table.concat(values,", ")
end

local function questTitle(id,quest)
    local title=text(call(C_QuestLog and C_QuestLog.GetTitleForQuestID,id))
    if not title or title=="" then title=quest and (quest.title or quest.name) end
    return text(title) and title~="" and clean(title) or nil
end

local function sourceInfo(self,ref)
    local source=self.data.sources[sourceKey(ref.kind,ref.sourceID)]
    local quest=ref.kind=="quest" and PC.Data and PC.Data.Quests and PC.Data.Quests[ref.sourceID]
    local faction=quest and quest.requiredFaction or source and source.faction
    return source,quest,faction and self.faction and faction~=self.faction
end

-- A legacy flag belongs to the source record only. Quest starts and ends
-- have their own Forever evidence. Never use referenceStarts/referenceEnds.
local function sourceLocations(source,quest)
    if quest then
        if quest.ends and #quest.ends>0 then return quest.ends end
        if quest.starts and #quest.starts>0 then return quest.starts end
    end
    if source and source.locationReference~="ClassicReference" then return source.locations end
end

local function factionLabel(self)
    return self.faction=="Horde" and T("Alliance only") or T("Horde only")
end

function Professions:SourceRows(record,mapID,kind,passive,owned,listed)
    local rows = {}
    if not self:IsEnabled() then return rows end
    local professionID=owned or self:OwnProfession(record)
    for _,ref in ipairs(record.sources or {}) do
        -- Rank pins and current offers already handle passive trainer visibility.
        local match=ref.confirmed==true and (not kind or ref.kind==kind) and not (listed and listed[ref.sourceID])
            and not (passive and ref.kind=="trainer" and ref.sourceVerified)
        local source,quest,otherFaction
        if match then source,quest,otherFaction=sourceInfo(self,ref) end
        if otherFaction then
            rows.otherFaction=true
            -- Only expand a reviewed teaching item for a tooltip or selection.
            -- These details must never become map pins or navigation choices.
            if not passive and not kind and not mapID and self.data.factionItems
                and self.data.factionItems[record.itemID]~=nil then
                if PC:IsSourceEnabled(ref.kind) then
                    local name=quest and (quest.title or quest.name) or source and source.name
                    local origin=L[ref.kind]..": "..clean(name,"#"..ref.sourceID).." ("..factionLabel(self)..")"
                    rows.origin=rows.origin and rows.origin.."\n"..origin or origin
                else
                    rows.filtered=true
                end
            end
        elseif match and not PC:IsSourceEnabled(ref.kind) then
            rows.filtered=true
        elseif match and (not passive or quest or source and source.locations and #source.locations>0) then
            local name = source and source.name
            if ref.startItemID then
                name=C_Item and text(call(C_Item.GetItemNameByID,ref.startItemID)) or ref.name
            elseif ref.kind=="quest" then
                name=questTitle(ref.sourceID,quest) or name
            elseif ref.kind=="container" then
                name=C_Item and text(call(C_Item.GetItemNameByID,ref.sourceID)) or name
            end
            local npcID=(ref.kind=="vendor" or ref.kind=="trainer" or ref.kind=="drop") and ref.sourceID or nil
            local availability=PC.Availability
            local available=not availability or availability:IsAvailable(npcID)
            local seasonal=availability and availability:Reason(npcID,available)
            -- A letter starts the chain. Its hand-in isn't a recipe pickup point.
            local locations=available and not ref.startItemID and sourceLocations(source,quest)
            if not locations or #locations==0 then locations={false} end
            local prerequisite=source and integer(source.requiredQuest) and PC.Data and PC.Data.Quests and PC.Data.Quests[source.requiredQuest]
            local title=prerequisite and text(prerequisite.name)
            -- A shared vendor pin must not inherit one pattern's requirement.
            if not passive and ref.requiredQuest then title=questTitle(ref.requiredQuest) or ref.questName end
            local requirement=title and T("Requires: %s"):format(title)
            for _,point in ipairs(locations) do
                if ref.kind=="quest" and PC.GetQuestPoint then point=PC:GetQuestPoint(point) end
                if not mapID or point and point.mapID==mapID and self:CanMarkOffer(ref.kind,professionID,record) then
                    local details = {}
                    if ref.kind~="quest" then
                        details[1]=ref.sourceVerified and T("Published Forever source; not current stock.") or L.captured
                    end
                    local dungeon
                    if source and text(source.dungeonID) and PC.Dungeons and PC.Dungeons.GetName then
                        dungeon=PC.Dungeons:GetName(source.dungeonID)
                        if text(dungeon) and dungeon~="" then details[#details+1]=dungeon end
                    end
                    if requirement then details[#details+1]=requirement end
                    if seasonal then details[#details+1]=seasonal end
                    if ref.cost then details[#details+1]=L.cost..": "..self:FormatCost(ref.cost) end
                    if source and source.approximate then details[#details+1] = L.approximate
                    elseif point and ref.kind~="quest" then
                        details[#details+1] = L.spawn
                    end
                    if record.requiredSkill and not (record.borrowed and record.borrowed.requiredSkill) and not (record.requiredSkillProvenance and record.requiredSkillProvenance.reference) then
                        local profID=professionID or record.professionID
                        details[#details+1]=L.requires:format(self.professionNames[profID] or tostring(profID),record.requiredSkill)
                        if ref.kind~="quest" then details[#details+1]=L.skillOnly end
                    end
                    local row = {id=record.id .. ":" .. ref.kind .. ":" .. ref.sourceID .. ":" .. (point and point.mapID or 0),
                        label=(ref.startItemID and T("Quest") or L[ref.kind] or ref.kind) .. ": " .. clean(name, "#" .. ref.sourceID), name=clean(name,"#" .. ref.sourceID),
                        kind=ref.kind, sourceID=ref.sourceID, npcID=npcID,
                        dungeon=dungeon, zoneMapID=source and source.zoneMapID, requirement=requirement, seasonal=seasonal,
                        details=details, borrowed=ref.borrowed, confirmed=ref.confirmed, cost=ref.cost,
                        approximate=source and source.approximate, reference=not ref.confirmed,
                        professionID=professionID,
                        serviceType=ref.kind=="trainer" and "profession-training" or ref.kind=="vendor" and "recipe-vendor" or nil}
                    if not available then row.available=false end
                    if point then row.mapID=point.mapID;row.x=point.x;row.y=point.y else details[#details+1]=L.noPosition end
                    rows[#rows+1]=row
                end
            end
        end
    end
    return rows
end

-- A known way to learn a recipe does not always have a waypoint.
local function addMethod(rows,kind,id,label)
    rows[#rows+1]={id=id,kind=kind,label=label,name=label,confirmed=true}
end

local function addVisitedVendors(self,record,rows,summary)
    -- Only consult this character's visits on demand, by exact teaching item.
    local visits=PC.Sources and PC.Sources.store and PC.Sources.store.records
    if not visits or not enabled("observeSources") then return end
    local key="item:"..record.itemID
    local alternate=record.alternateItemID and "item:"..record.alternateItemID
    for _,visit in pairs(visits) do
        if visit.kind=="vendor" and visit.offers and (visit.offers[key] or alternate and visit.offers[alternate])
            and (not PC.Availability or PC.Availability:IsAvailable(visit.npcID)) then
            local npc=self.data.sources["npc:"..visit.npcID]
            if npc and npc.faction and self.faction and self.faction~=npc.faction then
                if rows then rows.otherFaction=true end
            elseif PC:IsSourceEnabled("vendor") then
                if summary then return true end
                rows[#rows+1]={id=visit.id,kind="vendor",sourceID=visit.npcID,npcID=visit.npcID,
                    name=visit.label,label=L.vendor..": "..visit.label,mapID=visit.mapID,x=visit.x,y=visit.y,
                    confirmed=true,approximate=true,details={L.captured,L.approximate}}
            elseif rows then
                rows.filtered=true
            end
        end
    end
end

-- Only inspect method types for visible rows. Names, waypoints, quest
-- locations and item data are resolved on hover or selection.
function Professions:RecipeMethod(spell)
    local record=self.data.recipes[spell]
    if not record then return end
    local first,other,opposite
    for _,ref in ipairs(record.sources or {}) do
        if ref.confirmed and PC:IsSourceEnabled(ref.kind) then
            local _,_,excluded=sourceInfo(self,ref)
            if excluded then opposite=true
            elseif first and first~=ref.kind then other=true else first=ref.kind end
        end
    end
    if not first and record.itemID and PC:IsSourceEnabled("vendor") and addVisitedVendors(self,record,nil,true) then first="vendor" end
    local special=record.autoTaught and "automatic" or record.craftedBy and "crafted"
        or (record.worldDrop or record.dropAreas) and PC:IsSourceEnabled("drop") and (record.fished and "fishing" or "drop")
    if special and first and first~=special then other=true end
    local kind=first or special or nil
    -- Keep the method nil for hints. There is no confirmed local offer.
    if not kind and opposite and self.data.factionItems then
        local tradeable=self.data.factionItems[record.itemID]
        if tradeable then return nil,T("Neutral AH"),"auction" end
        if tradeable==false then return nil,factionLabel(self) end
    end
    local label=kind=="quest" and T("Quest") or kind=="automatic" and T("Automatic")
        or kind=="crafted" and T("Crafted") or kind=="fishing" and T("Fishing") or L[kind]
    return kind, label and (other and label.." +" or label) or "—"
end

function Professions:GetRecipeSources(spell)
    local record = integer(spell) and self.data.recipes[spell]
    if not record or not self:IsEnabled() then return {} end
    local rows=self:SourceRows(record)
    if #rows==0 and record.itemID then addVisitedVendors(self,record,rows) end
    for _,row in ipairs(rows) do
        local zone=row.zoneMapID or row.mapID
        local area=row.dungeon or zone and PC.GetMapName and PC:GetMapName(zone)
        if area and area~="" then row.summary=row.label.." · "..area end
    end
    if record.autoTaught then
        addMethod(rows,"automatic",spell,L.auto)
    elseif record.craftedBy then
        local plan=self.data.recipes[record.craftedBy]
        addMethod(rows,"crafted",plan.id,self:GetProfessionName(plan.professionID).." · "..self:GetName(plan))
    end
    if record.worldDrop or record.dropAreas then
        if PC:IsSourceEnabled("drop") then
            if record.worldDrop then
                table.insert(rows,1,{id="world",kind="drop",label=L.worldDrop,name=L.worldDrop,confirmed=true})
            end
            for _,area in ipairs(record.dropAreas or {}) do
                local name=integer(area) and PC:GetMapName(area) or PC.Dungeons:GetName(area)
                local label=record.fished and T("Fishing") or L.drop
                addMethod(rows,"drop","area:"..area,label..": "..name)
            end
        else
            rows.filtered=true
        end
    end
    if #rows>0 then
        rows.origin=nil
    elseif rows.origin and self.data.factionItems[record.itemID] then
        rows.hint=T("Players may sell this recipe at the neutral auction house in Booty Bay.")
    elseif rows.filtered and not rows.origin then
        rows.hint=T("Sources hidden by filters.")
    elseif rows.otherFaction then
        rows.hint=T("No known source for your faction.")
    else
        rows.hint=T("No confirmed Forever source.")
        if record.itemID then
            local item=TeachingItemName(record.itemID)
            rows.item=item~="" and item or T("Item #")..record.itemID
        end
    end
    return rows
end

local skillDetails={L.skillOnly}
function Professions:List(includeSources)
    if includeSources==false and self.listCache and self.listFaction==self.faction and self:IsEnabled() then return self.listCache end
    local rows = {}
    if not self:IsEnabled() or not self.store then return rows end
    for spell,record in pairs(self.data.recipes) do
        local professionID=self:OwnProfession(record)
        if professionID then
            local known=self:GetKnown(spell)
            -- The recipe list needs names and learned state. Expand locations
            -- only for callers that actually display or choose those sources.
            local required=not (record.borrowed and record.borrowed.requiredSkill or record.requiredSkillProvenance and record.requiredSkillProvenance.reference) and record.requiredSkill or nil
            local row={id=spell,name=self:GetName(record),professionID=professionID,professionName=self:GetProfessionName(professionID),
                category=self.data.recipeCategories and self.data.recipeCategories[spell],skillRequired=required,requiredSkill=required,
                known=known,itemID=record.itemID,craftedItemID=record.craftedItemID,
                requiredLevel=record.requiredLevel,details=skillDetails}
            if includeSources~=false then
                row.sources=self:GetRecipeSources(spell)
                row.skillReady=self:GetSkillReady(record,professionID)
                row.borrowed,row.autoTaught,row.sourceTotals=record.borrowed,record.autoTaught,record.sourceTotals
                row.status=known==true and L.known or known==false and L.missing or nil
            end
            rows[#rows+1]=row
        end
    end
    table.sort(rows,function(a,b) if a.name==b.name then return a.id<b.id end return a.name<b.name end)
    if includeSources==false then self.listCache,self.listFaction=rows,self.faction end
    return rows
end

-- Only immutable locations are indexed. Evaluate ownership, faction,
-- season, skill, known state and settings at display time.
function Professions:RecipesOnMap(mapID)
    if not mapID then return self.data.recipes end
    if not self.recipesByMap or self.indexedCatalog~=self.data.recipes then
        local maps={}
        for _,record in pairs(self.data.recipes) do
            for _,ref in ipairs(record.sources or {}) do
                if ref.confirmed and not (ref.kind=="trainer" and ref.sourceVerified) then
                    local source,quest=sourceInfo(self,ref)
                    local points=sourceLocations(source,quest)
                    if points then
                        for _,point in ipairs(points) do
                            if ref.kind=="quest" and PC.GetQuestPoint then point=PC:GetQuestPoint(point) end
                            local id=point and point.mapID
                            if id then
                                local group=maps[id]
                                if not group then group={};maps[id]=group end
                                if group[#group]~=record then group[#group+1]=record end
                            end
                        end
                    end
                end
            end
        end
        self.recipesByMap,self.indexedCatalog=maps,self.data.recipes
    end
    return self.recipesByMap[mapID]
end

function Professions:GetEntries(mapID)
    local entries,grouped={},{}
    if not self:IsEnabled() or not self.store or mapID ~= nil and not integer(mapID) then return entries end
    local ranks=PC.ProfessionRanks
    for _,record in pairs(self:RecipesOnMap(mapID) or {}) do
        local spell=record.id
        local matches,known,owned=self:MatchesRecipe(record)
        if matches and (not ranks or ranks:CanMarkSpell(spell)) then
            for _,source in ipairs(self:SourceRows(record,mapID,nil,true,owned)) do
                if source.mapID and (not mapID or source.mapID==mapID) then
                    local key=sourceKey(source.kind,source.sourceID) .. ":" .. source.mapID .. ":" .. source.kind
                    local entry=grouped[key]
                    if not entry then
                        entry={id="catalog:"..key,mapID=source.mapID,x=source.x,y=source.y,label=source.label,kind=source.kind,npcID=source.npcID,
                            sourceID=source.kind=="quest" and source.sourceID or nil,
                            details={unpack(source.details)},reference=source.reference,approximate=source.approximate,recipeCount=0,
                            professionIDs={},serviceType=source.serviceType}
                        grouped[key]=entry;entries[#entries+1]=entry
                    end
                    entry.recipeCount=entry.recipeCount+1
                    if source.professionID then
                        local found=false
                        for _,id in ipairs(entry.professionIDs) do if id==source.professionID then found=true;break end end
                        if not found then entry.professionIDs[#entry.professionIDs+1]=source.professionID end
                    end
                    if entry.recipeCount<=4 then
                        local status=known==true and L.known or known==false and L.missing or nil
                        entry.details[#entry.details+1]=self:GetName(record)..(status and " — "..status or "")
                    end
                end
            end
        end
    end
    for _,entry in ipairs(entries) do
        table.sort(entry.professionIDs)
        if #entry.professionIDs==1 then entry.professionID=entry.professionIDs[1] end
        if entry.recipeCount>4 then entry.details[#entry.details+1]=L.more:format(entry.recipeCount-4) end
    end
    if mapID and ranks and ranks.data and PC:IsSourceEnabled("trainer") then ranks:AppendMapTrainers(entries,mapID) end
    table.sort(entries,function(a,b) return a.id<b.id end)
    return entries
end

function Professions:GetNPCOffers(npcID)
    local offers={}
    if not self:IsEnabled() or not self.store or not integer(npcID) then return offers end
    if PC.Availability and not PC.Availability:IsAvailable(npcID) then return offers end
    for _,record in ipairs(self:GetRecipesForNPC(npcID)) do
        local spell=record.id
        local matches,known,professionID=self:MatchesRecipe(record)
        if matches and known==false then
            for _,ref in ipairs(record.sources or {}) do
                if ref.sourceID==npcID and PC:IsSourceEnabled(ref.kind) and (ref.kind=="trainer" or ref.kind=="vendor") and ref.confirmed==true then
                    local source=self.data.sources["npc:"..npcID]
                    if not source or not source.faction or not self.faction or source.faction==self.faction then
                        offers[#offers+1]={id=spell,name=self:GetName(record),kind="recipe",sourceKind=ref.kind,known=false,learnable=nil,professionID=professionID,
                            requiredSkill=not (record.borrowed and record.borrowed.requiredSkill or record.requiredSkillProvenance and record.requiredSkillProvenance.reference) and record.requiredSkill or nil,
                            itemID=record.itemID,reference=false,confirmed=true,cost=ref.cost,
                            skillReady=self:GetSkillReady(record,professionID),requiredLevel=record.requiredLevel,
                            skillReference=record.borrowed and record.borrowed.requiredSkill}
                    end
                    break
                end
            end
        end
    end
    local observed=PC.Sources and PC.Sources.GetLiveTrainerOffers and PC.Sources:GetLiveTrainerOffers(npcID) or {}
    local seen={}
    for _,offer in ipairs(offers) do seen[offer.name]=true end
    for _,offer in ipairs(observed) do if not seen[offer.name] then offers[#offers+1]=offer end end
    table.sort(offers,function(a,b) return a.name<b.name end)
    return offers
end

function Professions:GetNPCLines(npcID)
    local offers=self:GetNPCOffers(npcID)
    local lines={}
    for index=1,math.min(3,#offers) do
        local offer=offers[index]
        lines[#lines+1]=offer.name .. " — " .. L.missing
        if offer.reference then lines[#lines+1]=L.reference end
        if offer.kind=="training" then lines[#lines+1]=offer.learnable and L.learnable or L.unavailable end
    end
    if #offers>3 then lines[#lines+1]=L.more:format(#offers-3) end
    return lines
end

function Professions:ListTrainers()
    local rows,seen={},{ }
    if not self:IsEnabled() or not self.store then return rows end
    local trainers={}
    for _,recipe in ipairs(self:List(false)) do
        if PC.db.recipeDisplayMode=="all" or recipe.known~=true then
            for _,source in ipairs(self:SourceRows(self.data.recipes[recipe.id],nil,"trainer",false,recipe.professionID,trainers)) do
                trainers[source.sourceID]=true
                local key="profession-trainer:"..source.sourceID..":"..(source.mapID or 0)
                if source.kind=="trainer" and not seen[key] then
                    source.id=key;rows[#rows+1]=source;seen[key]=true
                end
            end
        end
    end
    for _,entry in ipairs(PC.Sources and PC.Sources:GetEntries(nil,true) or {}) do
        if entry.kind=="trainer" and entry.id:sub(1,8)=="trainer:" then
            local key="profession-trainer:"..(entry.npcID or entry.sourceID or entry.id)..":"..(entry.mapID or 0)
            if not seen[key] then rows[#rows+1]=entry;seen[key]=true end
        end
    end
    table.sort(rows,function(a,b) return a.id<b.id end)
    return rows
end

-- Trainer names can be shared by several ranks. Only an unambiguous entry
-- or an exact spell tooltip identifies which service the player bought.
function Professions:TrainingServiceSpell(index, name, rank)
    local training = self.data.training and self.data.training[self.classToken]
    if not training or not text(name) then return end
    if not self.trainingNames then
        local names = {}
        for id in pairs(training) do
            local info = publicTable(call(C_Spell and C_Spell.GetSpellInfo, id))
            local title = info and text(info.name)
            if title and title ~= "" then
                local sub = text(call(C_Spell and C_Spell.GetSpellSubtext or GetSpellSubtext, id))
                local key = title .. "\031" .. (sub or "")
                if names[key] == nil then names[key] = id else names[key] = false end
            end
        end
        self.trainingNames = names
    end
    local id = self.trainingNames[name .. "\031" .. (text(rank) or "")]
    if id then return id end
    if index then
        local data = publicTable(call(C_TooltipInfo and C_TooltipInfo.GetTrainerService, index))
        local spellType = Enum and Enum.TooltipDataType and Enum.TooltipDataType.Spell
        if data and spellType and U.IsPublic(data.type) and data.type == spellType
            and integer(data.id) and training[data.id] then return data.id end
    end
end

function Professions:NativeTrainingKnown(spell)
    if not self:IsEnabled() or blocked() then return nil end
    local bank=Enum and Enum.SpellBookSpellBank and Enum.SpellBookSpellBank.Player
    local api=C_SpellBook
    local function readKnown(id)
        if self.store and self.store.trainedSpells[id] then return true end
        local value
        if api and type(api.IsSpellKnownOrInSpellBook)=="function" then value=call(api.IsSpellKnownOrInSpellBook,id,bank,true)
        elseif api and type(api.IsSpellKnown)=="function" then value=call(api.IsSpellKnown,id,bank)
        else value=call(IsPlayerSpell,id) end
        if isTrue(value) then return true end
        if api and bank and type(api.FindSpellBookSlotForSpell)=="function" then
            -- Include hidden and inactive-spec spells, excluding future spells and flyouts.
            local slot, foundBank = call(api.FindSpellBookSlotForSpell, id, true, false, false, true)
            if integer(slot) and U.IsPublic(foundBank) and foundBank == bank then return true end
        end
        if isFalse(value) then return false end
    end
    local value=readKnown(spell)
    if isTrue(value) then return true end
    -- Some ranks leave the spellbook when replaced by a higher rank. A
    -- known later entry in an upstream explicit override group covers it.
    for _,group in ipairs(self.data.trainingOverrides and self.data.trainingOverrides[self.classToken] or {}) do
        local found=false
        for _,other in ipairs(group) do
            if other==spell then found=true end
            if found and other~=spell then
                local otherKnown=readKnown(other)
                if isTrue(otherKnown) then return true end
            end
        end
    end
    if isFalse(value) then return false end
end

function Professions:GetTrainingSources(spell)
    local rows={}
    if not self:IsEnabled() or not PC:IsSourceEnabled("trainer") or not integer(spell) then return rows end
    local info=C_Spell and publicTable(call(C_Spell.GetSpellInfo,spell))
    local name=info and text(info.name)
    if not name then return rows end
    local subtext=C_Spell and text(call(C_Spell.GetSpellSubtext,spell)) or text(call(GetSpellSubtext,spell))
    for _,record in pairs(PC.Sources and PC.Sources.store and PC.Sources.store.records or {}) do
        if record.kind=="trainer" then
            for offerKey,offer in pairs(record.offers or {}) do
                local exactSpell=integer(offer.spellID) and offer.spellID==spell
                local exactRank=offer.name==name and (text(offer.subText) or "")== (subtext or "")
                if exactSpell or not integer(offer.spellID) and exactRank then
                    local live=PC.Sources.liveTrainerRecord
                    local current=PC.Sources.trainerOpen and live and live.id==record.id and live.offers and live.offers[offerKey]
                    rows[#rows+1]={id="observed-training:"..spell..":"..record.id,
                        mapID=record.mapID,x=record.x,y=record.y,npcID=record.npcID,sourceID=record.npcID,
                        label=record.label,kind="trainer",confirmed=true,reference=false,
                        requiredLevel=offer.requiredLevel,requiredSkill=offer.requiredRank,price=current and current.price or nil,
                        learnable=current and current.serviceType=="available" or nil,
                        details={L.captured},serviceType="class-training"}
                    break
                end
            end
        end
    end
    return rows
end

local function classQuest(hints,raceID)
    for _,hint in ipairs(hints) do
        if not hint.races then return hint end
        for _,id in ipairs(hint.races) do
            if id==raceID then return hint end
        end
    end
end

-- Power over Poison lacks giver and turn-in points in the compact catalog.
-- Both are known NPCs in the same chain. Reuse their recorded spawns.
local poisonChains={[6125]={6121,6122,6123,6124,6125},[6130]={6126,6127,6128,6129,6130}}
local poisonTurnIn={2,3,3,2,1}

function Professions:GetClassQuestSources(hint)
    local rows={}
    if not PC:IsSourceEnabled("quest") or not publicTable(hint) then return rows end
    local quests=PC.Data and PC.Data.Quests or {}
    for _,reward in ipairs(hint.quests or {}) do
        local chain=poisonChains[reward]
        local steps=chain or {reward}
        local step,active=1
        -- An accepted step is stronger evidence than a partial completion log.
        for i=#steps,1,-1 do
            active=PC.Quests and PC.Quests:Get(steps[i])
            if active then step=i;break end
        end
        local done=false
        if not active then
            for i=#steps,1,-1 do
                if isTrue(call(C_QuestLog and C_QuestLog.IsQuestFlaggedCompleted,steps[i])) then
                    done=i==#steps
                    step=math.min(i+1,#steps)
                    break
                end
            end
        end
        local id=steps[step]
        local quest=quests[id] or {}
        local target=active and PC.Quests:ChooseDestination(id)
        if target and target.confirmed and not target.reference then
            rows[#rows+1]=target
        else
            local turnIn=done or active and (active.isComplete or chain and (step==1 or step==5))
            local points=turnIn and quest.ends or quest.starts
            if chain and (not points or #points==0) then
                local giver=turnIn and poisonTurnIn[step] or (step==5 and 2 or step)
                points=(quests[chain[giver]] or {}).starts
            end
            local title=questTitle(id,quest) or L.quest
            for _,value in ipairs(points or {}) do
                local p=PC:GetQuestPoint(value)
                if p and p.confirmed and not p.reference and integer(p.mapID)
                    and U.IsNumber(p.x) and p.x>=0 and p.x<=1 and U.IsNumber(p.y) and p.y>=0 and p.y<=1 then
                    local who=text(p.name) or text(p.label)
                    rows[#rows+1]={kind="quest",sourceID=id,npcID=p.npcID,mapID=p.mapID,x=p.x,y=p.y,
                        label=who and (title.." · "..who) or title,details={L.questSpell},confirmed=true}
                end
            end
        end
    end
    return rows
end

function Professions:ListTraining(forDisplay)
    if not self:IsEnabled() or not self.store or blocked() then return {} end
    local records = PC.Sources and PC.Sources.store and PC.Sources.store.records
    if records and self.classID and not self.checkedTrainerHistory then
        self.checkedTrainerHistory = true
        local training = self.data.training and self.data.training[self.classToken] or {}
        for _, record in pairs(records) do
            local teacher = self.data.classTrainers and self.data.classTrainers[record.npcID]
            if record.kind == "trainer" and not record.professionTrainer and teacher and teacher.classID == self.classID then
                for _, offer in pairs(record.offers or {}) do
                    if offer.serviceType == "used" and not offer.professionID then
                        local id = offer.spellID or self:TrainingServiceSpell(nil, offer.name, offer.subText)
                        if id and training[id] then self.store.trainedSpells[id] = true end
                    end
                end
            end
        end
    end
    -- Reuse one class list across tab, selection and search changes. Spell
    -- and trainer events discard it, including the end of a live price quote.
    if forDisplay and self.trainingRows and self.trainingRace==self.raceID then return self.trainingRows end
    local rows={}
    for spell,record in pairs(self.data.training and self.data.training[self.classToken] or {}) do
        local allowed=(not record.race or record.race==self.raceID) and (not record.faction or record.faction==self.faction)
        local info=allowed and C_Spell and publicTable(call(C_Spell.GetSpellInfo,spell))
        local known=info and self:NativeTrainingKnown(spell)
        local sources=info and self:GetTrainingSources(spell) or {}
        if info and known~=nil then
            local name=clean(info.name,T("Spell ")..spell)
            local subtext=C_Spell and text(call(C_Spell.GetSpellSubtext,spell))
            if subtext and subtext~="" then name=name.." ("..clean(subtext)..")" end
            local requiredLevel=C_Spell and call(C_Spell.GetSpellLevelLearned,spell)
            if not U.IsNumber(requiredLevel) or requiredLevel<=0 then requiredLevel=sources[1] and sources[1].requiredLevel or record.requiredLevel end
            local requirements={}
            if U.IsNumber(requiredLevel) and requiredLevel>0 then requirements[1]=L.level:format(requiredLevel) end
            local cost,costKind,learnable
            for _,source in ipairs(sources) do
                if U.IsNumber(source.price) and source.price>=0 then
                    cost,costKind,learnable=source.price,"current",not known and source.learnable or nil;break
                end
            end
            if cost==nil and U.IsInteger(record.cost) and record.cost>=0 then cost,costKind=record.cost,"base" end
            local costText
            if cost~=nil then
                costText=(costKind=="current" and L.currentCost or L.baseCost)..": "..self:FormatCost({{g=cost}})
                requirements[#requirements+1]=costText
            end
            -- Identify a quest source without treating it as a trainer offer
            -- or changing what the spellbook says the player has learned.
            local label
            local hint=record.questHints and classQuest(record.questHints,self.raceID)
            if hint and #sources==0 and cost==nil then
                label=name.." · "..L.quest
                if hint.quests and #hint.quests==1 then
                    local id=hint.quests[1]
                    local quest=PC.Data and PC.Data.Quests and PC.Data.Quests[id]
                    local title=questTitle(id,quest)
                    if title then requirements[#requirements+1]=title end
                end
            end
            rows[#rows+1]={id=spell,name=name,label=label,questHint=label and hint,kind="training",known=known,requiredLevel=requiredLevel,
                requirements=requirements,details=requirements,trainers=sources,sources=sources,confirmed=true,reference=false,
                cost=cost,costKind=costKind,costText=costText,learnable=learnable,
                status=known and L.known or L.missing}
        end
    end
    table.sort(rows,function(a,b) if (a.requiredLevel or 0)==(b.requiredLevel or 0) then return a.id<b.id end return (a.requiredLevel or 0)<(b.requiredLevel or 0) end)
    if forDisplay and #rows>0 then self.trainingRows,self.trainingRace=rows,self.raceID end
    return rows
end

function Professions:GetSummary(existingRows, visibleCount)
    if not self:IsEnabled() then return L.disabled end
    local rows=publicTable(existingRows) or self:List(false)
    if #rows==0 then
        if next(self.own or {}) then return T("No recipes for your professions in the catalog.") end
        return L.empty
    end
    local learned, hasUnknown = 0, false
    for _,row in ipairs(rows) do
        if row.known == true then learned = learned + 1
        elseif row.known == nil then hasUnknown = true end
    end
    local summary
    if visibleCount then
        local mode = PC.db.recipeDisplayMode == "all" and T("All") or T("Missing")
        summary = mode .. " · " .. L.shown:format(visibleCount, #rows, learned)
    else
        summary = L.summary:format(#rows, learned)
    end
    return summary .. (hasUnknown and " "..L.compare or "")
end

function Professions:ReadCharacter()
    if not self:IsEnabled() or self.identityRead then return end
    local _,classToken,classID=call(UnitClass,"player")
    self.classID=integer(classID)
    self.classToken=text(classToken)
    local _,_,raceID=call(UnitRace,"player")
    self.raceID=integer(raceID)
    self.faction=text(call(UnitFactionGroup,"player"))
    self.identityRead=true
end

function Professions:Initialize()
    self.data=PC.ProfessionData or {recipes={},sources={},classTrainers={}}
    self.recipeItemIndex,self.recipeNPCIndex=nil,nil
    self:ReadCharacter()
    local saved=publicTable(PC.char.professions)
    local knowledge={}
    for spell,row in pairs(saved and publicTable(saved.knowledge) or {}) do
        row=publicTable(row)
        if integer(spell) and self.data.recipes[spell] and row and isTrue(row.known) and integer(row.professionID) then
            knowledge[spell]={known=true,professionID=row.professionID}
        end
    end
    local professions={}
    for id,row in pairs(saved and publicTable(saved.professions) or {}) do
        row=publicTable(row)
        if integer(id) and row and U.IsNumber(row.rank) and row.rank>0 then
            professions[id]={rank=row.rank,name=clean(row.name,tostring(id)),icon=integer(row.icon) or text(row.icon),maxRank=skillCap(row.maxRank,row.rank)}
        end
    end
    local trainedSpells = {}
    for id, purchased in pairs(saved and publicTable(saved.trainedSpells) or {}) do
        if integer(id) and isTrue(purchased) then trainedSpells[id] = true end
    end
    self.store={version=2,knowledge=knowledge,professions=professions,trainedSpells=trainedSpells};PC.char.professions=self.store
    if blocked() then self:RefreshProfessions() end
    PC:RegisterEvent("TRADE_SKILL_SHOW",function() self.tradeOpen=true;self.craftOpen=false;self:ScanKnowledge() end)
    if type(GetNumCrafts)=="function" then
        PC:RegisterEvent("CRAFT_SHOW",function() self.tradeOpen=true;self.craftOpen=true;self:ScanKnowledge() end)
        PC:RegisterEvent("CRAFT_CLOSE",function() self.tradeOpen=false;self.craftOpen=false end)
        PC:RegisterEvent("CRAFT_UPDATE",function() if self.craftOpen then self:ScanKnowledge() end end)
    end
    local function queueScan()
        if self.scanPending or not (self.tradeOpen or self.knowledgeDirty or self.refreshPending) then return end
        if not C_Timer or not C_Timer.After then self:ScanKnowledge();return end
        self.scanPending=true
        C_Timer.After(0,function()
            if self.scanPending then self:ScanKnowledge() end
        end)
    end
    PC:RegisterEvent("TRADE_SKILL_DATA_SOURCE_CHANGED",queueScan)
    PC:RegisterEvent("TRADE_SKILL_CLOSE",function() self.tradeOpen=false;self.craftOpen=false;self.scanPending=nil end)
    PC:RegisterEvent("TRADE_SKILL_LIST_UPDATE",queueScan)
    local function learningChanged(event)
        self.trainingRows,self.trainingNames=nil,nil
        self.knowledgeDirty=true
        if not self:IsEnabled() then return end
        if blocked() then
            self.refreshPending=true
            -- Public own skill limits can update inside a dungeon as well
            -- (for example at Annora), without scanning recipe knowledge.
            if event=="SKILL_LINES_CHANGED" and self:RefreshProfessions() then self:Changed() end
            return
        end
        if not self:ScanKnowledge() then self:Changed() end
    end
    PC:RegisterEvent("SKILL_LINES_CHANGED",learningChanged)
    PC:RegisterEvent("SPELLS_CHANGED",learningChanged)
    local function trainingChanged()
        self.trainingRows, self.trainingNames = nil, nil
        if self:IsEnabled() then PC:Fire("PROFESSION_CATALOG_CHANGED") end
    end
    PC:RegisterEvent("ACTIVE_TALENT_GROUP_CHANGED", trainingChanged)
    PC:RegisterEvent("LEARNED_SPELL_IN_SKILL_LINE", function(_, id)
        local live = PC.Sources and PC.Sources.liveTrainerRecord
        if live and not live.professionTrainer and integer(id) then
            for _, offer in pairs(live.offers) do
                if offer.spellID == id and not offer.professionID and offer.serviceType == "available" then
                    self.store.trainedSpells[id] = true
                    break
                end
            end
        end
        trainingChanged()
    end)
    PC:RegisterEvent("PLAYER_LEVEL_UP",function() if self:IsEnabled() then self:Changed() end end)
    PC:RegisterEvent("NEW_RECIPE_LEARNED",function(_,spell)
        if not self:IsEnabled() then self.knowledgeDirty=true;return end
        if blocked() then
            if integer(spell) and self.data.recipes[spell] then
                self.pendingLearned=self.pendingLearned or {};self.pendingLearned[spell]=true
            end
            self.refreshPending=true;return
        end
        local record=integer(spell) and self.data.recipes[spell]
        local professionID=record and self:OwnProfession(record)
        if professionID and self:SetKnown(spell,true,professionID) then self:Changed() end
    end)
    local function refresh()
        if self:IsEnabled() and (self.refreshPending or self.knowledgeDirty) and not blocked() then self:ScanKnowledge() end
    end
    PC:RegisterEvent("PLAYER_REGEN_ENABLED",refresh)
    PC:RegisterEvent("PLAYER_ENTERING_WORLD",function() self.trainingRows=nil;self.refreshPending=true;refresh() end)
    PC:RegisterEvent("SPELL_DATA_LOAD_RESULT",function(_,spell)
        local spells=self.data.training and self.data.training[self.classToken]
        if integer(spell) and spells and spells[spell] then
            self.checkedTrainerHistory = nil
            trainingChanged()
        end
    end)
    PC:RegisterCallback("SOURCES_CHANGED",function() self.trainingRows=nil;self:ScanObservedKnowledge() end)
    PC:RegisterCallback("SETTINGS_CHANGED",function(key)
        local sourceSetting = PC:IsSourceSetting(key)
        if key and not sourceSetting and key~="enableProfessions" and key~="observeSources" and key~="recipeDisplayMode" then return end
        if sourceSetting or key=="recipeDisplayMode" then
            -- The cached recipe snapshot contains every learned state and no locations.
            PC:Fire("PROFESSIONS_CHANGED")
            return
        end
        if not self:IsEnabled() then
            if self.pendingLearned then self.knowledgeDirty=true end
            self.pendingLearned=nil
        end
        if not self:IsEnabled() or not self:ScanKnowledge() then self:Changed() end
    end)
    self:ScanKnowledge()
end
