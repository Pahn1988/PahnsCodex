local assertions=0
local function check(value,message)
    assertions=assertions+1
    assert(value,message)
end
local function equal(actual,expected,message)
    check(actual==expected,(message or "mismatch")..": "..tostring(actual).." ~= "..tostring(expected))
end
local function fixture(path)
    local file=assert(io.open(path));local text=file:read("*a");file:close()
    return assert(loadstring(text:sub(1,assert(text:find("\ndo\n",1,true))-1).."\nreturn setup"))()
end

local PC=fixture("tests/test_map.lua")()
local function texture()
    return {SetTexture=function(self,v)self.texture=v;self.atlas=nil end,
        SetAtlas=function(self,v)self.atlas=v end,SetTexCoord=function()end,
        SetShown=function(self,v)self.shown=v end,SetSize=function(self,w,h)self.width,self.height=w,h end,
        SetPoint=function(self,...)self.point={...}end,ClearAllPoints=function()end,Show=function()end,Hide=function()end}
end
local pin={Icon=texture(),QuestBackground=texture(),Selected=texture()}
function pin:SetSize(w,h)self.width,self.height=w,h end
function pin:CreateTexture()return texture()end
C_Texture={GetAtlasInfo=function()return {width=32,height=32}end}
PC.db.showQuestOverview=true
local variants={
    {"questAvailablePinScale","quest","available",18},
    {"questTurninPinScale","quest","turnin",18},
    {"questObjectivePinScale","quest","objective",32},
    {"innPinScale","inn",nil,18},{"flightPinScale","flight",nil,18},
    {"trainerPinScale","trainer",nil,18},{"vendorPinScale","vendor",nil,18},
    {"dropPinScale","drop",nil,22},{"objectPinScale","object",nil,22},
    {"objectPinScale","container",nil,22},{"waypointPinScale","waypoint",nil,22},
    {"entrancePinScale","entrance",nil,32},{"entrancePinScale","dungeon",nil,32},
    {"bossPinScale","boss",nil,22},
}
for _,row in ipairs(variants)do
    local key,kind,stage,base=unpack(row)
    local record={kind=kind,stage=stage,questID=kind=="quest" and 101 or nil,x=.2,y=.3}
    for _,value in ipairs({.5,1,2})do
        PC.db[key]=value
        PahnsCodexMapPinMixin.OnAcquired(pin,record)
        local service=kind=="inn" or kind=="flight" or kind=="trainer" or kind=="vendor"
        equal(pin.width,service and (base-4)*value+4 or base*value,key.." applies to its marker")
        equal(record.x,.2,"size leaves the source coordinates intact")
    end
    PC.db[key]=nil
end
PC.db.questTurninPinScale=2;PC.db.pinScale=1.25
local turnin={kind="quest",stage="turnin",questID=101,x=.2,y=.3}
PahnsCodexMapPinMixin.OnAcquired(pin,turnin)
equal(pin.width,45,"type size composes with the saved global size")
equal(pin.Icon.atlas,"QuestTurnin","question marks use the matching world-map icon")
equal(pin.Icon.point[2],-4,"icon inset scales with the symbol rather than shrinking its artwork")
check(not pin.QuestBackground.shown and not pin.Selected.shown,"question marks keep their plain presentation")
PahnsCodexMapPinMixin.OnAcquired(pin,{kind="quest",stage="available",questID=102,x=.2,y=.3})
equal(pin.width,22.5,"reusing a question-mark button does not enlarge an offer")
equal(pin.Icon.atlas,"QuestNormal","offers retain the confirmed artwork")
equal(pin.Icon.point[2],-2,"recycled offer restores the standard inset")
PC.db.pinScale=1;PC.db.flightPinScale=2
PahnsCodexMapPinMixin.OnAcquired(pin,{kind="quest",stage="available",questID=102,x=.2,y=.3,secondary={kind="flight"}})
equal(pin.width,18,"secondary symbol size leaves its quest unchanged")
equal(pin.ServiceBadge.width,28,"shared flight badge uses the flight setting")
PC.db.flightPinScale=1;PC.db.questTurninPinScale=0
equal(PC.Map:GetPinScale(turnin),.5,"defensive lower bound")
PC.db.questTurninPinScale=99
equal(PC.Map:GetPinScale(turnin),2,"defensive upper bound")
PC.db.questTurninPinScale=0/0
equal(PC.Map:GetPinScale(turnin),1,"invalid saved sizes use the default")

