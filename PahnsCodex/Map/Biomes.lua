local addonName,PC=...
local U,T,D=PC.Util,PC.Translate,PC.BiomeData
local B={catalog=D,slots={},equipped={},icons={}}
PC:RegisterModule("Biomes",B)

-- The same order is used by the index, hover captions and minimap.
B.types={
    {name=T("Forest and Grassland"),color="b1eb78"},
    {name=T("Marsh and Swamp"),color="56ede0"},
    {name=T("Wasteland"),color="dfa571"},
    {name=T("Desert"),color="ffcf58"},
    {name=T("Snowy"),color="95dfff"},
    {name=T("Mountainous"),color="e2e4f2"},
    {name=T("Haunted"),color="cf96ff"},
    {name=T("Cavernous or Underground"),color="86cddd"},
    {name=T("Stronghold or City"),color="ffc064"},
    {name=T("Volcanic"),color="ff794c"},
}
-- Both font strings and texture regions sample the same 48px cells.
local atlas="Interface\\AddOns\\"..addonName.."\\Media\\BiomeIcons.blp"
for id,biome in ipairs(B.types) do
    local x,y=(id-1)%5*48,math.floor((id-1)/5)*48
    biome.x,biome.y=x,y
    biome.crop=":256:128:"..x..":"..(x+48)..":"..y..":"..(y+48).."|t"
end

function B:SetIcon(icon,value)
    if type(value)=="table" then
        local x,y=value.x,value.y
        icon:SetTexture(atlas)
        icon:SetTexCoord(x/256,(x+48)/256,y/128,(y+48)/128)
    else
        -- A pooled minimap slot can change from a biome to an item.
        icon:SetTexture(value)
        icon:SetTexCoord(0,1,0,1)
    end
end

local effects={
    x2=T("Effect doubled"),x3=T("Effect tripled"),proc=T("Double trigger chance"),
    half=T("Half as many hits"),set=T("4 pieces · Double mana"),
    speed=T("Movement speed"),mana=T("Mana regeneration"),spirit=T("Spirit"),
    stamina=T("Stamina"),pierce=T("Spell penetration"),resist=T("Resistances"),
    stealth=T("Stealth"),health=T("Health regeneration"),food=T("Longer food buffs"),
    mount=T("Mount speed"),mirror=T("Speed and invisibility"),slow=T("Stronger slow"),
    power=T("Spell damage and healing"),fire=T("Extra fire damage"),attack=T("Attack power"),
}
local multipliers={x2="×2",x3="×3",proc="×2",set="×2",half="½"}
local function valid(value) return U.IsInteger(value) and value>0 end
local function readText(fn,...)
    local ok,s=U.Read(fn,...)
    if ok and U.IsPublic(s) and type(s)=="string" and s~="" then return s end
end
local function texture(file,size,world)
    -- Zero dimensions follow the caption font. Lift the inline icon slightly
    -- to centre it on the Fishing digits above the font's descender space.
    local dimensions=":"..size..":"..size..(world and ":0:1" or ":0:0")
    if type(file)=="table" then return "|T"..atlas..dimensions..file.crop end
    return "|T"..file..dimensions.."|t"
end
-- Unused transparent rows below the atlas cells reserve an exact width
-- inside a FontString without relying on the font's space character.
local function space(width)
    if width<=0 then return "" end
    return "|T"..atlas..":8:"..width..":0:0:256:128:120:128:108:116|t"
end
local function color(hex,text) return "|cff"..hex..text.."|r" end
local function includes(row,id)
    for _,key in ipairs(row) do if key==id then return true end end
    return false
end
B.Includes=includes

function B:AreaName(area)
    if not area.localName then
        area.localName=readText(C_Map and C_Map.GetAreaInfo,area.id)
    end
    return area.localName or area.name
end

function B:ItemName(item)
    if item.pieces then return item.name end
    if not item.localName then
        item.localName=readText(C_Item and C_Item.GetItemNameByID,item.id)
    end
    local name=item.localName or item.name
    return item.level and name.." ("..item.level..")" or name
end

function B:Effect(item) return effects[item.effect] end
function B:Bonus(item) return multipliers[item.effect] or "+" end

-- Only a few named enclaves have a distinct biome within their parent map.
-- Resolve names through the client's current locale, never through coordinates.
local function localArea(subzone,zone)
    if not B.enclaves then
        B.enclaves={}
        for _,area in ipairs(D.areas) do
            if not area.map and not area.instance and not area.parent then
                B.enclaves[B:AreaName(area)]=area
            end
        end
    end
    return B.enclaves[subzone] or B.enclaves[zone]
end

