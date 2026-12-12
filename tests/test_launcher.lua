-- Optional minimap launcher: only own frames, explicit clicks and drag-only work.
local SECRET={}
local scenarios,assertions=0,0
local function check(value,message)
    assertions=assertions+1
    if not value then error(message or "assertion failed",2)end
end
local function equal(actual,expected,message)
    check(actual==expected,(message or "mismatch")..": "..tostring(actual).." ~= "..tostring(expected))
end
local function near(actual,expected,message)check(math.abs(actual-expected)<.00001,message)end

local function setup(settings)
    local state={created=0,combat=false,cursorReads=0,nativeChanges=0,openCalls=0,settingsCalls=0,
        cursorX=400,cursorY=400,centreX=100,centreY=200,scale=2,shape="ROUND",events={},callbacks={}}
    local methods={}
    local function own(frame)
        if frame.native then state.nativeChanges=state.nativeChanges+1;error("native minimap may not be changed")end
        if frame.protected then error("protected frame may not be changed")end
    end
    function methods:IsForbidden()return self.forbidden or false end
    function methods:IsProtected()return self.protected or false end
    function methods:GetWidth()return self.width or 140 end
    function methods:GetHeight()return self.height or 140 end
    function methods:GetFrameLevel()return 8 end
    function methods:GetCenter()return state.centreX,state.centreY end
    function methods:GetEffectiveScale()return state.scale end
    function methods:IsShown()return self.shown end
    function methods:IsVisible()return self.shown and(not self.parent or self.parent:IsVisible())end
    function methods:SetScript(key,fn)own(self);self.scripts[key]=fn end
    function methods:GetScript(key)return self.scripts[key]end
    function methods:SetSize(width,height)own(self);self.width,self.height=width,height end
    function methods:SetHitRectInsets(...)own(self);self.insets={...}end
    function methods:SetPoint(...)own(self);self.point={...}end
    function methods:ClearAllPoints()own(self);self.point=nil end
    function methods:SetFrameLevel(level)own(self);self.level=level end
    function methods:RegisterForClicks(...)own(self);self.clicks={...}end
    function methods:RegisterForDrag(...)own(self);self.drags={...}end
    function methods:SetHighlightTexture(texture,blend)own(self);self.highlight,self.blend=texture,blend end
    function methods:SetEnabled(value)own(self);self.enabled=value end
    function methods:Hide()
        own(self);local old=self.shown;self.shown=false
        if old and self.scripts.OnHide then self.scripts.OnHide(self)end
    end
    function methods:Show()
        own(self);local old=self.shown;self.shown=true
        if not old and self.scripts.OnShow then self.scripts.OnShow(self)end
    end
    local function widget(native,parent)
        return setmetatable({native=native,parent=parent,shown=true,scripts={},textures={}}, {__index=methods})
    end
    function methods:CreateTexture(_,layer)
        own(self);local texture=widget(false,self);texture.layer=layer;self.textures[#self.textures+1]=texture;return texture
    end
    function methods:CreateMaskTexture()return self:CreateTexture()end
    function methods:CreateFontString()own(self);return widget(false,self)end
    function methods:SetTexture(value,wrapH,wrapV,filter)own(self);self.texture,self.filter=value,filter end
    function methods:SetColorTexture(...)own(self);self.fill={...}end
    function methods:SetText(value)own(self);self.text=value end
    function methods:SetTextColor(...)own(self);self.textColor={...}end
    function methods:SetShadowColor(...)own(self);self.shadowColor={...}end
    function methods:SetShadowOffset(...)own(self);self.shadowOffset={...}end
    function methods:SetAllPoints(relative)own(self);self.allPoints=relative end
    function methods:SetJustifyH(value)own(self);self.justifyH=value end
    function methods:SetJustifyV(value)own(self);self.justifyV=value end
    function methods:AddMaskTexture(mask)own(self);self.mask=mask end
    Minimap=widget(true);state.minimap=Minimap
    CreateFrame=function(kind,name,parent)
        equal(kind,"Button","launcher constructs only a button")
        equal(name,"PahnsCodexMinimapButton","launcher keeps one explicit own name")
        check(parent==Minimap,"launcher belongs to existing minimap")
        state.created=state.created+1
        local frame=widget(false,parent);frame.protected=state.createProtected
        return frame
    end
    IsAltKeyDown=function()return state.alt end
    GetLocale=function()return "enUS"end
    GetMinimapShape=function()return state.shape end
    GetCursorPosition=function()state.cursorReads=state.cursorReads+1;return state.cursorX,state.cursorY end
    SetCVar=function()error("no minimap preference writes")end
    GameTooltip={owner=nil,shown=false}
    function GameTooltip:IsOwned(owner)return self.owner==owner end
    function GameTooltip:SetOwner(owner)self.owner=owner end
    function GameTooltip:SetText(text)self.text=text end
    function GameTooltip:AddLine(line)self.lastLine=line end
    function GameTooltip:Show()self.shown=true end
    function GameTooltip:Hide()self.shown=false end
    local PC={name="PahnsCodex",db=settings or {showMinimapButton=true},Util={}}
    assert(loadfile("tests/core_fixture.lua"))(PC)
    PC.Util.IsPublic=function(value)return value~=SECRET end
    PC.Util.IsNumber=function(value)return value~=SECRET and type(value)=="number"and value==value and value~=math.huge and value~=-math.huge end
    function PC:RegisterModule(name,module)self[name]=module end
    function PC:RegisterEvent(name,callback)state.events[name]=callback end
    function PC:RegisterCallback(name,callback)state.callbacks[name]=callback end
    function PC:IsCombat()return state.combat end
    function PC:IsFeatureEnabled(key)return self.db[key]~=false end
    local uiFrame=widget(false);uiFrame.shown=false
    PC.UI={frame=uiFrame,SetTab=function(_,tab)equal(tab,"settings","right-click opens settings");state.settingsCalls=state.settingsCalls+1;return true end}
    function PC:Open()
        state.openCalls=state.openCalls+1
        if not self.UI.frame then self.UI.frame=widget(false);self.UI.frame.shown=false end
        if self.UI.frame:IsShown()then self.UI.frame:Hide()else self.UI.frame:Show()end
    end
    assert(loadfile("PahnsCodex/Core/Launcher.lua"))("PahnsCodex",PC)
    equal(state.created,0,"module load is lazy")
    PC.Launcher:Initialize()
    local function fire(name,...)state.events[name](name,...)end
    return PC,state,fire,widget
end

local function beginAltDrag(state,button)
    state.alt=true
    button.scripts.OnMouseDown(button,"LeftButton")
    button.scripts.OnDragStart(button,"LeftButton")
end

do
    local PC,s=setup({showMinimapButton=true,minimapButtonAngle=180})
    local L,button=PC.Launcher,PC.Launcher.button
    equal(#button.drags,1,"only the left button can drag")
    equal(button.drags[1],"LeftButton")
    button.scripts.OnEnter()
    equal(GameTooltip.lastLine,"Hold Alt and drag with the left mouse button")

    for _,modifier in ipairs({false,SECRET})do
        s.alt=modifier
        button.scripts.OnMouseDown(button,"LeftButton")
        button.scripts.OnDragStart(button,"LeftButton")
        check(not L.dragging and not button.scripts.OnUpdate,"drag requires Alt")
        button.scripts.OnDragStop()
        equal(PC.db.minimapButtonAngle,180)
    end
    equal(s.cursorReads,0,"ordinary drag does no cursor work")

    s.alt=true
    button.scripts.OnMouseDown(button,"LeftButton")
    button.scripts.OnClick(button,"LeftButton")
    equal(s.openCalls,0,"Alt-click without movement does not open the window")
    beginAltDrag(s,button)
    check(L.dragging,"Alt and left drag move the launcher")
    local angle=L.dragAngle
    s.alt=false
    s.cursorY=800
    button.scripts.OnUpdate()
    equal(button.scripts.OnUpdate,nil,"releasing Alt stops movement immediately")
    button.scripts.OnDragStop()
    button.scripts.OnClick(button,"LeftButton")
    equal(PC.db.minimapButtonAngle,angle,"saved the last position with Alt held")
    equal(s.openCalls,0,"early Alt release never toggles the main window")
    button.scripts.OnMouseDown(button,"LeftButton")
    button.scripts.OnClick(button,"LeftButton")
    equal(s.openCalls,1,"next normal click still opens the window")
    scenarios=scenarios+1
end

do
    local PC,s,fire=setup({showMinimapButton=false})
    equal(s.created,0,"disabled launcher creates no frame")
    PC.db.showMinimapButton=true;s.callbacks.SETTINGS_CHANGED("showMinimapButton")
    equal(s.created,1,"enabling launcher creates one own button")
    local button=PC.Launcher.button
    check(button.shown and button.enabled,"launcher is visible and interactive")
    equal(button.width,31,"standard button frame width")
    equal(button.height,31,"standard button frame height")
    equal(button.width-button.insets[1]-button.insets[2],32,"click target width preserved")
    equal(button.height-button.insets[3]-button.insets[4],32,"click target height preserved")
    equal(button.highlight,136477,"native highlight")
    local icon=PC.Launcher.icon
    equal(#button.textures,3,"native background, emblem, native overlay")
    local bg=button.textures[1]
    equal(bg.layer,"BACKGROUND")
    equal(bg.texture,136467)
    equal(bg.width,20)
    equal(bg.height,20)
    equal(bg.point[1],"CENTER")
    equal(bg.point[4],15.5)
    equal(bg.point[5],-15.5)
    local border=button.textures[3]
    equal(border.texture,136430,"native tracking border")
    equal(border.layer,"OVERLAY","native rim over emblem")
    equal(border.width,50,"padded texture sized to the neighboring rings")
    equal(border.height,50,"padded texture remains square")
    check(math.abs(30.99*border.width/53 - 29.16)<.25,"matches the measured ring diameter at the reported UI scale")
    equal(border.point[1],"TOPLEFT")
    equal(border.point[2],button)
    equal(border.point[3],"TOPLEFT")
    equal(border.point[4],0)
    equal(border.point[5],0)
    equal(icon.texture,"Interface\\AddOns\\PahnsCodex\\Media\\MinimapButton","uses packaged art")
    equal(icon.width,17,"non-Retail minimap icon width")
    equal(icon.height,17,"no image stretching")
    equal(icon.filter,"LINEAR","interpolate the prefiltered artwork at fractional UI scales")
    equal(icon.point[1],"CENTER","center the whole emblem")
    equal(icon.point[2],button,"attached to own launcher")
    equal(icon.point[3],"TOPLEFT","emblem and overlay use the same anchor")
    equal(icon.point[4],bg.point[4],"align to the visible ring horizontally")
    equal(icon.point[5],bg.point[5],"align to the visible ring vertically")
    equal(icon.mask,nil,"transparent edges need no additional crop")
    equal(PC.Launcher.monogram,nil,"no text over the artwork")
    equal(button.scripts.OnUpdate,nil,"idle launcher has no cursor polling")
    equal(s.cursorReads,0,"idle initialization reads no cursor")
    fire("PLAYER_ENTERING_WORLD");s.callbacks.SETTINGS_CHANGED("showMinimapButton")
    equal(s.created,1,"events reuse existing button")
    equal(s.nativeChanges,0,"launcher never changes native minimap")
    scenarios=scenarios+1
end

do
    local PC,s=setup()
    local button=PC.Launcher.button
    button.scripts.OnClick(button,"LeftButton")
    check(PC.UI.frame:IsShown(),"left click opens main window")
    equal(s.openCalls,1,"left click toggles once")
    button.scripts.OnClick(button,"RightButton")
    equal(s.openCalls,1,"right click does not accidentally close visible window")
    equal(s.settingsCalls,1,"right click chooses settings once")
    check(PC.UI.frame:IsShown(),"settings window stays open")
    button.scripts.OnClick(button,"LeftButton")
    check(not PC.UI.frame:IsShown(),"second left click closes main window normally")
    PC.UI.frame=nil
    button.scripts.OnClick(button,"RightButton")
    check(PC.UI.frame:IsShown(),"right click builds/opens missing main window")
    equal(s.settingsCalls,2,"newly opened window goes directly to settings")
    check(not PC.Launcher:Click("MiddleButton"),"unbound click performs no action")
    scenarios=scenarios+1
end

do
    local PC,s=setup({showMinimapButton=true,minimapButtonAngle=720})
    local L=PC.Launcher
    near(L.button.point[4],76,"normalized angle uses native round minimap radius")
    near(L.button.point[5],0,"normalized angle is due right")
    PC.db.minimapButtonAngle=-90;L:ApplySettings()
    near(L.button.point[4],0,"negative angle is normalized")
    near(L.button.point[5],-76,"negative angle retains correct orientation")
    PC.db.minimapButtonAngle=SECRET;L:ApplySettings()
    equal(L:GetAngle(),225,"restricted saved angle uses neutral default")
    check(PC.db.minimapButtonAngle==SECRET,"invalid stored data is never converted or persisted")
    PC.db.minimapButtonAngle=45;s.shape="SQUARE";s.minimap.width=100;s.minimap.height=80;L:ApplySettings()
    near(L.button.point[4],56,"square minimap follows actual horizontal edge")
    near(L.button.point[5],46,"square minimap follows actual vertical edge")
    s.shape=SECRET;L:ApplySettings()
    near(L.button.point[4],56/math.sqrt(2),"restricted shape safely retains round perimeter")
    equal(s.nativeChanges,0,"geometry leaves native dimensions and masks unchanged")
    scenarios=scenarios+1
end

do
    local PC,s=setup()
    local L,button=PC.Launcher,PC.Launcher.button
    s.cursorX,s.cursorY=600,400 -- /effectiveScale2 =>300,200, east of centre100,200.
    beginAltDrag(s,button)
    check(L.dragging and type(button.scripts.OnUpdate)=="function","drag explicitly starts cursor work")
    near(L.dragAngle,0,"cursor coordinates use native effective scale")
    equal(PC.db.minimapButtonAngle,nil,"drag does not persist on every update")
    near(button.point[4],76,"drag remains on minimap perimeter")
    near(button.point[5],0,"drag follows actual bearing")
    s.cursorX,s.cursorY=200,800;button.scripts.OnUpdate()
    near(L.dragAngle,90,"drag follows north")
    button.scripts.OnDragStop()
    near(PC.db.minimapButtonAngle,90,"stop stores chosen angle once")
    equal(button.scripts.OnUpdate,nil,"stop immediately releases cursor work")
    check(not L.dragging,"stop clears drag ownership")
    local reads=s.cursorReads;L:ApplySettings()
    equal(s.cursorReads,reads,"ordinary refresh never polls cursor")
    scenarios=scenarios+1
end

do
    local PC,s,fire=setup({showMinimapButton=true,minimapButtonAngle=90})
    local L,button=PC.Launcher,PC.Launcher.button
    beginAltDrag(s,button)
    s.combat=true;fire("PLAYER_REGEN_DISABLED")
    check(not button.enabled and not L.dragging,"combat disables interaction and ends own drag")
    equal(button.scripts.OnUpdate,nil,"combat stops drag polling")
    equal(PC.db.minimapButtonAngle,90,"interrupted drag does not overwrite saved position")
    check(not L:Click("LeftButton")and not L:StartDrag(),"combat cannot open or drag UI")
    equal(s.openCalls,0,"combat performs no main-window mutation")
    s.combat=false;fire("PLAYER_REGEN_ENABLED")
    check(button.enabled and button.shown,"out of combat restores optional launcher")
    beginAltDrag(s,button);button:Hide()
    equal(button.scripts.OnUpdate,nil,"hide releases active drag loop")
    check(not L.dragging,"hidden own button cannot keep drag state")
    equal(s.nativeChanges,0,"combat handling touches only own button")
    scenarios=scenarios+1
end

do
    local PC,s=setup()
    local L,button=PC.Launcher,PC.Launcher.button
    button.scripts.OnEnter()
    check(GameTooltip.shown and GameTooltip.owner==button,"launcher owns its concise tooltip")
    button.scripts.OnLeave()
    check(not GameTooltip.shown,"mouse leave dismisses the launcher tooltip")
    button.scripts.OnEnter()
    local foreign={};GameTooltip.owner=foreign
    L:HideTooltip()
    check(GameTooltip.shown,"cleanup never closes another owner's tooltip")
    beginAltDrag(s,button);PC.db.showMinimapButton=false;s.callbacks.SETTINGS_CHANGED("showMinimapButton")
    check(not button.shown and not L.dragging,"disabling hides button and clears drag")
    equal(button.scripts.OnUpdate,nil,"disabled module has no periodic work")
    check(not L:Click("RightButton"),"stale hidden click cannot open settings")
    for _,key in ipairs({"enableMapTools","enableWaypoints","enableQuests","enableProfessions","enableDungeons"})do
        PC.db[key]=false
        s.callbacks.SETTINGS_CHANGED(key)
    end
    check(button.shown and L:Click("RightButton"),"turning off all features leaves a working way back into settings")
    PC.db.enableQuests=true;s.callbacks.SETTINGS_CHANGED("enableQuests")
    check(not button.shown,"reenabling a feature restores the saved hidden preference")
    scenarios=scenarios+1
end

do
    local PC,s=setup()
    local L,button=PC.Launcher,PC.Launcher.button
    beginAltDrag(s,button)
    local oldAngle=L.angle
    s.cursorX=SECRET;button.scripts.OnUpdate()
    equal(L.angle,oldAngle,"secret cursor is not converted into an angle")
    s.cursorX=1000000;s.cursorY=-1000000;s.scale=SECRET;button.scripts.OnUpdate()
    equal(L.angle,oldAngle,"secret scale leaves position unchanged")
    s.scale=2;s.centreX=SECRET;button.scripts.OnUpdate()
    equal(L.angle,oldAngle,"secret minimap centre leaves position unchanged")
    s.centreX=100;button.scripts.OnUpdate()
    check(math.abs(button.point[4])<=76 and math.abs(button.point[5])<=76,"distant cursor cannot detach button from perimeter")
    button.scripts.OnDragStop()
    check(type(PC.db.minimapButtonAngle)=="number","only valid final drag angle is stored")
    scenarios=scenarios+1
end

do
    local PC,s,fire=setup({showMinimapButton=false})
    PC.db.showMinimapButton=true;Minimap=nil;fire("PLAYER_ENTERING_WORLD")
    equal(s.created,0,"missing native minimap never creates detached launcher")
    Minimap=s.minimap;s.combat=true;fire("PLAYER_REGEN_DISABLED")
    equal(s.created,0,"combat never constructs new launcher frames")
    s.combat=false;fire("ADDON_LOADED","Blizzard_Minimap")
    equal(s.created,1,"native minimap availability enables later attachment")
    PC.Launcher.button.protected=true
    local shown=PC.Launcher.button.shown
    PC.db.showMinimapButton=false;s.callbacks.SETTINGS_CHANGED("showMinimapButton")
    equal(PC.Launcher.button.shown,shown,"unexpected protected frame is never mutated during cleanup")
    equal(s.nativeChanges,0,"availability paths never mutate native map")
    scenarios=scenarios+1
end

print(string.format("Launcher: %d scenarios, %d assertions passed",scenarios,assertions))
