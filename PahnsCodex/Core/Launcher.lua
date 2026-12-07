local addonName, PC = ...
local T = PC.Translate or function(text) return text end

-- One optional launcher on the existing minimap. It owns no native scripts,
-- CVars, other addon buttons or minimap layout; cursor polling runs only while
-- the user deliberately drags this button.
local Launcher = {}
PC:RegisterModule("Launcher", Launcher)
local U = PC.Util
local DEFAULT_ANGLE = 225

local function Read(fn,...)
    if type(fn)~="function" then return false end
    return pcall(fn,...)
end
local function Usable(frame)
    if not U.IsPublic(frame) or not frame or (type(frame)~="table" and type(frame)~="userdata") then return false end
    if type(frame.IsForbidden)=="function" then
        local ok,value=Read(frame.IsForbidden,frame)
        if not ok or not U.IsPublic(value) or value~=false then return false end
    end
    return true
end
local function OwnUsable(frame)
    if not Usable(frame) then return false end
    if type(frame.IsProtected)=="function" then
        local ok,value=Read(frame.IsProtected,frame)
        if not ok or not U.IsPublic(value) or value~=false then return false end
    end
    return true
end
local featureSwitches = {enableMapTools=true, enableWaypoints=true, enableQuests=true, enableProfessions=true, enableDungeons=true}
local function Enabled()
    local settings = PC.db
    if not settings then return false end
    if settings.showMinimapButton ~= false or settings.enabled == false then return true end
    for key in pairs(featureSwitches) do
        if settings[key] ~= false then return false end
    end
    return true
end
local function AltDown()
    local ok,down=Read(IsAltKeyDown)
    return ok and U.IsPublic(down) and down==true
end
local function Angle(value)
    if not U.IsNumber(value) then return DEFAULT_ANGLE end
    return value%360
end
local function Bearing(x,y)
    if x==0 and y==0 then return end
    if type(math.atan2)=="function" then return math.atan2(y,x) end
    if x>0 then return math.atan(y/x) end
    if x<0 then return math.atan(y/x)+(y>=0 and math.pi or -math.pi) end
    return y>0 and math.pi/2 or -math.pi/2
end

function Launcher:GetAngle()
    return Angle(PC.db and PC.db.minimapButtonAngle)
end

function Launcher:HideTooltip()
    local ok,owned=Read(GameTooltip and GameTooltip.IsOwned,GameTooltip,self.button)
    if ok and U.IsPublic(owned) and owned==true then Read(GameTooltip.Hide,GameTooltip) end
end

function Launcher:Position(angle)
    if not OwnUsable(self.button) or not Usable(Minimap) or PC:IsCombat() then return false end
    local widthOK,width=Read(Minimap.GetWidth,Minimap)
    local heightOK,height=Read(Minimap.GetHeight,Minimap)
    if not widthOK or not heightOK or not U.IsNumber(width) or not U.IsNumber(height) or width<=0 or height<=0 then return false end
    angle=Angle(angle)
    local radians=math.rad(angle)
    local x,y=math.cos(radians),math.sin(radians)
    -- GetMinimapShape is an optional UI/addon convention. A missing or private
    -- value retains the native round perimeter; no masks or shapes are changed.
    local shapeOK,shape=Read(GetMinimapShape)
    if shapeOK and U.IsPublic(shape) and shape=="SQUARE" then
        local divisor=math.max(math.abs(x),math.abs(y))
        x,y=x/divisor,y/divisor
    end
    self.button:ClearAllPoints()
    self.button:SetPoint("CENTER",Minimap,"CENTER",x*(width/2+6),y*(height/2+6))
    self.angle=angle
    return true
end

function Launcher:StopDrag(save)
    local wasDragging=self.dragging
    self.dragging=nil
    if OwnUsable(self.button) then self.button:SetScript("OnUpdate",nil) end
    if save and wasDragging and Enabled() and not PC:IsCombat() and PC.db and U.IsNumber(self.dragAngle) then
        PC.db.minimapButtonAngle=Angle(self.dragAngle)
    end
    self.dragAngle=nil
end

function Launcher:UpdateDrag()
    if not self.dragging or not Enabled() or PC:IsCombat() or not OwnUsable(self.button) or not Usable(Minimap) then
        self:StopDrag(false);return
    end
    local visibleOK,visible=Read(self.button.IsVisible or self.button.IsShown,self.button)
    if not visibleOK or not U.IsPublic(visible) or visible~=true then self:StopDrag(false);return end
    if not AltDown() then self:StopDrag(true);return end
    local cursorOK,x,y=Read(GetCursorPosition)
    local centreOK,cx,cy=Read(Minimap.GetCenter,Minimap)
    local scaleOK,scale=Read(Minimap.GetEffectiveScale,Minimap)
    if not cursorOK or not centreOK or not scaleOK or not U.IsNumber(x) or not U.IsNumber(y)
        or not U.IsNumber(cx) or not U.IsNumber(cy) or not U.IsNumber(scale) or scale<=0 then return end
    local radians=Bearing(x/scale-cx,y/scale-cy)
    if not U.IsNumber(radians) then return end
    local angle=Angle(math.deg(radians))
    if self:Position(angle) then self.dragAngle=angle end
end

function Launcher:StartDrag()
    if not Enabled() or PC:IsCombat() or not OwnUsable(self.button) then return false end
    if not self.altClick or not AltDown() then return false end
    self:HideTooltip()
    self.dragging=true
    self.button:SetScript("OnUpdate",function()self:UpdateDrag()end)
    self:UpdateDrag()
    return true
