-- Exercise the full catalog with the same load order as the game.
local f=assert(io.open("tests/test_integration.lua"))
local src=f:read("*a");f:close()
local setup=assert(loadstring(src:sub(1,assert(src:find("\ndo\n",1,true))-1).."\nreturn setup"))()
local PC,state,event,flush=setup(nil,{id=11,token="DRUID"})
local p=PC.Professions
for _,id in ipairs(PC.professionIDs) do p.own[id]=300 end

local all={}
for _,side in ipairs({"Alliance","Horde"}) do
    p.faction=side
    local total,known,mapped=0,0,0
    for id,record in pairs(p.data.recipes) do
        total=total+1
        local rows=p:GetRecipeSources(id)
        local seen,position={},false
        if #rows>0 then
            assert(not rows.hint,id)
            all[id]=true
            known=known+1
        else
            assert(rows.otherFaction and rows.hint and rows.hint~="" and not rows.filtered,id)
        end
        for _,row in ipairs(rows) do
            assert(row.confirmed and not row.reference and row.label~="" and row.name~="" and not row.name:match("^#"),id)
            if row.mapID then
                assert(row.mapID>0 and row.x>=0 and row.x<=1 and row.y>=0 and row.y<=1,id)
                position=true
            else
                assert(not row.x and not row.y,id)
            end
            if row.npcID then
                local source=p.data.sources["npc:"..row.npcID]
                assert(not source.faction or source.faction==side,id)
            elseif row.kind=="quest" then
                local quest=PC.Data.Quests[row.sourceID]
                assert(not quest or not quest.requiredFaction or quest.requiredFaction==side,id)
            end
            local key=row.id..":"..tostring(row.x)..":"..tostring(row.y)
            assert(not seen[key],key)
            seen[key]=true
        end
        if position then mapped=mapped+1 end
    end
    assert(total==1981 and known==(side=="Horde" and 1957 or 1958) and mapped>=1363)
    print("Recipe sources",side,total,known,mapped)
    local trader=p:GetRecipeSources(1251749)
    assert(#trader==1 and trader[1].sourceID==(side=="Horde" and 248196 or 256729))
    local quest=p:GetRecipeSources(3399)
    if side=="Horde" then assert(#quest==0 and quest.otherFaction and quest.hint:find("faction"))
    else assert(quest[1].sourceID==564) end
end
local known=0
for id in pairs(all) do known=known+1 end
assert(known==1981)
for id in pairs(p.data.recipes) do
    assert(all[id], "Missing verified Forever source on both factions: "..id)
    assert(p.data.recipeIcons[id] and p.data.recipeCategories[id])
end
for id in pairs(p.data.recipeCategories) do assert(p.data.recipes[id],id) end
-- Old scrolls, client-only spells and item-only names must not enter any index.
for _,id in ipairs({12068,1293559,1252992,22967,11452,16965,2671,1253005}) do
    assert(not p.data.recipes[id] and not p.data.recipeIcons[id] and not p.data.recipeCategories[id])
    assert(#p:GetRecipeSources(id)==0 and not p:RecipeMethod(id))
end
for _,id in ipairs({254683,274277,251748}) do assert(#p:GetRecipesForItem(id)==0) end
for id in pairs(p.data.recipeIcons) do assert(p.data.recipes[id],id) end
-- Reject seasonal recipes across professions, both uses of the same seasonal
-- suit, two item-use spells and two recipes outside the seasonal tree.
for _,spell in ipairs({426607,439120,439134,461692,1213548,1232172,1213638,4073,19804,424641,470349}) do
    assert(not p.data.recipes[spell] and not p.data.recipeIcons[spell],spell)
    assert(#p:GetRecipeSources(spell)==0,spell)
end
assert(#p:GetRecipesForItem(210178)==0 and #p:GetRecipesForItem(232434)==0)
-- The two actual Dragonling crafts and current Forever versions stay available.
for _,spell in ipairs({3969,19830,428424,435841,435848,1219579,1294289}) do
    assert(p.data.recipes[spell] and p.data.recipeIcons[spell],spell)
end
-- Old account snapshots cannot put a removed recipe back in the cooldown list.
local previous={[1293559]={name="Unconfirmed recipe",professionID=171,readyAt=1},
                [461692]={name="Old recipe",professionID=197,readyAt=1},
                [18560]={name="Mooncloth",professionID=197,readyAt=1}}
PahnsCodexDB.characters.Old={professionCooldowns={name="Old",recipes=previous}}
local timers=PC.ProfessionCooldowns:List()
assert(#timers==1 and timers[1].name=="Mooncloth" and previous[461692] and previous[1293559])
PahnsCodexDB.characters.Old=nil
local water=p:GetRecipesForItem(288206)[1]
assert(water.id==11447 and water.craftedItemID==8827 and water.requiredSkill==180)
local fishing=p:GetRecipeSources(11447)
assert(#fishing==9 and fishing[1].label=="Fishing: Zone 2482" and not fishing[1].mapID)
PC.db.showDropSources=false
assert(#p:GetRecipeSources(11447)==0 and p:GetRecipeSources(11447).filtered)
PC.db.showDropSources=true
assert(p:GetRecipesForItem(18160)[1].id==9513 and p:GetRecipesForItem(7678)[1].id==9513)
assert(p:GetRecipeSources(3275)[1].kind=="automatic")
assert(p:GetRecipeSources(11456)[1].label:find("Goblin Rocket Fuel Recipe",1,true))
assert(p:GetRecipeSources(13028)[1].summary:find("Razorfen Downs",1,true))
assert(p:GetRecipeSources(1306522)[2].label:find("Hyjal Summit",1,true))
assert(p:GetRecipeSources(26086)[1].sourceID==180794)
assert(p:GetRecipeSources(1295805)[1].sourceID==95121)
assert(p:GetRecipeSources(2335)[1].label=="World drop")
for setting,id in pairs({showTrainerSources=2329,showVendorSources=1251749,showObjectSources=26086,
    showDropSources=2335,showQuestSources=1295805}) do
    PC.db[setting]=false
    local rows=p:GetRecipeSources(id)
    assert(#rows==0 and rows.filtered and rows.hint:find("filters"),id)
    PC.db[setting]=true
end

-- Recorded vendors are character-specific, and products are not learning items.
local records=PC.Sources.store.records
local record={id=999888,professionID=197,itemID=999881,craftedItemID=999882,sources={}}
p.data.recipes[record.id]=record
local visit={kind="vendor",id="vendor:999999:1434",npcID=999999,mapID=1434,
    label="Visited vendor",x=.42,y=.56,offers={}}
records[visit.id]=visit
PC.db.observeSources=true
visit.offers["item:"..record.craftedItemID]={itemID=record.craftedItemID}
assert(#p:GetRecipeSources(record.id)==0)
visit.offers["item:"..record.itemID]={itemID=record.itemID}
local observed=p:GetRecipeSources(record.id)
assert(#observed==1 and observed[1].npcID==visit.npcID and observed[1].approximate)
PC.db.showVendorSources=false
assert(#p:GetRecipeSources(record.id)==0 and p:GetRecipeSources(record.id).filtered)
PC.db.showVendorSources=true
PC.db.observeSources=false
assert(#p:GetRecipeSources(record.id)==0)
p.data.recipes[record.id]=nil
visit.offers["item:254683"]={itemID=254683}
PC.db.observeSources=true
assert(#p:GetRecipeSources(12068)==0 and #p:GetRecipesForItem(254683)==0)
PC.db.observeSources=false
records[visit.id]=nil

PC:Open();PC.UI:SetTab("recipes");flush()
local ui=PC.UI
ui.selection=1293088;ui:Refresh()
assert(ui.status:GetText():find("Gnomeregan",1,true) and not ui.show:IsEnabled())
ui:ShowEntryTooltip({entry=ui:Selected()})
assert(table.concat(state.tooltipLines," "):find("Crowd Pummeler 9-60",1,true))
ui.selection=2329;ui:Refresh()
assert(ui.status:GetText()=="" and ui.show:IsEnabled())
assert(state.calls==0 and #state.errors==0)
-- Every boss stays accessible even when only four fit in the tooltip.
ui.selection=1252240;ui:Refresh()
local drops=p:GetRecipeSources(1252240)
assert(#drops>4 and ui.navigate:IsEnabled())
ui:Act("navigate")
assert(ui.tab=="points" and #ui.entries==#drops)
ui.selection=ui.entries[5].id;ui:Refresh()
assert(ui:Selected().sourceInfoOnly and not ui.show:IsEnabled() and not ui.navigate:IsEnabled())
ui:Act("navigate");ui:Act("show")
assert(state.calls==0 and #state.errors==0)
ui:Act("remove")
assert(ui.tab=="recipes")
local german=setup(nil,{id=11,token="DRUID"},"deDE")
assert(german.Professions:GetRecipeSources(11447)[1].label=="Angeln: Zone 2482")
assert(#german.Professions:GetRecipeSources(12068)==0)
assert(german.Professions:GetRecipeSources(3275)[1].label=="Mit dem Beruf erlernt")
