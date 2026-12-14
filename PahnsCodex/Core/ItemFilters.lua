local _,PC=...
local T=PC.Translate or function(s)return s end
local U=PC.Util
local Read=U.Read
local Filters={}
PC.ItemFilters=Filters

-- TalentTab order for the nine Forever classes. The letters identify useful
-- stats, not eligibility. A caster and a healer can share spell power.
local classes={
    {1,T("Warrior"),{T("Arms"),"PSA"},{T("Fury"),"PSA"},{T("Protection"),"T"}},
    {2,T("Paladin"),{T("Holy"),"HBL"},{T("Protection"),"T"},{T("Retribution"),"PSL"}},
    {3,T("Hunter"),{T("Beast Mastery"),"RAP"},{T("Marksmanship"),"RAP"},{T("Survival"),"RAP"}},
    {4,T("Rogue"),{T("Assassination"),"PAS"},{T("Combat"),"PAS"},{T("Subtlety"),"PAS"}},
    {5,T("Priest"),{T("Discipline"),"HBL"},{T("Holy"),"HBL"},{T("Shadow"),"MBD"}},
    {7,T("Shaman"),{T("Elemental"),"MBNFC"},{T("Enhancement"),"PAS"},{T("Restoration"),"HB"}},
    {8,T("Mage"),{T("Arcane"),"MBX"},{T("Fire"),"MBF"},{T("Frost"),"MBC"}},
    {9,T("Warlock"),{T("Affliction"),"MBD"},{T("Demonology"),"MBDF"},{T("Destruction"),"MBFD"}},
    {11,T("Druid"),{T("Balance"),"MBXN"},{T("Feral Combat"),"PAST"},{T("Restoration"),"HB"}},
}
local byClass={}
for _,class in ipairs(classes) do byClass[class[1]]=class end

-- Hotfixed boss gear often has no ItemSparse row in the offline export.
-- GetItemStats returns locale-independent keys. Stamina, armor and generic
-- crit alone do not identify a talent tree.
local tags={
    AGILITY="A",STRENGTH="S",INTELLECT="I",SPIRIT="W",MANA_REGENERATION="W",MANA="I",
    DEFENSE_SKILL_RATING="T",DODGE_RATING="T",PARRY_RATING="T",BLOCK_RATING="T",BLOCK_VALUE="T",
    ATTACK_POWER="P",PHYSICAL_DAMAGE_DONE="P",EXPERTISE_RATING="P",RANGED_ATTACK_POWER="R",
    SPELL_HEALING_DONE="H",SPELL_DAMAGE_DONE="M",SPELL_POWER="B",SPELL_PENETRATION="M",
    HOLY_DAMAGE_DONE="L",FIRE_DAMAGE_DONE="F",FROST_DAMAGE_DONE="C",SHADOW_DAMAGE_DONE="D",
    ARCANE_DAMAGE_DONE="X",NATURE_DAMAGE_DONE="N",
    HIT_SPELL_RATING="M",CRIT_SPELL_RATING="M",HIT_MELEE_RATING="P",CRIT_MELEE_RATING="P",
    HIT_RANGED_RATING="R",CRIT_RANGED_RATING="R",
}
local slots={1,2,3,16,5,9,10,6,7,8,11,12,21,22,17,15,28}
local slotKeys={[1]="HEAD",[2]="NECK",[3]="SHOULDER",[4]="BODY",[5]="CHEST",[6]="WAIST",[7]="LEGS",
    [8]="FEET",[9]="WRIST",[10]="HAND",[11]="FINGER",[12]="TRINKET",[13]="WEAPON",[14]="SHIELD",
    [15]="RANGED",[16]="CLOAK",[17]="2HWEAPON",[19]="TABARD",[20]="ROBE",[21]="WEAPONMAINHAND",
    [22]="WEAPONOFFHAND",[23]="HOLDABLE",[25]="THROWN",[26]="RANGEDRIGHT",[28]="RELIC"}
