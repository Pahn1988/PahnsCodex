local _,PC=...
local U,T,B=PC.Util,PC.Translate,PC.Biomes
local panel={checks={},sliders={},buttons={},rows={}}
PC.BiomePanel=panel

local function label(parent,text,x,y,width,font)
    local f=parent:CreateFontString(nil,"OVERLAY",font or "GameFontHighlight")
    f:SetPoint("TOPLEFT",x,-y);f:SetWidth(width)
    f:SetJustifyH("LEFT");f:SetWordWrap(false)
    f:SetShadowColor(0,0,0,1);f:SetShadowOffset(1,-1)
    f:SetText(text)
    return f
end
local function rule(parent,x,y,w,h)
    local line=parent:CreateTexture(nil,"BACKGROUND")
    line:SetPoint("TOPLEFT",x,-y);line:SetSize(w,h or 1)
    line:SetColorTexture(.93,.68,.26,.56)
end
local function checkbox(frame,key,text,x,y,width)
    local c=CreateFrame("CheckButton",nil,frame,"UICheckButtonTemplate")
    c:SetSize(22,22);c:SetPoint("TOPLEFT",x,-y)
    c:SetHitRectInsets(0,22-width,0,0)
    label(c,text,24,5,width-24,"GameFontHighlightSmall")
    c:SetScript("OnClick",function(f)
        PC:SetSetting(key,f:GetChecked() and true or false)
        f:SetChecked(PC.db[key])
    end)
    panel.checks[key]=c
end
local function updateSlider(key,value)
    local control=panel.sliders[key]
    local range=PC.biomeLayout[key]
    local automatic=range.auto and value==0
    local position=automatic and range[1]-1 or value
    panel.updating=true
    if control.slider:GetValue()~=position then control.slider:SetValue(position) end
    control.label:SetText(automatic and T("Auto") or value.." px")
    panel.updating=nil
end

local function slider(frame,key,name,x,y)
    local range=PC.biomeLayout[key]
    local low,high=range[1]-(range.auto and 1 or 0),range[2]
    label(frame,name,x,y,93,"GameFontHighlightSmall")
    local s=CreateFrame("Slider",nil,frame,"OptionsSliderTemplate")
    s:SetPoint("TOPLEFT",x+94,-y);s:SetSize(143,14);s:SetMinMaxValues(low,high);s:SetValueStep(1)
    if s.SetObeyStepOnDrag then s:SetObeyStepOnDrag(true) end
    if s.Low then s.Low:SetText("") end
    if s.High then s.High:SetText("") end
    local value=label(frame,"",x+239,y,51,"GameFontHighlightSmall")
    value:SetJustifyH("RIGHT")
    s:SetScript("OnValueChanged",function(_,v)
        if not panel.updating and U.IsNumber(v) then PC:SetSetting(key,math.floor(v+.5)) end
    end)
    s:EnableMouseWheel(true)
    s:SetScript("OnMouseWheel",function(self,delta)
        if self:IsEnabled() then self:SetValue(U.Clamp(self:GetValue()+delta,low,high)) end
    end)
    panel.sliders[key]={slider=s,label=value}
end

local function controls(frame,x,world)
    local keys=world and {"worldBiomeIconSize","worldBiomeGap","worldBiomeX","worldBiomeY"}
        or {"biomeIconSize","biomeGap","biomeX","biomeY"}
    label(frame,world and T("World map") or T("Minimap"),x,4,world and 190 or 74,"GameFontNormal")
    if not world then checkbox(frame,"biomeTooltip",T("Show tooltip"),x+74,0,131) end
    rule(frame,x,21,290)
    checkbox(frame,world and "showBiomes" or "showMinimapBiomes",T("Show biomes"),x,22,137)
    checkbox(frame,world and "showBiomeItems" or "showMinimapBiomeItems",T("Item bonuses"),x+137,22,153)
    slider(frame,keys[1],T("Size"),x,46)
    slider(frame,keys[2],T("Gap"),x,65)
    slider(frame,keys[3],T("Left / Right"),x,84)
    slider(frame,keys[4],T("Down / Up"),x,103)
    local reset=CreateFrame("Button",nil,frame,"UIPanelButtonTemplate")
    reset:SetPoint("TOPLEFT",x+206,1);reset:SetSize(85,20);reset:SetText(T("Reset"))
    local resetText=reset.GetFontString and reset:GetFontString()
    if resetText and resetText:GetUnboundedStringWidth()>75 then resetText:SetFontObject("GameFontNormalSmall") end
    reset:SetScript("OnClick",function()
        for _,key in ipairs(keys) do PC:SetSetting(key,PC.biomeLayout[key].default) end
    end)
    return reset