function B:Locate(mapID)
    if PC:IsInInstance() then
        local ok,_,_,_,_,_,_,_,id=U.Read(GetInstanceInfo)
        if not ok or not valid(id) then return end
        local area=D.instances[id]
        if area and area.subzones then
            local sub=readText(GetSubZoneText)
            if sub then
                for _,row in ipairs(area.subzones) do
                    if sub==row.name or sub==self:AreaName(row) then
                        return #row>0 and row or nil
                    end
                end
            end
        end
        return area
    end
    local sub=readText(GetSubZoneText)
    local zone=readText(GetZoneText)
    return localArea(sub,zone) or D.maps[mapID]
end

-- Cache slots, not bag contents. Equipment changes update the single affected
-- slot. One item can belong to two biome groups or require a set threshold.
local function slotUsed(slot) return valid(slot) and slot<=18 and slot~=4 end
function B:ReadSlot(slot)
    local ok,id=U.Read(GetInventoryItemID,"player",slot)
    if not ok or not U.IsPublic(id) then self.retry=true;id=nil end
    local nextID=valid(id) and D.items[id] and id or nil
    if self.slots[slot]==nextID then return false end
    self.slots[slot]=nextID
    return true
end

function B:UpdateEquipment(slot)
    if PC:IsCombat() then self.retry=true;return end
    if type(GetInventoryItemID)~="function" then return end
    local changed=false
    if slot and self.scanned then
        changed=self:ReadSlot(slot)
    else
        self.retry=nil
        for index=1,18 do
            if slotUsed(index) and self:ReadSlot(index) then changed=true end
        end
        self.scanned=true
    end
    if not changed then return end
    local equipped,seen={},{}
    for index=1,18 do
        local id=self.slots[index]
        if id and not seen[id] then
            local item=D.items[id]
            seen[id]=true
            if item.pieces then
                seen[item]=(seen[item] or 0)+1
                if seen[item]==4 then equipped[#equipped+1]=item end
            else equipped[#equipped+1]=item end
        end
    end
    self.equipped=equipped
    self.gearVersion=(self.gearVersion or 0)+1
    return true
end

function B:Matches(area,item)
    for _,id in ipairs(item) do if includes(area,id) then return true end end
    return false
end

function B:NeedsEquipment()
    if PC:IsFeatureEnabled("enableMapTools") and (PC.db.showBiomeItems or PC.db.showMinimapBiomeItems) then return true end
    local ui=PC.UI
    return ui and ui.tab=="biomes" and ui.frame and ui.frame:IsShown()
end

function B:Enabled()
    return PC:IsFeatureEnabled("enableMapTools") and (PC.db.showBiomes or PC.db.showBiomeItems)
end

function B:Caption(area,biomes,gear,size,showName,compact,gap)
    if not area then return end
    local parts={}
    local world=gap~=nil or size==0
    if biomes then
        for _,key in ipairs(area) do parts[#parts+1]=texture(self.types[key],size,world) end
    end
    if showName then parts[#parts+1]=self:AreaName(area) end
    if gear then
        for _,item in ipairs(self.equipped) do
            if self:Matches(area,item) then
                local label=showName and not compact and " "..color("76c6ff",self:ItemName(item)).." " or ""
                parts[#parts+1]=texture(item.icon,size,world)..label..color("8bf56c",self:Bonus(item))
            end
        end
    end
    if #parts>0 then return table.concat(parts,gap and space(gap) or " ") end
end

function B:WorldCaption(mapID)
    local db=PC.db
    return self:Caption(D.maps[mapID],db.showBiomes,db.showBiomeItems,db.worldBiomeIconSize,nil,nil,db.worldBiomeGap)
end

-- Use one anchor even at (0,0). Switching from inline text to an overlay
-- halfway through a drag changes the baseline on the other axis.
function B:PositionCaption(state,payload)
    local row=state.biomeRow
    local x,y=PC.db.worldBiomeX,PC.db.worldBiomeY
    if not payload or not payload.icons then
        if row and row:IsShown() then row:Hide() end
        return payload and payload.fishing
    end
    local label=state.label
    if not label.CreateFontString or not label.Description.GetFont then return payload.fishing end
    if not row then
        row=label:CreateFontString(nil,"OVERLAY",SubZoneTextFont and "SubZoneTextFont" or "GameFontHighlight")
        row:SetWordWrap(false)
        state.biomeRow=row
    end
    if state.iconText~=payload.icons or state.prefix~=payload.prefix then
        local face,height,flags=label.Description:GetFont()
        if face and U.IsNumber(height) then row:SetFont(face,height,flags or "") end
        row:SetText(payload.prefix or "")
        state.rowCenterX=row:GetUnboundedStringWidth()/2
        state.rowCenterY=-(height or row:GetStringHeight())/2
        row:SetText(payload.icons)
        state.iconText,state.prefix=payload.icons,payload.prefix
        state.reserved=(payload.prefix or "")..space(math.ceil(row:GetUnboundedStringWidth()))
        state.rowX=nil
    end
    if state.rowX~=x or state.rowY~=y then
        row:ClearAllPoints()
        row:SetPoint("CENTER",label.Description,"TOP",state.rowCenterX+x,state.rowCenterY+y)
        state.rowX,state.rowY=x,y
    end
    if not row:IsShown() then row:Show() end
    return state.reserved
end

function B:ShowTooltip(frame)
    local tip,area=GameTooltip,self.current
    if not tip or not PC.db.biomeTooltip or not area then return end
    tip:SetOwner(frame,"ANCHOR_LEFT")
    if PC.db.showMinimapBiomes then
        for _,id in ipairs(area) do
            local t=self.types[id]
            tip:AddLine(texture(t,18).." "..color(t.color,t.name),1,1,1)
        end
    end
    if PC.db.showMinimapBiomeItems then
        for _,item in ipairs(self.equipped) do
            if self:Matches(area,item) then
                if PC.db.showMinimapBiomes then tip:AddLine(" ") end
                tip:AddLine(texture(item.icon,17).." "..self:ItemName(item),.43,.78,1)
                tip:AddLine(self:Effect(item),.6,1,.42)
            end
        end
    end
    tip:Show()
end

local function hideTip(frame)
    if GameTooltip and GameTooltip.IsOwned and GameTooltip:IsOwned(frame) then GameTooltip:Hide() end
end
local function makeStrip()
    local frame=CreateFrame("Frame",nil,Minimap)
    frame:SetScript("OnEnter",function(f) B:ShowTooltip(f) end)
    frame:SetScript("OnLeave",hideTip)
    frame:SetScript("OnHide",hideTip)
    return frame
end

function B:Draw()
    local area,db=self.current,PC.db
    local n=0
    if area and Minimap and PC:IsFeatureEnabled("enableMapTools") and not PC:IsCombat() then
        if db.showMinimapBiomes then
            for _,id in ipairs(area) do n=n+1;self.icons[n]=self.types[id] end
        end
        if db.showMinimapBiomeItems then
            for _,item in ipairs(self.equipped) do
                if self:Matches(area,item) then n=n+1;self.icons[n]=item.icon end
            end
        end
    end
    local frame=self.strip
    if n==0 then if frame then frame:Hide() end;return end
    if not frame then frame=makeStrip();self.strip=frame;frame.textures={} end
    local size,gap=db.biomeIconSize,db.biomeGap
    frame:SetSize(n*size+(n-1)*gap,size)
    frame:ClearAllPoints()
    frame:SetPoint("TOP",Minimap,"BOTTOM",db.biomeX,db.biomeY)
    frame:EnableMouse(db.biomeTooltip)
    if frame.SetMouseClickEnabled then frame:SetMouseClickEnabled(false) end
    for i=1,n do
        local icon=frame.textures[i]
        if not icon then icon=frame:CreateTexture(nil,"ARTWORK");frame.textures[i]=icon end
        icon:SetSize(size,size);icon:ClearAllPoints()
        icon:SetPoint("LEFT",frame,"LEFT",(i-1)*(size+gap),0)
        self:SetIcon(icon,self.icons[i]);icon:Show()
    end
    for i=n+1,#frame.textures do frame.textures[i]:Hide() end
    frame:Show()
    if GameTooltip and GameTooltip.IsOwned and GameTooltip:IsOwned(frame) then
        if db.biomeTooltip then self:ShowTooltip(frame) else hideTip(frame) end
    end
end

function B:Refresh(gearChanged)
    self:Draw()
    if gearChanged and PC.db.showBiomeItems and PC.Map then PC.Map:RefreshCaptions() end
    if PC.UI and PC.UI.tab=="biomes" then PC.UI:ScheduleRefresh() end
end

function B:OnAreaChanged(mapID)
    local area=self:Locate(mapID)
    local gear=not self.scanned and self:NeedsEquipment() and self:UpdateEquipment()
    if area~=self.current or gear then self.current=area;self:Refresh(gear) end
end

function B:Initialize()
    PC:RegisterEvent("PLAYER_EQUIPMENT_CHANGED",function(_,slot)
        if not slotUsed(slot) or not self.scanned then return end
        if not self:NeedsEquipment() then self.scanned=nil;return end
        if self:UpdateEquipment(slot) then self:Refresh(true) end
    end)
    PC:RegisterEvent("PLAYER_REGEN_DISABLED",function() if self.strip then self.strip:Hide() end end)
    PC:RegisterEvent("PLAYER_REGEN_ENABLED",function() self:Refresh(self.retry and self:UpdateEquipment()) end)
    PC:RegisterCallback("BIOME_LAYOUT_CHANGED",function(_,_,world)
        if not world then self:Draw() end
    end)
    PC:RegisterCallback("SETTINGS_CHANGED",function(key)
        if not key or key=="enableMapTools" or key=="showMinimapBiomes" or key=="showMinimapBiomeItems"
            or key=="showBiomeItems" or key=="biomeTooltip" then
            if not self.scanned and self:NeedsEquipment() then self:UpdateEquipment() end
            self:Draw()
        end
    end)
end
