local _,PC=...
local T,U=PC.Translate,PC.Util
local Read=U.Read
local panel={group=0,rows={},buttons={},sides={},recipes=false}
PC.Factions=panel
local stride,viewport=49,294
local names={T("Warsong Gulch"),T("Arathi Basin"),T("Alterac Valley"),T("Darkspear Islands"),T("Honor and ranks")}
local sides={Alliance=FACTION_ALLIANCE or T("Alliance"),Horde=FACTION_HORDE or T("Horde")}
local sources={
    Alliance={
        {890,T("Silverwing Sentinels"),"Illiyana Moonblaze",1440,.615,.839},
        {509,T("The League of Arathor"),"Samuel Hawke",1417,.460,.452},
        {730,T("Stormpike Guard"),"Thanthaldis Snowgleam",1416,.395,.816},
        {2799,T("Theramore Expeditionary Force"),"Bryanna Embreeze",1413,.634,.586},
        {"Alliance",sides.Alliance,"Captain Dirgehammer",1453,.758,.670},
    },
    Horde={
        {889,T("Warsong Outriders"),"Kelm Hargunth",1413,.467,.084},
        {510,T("The Defilers"),"Rutherford Twing",1417,.734,.297},
        {729,T("Frostwolf Clan"),"Jekyll Flandring",1416,.628,.593},
        {2798,T("Darkspear Raiders"),"Creeg Bothunk",1413,.651,.346},
        {"Horde",sides.Horde,"Lady Palanseer",1454,.372,.644},
    },
}
local nightclaw={2758,T("Nightclaw Druids")}
local timbermaw={576,T("Timbermaw Hold")}
local argent={529,T("Argent Dawn")}
local cenarion={609,T("Cenarion Circle")}
local recipeSources={
    Alliance={nightclaw,timbermaw,argent,cenarion,{2740,T("Kirin Tor")}},
    Horde={nightclaw,timbermaw,argent,cenarion,{2787,T("Earthen Ring")}},
}
local weapons={Alliance={"Captain O'Neal",.744,.674},Horde={"Sergeant Thunderhorn",.366,.662}}
local accessories={Alliance={"Master Sergeant Biggins",.750,.676},Horde={"Brave Stonehide",.366,.660}}
local standings={[5]=T("Friendly"),[6]=T("Honored"),[7]=T("Revered"),[8]=T("Exalted")}
local function standing(index)
    return index and (_G["FACTION_STANDING_LABEL"..index] or standings[index]) or "—"
end
local function reputation(source)
    local id=source[1]
    if type(id)~="number" then return source[2] end
    local ok,data=Read(C_Reputation and C_Reputation.GetFactionDataByID,id)
    if ok and U.IsPublic(data) and type(data)=="table" then
        return U.Text(data.name,source[2]),U.IsNumber(data.reaction) and data.reaction or nil
    end
    local got,name,_,rank=Read(GetFactionInfoByID,id)
    if got then return U.Text(name,source[2]),U.IsNumber(rank) and rank or nil end
    return source[2]
end
local function price(copper)
    if copper==0 then return T("Price unavailable") end
    local ok,money=Read(C_CurrencyInfo and C_CurrencyInfo.GetCoinTextureString or GetCoinTextureString,copper)
    return T("Base price").."  "..(ok and U.Text(money) or ("%dg %ds %dc"):format(math.floor(copper/10000),math.floor(copper/100)%100,copper%100))
end
local function requirement(entry)
    if not entry.honor then return standing(entry.rank+1) end
    return entry.rank>0 and T("Rank %d"):format(entry.rank) or T("Honor")
end
local function itemName(id)
    local ok,name=Read(C_Item and C_Item.GetItemInfo or GetItemInfo,id)
    return ok and U.Text(name,T("Item ")..id) or T("Item ")..id