local function validText(value)
    return U.IsPublic(value) and type(value)=="string" and value~="" and value or nil
end
local function slotName(slot)
    local key=slotKeys[slot]
    return key and _G["INVTYPE_"..key] or nil
end
local armorNames={"Cloth","Leather","Mail","Plate"}
local function subName(kind,sub)
    local ok,name=Read(C_Item and C_Item.GetItemSubClassInfo or GetItemSubClassInfo,kind,sub)
    return ok and validText(name) or kind==4 and (armorNames[sub] or sub==6 and (INVTYPE_SHIELD or "Shield"))
end
local function slotMatches(filter,slot)
    if filter==slot then return true end
    if filter==5 then return slot==20 end
    if filter==21 then return slot==13 or slot==17 end
    if filter==22 then return slot==13 or slot==14 or slot==23 end
    if filter==15 then return slot==25 or slot==26 end
    return false
end

-- Both the guide and the filters can already have the client fields.
-- Reuse the shared catalog group unless the item actually changed.
local slotIDs={}
for index,key in pairs(slotKeys) do slotIDs["INVTYPE_"..key]=index end
function Filters:ItemFact(itemID,loc,kind,sub)
    if not U.IsNumber(kind) or not U.IsNumber(sub) then return end
    local info=PC.ItemFacts and PC.ItemFacts[itemID]
    local slot=slotIDs[validText(loc)] or 0
    if (kind==2 or kind==4) and slot==0 and info then return end
    if not info or kind~=info.kind or sub~=info.sub or slot~=info.slot then
        local masks=PC.ItemProficiencies and PC.ItemProficiencies[kind]
        local sameType=info and info.kind==kind and info.sub==sub
        local mask=sameType and info.mask or masks and masks[sub]
        if info and not mask and (kind==2 or kind==4) then return end
        info={kind=kind,sub=sub,slot=slot,mask=mask}
    end
    return info
end

-- A dropped recipe and its product share a row, but have different types.
-- Keep both results on that row only. Incomplete reads can be retried.
function Filters:Info(itemID,entry,product)
    if not itemID then return end
    if entry then
        if product and entry.productFactID==itemID then return entry.productFact end
        if entry.factID==itemID then return entry.fact end
    end
    local ok,id,_,_,loc,_,kind,sub=Read(C_Item and C_Item.GetItemInfoInstant or GetItemInfoInstant,itemID)
    local info=ok and U.IsNumber(id) and id==itemID and self:ItemFact(itemID,loc,kind,sub)
    if not info then return PC.ItemFacts and PC.ItemFacts[itemID] end
    if entry then
        if product then entry.productFactID,entry.productFact=itemID,info
        else entry.factID,entry.fact=itemID,info end
    end
    return info
end

local function itemLink(id)
    local ok,_,link=Read(C_Item and C_Item.GetItemInfo or GetItemInfo,id)
    if ok then return validText(link) end
end

local function liveStats(id,link)
    local ok,values=Read(C_Item and C_Item.GetItemStats or GetItemStats,link or ("item:"..id))
    if not ok or not U.IsPublic(values) or type(values)~="table" then return end
    local text,hasValue="",false
    for key,value in pairs(values) do
        if validText(key) and U.IsNumber(value) and value>0 then
            hasValue=true
            local tag=tags[key:match("^ITEM_MOD_(.+)_SHORT$") or key]
            if tag then text=text..tag end
        end
    end
    if hasValue then return text end
end

local function suggested(classID,spec,stats)
    if not stats or stats=="" then return false end
    local tree=byClass[classID][spec+2]
    local signals=tree[2]
    if stats:find("["..signals.."]") then return true end
    -- Intellect or spirit may help either caster role on otherwise neutral gear.
    return signals:find("B")~=nil and stats:find("[IW]")~=nil and not stats:find("[HMBLFCDXNPRSAT]")
end

