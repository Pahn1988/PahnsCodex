local _,PC=...
local T=PC.Translate
local List={tabs={},collapsed={},height=24,viewport=178}
PC.RecipeList=List
local icons={
    trainer="INV_Misc_Book_09",vendor="INV_Misc_Coin_01",drop="INV_Misc_Bone_HumanSkull_01",
    quest="INV_Misc_Note_01",fishing="Trade_Fishing",container="INV_Misc_Bag_10",object="INV_Misc_Gear_01",
    crafted="Trade_BlackSmithing",automatic="INV_Misc_Book_11",auction="INV_Misc_Coin_02",
}
local function label(parent,width,style)
    local f=parent:CreateFontString(nil,"OVERLAY",style or "GameFontHighlight")
    f:SetWidth(width);f:SetJustifyH("LEFT");f:SetWordWrap(false)
    f:SetShadowColor(0,0,0,1);f:SetShadowOffset(1,-1)
    return f
end
local function cell(parent,x,width,title)
    local f=label(parent,width,"GameFontNormalSmall")
    f:SetPoint("BOTTOMLEFT",x,2);f:SetText(title)
end

function List:Clear()
    self.display,self.filtered,self.catalog,self.byID,self.scope=nil,nil,nil,nil,nil
end

function List:Layout(ui,active)
    if active and not self.bar then
        local bar=CreateFrame("Frame",nil,ui.frame)
        bar:SetPoint("TOPLEFT",22,-198);bar:SetSize(574,43)
        cell(bar,30,250,T("Recipe"));cell(bar,284,72,T("Skill"));cell(bar,364,203,T("Source"))
        self.bar=bar
        self.filters=PC.ItemFilters:Create(bar,true,166,function()
            self.display,ui.selection=nil,nil
            ui.scroll:SetVerticalScroll(0)
            ui:Refresh()
        end)
        self.filters.button:SetPoint("TOPLEFT",380,25)
        local function loaded(_,id,success)
            if PC.Util.IsNumber(id) and PC.Util.IsPublic(success) and success and self.filters:Received(id) then
                self.display=nil
                if self.active then ui:ScheduleRefresh() end
            end
        end
        PC:RegisterEvent("GET_ITEM_INFO_RECEIVED",loaded)
        PC:RegisterEvent("ITEM_DATA_LOAD_RESULT",loaded)
        PC:RegisterCallback("PROFESSION_CATALOG_CHANGED",function()
            if self.catalog~=PC.Professions.listCache then self:Clear() end
        end)
    end
    if self.active==active then return end
    self.active=active
    ui.search:SetWidth(active and 360 or 575)
    if self.bar then self.bar:SetShown(active) end
    ui.scroll:ClearAllPoints();ui.scroll:SetPoint("TOPLEFT",22,active and -243 or -201)
    ui.scroll:SetHeight(active and self.viewport or 220)
    ui.navigate:ClearAllPoints();ui.navigate:SetPoint("LEFT",active and 164 or 0,0)
    if not active and self.catalog~=PC.Professions.listCache then self:Clear() end
end

function List:Select(id)
    if PC:IsCombat() or self.profession==id then return end
    local ui=PC.UI
    self.profession,ui.selection=id,nil
    ui.scroll:SetVerticalScroll(0)
    ui:SetStatus("");ui:Refresh()
end

function List:Tab(index)
    if self.tabs[index] then return self.tabs[index] end
    local tab=CreateFrame("Button",nil,self.bar)
    tab.bg=tab:CreateTexture(nil,"BACKGROUND");tab.bg:SetAllPoints()
    tab.line=tab:CreateTexture(nil,"ARTWORK");tab.line:SetHeight(1)
    tab.line:SetPoint("BOTTOMLEFT");tab.line:SetPoint("BOTTOMRIGHT");tab.line:SetColorTexture(1,.78,.18,1)
    tab:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight","ADD")
    tab.icon=tab:CreateTexture(nil,"ARTWORK");tab.icon:SetSize(18,18)
    tab.title=label(tab,80,"GameFontNormalSmall");tab.title:SetJustifyH("CENTER")
    tab:SetScript("OnClick",function(b)List:Select(b.profession)end)
    tab:SetScript("OnEnter",function(b)
        if GameTooltip then GameTooltip:SetOwner(b,"ANCHOR_TOP");GameTooltip:AddLine(b.name,1,.82,0);GameTooltip:Show() end
    end)
    tab:SetScript("OnLeave",function()if GameTooltip then GameTooltip:Hide() end end)
    self.tabs[index]=tab
    return tab
end

local function order(a,b)
    local x,y=a.skillRequired or math.huge,b.skillRequired or math.huge
    if x~=y then return x<y end
    if a.name~=b.name then return a.name<b.name end
    return a.id<b.id
end