end
local function highlight(parent)
    local t=parent:CreateTexture(nil,"BACKGROUND")
    t:SetAllPoints();t:SetColorTexture(.96,.62,.06,.27)
    return t
end
local function hideTip(frame)
    if GameTooltip and GameTooltip.IsOwned and GameTooltip:IsOwned(frame) then GameTooltip:Hide() end
end

-- Query only items in the selected biome while the directory is on screen.
-- The personal bank is included. Shared and account storage are excluded.
local function hasItem(id)
    local ok,count=U.Read(C_Item and C_Item.GetItemCount or GetItemCount,id,true,false,false,false)
    return ok and U.IsNumber(count) and count>0
end
function panel:Owned(item)
    for _,v in ipairs(B.equipped) do if v==item then return true,true end end
    self.owned=self.owned or {}
    if self.owned[item]==nil then
        if item.pieces then
            local count=0
            for _,id in ipairs(item.pieces) do if hasItem(id) then count=count+1 end end
            self.owned[item]=count>=4
        else
            self.owned[item]=hasItem(item.id)
        end
    end
    return self.owned[item],false
end

function panel:Select(id)
    if PC:IsCombat() or not B.types[id] then return end
    self.selected=id
    self.scroll:SetVerticalScroll(0)
    self:Fill()
end

function panel:Build(ui)
    local frame=CreateFrame("Frame",nil,ui.frame)
    self.frame=frame
    frame:SetPoint("TOPLEFT",0,-64);frame:SetSize(650,389)
    self.worldReset=controls(frame,24,true)
    self.reset=controls(frame,336,false)
    PC:RegisterCallback("BIOME_LAYOUT_CHANGED",updateSlider)
    rule(frame,325,2,1,118)
    rule(frame,23,123,604);rule(frame,23,148,604)
    self.zone=label(frame,"",24,126,602);self.zone:SetJustifyH("CENTER")
    rule(frame,301,152,1,232)
    label(frame,T("Biomes"),34,155,253,"GameFontNormal")
    rule(frame,30,171,252)
    for i,biome in ipairs(B.types) do
        local b=CreateFrame("Button",nil,frame)
        b:SetPoint("TOPLEFT",32,-175-(i-1)*21);b:SetSize(255,21)
        b:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight","ADD")
        b.selected=highlight(b)
        local icon=b:CreateTexture(nil,"ARTWORK")
        icon:SetPoint("LEFT",4,0);icon:SetSize(20,20);B:SetIcon(icon,biome)
        b.title=label(b,"|cff"..biome.color..biome.name.."|r",31,5,222)
        b:SetScript("OnClick",function() panel:Select(i) end)
        self.buttons[i]=b
    end
    local scroll=CreateFrame("ScrollFrame",nil,frame,"UIPanelScrollFrameTemplate")
    scroll:SetPoint("TOPLEFT",320,-152);scroll:SetSize(286,232)
    local child=CreateFrame("Frame",nil,scroll)
    child:SetSize(286,1);scroll:SetScrollChild(child)
    self.scroll,self.child=scroll,child
    self.equipment=label(child,"",0,3,281,"GameFontNormal")
    rule(child,0,21,278)
    self.areas=label(child,"",0,0,281,"GameFontNormal")
    self.empty=label(child,"",8,30,270,"GameFontHighlightSmall")
    self.empty:SetWordWrap(true)
    self.noAreas=label(child,T("No confirmed area yet."),8,0,270,"GameFontHighlightSmall")
    local function dirty()
        panel.owned=nil;panel.dirty=true
        if ui.tab=="biomes" and ui.frame:IsShown() then ui:ScheduleRefresh() end
    end
    for _,event in ipairs({"BAG_UPDATE_DELAYED","BANKFRAME_OPENED","BANKFRAME_CLOSED","PLAYERBANKSLOTS_CHANGED"}) do
        PC:RegisterEvent(event,dirty)
    end
end

local function tooltip(row)
    if not GameTooltip or not row.item then return end
    GameTooltip:SetOwner(row,"ANCHOR_RIGHT")
    if row.item.pieces then
        GameTooltip:AddLine(B:ItemName(row.item))
        GameTooltip:AddLine(B:Effect(row.item),.83,.83,.83)
    elseif GameTooltip.SetItemByID then GameTooltip:SetItemByID(row.item.id)
    elseif GameTooltip.SetHyperlink then GameTooltip:SetHyperlink("item:"..row.item.id)
    else GameTooltip:AddLine(B:ItemName(row.item)) end
    GameTooltip:Show()