-- Some server-only items have a class restriction in their localized tooltip.
-- Accept only an explicit class list. Never infer restrictions from red text.
local function classList(id)
    if not ITEM_CLASSES_ALLOWED or not C_TooltipInfo or not C_TooltipInfo.GetItemByID then return end
    local prefix=ITEM_CLASSES_ALLOWED:match("^(.-)%%s")
    if not prefix or prefix=="" then return end
    local ok,data=Read(C_TooltipInfo.GetItemByID,id)
    if not ok or not U.IsPublic(data) or type(data)~="table" or not U.IsPublic(data.lines) or type(data.lines)~="table" then return end
    for _,line in ipairs(data.lines) do
        local text=U.IsPublic(line) and type(line)=="table" and validText(line.leftText)
        if text then
            text=text:gsub("|c%x%x%x%x%x%x%x%x",""):gsub("|r","")
            if text:sub(1,#prefix)==prefix then
                local allowed={}
                for _,c in ipairs(classes) do
                    local ok,name=Read(GetClassInfo,c[1])
                    if text:find(ok and validText(name) or c[2],#prefix+1,true) then allowed[c[1]]=true end
                end
                if next(allowed) then return allowed end
            end
        end
    end
    return false
end

function Filters:Active()
    return self.classID or self.slot or self.kind or self.scrolls or self.profession
end

-- Forever class tokens are miscellaneous items. Filter by the slot and the
-- armor of the redeeming class, never by the token's own (empty) stats.
local warden={[3]=3,[8]=1,[11]=2}
local sentinel={[2]=4,[4]=2,[5]=1}
local harbinger={[1]=4,[7]=3,[9]=1}
local tokens={}
for _,pair in ipairs({{279024,5},{279028,3},{279031,1},{279034,10},{279037,7},{279040,8}}) do
    for offset,classes in ipairs({warden,sentinel,harbinger}) do
        tokens[pair[1]+offset-1]={slot=pair[2],classes=classes}
    end
end

function Filters:TokenLabel(id)
    local token=tokens[id]
    if token then return T("Tier token").." · "..(slotName(token.slot) or "") end
end

local function tokenMatches(self,token)
    if self.slot and token.slot~=self.slot then return false end
    if self.classID and not token.classes[self.classID] then return false end
    if not self.kind or self.kind==15 then return true end
    if self.kind~=4 then return false end
    if not self.sub then return true end
    if self.classID then return token.classes[self.classID]==self.sub end
    for _,sub in pairs(token.classes) do if sub==self.sub then return true end end
    return false
end

function Filters:Matches(itemID,entry)
    if not self:Active() then return true end
    if self.profession then
        if not entry.recipe or self.profession~=entry.recipe.professionID then return false end
        if not (self.classID or self.slot or self.kind) then return true end
    end
    if tokens[itemID] and not self.scrolls then return tokenMatches(self,tokens[itemID]) end
    local info=self:Info(itemID,entry)
    if not info then return false end
    if self.scrolls then
        if info.kind~=9 or (info.sub==0 and not (PC.LootProducts and PC.LootProducts[itemID])) then return false end
        if not (self.kind or self.classID or self.slot) then return true end
        itemID=PC.LootProducts and PC.LootProducts[itemID]
        info=self:Info(itemID,entry,true)
        if not info then return false end
    end
    if self.kind and self.kind~=info.kind then return false end
    if self.sub and (info.sub~=self.sub or info.slot==16) then return false end
    if self.slot and not slotMatches(self.slot,info.slot) then return false end
    if not self.classID then return true end
    if (info.kind~=2 and info.kind~=4) or info.slot==0 then return false end
    if info.mask and math.floor(info.mask/2^(self.classID-1))%2==0 then return false end
    -- Keep live results on the row, never on a fact shared by many items.
    -- Only read cached equipment when we already have a usable fallback.
    local stats=entry.itemStats or info.stats
    local needsClasses=info.stats==nil and entry.allowedClasses==nil and C_TooltipInfo and ITEM_CLASSES_ALLOWED
    local needsStats=self.spec and entry.itemStats==nil
    if needsStats and info.stats~=nil and not PC:IsCombat() then
        local ok,cached=Read(C_Item and C_Item.IsItemDataCachedByID,itemID)
        if (ok and U.IsPublic(cached) and cached==true) or (not self.scrolls and entry.link) then
            local current=liveStats(itemID,not self.scrolls and entry.link)
            if current then entry.itemStats=current;stats=current end
        elseif ok and U.IsPublic(cached) and cached==false and not (self.waiting and self.waiting[itemID]) then
            -- A later tooltip or merchant visit may load the item naturally.
            self.waiting=self.waiting or {}
            self.waiting[itemID]=true
        end
    elseif info.stats==nil and (needsClasses or needsStats) and not PC:IsCombat() then
        local product=self.recipes or self.scrolls or self.factions
        local pending=self.waiting and self.waiting[itemID]
        if pending~=true then
            local link
            if product then link=itemLink(itemID) else link=entry.link end
            if link and needsClasses then entry.allowedClasses=classList(itemID) end
            if needsStats then
                stats=liveStats(itemID,link)
                -- An uncached item may temporarily have an empty table.
                if stats and (stats~="" or link) then entry.itemStats=stats end
            end
            if product and not link and not pending and C_Item and C_Item.RequestLoadItemDataByID then
                self.waiting=self.waiting or {}
                self.waiting[itemID]=true
                Read(C_Item.RequestLoadItemDataByID,itemID)
            end
        end
    end
    if entry.allowedClasses and not entry.allowedClasses[self.classID] then return false end
    if not self.spec then return true end
    if stats==nil or stats=="" then self.unrated=self.unrated+1;return false end
    return suggested(self.classID,self.spec,stats)
end

function Filters:Received(id)
    if self.waiting and self.waiting[id]==true then
        self.waiting[id]="received"
        return true
    end
end

function Filters:Describe()
    local labels={}
    if self.profession then labels[1]=PC.Professions:GetProfessionName(self.profession) end
    local class=byClass[self.classID]
    if class then
        labels[#labels+1]=class[2]
        if self.spec then labels[#labels+1]=T("%s (suggested)"):format(class[self.spec+2][1]) end
    end
    if self.scrolls then labels[#labels+1]=T("Recipes") end
    if self.kind then labels[#labels+1]=self.typeName end
    if self.slot then labels[#labels+1]=slotName(self.slot) end
    return table.concat(labels," · ")
end

function Filters:Summary(shown,total)
    local text=shown.."/"..total.." · "..self:Describe()
    if self.unrated>0 then text=text.." · "..T("Unrated items: %d"):format(self.unrated) end
    return text
end

function Filters:Update()
    local label=self:Describe()
    self.button:SetText(label~="" and label or T("Filters"))
    local font=self.button.GetFontString and self.button:GetFontString()
    if font and font.GetUnboundedStringWidth and font:GetUnboundedStringWidth()>self.button:GetWidth()-20 then
        self.button:SetText(T("Filters").." *")
    end
    self.reset:SetShown(not not self:Active())
end

function Filters:Change(key,value,extra,name)
    if PC:IsCombat() then return end
    if key=="class" then self.classID,self.spec=value,extra
    elseif key=="profession" then self.profession=value
    elseif key=="slot" then self.slot=value
    elseif key=="type" then self.kind,self.sub,self.typeName=value,extra,name or (extra and subName(value,extra))
    elseif key=="scrolls" then self.scrolls=value
    elseif key=="reset" then self.classID,self.spec,self.slot,self.kind,self.sub,self.typeName,self.scrolls,self.profession=nil,nil,nil,nil,nil,nil,nil,nil end
    self.waiting=nil
    self:Update()
    self.refresh()
end

function Filters:Menu(root)
    local function keepOpen(item)
        if MenuResponse and MenuResponse.Refresh and item and item.SetResponse then item:SetResponse(MenuResponse.Refresh) end
    end
    local function option(parent,label,key,value,extra)
        local function selected()
            if key=="class" then return self.classID==value and self.spec==extra end
            if key=="profession" then return self.profession==value end
            if key=="slot" then return self.slot==value end
            return self.kind==value and self.sub==extra
        end
        keepOpen(parent:CreateRadio(label,selected,function()self:Change(key,value,extra,label)end))
    end
    if self.professions then
        local professions=root:CreateButton(T("All professions"))
        option(professions,T("All"),"profession")
        for _,id in ipairs(PC.professionIDs) do
            if self.professions[id] then option(professions,PC.Professions:GetProfessionName(id),"profession",id) end
        end
    elseif not self.recipes and not self.factions then
        keepOpen(root:CreateCheckbox(T("Recipes"),function()return self.scrolls end,function()self:Change("scrolls",not self.scrolls)end))
    end
    local classMenu=root:CreateButton(T("Class and spec"))
    option(classMenu,T("All"),"class")
    for _,c in ipairs(classes) do
        local menu=classMenu:CreateButton(c[2])
        option(menu,T("All"),"class",c[1])
        menu:CreateTitle(T("Suggestions by stats"))
        for index=1,3 do option(menu,c[index+2][1],"class",c[1],index) end
    end
    local types=root:CreateButton(T("Item type"))
    option(types,T("All"),"type")
    local function kindLabel(kind,fallback)
        local ok,label=Read(C_Item and C_Item.GetItemClassInfo or GetItemClassInfo,kind)
        return ok and validText(label) or fallback
    end
    option(types,kindLabel(4,"Armor"),"type",4)
    for _,sub in ipairs({1,2,3,4,6}) do option(types,subName(4,sub),"type",4,sub) end
    local weapon=types:CreateButton(kindLabel(2,"Weapons"))
    option(weapon,kindLabel(2,"Weapons"),"type",2)
    for _,sub in ipairs({0,1,2,3,4,5,6,7,8,10,13,15,16,18,19}) do
        local label=subName(2,sub)
        if label then
            if sub==0 or sub==4 or sub==7 then label=label.." · "..(INVTYPE_WEAPON or "1H")
            elseif sub==1 or sub==5 or sub==8 then label=label.." · "..(INVTYPE_2HWEAPON or "2H") end
            option(weapon,label,"type",2,sub)
        end
    end
    for _,id in ipairs({0,1,6,7,11,12,13,15}) do
        local label=kindLabel(id)
        if label then option(types,label,"type",id) end
    end
    local slotMenu=root:CreateButton(T("Equipment slot"))
    option(slotMenu,T("All"),"slot")
    for _,slot in ipairs(slots) do
        local label=slotName(slot)
        if label then option(slotMenu,label,"slot",slot) end
    end
    root:CreateDivider()
    root:CreateButton(RESET or T("Reset"),function()self:Change("reset")end)
end

function Filters:Create(parent,recipes,width,refresh)
    local state=setmetatable({recipes=recipes,refresh=refresh,unrated=0},{__index=Filters})
    local button=CreateFrame("Button",nil,parent,"UIPanelButtonTemplate")
    state.button=button
    button:SetSize(width,24)
    button:SetScript("OnClick",function(b)
        if not PC:IsCombat() and MenuUtil and MenuUtil.CreateContextMenu then
            MenuUtil.CreateContextMenu(b,function(_,root)state:Menu(root)end)
        end
    end)
    button:SetScript("OnEnter",function(b)
        if not GameTooltip then return end
        GameTooltip:SetOwner(b,"ANCHOR_TOP")
        GameTooltip:SetText(T("Filters"),1,.82,0)
        if state:Active() then GameTooltip:AddLine(state:Describe(),1,1,1,true) end
        GameTooltip:AddLine(T("Class filters use equipment proficiencies. Spec suggestions use item stats."),.85,.85,.85,true)
        if state.unrated>0 then GameTooltip:AddLine(T("Unrated items: %d"):format(state.unrated),1,.82,0,true) end
        GameTooltip:Show()
    end)
    local reset=CreateFrame("Button",nil,parent,"UIPanelButtonTemplate")
    state.reset=reset
    reset:SetSize(25,24);reset:SetPoint("LEFT",button,"RIGHT",3,0);reset:SetText("×")
    reset:SetScript("OnClick",function()state:Change("reset")end)
    reset:SetScript("OnEnter",function(b)
        if GameTooltip then GameTooltip:SetOwner(b,"ANCHOR_TOP");GameTooltip:SetText(RESET or T("Reset"));GameTooltip:Show() end
    end)
    local function leave()if GameTooltip then GameTooltip:Hide() end end
    button:SetScript("OnLeave",leave);reset:SetScript("OnLeave",leave)
    state:Update()
    return state
end

-- Use the client's real links and bindings. An uncached click is never replayed
-- later, when the player may be typing in a different chat window.
function Filters:ModifiedClick(id,link,spellID,productID)
    local _,chat=Read(IsModifiedClick,"CHATLINK")
    local _,dress=Read(IsModifiedClick,"DRESSUP")
    if not IsModifiedClick then
        chat=IsShiftKeyDown and IsShiftKeyDown()
        dress=IsControlKeyDown and IsControlKeyDown()
    end
    if not U.IsPublic(chat) or not U.IsPublic(dress) or (chat~=true and dress~=true) then return false end
    if PC:IsCombat() then return true end
    if id then
        local product=productID or PC.LootProducts and PC.LootProducts[id]
        if dress and not chat and product then
            id,link=product,nil
        end
        link=validText(link) or itemLink(id)
        if not link then
            Read(C_Item and C_Item.RequestLoadItemDataByID,id)
            if UIErrorsFrame and RETRIEVING_ITEM_INFO then UIErrorsFrame:AddMessage(RETRIEVING_ITEM_INFO,1,.82,0) end
            return true
        end
    elseif spellID and chat then
        local ok,value=Read(C_Spell and C_Spell.GetSpellLink or GetSpellLink,spellID)
        if ok then link=validText(value) end
    end
    if link then
        if HandleModifiedItemClick then Read(HandleModifiedItemClick,link)
        elseif chat then Read(ChatFrameUtil and ChatFrameUtil.InsertLink or ChatEdit_InsertLink,link)
        elseif dress then Read(DressUpItemLink or DressUpLink,link) end
    end
    return true
end

function Filters:Tooltip(owner,id,link,name,spellID,productID)
    GameTooltip:SetOwner(owner,"ANCHOR_RIGHT")
    local ok
    if link then ok=Read(GameTooltip.SetHyperlink,GameTooltip,link) end
    if not ok and id then
        ok=Read(GameTooltip.SetItemByID,GameTooltip,id)
        if not ok then ok=Read(GameTooltip.SetHyperlink,GameTooltip,"item:"..id) end
    elseif not id and spellID then
        ok=Read(GameTooltip.SetSpellByID,GameTooltip,spellID)
    end
    if not ok then GameTooltip:SetText(name or id and (T("Item ")..id) or "") end
    local target=productID or PC.LootProducts and PC.LootProducts[id] or id
    local known,preview=Read(target and C_Item and C_Item.IsDressableItemByID,target)
    if not known or not U.IsPublic(preview) then
        local info=self:Info(target)
        local slot=info and info.slot
        preview=slot and slot>0 and slot~=2 and slot~=11 and slot~=12 and slot~=28
    end
    GameTooltip:AddLine(preview and T("Ctrl-click to preview · Shift-click to link") or T("Shift-click to link"),.6,1,.6,true)
end
