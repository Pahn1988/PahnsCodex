local addonName, PC = ...
local Backgrounds = {}
PC:RegisterModule("Backgrounds", Backgrounds)
local U = PC.Util
local PREFIX = "Interface\\AddOns\\"..addonName.."\\Media\\"
local CLASS_BACKGROUNDS={
    DRUID="Druid",WARRIOR="Warrior",PALADIN="Paladin",HUNTER="Hunter",
    ROGUE="Rogue",PRIEST="Priest",SHAMAN="Shaman",MAGE="Mage",WARLOCK="Warlock",
}
local WINDOW_BACKGROUNDS={quests="Quests",recipes="Recipes",settings="Settings",biomes="Biomes"}

function Backgrounds:Initialize()
    -- No startup texture loads, timers or event polling.
end

function Backgrounds:ClassFile(token)
    local file=U.IsPublic(token) and type(token)=="string" and CLASS_BACKGROUNDS[token]
    return file and "Classes\\"..file..".blp" or nil
end

function Backgrounds:WindowFile(page)
    local file=U.IsPublic(page) and type(page)=="string" and WINDOW_BACKGROUNDS[page]
    return file and "Windows\\"..file..".blp" or nil
end

function Backgrounds:Create(frame,left,top,right,bottom,sublevel)
    local art=frame:CreateTexture(nil,"BACKGROUND",nil,sublevel or -6)
    art:SetPoint("TOPLEFT",left,top);art:SetPoint("BOTTOMRIGHT",right,bottom)
    art:SetAlpha(1);art:Hide()
    return art
end

function Backgrounds:Clear(art)
    if not art then return end
    art:Hide()
    if art.pahnArtPath then art:SetTexture(nil) end
    art.pahnArtPath,art.pahnArtAvailable,art.pahnArtAspect,art.pahnArtBrightness=nil,nil,nil,nil
    art.pahnArtSaturation=nil
    art.pahnArtOpacity=nil
end

-- One texture per window, bound only while that view is visible. Changing
-- brightness, list contents or window size never reloads the image file.
function Backgrounds:Show(art,frame,path,brightness,insetWidth,insetHeight)
    if not art or not frame then return false end
    local opacity=U.IsNumber(PC.db.backgroundOpacity) and math.max(0,math.min(1,PC.db.backgroundOpacity)) or .25
    if not frame:IsShown() or not PC:IsFeatureEnabled() or not path or opacity==0 then
        self:Clear(art);return false
    end
    if art.pahnArtPath~=path then
        art.pahnArtPath=path
        art.pahnArtSaturation=nil
        local ok,result=pcall(art.SetTexture,art,PREFIX..path,nil,nil,"TRILINEAR")
        -- Addon-local files need no CASC file ID. A nil return can be success.
        art.pahnArtAvailable=ok and U.IsPublic(result) and result~=false
        if not art.pahnArtAvailable then art:SetTexture(nil) end
    end
    local width,height=frame:GetWidth(),frame:GetHeight()
    if U.IsNumber(width) and U.IsNumber(height) then
        width,height=width-(insetWidth or 0),height-(insetHeight or 0)
        if width>0 and height>0 then
            local aspect=width/height
            if art.pahnArtAspect~=aspect then
                art.pahnArtAspect=aspect
                if aspect>=1 then
                    local margin=(1-1/aspect)/2
                    art:SetTexCoord(0,1,margin,1-margin)
                else
                    local margin=(1-aspect)/2
                    art:SetTexCoord(margin,1-margin,0,1)
                end
            end
        end
    end
    brightness=U.IsNumber(brightness) and math.max(.35,math.min(1,brightness)) or 1
    if art.pahnArtBrightness~=brightness then
        art.pahnArtBrightness=brightness
        art:SetVertexColor(brightness,brightness,brightness)
    end
    local saturation=U.IsNumber(PC.db.backgroundSaturation) and math.max(0,math.min(1,PC.db.backgroundSaturation)) or 1
    if art.pahnArtSaturation~=saturation and type(art.SetDesaturation)=="function" then
        art.pahnArtSaturation=saturation
        art:SetDesaturation(1-saturation)
    end
    if art.pahnArtOpacity~=opacity then art.pahnArtOpacity=opacity;art:SetAlpha(opacity) end
    art:SetShown(art.pahnArtAvailable==true)
    return art.pahnArtAvailable==true
end
