-- Real source joins and destinations, without a running game client.
local assertions=0
local function check(value,message) assertions=assertions+1;assert(value,message) end
local PC={Data={},Util={},db={},char={}}
function PC:IsFeatureEnabled()return true end
function PC:RegisterModule(name,module)self[name]=module end
assert(loadfile("tests/core_fixture.lua"))(PC)
function PC.Util.IsPublic()return true end
function PC.Util.IsNumber(v)return type(v)=="number" and v==v and math.abs(v)<math.huge end
assert(loadfile("PahnsCodex/Quests/QuestPoints.lua"))("PahnsCodex",PC)
assert(loadfile("PahnsCodex/Data/Quests.lua"))("PahnsCodex",PC)
assert(loadfile("PahnsCodex/Data/Professions.lua"))("PahnsCodex",PC)
local oldHorde=PC.Data.Quests[93225]
local oldObserved=PC.Data.Quests[94678].objectives
local oldRecipe=PC.ProfessionData.recipes[1219587]
local oldRecipeSources=oldRecipe.sources
assert(loadfile("PahnsCodex/Data/Wowhead.lua"))("PahnsCodex",PC)

local horde=PC.Data.WowheadSupplement.quests[93225]
check(PC.Data.Quests[93225].wowheadSupplement,"reviewed exact Forever quest gaps are activated")
check(#oldHorde.ends==0 and #oldHorde.objectives==0,"original pooled records remain untouched")
check(horde.ends[1].npcID==5412,"exact Horde finisher identity remains in the offline evidence")
check(PC.Data.WowheadSupplement.quests[93224].ends[1].npcID==5396,"Alliance finisher never borrowed for Horde")
check(horde.objectives[1].type=="item" and horde.objectives[1].id==254432,"actual totem item identity")
check(horde.objectives[1].count==5 and #horde.objectives[1].points>100,"documented item count and source locations")
for _,point in ipairs(horde.objectives[1].points) do
    check(point.mapID==1443 and point.confirmed==true and point.reference==false,"reviewed source locations belong to the exact Desolace map")
end
for i,old in ipairs(oldObserved) do
    local current=PC.Data.Quests[94678].objectives[i]
    check(current==old and current.points==old.points and current.indexVerified,"observed native objective identities and positions preserved")
end
for _,questID in ipairs({94532,94535}) do
    local quest=PC.Data.WowheadSupplement.quests[questID]
    check(#quest.objectives>0,"reported Riverglades quest has requirements")
    for _,objective in ipairs(quest.objectives) do
        check(#objective.points>0,"exact source NPC pages fill omitted new-zone positions")
        for _,point in ipairs(objective.points) do check(point.mapID==2548,"new-zone points never relabeled as old Redridge coordinates") end
    end
end
local recipe=PC.ProfessionData.recipes[1219587]
check(#oldRecipeSources==1 and oldRecipe.sources==oldRecipeSources,"original profession source array is unchanged")
check(#recipe.sources==2,"new Horde vendor supplements existing Alliance vendor")
check(recipe.requiredSkill==300 and recipe.sources[1].confirmed,"previous valid requirement and live evidence preserved")
local vendor=PC.ProfessionData.sources["npc:248199"]
check(vendor.name=="Beneris" and vendor.faction=="Horde","exact new vendor identity and faction")
check(vendor.locations[1].mapID==1413,"vendor page provides native Barrens UiMapID")
check(#PC.ProfessionData.recipes[2329].sources==31,"documented basic alchemy trainer relationships filled")
local plans=PC.ProfessionData.recipes[9957]
check(plans.requiredSkill==205,"plans 7994 require Blacksmithing 205")
check(plans.itemID==7994,"learning item is distinct from crafted output")
local sourceKinds={}
for _,source in ipairs(plans.sources) do sourceKinds[source.kind]=source.sourceID;check(not source.confirmed,"database references do not claim an actual visit") end
check(sourceKinds.vendor==3356 and sourceKinds.quest==2756,"explicit recipe vendor and reward quest")

assert(loadfile("PahnsCodex/Quests/Quests.lua"))("PahnsCodex",PC)
local destinations=PC.Quests:BuildCatalogDestinations({id=93225,title="Carved Centaur Totems",isComplete=false,objectiveStates={}})
check(#destinations>100,"current reviewed Horde objective points are displayed without requiring a local capture")
local turnin=PC.Quests:BuildCatalogDestinations({id=93225,title="Carved Centaur Totems",isComplete=true,objectiveStates={}})
check(#turnin>0 and turnin[1].npcID==5412,"exact reviewed Horde finisher is available after completion")
print(string.format("Wowhead data: %d assertions passed",assertions))