end
local function cost(entry)
    if entry.recipe and entry.recipe.worldDrop then return T("World drop") end
    if not entry.honor then return price(entry.copper) end
    local value=entry.honor.." "..T("Honor")
    if entry.marks>0 then
        value=value.." + "..T("%d marks"):format(entry.marks).." ("..names[entry.bg]..")"
    elseif entry.seal>0 then
        value=T("Seal").." ("..value..") + "..itemName(entry.base)
    elseif entry.copper>0 then
        value=value.." + "..price(entry.copper)
    end
    return value
end
local function vendor(entry)
    if entry.recipe then
        for _,ref in ipairs(entry.recipe.sources) do
            if ref.kind=="vendor" and ref.confirmed and not ref.borrowed then
                local npc=PC.ProfessionData.sources["npc:"..ref.sourceID]
                local pos=npc and npc.locations and npc.locations[1]
                if pos and (not npc.faction or npc.faction==panel.side) then
                    return {mapID=pos.mapID,label=npc.name,x=pos.x,y=pos.y,kind="waypoint"}
                end
            end
        end
        return
    end
    local data=panel.sources[entry.group]
    local name,x,y=data[3],data[5],data[6]
    if entry.group==5 then
        if entry.rank==14 then name,x,y=unpack(weapons[panel.side])
        elseif entry.rank>0 and entry.rank<=4 then name,x,y=unpack(accessories[panel.side]) end
    end
    return {mapID=data[4],label=name,x=x,y=y,kind="waypoint"}
end
local function order(a,b)
    if not a.recipe and a.level~=b.level then return a.level>b.level end
    if a.group~=b.group then return a.group<b.group end
    if a.rank~=b.rank then return a.rank<b.rank end
    return a.itemID<b.itemID
end