end

function Launcher:OpenSettings()
    if not Enabled() or PC:IsCombat() or not PC.UI or type(PC.UI.SetTab)~="function" then return false end
    local frame=PC.UI.frame
    local ok,shown=Read(frame and frame.IsShown,frame)
    if not (ok and U.IsPublic(shown) and shown==true) then
        if type(PC.Open)~="function" then return false end
        PC:Open()
    end
    frame=PC.UI.frame
    ok,shown=Read(frame and frame.IsShown,frame)
    if not ok or not U.IsPublic(shown) or shown~=true then return false end
    return PC.UI:SetTab("settings")
end

function Launcher:Click(mouseButton)
    if not Enabled() or PC:IsCombat() then return false end
    if mouseButton=="LeftButton" and (self.altClick or AltDown()) then return false end
    self:HideTooltip()
    if mouseButton=="RightButton" then return self:OpenSettings() end
    if mouseButton=="LeftButton" and type(PC.Open)=="function" then PC:Open();return true end
    return false
end

function Launcher:CreateButton()
    if self.button then return OwnUsable(self.button) end
    if not Enabled() or PC:IsCombat() or not Usable(Minimap) or type(CreateFrame)~="function" then return false end
    local button=CreateFrame("Button","PahnsCodexMinimapButton",Minimap)
    if not OwnUsable(button) then return false end
    self.button=button
    button:Hide()
    button:SetSize(31,31)
    -- Keep the existing 32-unit click area around the standard frame.
    button:SetHitRectInsets(-.5,-.5,-.5,-.5)
    local ok,level=Read(Minimap.GetFrameLevel,Minimap)
    if ok and U.IsNumber(level) then button:SetFrameLevel(level+10) end
    button:RegisterForClicks("LeftButtonUp","RightButtonUp")
    button:RegisterForDrag("LeftButton")
    button:SetHighlightTexture(136477)
    -- The tracking texture is padded on the right and bottom. At 50 units
    -- its visible ring matches the other buttons and surrounds (15.5,15.5).
    local background=button:CreateTexture(nil,"BACKGROUND")
    background:SetTexture(136467)
    background:SetSize(20,20)
    background:SetPoint("CENTER",button,"TOPLEFT",15.5,-15.5)
    local icon=button:CreateTexture(nil,"ARTWORK")
    icon:SetSize(17,17)
    icon:SetPoint("CENTER",button,"TOPLEFT",15.5,-15.5)
    icon:SetTexture("Interface\\AddOns\\"..addonName.."\\Media\\MinimapButton",nil,nil,"LINEAR")
    self.icon=icon
    local border=button:CreateTexture(nil,"OVERLAY")
    border:SetTexture(136430)
    border:SetSize(50,50)
    border:SetPoint("TOPLEFT",button,"TOPLEFT",0,0)
    -- Remember Alt on press so releasing it before the mouse never toggles the window.
    button:SetScript("OnMouseDown",function(_,mouseButton)
        if mouseButton=="LeftButton" then self.altClick=AltDown() end
    end)
    button:SetScript("OnClick",function(_,mouseButton)self:Click(mouseButton)end)
    button:SetScript("OnDragStart",function()self:StartDrag()end)
    button:SetScript("OnDragStop",function()self:StopDrag(true)end)
    button:SetScript("OnHide",function()self.altClick=nil;self:StopDrag(false);self:HideTooltip()end)
    button:SetScript("OnShow",function()self:Position(self:GetAngle())end)
    button:SetScript("OnEnter",function()
        if not Enabled() or not GameTooltip then return end
        GameTooltip:SetOwner(button,"ANCHOR_LEFT")
        GameTooltip:SetText(PC.name or "PahnsCodex",1,.82,0)
        GameTooltip:AddLine(T("Left-click: Open"),1,1,1)
        GameTooltip:AddLine(T("Right-click: Settings"),1,1,1)
        GameTooltip:AddLine(T("Hold Alt and drag with the left mouse button"),.75,.75,.75)
        GameTooltip:Show()
    end)
    button:SetScript("OnLeave",function()self:HideTooltip()end)
    return true
end

function Launcher:ApplySettings()
    if not Enabled() then
        self:StopDrag(false);self:HideTooltip()
        if OwnUsable(self.button) then self.button:Hide() end
        return
    end
    if not self.button and not self:CreateButton() then return end
    if not OwnUsable(self.button) then return end
    if PC:IsCombat() then
        self:StopDrag(false);self:HideTooltip();self.button:SetEnabled(false)
        return
    end
    self.button:SetEnabled(true)
    self:Position(self:GetAngle())
    self.button:Show()
end

function Launcher:Initialize()
    PC:RegisterCallback("SETTINGS_CHANGED",function(key)
        if key==nil or key=="enabled" or key=="showMinimapButton" or key=="minimapButtonAngle" or featureSwitches[key] then self:ApplySettings() end
    end)
    PC:RegisterEvent("PLAYER_REGEN_DISABLED",function()self:ApplySettings()end)
    PC:RegisterEvent("PLAYER_REGEN_ENABLED",function()self:ApplySettings()end)
    for _,event in ipairs({"PLAYER_ENTERING_WORLD","UI_SCALE_CHANGED","DISPLAY_SIZE_CHANGED","MINIMAP_UPDATE_ZOOM"})do
        PC:RegisterEvent(event,function()self:ApplySettings()end)
    end
    PC:RegisterEvent("ADDON_LOADED",function(_,name)if name=="Blizzard_Minimap"then self:ApplySettings()end end)
    self:ApplySettings()
end
