local addonName, PC = ...
local T = PC.Translate or function(text) return text end

local Sources = { merchantOpen = false, trainerOpen = false }
PC.Sources = Sources
PC.professionIconSize = 14 -- visible texture size on both maps
PC:RegisterModule("Sources", Sources)

local U = PC.Util

local L = {
    observed = T("Observed on the last visit; not current stock."),
    near = T("Recorded near the visited NPC."),
    known = T("Already known"),
    available = T("Learnable when visited"),
    unavailable = T("Not yet learnable when visited"),
    trainer = T("Trainer"),
    vendor = T("Recipe vendor"),
    more = T("%d more offers"),
}

-- Recipe item subclasses are stable client constants, not source locations.
-- Books without a proven profession relation are retained but not presented
-- as recipes for the player's profession.
local recipeProfessions = {
    [1] = 165, [2] = 197, [3] = 202, [4] = 164, [5] = 185,
    [6] = 171, [7] = 129, [8] = 333, [9] = 356,
    [10] = 755, [11] = 773,
}
local professionIDs = { 164, 165, 171, 182, 185, 186, 197, 202, 333, 356, 393, 129, 755, 773 }
-- Native client assets only. The character's own GetProfessionInfo icon wins
-- when available; these stable classic icons cover clients with skill-line
-- information but no profession-book enumeration.
local professionIcons = {
    [129]="Spell_Holy_SealOfSacrifice",[164]="Trade_BlackSmithing",[165]="Trade_LeatherWorking",
    [171]="Trade_Alchemy",[182]="Trade_Herbalism",[185]="INV_Misc_Food_15",[186]="Trade_Mining",
    [197]="Trade_Tailoring",[202]="Trade_Engineering",[333]="Trade_Engraving",[356]="Trade_Fishing",
    [393]="INV_Misc_Pelt_Wolf_01",[755]="INV_Misc_Gem_01",[773]="INV_Inscription_Tradeskill01",
}
local professionLabels = {
    [129]=T("First Aid"),[164]=T("Blacksmithing"),[165]=T("Leatherworking"),
    [171]=T("Alchemy"),[182]=T("Herbalism"),[185]=T("Cooking"),[186]=T("Mining"),
    [197]=T("Tailoring"),[202]=T("Engineering"),[333]=T("Enchanting"),
    [356]=T("Fishing"),[393]=T("Skinning"),[755]=T("Jewelcrafting"),[773]=T("Inscription"),
}
local classTokens = {[1]="WARRIOR",[2]="PALADIN",[3]="HUNTER",[4]="ROGUE",[5]="PRIEST",[6]="DEATHKNIGHT",[7]="SHAMAN",[8]="MAGE",[9]="WARLOCK",[11]="DRUID"}
local classLabels = {
    WARRIOR=T("Warrior"),PALADIN=T("Paladin"),HUNTER=T("Hunter"),ROGUE=T("Rogue"),
    PRIEST=T("Priest"),DEATHKNIGHT=T("Death Knight"),SHAMAN=T("Shaman"),
    MAGE=T("Mage"),WARLOCK=T("Warlock"),DRUID=T("Druid"),
}
local classCoords = {
    WARRIOR={0,.25,0,.25},MAGE={.25,.49609375,0,.25},ROGUE={.49609375,.7421875,0,.25},DRUID={.7421875,.98828125,0,.25},
    HUNTER={0,.25,.25,.5},SHAMAN={.25,.49609375,.25,.5},PRIEST={.49609375,.7421875,.25,.5},WARLOCK={.7421875,.98828125,.25,.5},
    PALADIN={0,.25,.5,.75},DEATHKNIGHT={.25,.5,.5,.75},
}
local MAX_ROWS, MAX_RECORDS = 512, 256
local function enabled(key)
    if type(PC.IsFeatureEnabled)=="function" then return PC:IsFeatureEnabled(key) end
    return not PC.db or PC.db.enabled~=false and PC.db[key]~=false
end
local function professionsEnabled() return enabled("enableProfessions") end
local function observeEnabled() return professionsEnabled() and enabled("observeSources") end
local sourceSettings={vendor="showVendorSources",trainer="showTrainerSources",drop="showDropSources",quest="showQuestSources",object="showObjectSources",container="showObjectSources"}
local function sourceEnabled(kind)
    if type(PC.IsSourceEnabled)=="function" then return PC:IsSourceEnabled(kind) end
    return professionsEnabled() and sourceSettings[kind] and enabled(sourceSettings[kind]) or false
end

local function publicString(value)
    return U.IsPublic(value) and type(value) == "string" and value or nil
end

local function publicTable(value)
    return U.IsPublic(value) and type(value) == "table" and value or nil
end

local function number(value)
    return U.IsNumber(value) and value or nil
end

function Sources:GetProfessionIcon(id)
    if not number(id) or not professionIcons[id] then return end
    local icons = PC.Professions and PC.Professions.professionIcons
    local native = icons and icons[id]
    if number(native) and native > 0 or publicString(native) and native ~= "" then return native end
    return "Interface\\Icons\\" .. professionIcons[id]
end