end
function panel:Row(index,top)
    local row=self.rows[index]
    if not row then
        row=CreateFrame("Frame",nil,self.child)
        row:SetWidth(278);row.selected=highlight(row)
        row.icon=row:CreateTexture(nil,"ARTWORK")
        row.icon:SetSize(29,29);row.icon:SetPoint("LEFT",4,0)
        row.name=label(row,"",0,0,240)
        row.bonus=label(row,"",41,19,233,"GameFontHighlightSmall")
        row:SetScript("OnEnter",tooltip);row:SetScript("OnLeave",hideTip);row:SetScript("OnHide",hideTip)
        self.rows[index]=row
    end
    if row.item then hideTip(row) end
    row:ClearAllPoints();row:SetPoint("TOPLEFT",0,-top)
    row.name:ClearAllPoints();row:Show()
    return row
end

function panel:Fill()
    local selected=self.selected
    for i,b in ipairs(self.buttons) do b.selected:SetShown(i==selected) end
    local n,y=0,25
    for _,item in ipairs(B.catalog.gear) do
        if B.Includes(item,selected) then
            local owned,equipped=self:Owned(item)
            if owned then
                n=n+1
                local row=self:Row(n,y)
                row.item=item;row:EnableMouse(true);row.selected:Hide()
                row:SetHeight(36);row.icon:SetTexture(item.icon);row.icon:Show()
                row.name:SetPoint("TOPLEFT",41,-2);row.name:SetWidth(234)
                row.name:SetText(B:ItemName(item));row.name:SetTextColor(.43,.78,1)
                row.bonus:SetText(B:Effect(item));row.bonus:Show()
                if equipped then row.bonus:SetTextColor(.55,1,.4) else row.bonus:SetTextColor(.83,.83,.83) end
                y=y+37
            end
        end
    end
    self.equipment:SetText(T("Equipment").." ("..n..")")
    self.empty:SetShown(n==0)
    if n==0 then self.empty:SetText(T("No matching items owned."));y=y+33 end
    self.areas:ClearAllPoints();self.areas:SetPoint("TOPLEFT",0,-y-5)
    y=y+25
    local count=0
    for _,area in ipairs(B.catalog.areas) do
        if B.Includes(area,selected) then
            count=count+1
            local row=self:Row(n+count,y)
            row.item=nil;row:EnableMouse(false);row:SetHeight(21)
            row.name:SetPoint("TOPLEFT",8,-4);row.name:SetWidth(265)
            row.name:SetText(B:AreaName(area));row.name:SetTextColor(1,1,1)
            row.icon:Hide();row.bonus:Hide();row.selected:SetShown(area==B.current)
            y=y+21
        end
    end
    self.areas:SetText(T("Areas").." ("..count..")")
    self.noAreas:SetShown(count==0)
    if count==0 then
        self.noAreas:ClearAllPoints();self.noAreas:SetPoint("TOPLEFT",8,-y);y=y+25
    end
    for i=n+count+1,#self.rows do self.rows[i].item=nil;self.rows[i]:Hide() end
    self.child:SetHeight(y)
    if self.scroll:GetVerticalScroll()>math.max(y-self.scroll:GetHeight(),0) then self.scroll:SetVerticalScroll(math.max(y-self.scroll:GetHeight(),0)) end
    self.lastArea,self.lastGear,self.dirty=B.current,B.gearVersion,nil
end

function panel:Layout(ui,active,combat)
    if not active then
        if self.frame and self.frame:IsShown() then self.frame:Hide();self.owned=nil;self.dirty=true end
        return
    end
    if not self.frame then self:Build(ui);self.dirty=true end
    if not B.scanned and not combat then B:UpdateEquipment() end
    self.frame:Show()
    for key,c in pairs(self.checks) do c:SetChecked(PC.db[key]);c:SetEnabled(not combat) end
    for key,control in pairs(self.sliders) do
        control.slider:SetEnabled(not combat)
        updateSlider(key,PC.db[key])
    end
    self.reset:SetEnabled(not combat)
    self.worldReset:SetEnabled(not combat)
    for _,button in ipairs(self.buttons) do button:SetEnabled(not combat) end
    if self.lastGear~=B.gearVersion then self.owned=nil end
    if self.dirty or self.lastArea~=B.current or self.lastGear~=B.gearVersion then
        if not self.selected then
            local area=B.current
            self.selected=area and area[1] or 1
            for _,item in ipairs(B.equipped) do
                if area and B:Matches(area,item) then
                    for _,key in ipairs(item) do if B.Includes(area,key) then self.selected=key;break end end
                    break
                end
            end
        end
        self.zone:SetText(B:Caption(B.current,true,true,18,true) or T("No confirmed area yet."))
        if B.current and self.zone:GetUnboundedStringWidth()>self.zone:GetWidth() then
            self.zone:SetText(B:Caption(B.current,true,true,16,true,true))
        end
        self:Fill()
    end
end
