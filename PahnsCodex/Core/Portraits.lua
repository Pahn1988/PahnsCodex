local _, PC = ...
local Portraits = {}
PC:RegisterModule("Portraits", Portraits)
local U = PC.Util
function Portraits:Initialize()
    -- Portrait surfaces are bound only when an actual guide/map row is shown.
end
local function read(fn, ...)
    if type(fn) ~= "function" then return false end
    return pcall(fn, ...)
end
local function allowed()
    return not PC:IsCombat() and (not PC.IsFeatureEnabled or PC:IsFeatureEnabled("enableDungeons"))
end

-- Keep a native portrait's surface alive across loot/list refreshes. Repeatedly
-- clearing it interrupts the client's asynchronous creature portrait loading.
-- At most two delayed retries are made per new binding; no polling or models.
function Portraits:Apply(texture, owner, displayID, art, crop, fallback)
    if not texture or not allowed() then return false end
    local validID=U.IsNumber(displayID) and displayID>0 and displayID%1==0
    displayID=validID and displayID or nil
    if not U.IsPublic(art) or not (type(art)=="string" or U.IsNumber(art)) then art=nil end
    if not U.IsPublic(crop) or type(crop)~="table" or not U.IsNumber(crop[1]) or not U.IsNumber(crop[2])
        or not U.IsNumber(crop[3]) or not U.IsNumber(crop[4]) then crop={0,1,0,1} end
    if not U.IsPublic(fallback) or not (type(fallback)=="string" or U.IsNumber(fallback)) then fallback=nil end
    local key=table.concat({displayID or "",art or "",crop[1],crop[2],crop[3],crop[4],fallback or ""},":")
    local state=texture.pahnPortraitBinding
    if state and state.key==key and state.renderer==SetPortraitTextureFromCreatureDisplayID then
        texture:SetShown(state.shown)
        return state.drawn
    end
    state={key=key,renderer=SetPortraitTextureFromCreatureDisplayID,attempts=0}
    texture.pahnPortraitBinding=state
    texture:SetTexture(nil);texture:SetTexCoord(0,1,0,1)
    local function draw()
        if texture.pahnPortraitBinding~=state or not allowed() then return end
        state.attempts=state.attempts+1
        local drawn=false
        if displayID and type(state.renderer)=="function" then
            texture:Show()
            local ok,result=read(state.renderer,texture,displayID)
            drawn=ok and U.IsPublic(result) and result~=false
            if drawn then texture:SetTexCoord(0,1,0,1) end
        end
        if not drawn and art then
            texture:SetTexCoord(unpack(crop,1,4))
            local ok,result=read(texture.SetTexture,texture,art)
            drawn=ok and U.IsPublic(result) and result~=false
        end
        state.drawn=drawn
        state.shown=drawn or fallback~=nil
        if not drawn then texture:SetTexture(fallback) end
        texture:SetShown(state.shown)
        if displayID and type(state.renderer)=="function" and state.attempts<3 and C_Timer and type(C_Timer.After)=="function" then
            local delay=state.attempts==1 and .2 or .8
            C_Timer.After(delay,function()
                if texture.pahnPortraitBinding~=state then return end
                local ok,visible=read(owner and (owner.IsVisible or owner.IsShown),owner)
                if ok and U.IsPublic(visible) and visible==true then draw() end
            end)
        end
    end
    draw()
    return state.drawn
end