function List:Filter(ui,rows,query,combat)
    local all=PC.db.recipeDisplayMode=="all"
    if self.catalog==rows and self.display and self.selected==self.profession and self.query==query
        and self.all==all and self.combat==combat then return self.filtered,self.scope end
    if self.catalog~=rows then
        self.catalog=rows
        local byID,ids={},{}
        for _,entry in ipairs(rows) do
            local id=entry.professionID
            if not byID[id] then ids[#ids+1]=id;byID[id]={name=entry.professionName or tostring(id)} end
            local group=byID[id]
            group[#group+1]=entry
        end
        table.sort(ids,function(a,b)return byID[a].name<byID[b].name end)
        self.byID,self.ids=byID,ids
        if not byID[self.profession] then self.profession=nil end
    end
    local count=#self.ids+1
    local width=math.floor(574/count)
    for i=1,count do
        local id=self.ids[i-1]
        local tab=self:Tab(i)
        local active=self.profession==id
        local icon=id and PC.Sources:GetProfessionIcon(id) or "Interface\\Icons\\INV_Misc_Bag_08"
        local compact=width<86
        tab.profession=id;tab.name=id and self.byID[id].name or T("All professions")
        tab:ClearAllPoints();tab:SetPoint("TOPLEFT",(i-1)*width,0)
        tab:SetSize((i==count and 574-(i-1)*width or width)-1,24)
        tab.title:SetWidth(width-26);tab.title:SetText(tab.name)
        if tab.title.GetUnboundedStringWidth and tab.title:GetUnboundedStringWidth()>width-26 then compact=true end
        tab.icon:ClearAllPoints();tab.icon:SetPoint(compact and "CENTER" or "LEFT",compact and 0 or 4,0)
        tab.icon:SetTexture(icon);tab.title:SetShown(not compact)
        tab.title:ClearAllPoints();tab.title:SetPoint("LEFT",23,0)
        tab.title:SetTextColor(1,active and .96 or .82,active and .74 or .12)
        tab.bg:SetColorTexture(active and .39 or .055,active and .23 or .05,.04,.82)
        tab.line:SetShown(active);tab:SetEnabled(not combat);tab:Show()
    end
    for i=count+1,#self.tabs do self.tabs[i]:Hide() end
    local scope=self.byID[self.profession] or rows
    local filtering=self.filters:Active()
    self.filters.unrated=0
    local grouped=query=="" and (self.profession or #self.ids>1)
    local filtered,groups,keys={},{},{}
    for _,entry in ipairs(scope) do
        local group=self.profession and entry.category or entry.professionName or T("Recipes")
        if (all or entry.known~=true) and (query=="" or entry.name:lower():find(query,1,true)
            or group:lower():find(query,1,true)) and (not filtering or self.filters:Matches(entry.craftedItemID,entry)) then
            filtered[#filtered+1]=entry
            if grouped then
                if not groups[group] then keys[#keys+1]=group;groups[group]={} end
                local bucket=groups[group];bucket[#bucket+1]=entry
            end
        end
    end
    local display=filtered
    if grouped then
        display={}
        table.sort(keys)
        for _,name in ipairs(keys) do
            local key=(filtering and "filtered:" or "")..(self.profession or 0)..":"..name
            local bucket=groups[name]
            display[#display+1]={heading=key,name=name}
            if not self.collapsed[key] then
                table.sort(bucket,order)
                for _,entry in ipairs(bucket) do display[#display+1]=entry end
            end
        end
    end
    self.display,self.filtered,self.scope=display,filtered,scope
    self.selected,self.query,self.all,self.combat=self.profession,query,all,combat
    return filtered,scope
end

function List:Bind(row,entry,index,ui)
    if not row.stripe then
        local preview=CreateFrame("Button",nil,row)
        preview:SetAllPoints(row.icon)
        preview:SetScript("OnEnter",function(button)
            local recipe=row.entry
            if GameTooltip and recipe and not recipe.heading then
                PC.ItemFilters:Tooltip(button,recipe.craftedItemID or recipe.itemID,nil,recipe.name,recipe.id)
                GameTooltip:Show()
            end
        end)
        preview:SetScript("OnLeave",function()if GameTooltip then GameTooltip:Hide() end end)
        preview:SetScript("OnClick",function()row:GetScript("OnClick")(row)end)
        row.preview=preview
        row.stripe=row:CreateTexture(nil,"BACKGROUND",nil,-2);row.stripe:SetAllPoints()
        row.method=label(row,181,"GameFontHighlightSmall");row.method:SetPoint("LEFT",388,0)
        row.methodIcon=row:CreateTexture(nil,"ARTWORK");row.methodIcon:SetPoint("LEFT",364,0);row.methodIcon:SetSize(17,17)
        row.label:SetShadowColor(0,0,0,1);row.label:SetShadowOffset(1,-1)
        row.sub:SetShadowColor(0,0,0,1);row.sub:SetShadowOffset(1,-1)
    end
    row.preview:SetShown(not entry.heading)
    row.stripe:Show();row:SetHeight(self.height-1)
    row.label:ClearAllPoints();row.label:SetPoint("LEFT",30,0)
    row.label:SetWidth(entry.heading and 530 or 242)
    row.sub:ClearAllPoints();row.sub:SetPoint("LEFT",284,0);row.sub:SetWidth(72)
    row.method:SetShown(not entry.heading);row.methodIcon:Hide()
    row.selected:SetShown(not entry.heading and ui.selection==entry.id)
    row.label:SetText(entry.name);row.icon:Show()
    if entry.heading then
        row.stripe:SetColorTexture(.38,.24,.05,.38)
        row.label:SetTextColor(1,.82,.16);row.sub:SetText("")
        row.icon:SetSize(16,16)
        row.icon:SetTexture(self.collapsed[entry.heading] and "Interface\\Buttons\\UI-PlusButton-Up" or "Interface\\Buttons\\UI-MinusButton-Up")
    else
        row.stripe:SetColorTexture(0,0,0,index%2==0 and .07 or 0)
        row.label:SetTextColor(1,1,1)
        row.sub:SetText(entry.skillRequired or "—")
        row.icon:SetSize(21,21)
        entry.texture=entry.texture or ui:GetRecipeTexture(entry)
        row.icon:SetTexture(entry.texture);row.icon:SetShown(entry.texture~=nil)
        local kind,method,hintIcon=PC.Professions:RecipeMethod(entry.id)
        row.method:SetText(method or "—")
        local icon=icons[kind or hintIcon]
        if icon then row.methodIcon:SetTexture("Interface\\Icons\\"..icon);row.methodIcon:Show() end
    end
end