-- Expand just the selected side when opened. No item cache scan on login.
function panel:Catalog()
    local items={}
    self.sources=(self.recipes and recipeSources or sources)[self.side]
    self.filters.professions=self.recipes and {} or nil
    for group,source in ipairs(self.sources) do
        local data=PC.FactionRewards[source[1]]
        local honor=type(source[1])=="string"
        for i=1,#data,honor and 9 or 4 do
            local row={group=group,itemID=data[i],level=data[i+1],rank=data[i+2],copper=data[i+3]}
            if self.recipes then
                local recipe=PC.ProfessionData.recipes[data[i]]
                row.recipe,row.itemID,row.product=recipe,recipe.itemID,recipe.craftedItemID
                self.filters.professions[recipe.professionID]=true
            elseif honor then
                row.honor,row.bg,row.marks=data[i+3],data[i+4],data[i+5]
                row.base,row.seal,row.copper=data[i+6],data[i+7],data[i+8]
            end
            items[#items+1]=row
        end
    end
    table.sort(items,order)
    self.catalog=items
end

local function skill(recipe)
    return PC.Professions:GetProfessionName(recipe.professionID).." "..recipe.requiredSkill
end

function panel:Details()
    local entry=self.selected
    self.details:SetShown(entry~=nil)
    if not entry then self.point=nil;return end
    local target=vendor(entry)
    self.point=target
    local name,rank=reputation(self.sources[entry.group])
    local label=name.." · "..requirement(entry)
    if not entry.honor then label=label.."     "..T("Your reputation").."  "..standing(rank) end
    self.condition:SetText(label)
    local source=entry.recipe and entry.recipe.worldDrop and T("World drop") or T("No confirmed map position")
    self.merchant:SetText(target and target.label.." · "..PC:GetMapName(target.mapID)..("  (%.1f, %.1f)"):format(target.x*100,target.y*100) or source)
    local amount=target and cost(entry) or ""
    if entry.recipe then
        local required=skill(entry.recipe)
        if entry.recipe.requiredSpec then
            local ok,name=Read(C_Spell and C_Spell.GetSpellName or GetSpellInfo,entry.recipe.requiredSpec)
            if ok and U.Text(name)~="" then required=required.." · "..name end
        end
        amount=required..(target and "     "..amount or "")
        if PC.Professions:GetKnown(entry.recipe.id) then amount=amount.."     "..T("Known") end
    end
    self.amount:SetText(amount)
    self.map:SetShown(target~=nil)
    self.map:SetEnabled(target~=nil and not PC:IsCombat())
end

function panel:ShowItem(row)
    local item=row.item
    if not item or not GameTooltip then return end
    self.filters:Tooltip(row,item.itemID,item.link,item.name,nil,item.product)
    local name,current=reputation(self.sources[item.group])
    GameTooltip:AddLine(name.." · "..requirement(item),1,.82,.22,true)
    if current then GameTooltip:AddLine(T("Your reputation").."  "..standing(current),.85,.85,.85,true) end
    GameTooltip:AddLine(cost(item),1,1,1,true)
    if item.seal and item.seal>0 then GameTooltip:AddLine(itemName(item.seal),.9,.8,.5,true) end
    GameTooltip:Show()
end

-- Match Recipes and keep the stripe on the same entry when scrolling.
local function shade(row,index,selected)
    if selected then row.stripe:SetColorTexture(1,.82,0,.12)
    else row.stripe:SetColorTexture(0,0,0,index%2==0 and .07 or 0) end
end

function panel:Render(scrolling)
    if not self.items then return end
    local offset=math.floor(self.scroll:GetVerticalScroll()/stride)
    if scrolling and offset==self.offset then return end
    self.offset=offset
    self.visible={}
    for i,row in ipairs(self.rows) do
        local item=self.items[i+offset]
        local hovered=row.item~=item and GameTooltip and GameTooltip.IsOwned and GameTooltip:IsOwned(row)
        if hovered then GameTooltip:Hide() end
        row.item=item
        row:SetShown(item~=nil)
        if item then
            local id=item.itemID
            if not item.link then
                local info=PC.DungeonGuide:ItemRecord(id)
                item.name,item.link,item.icon=info.name,info.link,info.icon
                if not item.link then self.visible[id]=true end
            end
            row:ClearAllPoints();row:SetPoint("TOPLEFT",0,-(i+offset-1)*stride)
            row.icon:SetTexture(item.icon or "Interface\\Icons\\INV_Misc_QuestionMark")
            row.title:SetText(item.link or item.name or item.recipe and PC.Professions:GetName(item.recipe) or T("Item ")..id)
            if item.recipe then
                row.sub:SetText(skill(item.recipe).." · "..requirement(item).." · "..self.sources[item.group][2])
            else
                local level=item.level>0 and T("Level %d"):format(item.level).." · " or ""
                row.sub:SetText(level..requirement(item).." · "..names[item.group])
            end
            shade(row,i+offset,self.selected==item)
            if hovered and scrolling then self:ShowItem(row) end
        end
    end
    if not scrolling then self:Details() end
end

function panel:Filter(reset)
    if not self.catalog then self:Catalog() end
    local items,counts,selection={},{[0]=0}
    local active=self.filters:Active()
    self.filters.unrated=0
    for _,row in ipairs(self.catalog) do
        if not active or self.filters:Matches(row.product or row.itemID,row) then
            counts[0]=counts[0]+1
            counts[row.group]=(counts[row.group] or 0)+1
            if self.group==0 or row.group==self.group then
                items[#items+1]=row
                if row==self.selected then selection=row end
            end
        end
    end
    self.items=items
    self.selected=not reset and selection or items[1]
    for i=0,5 do self.buttons[i].count:SetText(counts[i] or 0) end
    self.empty:SetShown(#items==0)
    local size=math.max(1,#items*stride)
    self.child:SetHeight(size)
    if self.scroll.ScrollBar then self.scroll.ScrollBar:SetShown(size>viewport) end
    if reset then self.scroll:SetVerticalScroll(0)
    elseif self.scroll:GetVerticalScroll()>math.max(0,size-viewport) then self.scroll:SetVerticalScroll(math.max(0,size-viewport)) end
end

function panel:Refresh(reset)
    local combat=PC:IsCombat()
    -- Names, links and reputation can change without changing filter results.
    if reset or not self.items or self.refilter or (self.filteredInCombat and not combat) then
        self.refilter=nil
        self:Filter(reset)
        self.filteredInCombat=combat and self.filters.classID
    end
    for side,b in pairs(self.sides) do b:SetEnabled(not combat and side~=self.side) end
    self.gearButton:SetEnabled(not combat and self.recipes)
    self.recipeButton:SetEnabled(not combat and not self.recipes and PC:IsFeatureEnabled("enableProfessions"))
    self.buttons[0].title:SetText(self.recipes and T("Recipes") or T("All PvP"))
    for i=0,5 do
        local b=self.buttons[i]
        shade(b,i+1,i==self.group)
        b:SetEnabled(not combat)
        if i>0 then
            local name,rank=reputation(self.sources[i])
            b.title:SetText(self.recipes and name or names[i])
            b.sub:SetText(self.recipes and T("Your reputation").."  "..standing(rank) or name)
        end
    end
    local filter=self.filters
    self.hint:SetText((filter.spec or filter.button:GetText()==T("Filters").." *") and filter:Describe()
        or T("Ctrl-click to preview · Shift-click to link"))
    self:Render()
end

local function label(parent,x,y,w,font)
    local f=parent:CreateFontString(nil,"OVERLAY",font or "GameFontHighlightSmall")
    f:SetPoint("TOPLEFT",x,-y);f:SetWidth(w);f:SetJustifyH("LEFT");f:SetWordWrap(false)
    f:SetShadowColor(0,0,0,1);f:SetShadowOffset(1,-1)
    return f
end
local function fill(parent)
    local tex=parent:CreateTexture(nil,"BACKGROUND")
    tex:SetAllPoints(parent)
    return tex
end
local function choice(parent,w)
    local b=CreateFrame("Button",nil,parent)
    b:SetSize(w,stride-2)
    b.stripe=fill(b)
    b:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight","ADD")
    return b
end
local function button(parent,x,y,w,text,action)
    local b=CreateFrame("Button",nil,parent,"UIPanelButtonTemplate")
    b:SetSize(w,24);b:SetPoint("TOPLEFT",x,-y);b:SetText(text)
    b:SetScript("OnClick",function()if not PC:IsCombat() then action() end end)
    return b
end
local function leave()if GameTooltip then GameTooltip:Hide() end end

function panel:Switch(recipes)
    if recipes and not PC:IsFeatureEnabled("enableProfessions") then return end
    self.recipes,self.catalog,self.group=recipes,nil,0
    self.filters:Change("reset")
end

function panel:Build(ui)
    local root=CreateFrame("Frame",nil,ui.frame)
    self.frame=root
    root:SetSize(610,438);root:SetPoint("TOPLEFT",20,-76)
    local ok,side=Read(UnitFactionGroup,"player")
    self.side=ok and U.IsPublic(side) and sides[side] and side or "Alliance"
    for i,key in ipairs({"Alliance","Horde"}) do
        local faction=key
        local crest=key=="Alliance" and 132067 or 132068
        local text=("|T%d:18:18:0:0:32:32:0:29:0:29|t %s"):format(crest,sides[key])
        self.sides[key]=button(root,(i-1)*96,0,92,text,function()
            self.side,self.catalog=faction,nil
            self.filters.waiting=nil
            self:Refresh(true)
        end)
    end
    self.gearButton=button(root,201,0,66,"PvP",function()self:Switch(false)end)
    self.recipeButton=button(root,271,0,123,T("Recipes"),function()self:Switch(true)end)
    self.filters=PC.ItemFilters:Create(root,false,172,function()self:Refresh(true)end)
    self.filters.factions=true
    self.filters.button:SetPoint("TOPLEFT",410,0)
    for i=0,5 do
        local index=i
        local b=choice(root,188)
        b:SetPoint("TOPLEFT",0,-39-i*stride)
        b.title=label(b,8,7,152,"GameFontNormal")
        b.count=label(b,151,7,30);b.count:SetJustifyH("RIGHT")
        b.sub=label(b,7,26,177)
        if i==0 then b.sub:SetText(T("All factions")) end
        b:SetScript("OnClick",function()if not PC:IsCombat() then self.group=index;self:Refresh(true) end end)
        b:SetScript("OnEnter",function(owner)
            if not GameTooltip or index==0 then return end
            local name,rank=reputation(self.sources[index])
            GameTooltip:SetOwner(owner,"ANCHOR_RIGHT");GameTooltip:SetText(name)
            if type(self.sources[index][1])=="number" then GameTooltip:AddLine(T("Your reputation").."  "..standing(rank),1,.82,0,true) end
            GameTooltip:Show()
        end)
        b:SetScript("OnLeave",leave)
        self.buttons[i]=b
    end
    self.scroll=CreateFrame("ScrollFrame",nil,root,"UIPanelScrollFrameTemplate")
    self.scroll:SetSize(383,viewport);self.scroll:SetPoint("TOPLEFT",201,-39)
    self.child=CreateFrame("Frame",nil,self.scroll);self.child:SetSize(382,1);self.scroll:SetScrollChild(self.child)
    -- Buttons cover most of the viewport. Handle the wheel there and in the gaps.
    local function wheel(_,delta)
        local current=self.scroll:GetVerticalScroll()
        local limit=math.max(0,self.child:GetHeight()-viewport)
        local target=U.Clamp(current-delta*stride,0,limit)
        if target~=current then self.scroll:SetVerticalScroll(target) end
    end
    self.scroll:EnableMouseWheel(true)
    self.scroll:SetScript("OnMouseWheel",wheel)
    self.empty=label(root,206,62,370);self.empty:SetText(T("No matching entries."))
    for i=1,7 do
        local row=choice(self.child,382)
        row:EnableMouseWheel(true)
        row:SetScript("OnMouseWheel",wheel)
        row.icon=row:CreateTexture(nil,"ARTWORK");row.icon:SetSize(35,35);row.icon:SetPoint("LEFT",6,0)
        row.title=label(row,49,7,326,"GameFontHighlight")
        row.sub=label(row,49,26,326);row.sub:SetTextColor(.85,.8,.68)
        row:SetScript("OnEnter",function(b)self:ShowItem(b)end)
        row:SetScript("OnLeave",leave)
        row:SetScript("OnClick",function(b)
            if not b.item or PC:IsCombat() or self.filters:ModifiedClick(b.item.itemID,b.item.link,nil,b.item.product) then return end
            self.selected=b.item;self:Render()
        end)
        self.rows[i]=row
    end
    self.scroll:HookScript("OnVerticalScroll",function()self:Render(true)end)
    local details=CreateFrame("Frame",nil,root);self.details=details
    details:SetSize(610,80);details:SetPoint("TOPLEFT",0,-346);fill(details):SetColorTexture(0,0,0,.07)
    self.condition=label(details,10,9,585,"GameFontNormal")
    self.merchant=label(details,10,33,433,"GameFontHighlight")
    self.amount=label(details,10,55,585)
    self.map=button(details,448,27,150,T("Show on map"),function()
        if self.point and ui:ShowMap(self.point.mapID,self.point) then ui.frame:Hide() end
    end)
    self.hint=label(root,0,446,610)
    self.hint:SetTextColor(.85,.8,.68)
    local function loaded(_,id,success)
        if not U.IsNumber(id) or not U.IsPublic(success) or not success then return end
        if self.filters:Received(id) then self.refilter=true end
        if self.active and (self.refilter or self.visible and self.visible[id] or self.selected and self.selected.base==id) then
            ui:ScheduleRefresh()
        end
    end
    PC:RegisterEvent("GET_ITEM_INFO_RECEIVED",loaded)
    PC:RegisterEvent("ITEM_DATA_LOAD_RESULT",loaded)
    PC:RegisterEvent("UPDATE_FACTION",function()if self.active then ui:ScheduleRefresh() end end)
end

function panel:Layout(ui,active)
    self.active=active
    if not active then
        if self.frame then self.frame:Hide() end
        return
    end
    if not self.frame then self:Build(ui) end
    self.frame:Show()
    self.hint:SetShown(ui.status:GetText()=="")
    if self.recipes and not PC:IsFeatureEnabled("enableProfessions") and not PC:IsCombat() then
        return self:Switch(false)
    end
    self:Refresh()
end