-- Pure presentation lookup: no inventory, spellbook, coordinates or trainer
-- scans on hover/acquisition. Service identity is separate from NPC identity
-- and does not assert that an unvisited teacher has something learnable now.
function Sources:GetMapPresentation(record)
    record=publicTable(record)
    if not record then return nil end
    local kind=publicString(record.kind)
    if kind~="trainer" and kind~="vendor" then return nil end
    local catalog=PC.Professions
    local token=number(record.classID) and classTokens[record.classID]
    if kind=="trainer" and token and publicString(record.serviceType)=="class-training" then
        local coords=publicTable(CLASS_ICON_TCOORDS) and publicTable(CLASS_ICON_TCOORDS[token]) or classCoords[token]
        local copy={}
        for i=1,4 do
            if not number(coords and coords[i]) or coords[i]<0 or coords[i]>1 then copy=nil;break end
            copy[i]=coords[i]
        end
        if copy then
            local names=publicTable(LOCALIZED_CLASS_NAMES_MALE)
            local name=names and publicString(names[token]) or classLabels[token] or token
            return {texture="Interface\\TargetingFrame\\UI-Classes-Circles",texCoord=copy,
                label=T("Class trainer: ")..name}
        end
    end
    local ids,seen={},{}
    local function add(id)
        if number(id) and professionIcons[id] and not seen[id] then ids[#ids+1]=id;seen[id]=true end
    end
    add(record.professionID)
    for _,id in ipairs(publicTable(record.professionIDs) or {}) do add(id) end
    table.sort(ids)
    local names={}
    for _,id in ipairs(ids) do
        local name=catalog and catalog.professionNames and publicString(catalog.professionNames[id])
        names[#names+1]=name or professionLabels[id]
    end
    local prefix=kind=="vendor" and T("Recipes") or T("Profession trainer")
    if publicString(record.serviceType)=="profession-rank"then prefix=T("Profession rank")end
    local label=#names>0 and prefix..": "..table.concat(names,", ") or kind=="vendor" and L.vendor or L.trainer
    local texture = #ids == 1 and self:GetProfessionIcon(ids[1])
    return {texture=texture or "Interface\\Icons\\INV_Misc_Gear_01",label=label}
end

local function call(fn, ...)
    if type(fn) ~= "function" then return nil end
    local ok, a, b, c, d, e, f, g, h, i, j, k, l, m, n = pcall(fn, ...)
    if not ok then return nil end
    return a, b, c, d, e, f, g, h, i, j, k, l, m, n
end

local function observedAt()
    return number(call(time)) or 0
end

local function integer(value, minimum)
    return number(value) and value % 1 == 0 and value >= (minimum or 0) and value or nil
end

-- SavedVariables are user-editable and can outlive old alpha builds. Retain
-- valid observations and discard malformed rows before any UI consumes them.
local function sanitizeStore(store)
    local records, knownRecipes, count = {}, {}, 0
    for itemID, known in pairs(publicTable(store.knownRecipes) or {}) do
        if integer(itemID, 1) and U.IsPublic(known) and known == true then knownRecipes[itemID] = true end
    end
    for _, raw in pairs(publicTable(store.records) or {}) do
        raw = publicTable(raw)
        local kind = raw and publicString(raw.kind)
        if raw and (kind == "vendor" or kind == "trainer")
            and integer(raw.npcID, 1) and integer(raw.mapID, 1)
            and number(raw.x) and raw.x >= 0 and raw.x <= 1
            and number(raw.y) and raw.y >= 0 and raw.y <= 1 and publicString(raw.label) then
            local record = {
                id = kind .. ":" .. raw.npcID .. ":" .. raw.mapID,
                npcID = raw.npcID, mapID = raw.mapID, x = raw.x, y = raw.y,
                label = raw.label, kind = kind, observedAt = number(raw.observedAt) or 0,
                confirmedRelevant = U.IsPublic(raw.confirmedRelevant) and raw.confirmedRelevant == true or false,
                professionTrainer = U.IsPublic(raw.professionTrainer) and raw.professionTrainer == true or false,
                offers = {},
            }
            local rows = 0
            for _, offer in pairs(publicTable(raw.offers) or {}) do
                offer = publicTable(offer)
                if offer and publicString(offer.name) then
                    local cleaned = {
                        name = offer.name, price = number(offer.price),
                        requiredLevel = number(offer.requiredLevel),
                        requiredSkill = publicString(offer.requiredSkill), requiredRank = number(offer.requiredRank),
                        subText = publicString(offer.subText), professionID = integer(offer.professionID, 1),
                        spellID = integer(offer.spellID, 1),
                        professionName = publicString(offer.professionName), subClassID = integer(offer.subClassID),
                        seenStock = number(offer.seenStock),
                        extendedCost = U.IsPublic(offer.extendedCost) and offer.extendedCost == true or false,
                    }
                    if kind == "vendor" and integer(offer.itemID, 1) then
                        cleaned.itemID = offer.itemID
                        record.offers["item:" .. offer.itemID] = cleaned
                        rows = rows + 1
                    elseif kind == "trainer" and publicString(offer.serviceType)
                        and (offer.serviceType == "available" or offer.serviceType == "unavailable" or offer.serviceType == "used") then
                        cleaned.serviceType = offer.serviceType
                        record.offers[offer.name .. "\031" .. (cleaned.subText or "")] = cleaned
                        rows = rows + 1
                    end
                end
                if rows >= MAX_ROWS then break end
            end
            if next(record.offers) then records[record.id] = record; count = count + 1 end
        end
        if count >= MAX_RECORDS then break end
    end
    store.records, store.knownRecipes = records, knownRecipes
end

local function npcIDFromGUID(guid)
    guid = publicString(guid)
    if not guid then return nil end
    local kind = guid:match("^([^-]+)")
    if kind ~= "Creature" and kind ~= "Vehicle" then return nil end
    local id = tonumber(guid:match("^[^-]+%-[^-]+%-[^-]+%-[^-]+%-[^-]+%-(%d+)%-"))
    return id and id > 0 and id or nil
end

function Sources:IsBlocked()
    if not professionsEnabled() then return true end
    if PC:IsCombat() then return true end
    if type(IsInInstance) ~= "function" then return true end
    local inside = call(IsInInstance)
    return not U.IsPublic(inside) or inside ~= false
end

function Sources:RefreshProfessions()
    if not professionsEnabled() then return end
    local professions, names = {}, {}
    local catalog=PC.Professions
    if catalog and type(catalog.RefreshProfessions)=="function" and publicTable(catalog.own) then
        -- The profession module owns the validated character snapshot, including
        -- temporary login/API gaps and explicit unlearning. Reuse that evidence
        -- instead of scanning the same skills again and clearing good knowledge
        -- just because one of the public getters temporarily returns nothing.
        for skillID,rank in pairs(catalog.own) do
            if integer(skillID,1) and number(rank) and rank>0 then
                professions[skillID]=rank
                local name=publicString(catalog.professionNames and catalog.professionNames[skillID])
                if name then names[name]=skillID end
            end
        end
    else
        -- Standalone/older hosts without the character catalogue.
        if C_SkillInfo and type(C_SkillInfo.GetSkillLineInfoByID) == "function" then
            for _, skillID in ipairs(professionIDs) do
                local info = publicTable(call(C_SkillInfo.GetSkillLineInfoByID, skillID))
                if info and number(info.rank) and info.rank > 0 then
                    professions[skillID] = info.rank
                    local name = publicString(info.name)
                    if name then names[name] = skillID end
                end
            end
        end
        if type(GetProfessions) == "function" and type(GetProfessionInfo) == "function" then
            local indices = { call(GetProfessions) }
            for _, index in pairs(indices) do
                if number(index) then
                    local name, _, rank, _, _, _, skillID = call(GetProfessionInfo, index)
                    if number(skillID) and number(rank) and rank > 0 then
                        professions[skillID] = rank
                        name = publicString(name)
                        if name then names[name] = skillID end
                    end
                end
            end
        end
        local linked=C_TradeSkillUI and call(C_TradeSkillUI.IsTradeSkillLinked)
        local guild=C_TradeSkillUI and call(C_TradeSkillUI.IsTradeSkillGuild)
        if self.tradeOpen and U.IsPublic(linked) and linked==false and U.IsPublic(guild) and guild==false
            and C_TradeSkillUI and type(C_TradeSkillUI.GetBaseProfessionInfo) == "function" then
            local info = publicTable(call(C_TradeSkillUI.GetBaseProfessionInfo))
            if info and number(info.professionID) and number(info.skillLevel) and info.skillLevel > 0 then
                professions[info.professionID] = info.skillLevel
                local name = publicString(info.professionName)
                if name then names[name] = info.professionID end
            end
        end
    end
    -- Clear positive recipe evidence if a profession was removed. A profession
    -- can later be learned again without keeping its old recipe collection.
    if self.professions and self.store then
        for skillID in pairs(self.professions) do
            if not professions[skillID] then
                self.store.knownRecipes = {}
                break
            end
        end
    end
    self.professions, self.professionNames = professions, names
end

function Sources:GetContext(kind)
    if not observeEnabled() then return nil end
    if self:IsBlocked() then return nil end
    local mapID, x, y = PC:GetPlayerPosition()
    if not integer(mapID, 1) or not number(x) or not number(y)
        or x < 0 or x > 1 or y < 0 or y > 1 then return nil end
    local npcID = npcIDFromGUID(call(UnitGUID, "npc"))
    local name = publicString(call(UnitName, "npc"))
    if not npcID or not name then return nil end
    return {
        id = kind .. ":" .. npcID .. ":" .. mapID,
        npcID = npcID, label = name, kind = kind,
        mapID = mapID, x = x, y = y, observedAt = observedAt(),
    }
end

local function getItemInfo(itemID)
    local fn = C_Item and C_Item.GetItemInfo or GetItemInfo
    if type(fn) ~= "function" then return nil end
    local name, link, _, _, _, _, subType, _, _, _, _, classID, subClassID = call(fn, itemID)
    if not publicString(name) or not number(classID) then
        Sources.requestedItems = Sources.requestedItems or {}
        if not Sources.requestedItems[itemID] and C_Item and type(C_Item.RequestLoadItemDataByID) == "function" then
            Sources.requestedItems[itemID] = true
            call(C_Item.RequestLoadItemDataByID, itemID)
        end
        return nil
    end
    local recipeClass = Enum and Enum.ItemClass and number(Enum.ItemClass.Recipe) or 9
    if classID ~= recipeClass then return nil end
    return publicString(name), publicString(link), number(subClassID), publicString(subType)
end

function Sources:ReadRecipeEvidence(itemID, merchantIndex)
    if not observeEnabled() then return end
    if not C_TooltipInfo then return end
    local data
    if merchantIndex and type(C_TooltipInfo.GetMerchantItem) == "function" then
        data = publicTable(call(C_TooltipInfo.GetMerchantItem, merchantIndex))
    elseif type(C_TooltipInfo.GetItemByID) == "function" then
        data = publicTable(call(C_TooltipInfo.GetItemByID, itemID))
    end
    if not data or not publicTable(data.lines) then return end
    local knownText = publicString(_G.ITEM_SPELL_KNOWN)
    if not knownText then return end
    for _, line in ipairs(data.lines) do
        line = publicTable(line)
        local text = line and publicString(line.leftText)
        if text then
            text = text:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")
            if text == knownText then
                if not self.store.knownRecipes[itemID] then self.evidenceChanged = true end
                self.store.knownRecipes[itemID] = true
                return
            end
        end
    end
    -- Absence of "Already known" is not evidence that a recipe is unlearned.
end

function Sources:GetMerchantOffer(index)
    if not observeEnabled() then return nil end
    local itemID = number(call(GetMerchantItemID, index))
    local link = publicString(call(GetMerchantItemLink, index))
    if not itemID and link then itemID = tonumber(link:match("item:(%d+)")) end
    if not itemID then return nil end
    local name, _, subClassID, subType = getItemInfo(itemID)
    if not name then return nil end
    local info
    if C_MerchantFrame and type(C_MerchantFrame.GetItemInfo) == "function" then
        info = publicTable(call(C_MerchantFrame.GetItemInfo, index))
    elseif type(GetMerchantItemInfo) == "function" then
        local oldName, texture, price, stackCount, numAvailable, isPurchasable, isUsable, extended = call(GetMerchantItemInfo, index)
        if publicString(oldName) then
            info = { price = price, numAvailable = numAvailable, stackCount = stackCount,
                isPurchasable = isPurchasable, isUsable = isUsable, hasExtendedCost = extended }
        end
    end
    self:ReadRecipeEvidence(itemID, index)
    return {
        itemID = itemID, name = name, subClassID = subClassID,
        professionID = subClassID and recipeProfessions[subClassID] or nil,
        professionName = subType,
        price = info and number(info.price) or nil,
        seenStock = info and number(info.numAvailable) or nil,
        extendedCost = info and U.IsPublic(info.hasExtendedCost) and info.hasExtendedCost == true or false,
    }
end

local function sameOffer(a, b)
    if not a or not b then return false end
    for _, key in ipairs({ "itemID", "spellID", "name", "professionID", "professionName", "price", "seenStock", "extendedCost", "serviceType", "requiredLevel", "requiredSkill", "requiredRank", "subText" }) do
        if a[key] ~= b[key] then return false end
    end
    return true
end

function Sources:SaveRecord(context, offers)
    if not observeEnabled() then return false end
    local previous = self.store.records[context.id]
    local changed = previous == nil or self.evidenceChanged == true
    self.evidenceChanged = nil
    if previous then
        -- Revisited NPC offers may be filtered or temporarily out of stock.
        -- Retain previous observations, never claim a partial visit is a full list.
        for key, offer in pairs(previous.offers or {}) do
            if not offers[key] then offers[key] = offer end
        end
        if previous.label ~= context.label then changed = true end
        if previous.confirmedRelevant ~= context.confirmedRelevant
            or previous.professionTrainer ~= context.professionTrainer then changed = true end
        for key, offer in pairs(offers) do
            if not sameOffer(offer, previous.offers and previous.offers[key]) then changed = true end
        end
    end
    context.offers = offers
    self.store.records[context.id] = context
    local count, oldestKey, oldestTime = 0, nil, math.huge
    for key, record in pairs(self.store.records) do
        count = count + 1
        if key ~= context.id and (record.observedAt or 0) < oldestTime then
            oldestKey, oldestTime = key, record.observedAt or 0
        end
    end
    if count > MAX_RECORDS and oldestKey then self.store.records[oldestKey] = nil; changed = true end
    if changed then PC:Fire("SOURCES_CHANGED") end
    return changed
end

function Sources:CaptureMerchant()
    if not observeEnabled() or not self.merchantOpen or not self.store then return end
    if self:IsBlocked() then self.merchantPending=true;self.refreshPending=true;return end
    self.merchantPending=nil
    local context = self:GetContext("vendor")
    if not context then return end
    local count = number(call(GetMerchantNumItems))
    if not count or count < 0 then return end
    local offers = {}
    for index = 1, math.min(count, MAX_ROWS) do
        local offer = self:GetMerchantOffer(index)
        if offer then offers["item:" .. offer.itemID] = offer end
    end
    -- Avoid recording unrelated merchants with no observed recipe items.
    if next(offers) or self.store.records[context.id] then self:SaveRecord(context, offers) end
end

function Sources:CaptureTrainer()
    if not observeEnabled() or not self.trainerOpen or not self.store then return end
    if self:IsBlocked() then self.trainerPending=true;self.refreshPending=true;return end
    self.trainerPending=nil
    local hadLive = self.liveTrainerRecord ~= nil
    self.liveTrainerRecord = nil
    self.currentTrainerID = nil
    local context = self:GetContext("trainer")
    if not context then if hadLive then PC:Fire("SOURCES_CHANGED") end; return end
    self.currentTrainerID = context.npcID
    local count = number(call(GetNumTrainerServices))
    if not count or count < 0 then if hadLive then PC:Fire("SOURCES_CHANGED") end; return end
    -- The public rank limit may have changed before SKILL_LINES_CHANGED arrives.
    local catalog = PC.Professions
    if catalog and catalog.RefreshProfessions and catalog:RefreshProfessions() then self:RefreshProfessions() end
    local trainerType = C_Trainer and number(call(C_Trainer.GetTrainerType))
    local professionType = Enum and Enum.TrainerType and number(Enum.TrainerType.Tradeskills)
    context.professionTrainer = trainerType and professionType and trainerType == professionType or false
    local types = Enum and Enum.TrainerType
    local teacher = catalog and catalog.data and catalog.data.classTrainers and catalog.data.classTrainers[context.npcID]
    local classTrainer = teacher and teacher.classID == catalog.classID
    if trainerType ~= nil and types and types.General ~= nil then
        classTrainer = trainerType == types.General and (not teacher or teacher.classID == catalog.classID)
    end
    context.confirmedRelevant = false
    local offers = {}
    for index = 1, math.min(count, MAX_ROWS) do
        local name, serviceType, _, requiredLevel, subText = call(GetTrainerServiceInfo, index)
        name, serviceType, subText = publicString(name), publicString(serviceType), publicString(subText)
        if name and (serviceType == "available" or serviceType == "unavailable" or serviceType == "used") then
            local skill, rank = call(GetTrainerServiceSkillReq, index)
            local skillLine = publicString(call(GetTrainerServiceSkillLine, index))
            local professionID = self.professionNames[skillLine] or self.professionNames[publicString(skill)]
            local price = number(call(GetTrainerServiceCost, index))
            local spellID
            if classTrainer and not professionID and catalog and catalog.TrainingServiceSpell then
                spellID = catalog:TrainingServiceSpell(index, name, subText)
                if spellID and serviceType == "used" then catalog.store.trainedSpells[spellID] = true end
            end
            local key = name .. "\031" .. (subText or "")
            offers[key] = { name = name, serviceType = serviceType, subText = subText, spellID = spellID,
                requiredLevel = number(requiredLevel), requiredSkill = publicString(skill),
                requiredRank = number(rank), price = price, professionID = professionID }
            if serviceType == "available" or serviceType == "used" then context.confirmedRelevant = true end
        end
    end
    -- SaveRecord merges historical offers that a current user filter hid.
    -- Keep a separate fresh snapshot: only visible native rows are live.
    local live = {}
    for key,value in pairs(context) do live[key]=value end
    live.offers = {}
    for key,value in pairs(offers) do live.offers[key]=value end
    self.liveTrainerRecord = live
    local changed
    if next(offers) or self.store.records[context.id] then changed=self:SaveRecord(context, offers) end
    if not changed then PC:Fire("SOURCES_CHANGED") end
end

function Sources:ScheduleMerchantScan()
    if not observeEnabled() or self.scanScheduled or not self.merchantOpen then return end
    if self:IsBlocked() then self.merchantPending=true;self.refreshPending=true;return end
    self.scanScheduled = true
    local function scan()
        self.scanScheduled = nil
        self:CaptureMerchant()
    end
    if C_Timer and type(C_Timer.After) == "function" then C_Timer.After(0.15, scan) else scan() end
end

local function belongsToProfession(recipe,professionID)
    for _,id in ipairs(recipe.professionIDs or {recipe.professionID}) do if id==professionID then return true end end
    return false
end

function Sources:IsLiveOffer(record,key,offer)
    local live=self.liveTrainerRecord
    return self.trainerOpen and live and self.currentTrainerID==record.npcID
        and live.npcID==record.npcID and live.offers[key]==offer
end

function Sources:MatchesRecipeOffer(record,key,offer,professionID,forMap)
    local catalog=PC.Professions
    if forMap and catalog and catalog.CanMarkOffer and not catalog:CanMarkOffer(record.kind,professionID,nil,offer) then return false end
    local recipes={}
    if record.kind=="vendor" and catalog and type(catalog.GetRecipesForItem)=="function" then
        recipes=catalog:GetRecipesForItem(offer.itemID)
    elseif integer(offer.spellID,1) and catalog and catalog.data and catalog.data.recipes[offer.spellID] then
        recipes={catalog.data.recipes[offer.spellID]}
    end
    if #recipes>0 and catalog and type(catalog.MatchesRecipe)=="function" then
        for _,recipe in ipairs(recipes) do
            if belongsToProfession(recipe,professionID) then
                local known=record.kind=="vendor" and self.store.knownRecipes[offer.itemID]==true and true or nil
                if known==nil and self:IsLiveOffer(record,key,offer) then known=offer.serviceType=="used" end
                local ranks=PC.ProfessionRanks
                if catalog:MatchesRecipe(recipe,known)
                    and (not forMap or not catalog.CanMarkOffer or catalog:CanMarkOffer(record.kind,professionID,recipe))
                    and (not forMap or not ranks or ranks:CanMarkSpell(recipe.id)) then return true end
            end
        end
        return false
    end
    -- No item/spell identity means there is no recipe-level negative evidence.
    -- An actually visible native trainer service is the narrow exception: its
    -- unused state and documented requirements describe this service now.
    if PC.db and publicString(PC.db.recipeDisplayMode)=="all" then return true end
    return record.kind=="trainer" and self:IsLiveOffer(record,key,offer) and offer.serviceType~="used"
end

function Sources:RelevantOffers(record,forMap)
    local result = {}
    if not professionsEnabled() or not sourceEnabled(record.kind) then return result end
    for key, offer in pairs(record.offers or {}) do
        if record.kind == "trainer" then
            local catalog=PC.Professions
            local recipe=integer(offer.spellID,1) and catalog and catalog.data and catalog.data.recipes[offer.spellID]
            local professionID=offer.professionID
            if not professionID and recipe and type(catalog.OwnProfession)=="function" then professionID=catalog:OwnProfession(recipe) end
            local professionMatch = professionID and self.professions[professionID]
            local belongsToPlayer = record.professionTrainer and professionMatch
                or not record.professionTrainer and (record.confirmedRelevant or professionMatch)
            -- Old trainer visits with just a localized name cannot prove a
            -- missing skill. Keep the visit, but do not pin it indefinitely.
            local ranks=PC.ProfessionRanks
            local rank=ranks and ranks.bySpell and ranks.bySpell[offer.spellID]
            if forMap and rank then
                if offer.serviceType~="used" and ranks:CanMarkSpell(offer.spellID)
                    and (not catalog or not catalog.CanMarkOffer or catalog:CanMarkOffer("trainer",rank.profession.id,nil,offer)) then
                    result[#result+1]=offer
                end
            elseif belongsToPlayer and (not forMap or offer.serviceType~="used"
                and (recipe or self:IsLiveOffer(record,key,offer))) then
                if record.professionTrainer or recipe or forMap and professionMatch then
                    if professionMatch and self:MatchesRecipeOffer(record,key,offer,professionID,forMap) then result[#result+1]=offer end
                elseif offer.serviceType~="used" and not (offer.spellID and not professionID and catalog
                    and catalog.NativeTrainingKnown and catalog:NativeTrainingKnown(offer.spellID)) then
                    result[#result+1]=offer
                end
            end
        else
            local professionID = offer.professionID or self.professionNames[offer.professionName]
            if professionID and self.professions[professionID] and self:MatchesRecipeOffer(record,key,offer,professionID,forMap) then
                result[#result + 1] = offer
            end
        end
    end
    table.sort(result, function(a, b) return a.name < b.name end)
    return result
end

local function describeOffer(offer, kind)
    local status = kind == "trainer" and (offer.serviceType == "used" and L.known or offer.serviceType == "available" and L.available or L.unavailable) or nil
    local line = offer.name
    if offer.subText and offer.subText ~= "" then line = line .. " (" .. offer.subText .. ")" end
    if offer.requiredSkill and offer.requiredRank then line = line .. " — " .. offer.requiredSkill .. " " .. offer.requiredRank end
    return line .. (status and " — " .. status or "")
end

function Sources:GetEntries(mapID,observedTrainersOnly)
    local entries = {}
    if not professionsEnabled() or not self.store or not U.IsPublic(mapID) then return entries end
    if mapID ~= nil and not integer(mapID, 1) then return entries end
    for _, record in pairs(self.store.records) do
        if (not observedTrainersOnly or record.kind=="trainer") and (not mapID or record.mapID == mapID)
            and (not PC.Availability or PC.Availability:IsAvailable(record.npcID)) then
            local offers = self:RelevantOffers(record,mapID~=nil)
            if #offers > 0 then
                local details = { L.observed, L.near }
                for index = 1, math.min(#offers, 5) do details[#details + 1] = describeOffer(offers[index], record.kind) end
                if #offers > 5 then details[#details + 1] = L.more:format(#offers - 5) end
                local entry = {
                    id = record.id, mapID = record.mapID, x = record.x, y = record.y,
                    label = record.label, kind = record.kind, npcID = record.npcID,
                    observedAt = record.observedAt, details = details,
                }
                local ids,seen={},{}
                for _,offer in ipairs(offers) do
                    local id=integer(offer.professionID,1)
                    if id and not seen[id] then ids[#ids+1]=id;seen[id]=true end
                end
                table.sort(ids)
                entry.professionIDs=ids
                if #ids==1 then entry.professionID=ids[1] end
                local catalog=PC.Professions
                local trainer=catalog and catalog.data and catalog.data.classTrainers and catalog.data.classTrainers[record.npcID]
                if record.kind=="trainer" and #ids==0 and trainer and integer(trainer.classID,1) then
                    entry.classID=trainer.classID;entry.classToken=classTokens[trainer.classID];entry.serviceType="class-training"
                else entry.serviceType=record.kind=="vendor" and "recipe-vendor" or #ids>0 and "profession-training" or nil end
                local presentation=self:GetMapPresentation(entry)
                entry.serviceLabel=presentation and presentation.label
                entries[#entries + 1] = entry
            end
        end
    end
    if not observedTrainersOnly and PC.Professions and PC.Professions.GetEntries then
        local seen = {}
        for _, entry in ipairs(entries) do seen[(entry.npcID or 0) .. ":" .. entry.mapID .. ":" .. entry.kind] = true end
        for _, entry in ipairs(PC.Professions:GetEntries(mapID)) do
            local key = (entry.npcID or entry.sourceID or entry.id) .. ":" .. entry.mapID .. ":" .. entry.kind
            if not seen[key] then
                local presentation=self:GetMapPresentation(entry)
                entry.serviceLabel=presentation and presentation.label
                entries[#entries+1] = entry; seen[key] = true
            end
        end
    end
    table.sort(entries, function(a, b) return a.id < b.id end)
    return entries
end

function Sources:GetNPCLines(npcID)
    if not professionsEnabled() then return {} end
    if PC.Professions and PC.Professions.GetNPCLines then return PC.Professions:GetNPCLines(npcID) end
    local lines = {}
    if not self.store or not number(npcID) then return lines end
    local unique = {}
    for _, record in pairs(self.store.records) do
        if record.npcID == npcID then
            for _, offer in ipairs(self:RelevantOffers(record)) do
                local line = describeOffer(offer, record.kind)
                if not unique[line] then unique[line] = true; lines[#lines + 1] = line end
            end
        end
    end
    table.sort(lines)
    local total = #lines
    while #lines > 3 do table.remove(lines) end
    if total > 3 then lines[#lines + 1] = L.more:format(total - 3) end
    if #lines > 0 then table.insert(lines, 1, (PC.name or "PahnsCodex") .. " · " .. L.observed) end
    return lines
end

-- Only the currently open, player-requested trainer window proves these
-- service states now. Old snapshots remain explicitly historical in the
-- Sources browser and never become a persistent "missing spell" badge.
function Sources:GetLiveTrainerOffers(npcID)
    local offers = {}
    if not observeEnabled() or not sourceEnabled("trainer") or self:IsBlocked() or not self.trainerOpen or self.currentTrainerID ~= npcID then return offers end
    local seen = {}
    for _, record in ipairs(self.liveTrainerRecord and {self.liveTrainerRecord} or {}) do
        if record.kind == "trainer" and record.npcID == npcID then
            for _, offer in ipairs(self:RelevantOffers(record)) do
                local label = offer.name
                if not offer.professionID and publicString(offer.subText) and offer.subText ~= "" then
                    label = label .. " (" .. offer.subText .. ")"
                end
                if offer.serviceType~="used" and not seen[label] then
                    local trainer=PC.Professions and PC.Professions.data and PC.Professions.data.classTrainers
                        and PC.Professions.data.classTrainers[npcID]
                    offers[#offers+1] = { name=label, kind="training", sourceKind="trainer", known=false,
                        classID=not offer.professionID and trainer and integer(trainer.classID,1) or nil,
                        learnable=offer.serviceType=="available", professionID=offer.professionID,
                        requiredSkill=offer.requiredRank, requiredLevel=offer.requiredLevel, price=offer.price,
                        confirmed=true, reference=false }
                    seen[label] = true
                end
            end
        end
    end
    return offers
end

function Sources:OnUnitTooltip(tooltip, data)
    if not PC.db.showSourceTooltips or self:IsBlocked() then return end
    if not tooltip or type(tooltip.AddLine) ~= "function" then return end
    local _, unit = call(tooltip.GetUnit, tooltip)
    unit = publicString(unit)
    local npcID = unit and npcIDFromGUID(call(UnitGUID, unit))
    data = publicTable(data)
    if not npcID and data then npcID = npcIDFromGUID(data.guid) end
    if not npcID then return end
    if self.tooltipUnits[tooltip] == npcID then return end
    local lines = self:GetNPCLines(npcID)
    if #lines == 0 then return end
    self.tooltipUnits[tooltip] = npcID
    tooltip:AddLine(" ")
    for _, line in ipairs(lines) do tooltip:AddLine(line, 0.85, 0.82, 0.72, true) end
end

function Sources:InstallTooltipHook()
    if not professionsEnabled() or self.tooltipHookInstalled then return end
    self.tooltipUnits = setmetatable({}, { __mode = "k" })
    if not GameTooltip then return end
    self.tooltipHookInstalled = true
    if type(GameTooltip.HookScript) == "function" then
        GameTooltip:HookScript("OnTooltipCleared", function(tooltip) self.tooltipUnits[tooltip] = nil end)
    end
    if TooltipDataProcessor and type(TooltipDataProcessor.AddTooltipPostCall) == "function"
        and Enum and Enum.TooltipDataType and number(Enum.TooltipDataType.Unit) then
        TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Unit, function(tooltip, data)
            self:OnUnitTooltip(tooltip, data)
        end)
    elseif type(GameTooltip.HasScript) == "function" and GameTooltip:HasScript("OnTooltipSetUnit") then
        GameTooltip:HookScript("OnTooltipSetUnit", function(tooltip) self:OnUnitTooltip(tooltip) end)
    end
end

function Sources:Initialize()
    if not publicTable(PC.char.sources) or number(PC.char.sources.version) ~= 1 then
        PC.char.sources = { version = 1, records = {}, knownRecipes = {} }
    end
    self.store = PC.char.sources
    self.tooltipUnits = setmetatable({}, { __mode = "k" })
    sanitizeStore(self.store)
    self:RefreshProfessions()
    self:InstallTooltipHook()
    PC:RegisterEvent("MERCHANT_SHOW", function()
        self.merchantOpen = true
        self.requestedItems = {}
        self:ScheduleMerchantScan()
    end)
    PC:RegisterEvent("MERCHANT_UPDATE", function() self:ScheduleMerchantScan() end)
    PC:RegisterEvent("MERCHANT_CLOSED", function() self.merchantOpen=false;self.merchantPending=nil end)
    PC:RegisterEvent("TRAINER_SHOW", function()
        self.trainerOpen = true
        self.liveTrainerRecord = nil
        self:CaptureTrainer()
    end)
    PC:RegisterEvent("TRAINER_UPDATE", function() self:CaptureTrainer() end)
    PC:RegisterEvent("TRAINER_CLOSED", function()
        local hadLive=self.liveTrainerRecord~=nil
        self.trainerOpen=false;self.trainerPending=nil;self.currentTrainerID=nil;self.liveTrainerRecord=nil
        if hadLive then PC:Fire("SOURCES_CHANGED") end
    end)
    PC:RegisterEvent("GET_ITEM_INFO_RECEIVED", function() self:ScheduleMerchantScan() end)
    PC:RegisterEvent("ITEM_DATA_LOAD_RESULT", function() self:ScheduleMerchantScan() end)
    PC:RegisterEvent("TRADE_SKILL_SHOW",function()
        self.tradeOpen=true
        if self:IsBlocked() then self.professionPending=true;self.refreshPending=true;return end
        self:RefreshProfessions();PC:Fire("SOURCES_CHANGED")
    end)
    PC:RegisterEvent("TRADE_SKILL_CLOSE",function() self.tradeOpen=false end)
    if type(PC.RegisterCallback)=="function" then PC:RegisterCallback("SETTINGS_CHANGED",function(key)
        local sourceSetting=false
        for _,setting in pairs(sourceSettings) do if key==setting then sourceSetting=true end end
        if key and not sourceSetting and key~="enabled" and key~="enableProfessions" and key~="observeSources" and key~="recipeDisplayMode" then return end
        if sourceSetting or key=="recipeDisplayMode" then PC:Fire("SOURCES_CHANGED");return end
        if not observeEnabled() then
            self.liveTrainerRecord=nil;self.currentTrainerID=nil;self.merchantPending=nil;self.trainerPending=nil
        end
        if professionsEnabled() then
            self:RefreshProfessions();self:InstallTooltipHook()
            self.professionPending=nil;self.refreshPending=nil
            if self.merchantOpen then self:ScheduleMerchantScan() end
            if self.trainerOpen then self:CaptureTrainer() end
        end
        PC:Fire("SOURCES_CHANGED")
    end) end
    PC:RegisterEvent("SKILL_LINES_CHANGED", function()
        if self:IsBlocked() then self.professionPending=true;self.refreshPending=true;return end
        self:RefreshProfessions()
        PC:Fire("SOURCES_CHANGED")
    end)
    PC:RegisterEvent("TRADE_SKILL_LIST_UPDATE", function()
        if not self.tradeOpen and not self.merchantOpen and not self.refreshPending then return end
        if self:IsBlocked() then self.professionPending=true;self.refreshPending=true;return end
        self:RefreshProfessions()
        self:ScheduleMerchantScan()
        PC:Fire("SOURCES_CHANGED")
    end)
    local function refreshAfterRestriction()
        if professionsEnabled() and self.refreshPending and not self:IsBlocked() then
            self.refreshPending = nil
            local professionsChanged=self.professionPending
            self.professionPending=nil
            if professionsChanged then self:RefreshProfessions() end
            if self.merchantPending or professionsChanged then self:ScheduleMerchantScan() end
            if self.trainerPending or professionsChanged then self:CaptureTrainer() end
            if professionsChanged then PC:Fire("SOURCES_CHANGED") end
        end
    end
    PC:RegisterEvent("PLAYER_REGEN_ENABLED", refreshAfterRestriction)
    PC:RegisterEvent("PLAYER_ENTERING_WORLD", refreshAfterRestriction)
end