local core=fixture("tests/test_integration.lua")()
local tested={}
for _,row in ipairs(variants)do
    local key=row[1]
    if not tested[key]then
    tested[key]=true
    equal(core.db[key],1,"existing profiles default each type to 100 percent")
    check(core:SetSetting(key,1.35),"type size is a real saved setting")
    equal(core.db[key],1.35,"setting is saved without changing the global size")
    check(core:SetSetting(key,99),"numeric values are bounded")
    equal(core.db[key],2,"upper bound is persisted")
    check(not core:SetSetting(key,0/0),"invalid values are rejected")
    core:SetSetting(key,1.35)
    end
end
core:InitializeDatabase()
equal(core.db.questTurninPinScale,1.35,"type sizes survive database initialization")
local loot=core.DungeonGuide:GetLoot({creatureID=10430,reference=core.Data.GuideBosses.upperblackrock["upperblackrock:1:6"]})
local skinning
for _,item in ipairs(loot)do if item.itemID==12731 then skinning=item.sourceRequirement end end
equal(skinning,"Requires Skinning 315","harvested loot explains its profession requirement")
local foundCache=0
for spell,recipe in pairs(core.ProfessionData.recipes)do
    for _,source in ipairs(recipe.sources or {})do
        if source.kind=="object" and source.sourceID==179501 then
            local rows=core.Professions:GetRecipeSources(spell)
            local found
            for _,row in ipairs(rows)do
                if row.kind=="object" and row.sourceID==179501 then
                    check(row.name=="Knot Thimblejack's Cache","object ID is resolved in its own namespace")
                    check(not row.mapID and not row.x,"an instance name does not invent a map coordinate")
                    found=true
                end
            end
            check(found,"published cache source appears in the recipe browser")
            foundCache=foundCache+1
        end
    end
end
equal(foundCache,11,"all eleven published cache patterns have a source")
local hoof=core.ProfessionData.recipes[1294289]
equal(hoof.craftedItemID,274490,"new recipe crafts the current client item")
equal(hoof.itemID,274491,"new recipe uses its actual teaching pattern")
equal(hoof.requiredSkill,165,"teaching-item skill requirement is preserved")
equal(core.ProfessionData.recipeIcons[1294289],132539,"new recipe has the product icon")
local vendors={}
for _,row in ipairs(core.Professions:GetRecipeSources(1294289))do vendors[row.sourceID]=row end
check(vendors[253139] and vendors[253140],"both published centaur quartermasters are available as sources")

local uiPC,state,flush=fixture("tests/test_ui.lua")()
uiPC:Open();flush()
local ui=uiPC.UI
ui.tab="settings";ui.settingsCategory="symbolSizes";ui:Refresh()
for _,row in ipairs(variants)do
    local slider=ui.sliders[row[1]].slider
    check(slider:IsShown(),"each symbol type is reachable in settings")
    equal(slider.width,150,"sliders fit the two-column category")
    local point=slider.anchors[1]
    check(point[2]>=8 and point[2]+slider.width+60<=450,"slider and value fit inside the panel")
    check(point[3]>=-304,"all sliders remain above the help text")
end
ui.sliders.questTurninPinScale.slider.scripts.OnValueChanged(nil,1.4)
equal(uiPC.db.questTurninPinScale,1.4,"question-mark control updates its own setting")
equal(uiPC.db.pinScale,1,"question-mark control keeps the global setting")
state.combat=true;ui:Refresh()
check(not ui.sliders.questTurninPinScale.slider.enabled,"size changes are disabled during combat")
print("Symbol sizes: "..assertions.." assertions passed")
