-- Exercise the full catalog with the same load order as the game.
local f=assert(io.open("tests/test_integration.lua"))
local src=f:read("*a");f:close()
local setup=assert(loadstring(src:sub(1,assert(src:find("\ndo\n",1,true))-1).."\nreturn setup"))()
local PC,state,event,flush=setup(nil,{id=11,token="DRUID"})
local p=PC.Professions
for _,id in ipairs(PC.professionIDs) do p.own[id]=300 end

assert(p.data.recipeCategories[23703]=="Leather Belts")
do
    local old=C_QuestLog.GetTitleForQuestID
    C_QuestLog.GetTitleForQuestID=nil
    local pants=p:GetRecipeSources(1292957)[1]
    assert(pants.sourceID==264797 and pants.requirement=="Requires: Friendly Advice")
    C_QuestLog.GetTitleForQuestID=function(id)assert(id==96344);return "Localized title" end
    assert(p:GetRecipeSources(1292957)[1].requirement=="Requires: Localized title")
    assert(not p:GetRecipeSources(1292958)[1].requirement,"gloves at the same vendor have no pants requirement")
    assert(not p:SourceRows(p.data.recipes[1292957],2482,nil,true,197)[1].requirement)
    C_QuestLog.GetTitleForQuestID=old
end

local all={}
for _,side in ipairs({"Alliance","Horde"}) do
    p.faction=side
    local total,known,mapped=0,0,0
    local tradable,bound=0,0
    for id,record in pairs(p.data.recipes) do
        total=total+1
        local rows=p:GetRecipeSources(id)
        local seen,position={},false
        if #rows>0 then
            assert(not rows.hint and not rows.origin,id)
            all[id]=true
            known=known+1
        else
            assert(rows.otherFaction and rows.hint and rows.hint~="" and not rows.filtered,id)
            if not record.requiredFaction then
                local method,label,icon=p:RecipeMethod(id)
                local sideLabel=side=="Horde" and "Alliance only" or "Horde only"
                assert(not method and rows.origin and rows.origin:find(sideLabel,1,true) and not rows.origin:find("#%d+"),id)
                if label=="Neutral AH" then
                    assert(icon=="auction" and p.data.factionItems[record.itemID]==true and rows.hint:find("Booty Bay"),id)
                    tradable=tradable+1
                else
                    assert(label==sideLabel and not icon and not rows.hint:find("auction") and p.data.factionItems[record.itemID]==false,id)
                    bound=bound+1
                end
            end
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
    assert(total==1988 and known==(side=="Horde" and 1964 or 1965) and mapped>=(side=='Horde' and 1393 or 1399))
    assert(tradable==(side=="Horde" and 22 or 13) and bound==(side=="Horde" and 2 or 9))
    print("Recipe sources",side,total,known,mapped,"neutral AH",tradable,"bound",bound)
    local trader=p:GetRecipeSources(1251749)
    assert(#trader==1 and trader[1].sourceID==(side=="Horde" and 248196 or 256729))
    local quest=p:GetRecipeSources(3399)
    local pins=0
    for _,pin in ipairs(p:GetEntries(1438)) do
        if pin.sourceID==4161 then
            assert(pin.kind=="quest" and pin.x==.5712 and pin.y==.613 and pin.recipeCount==1)
            pins=pins+1
        end
    end
    assert(pins==(side=="Horde" and 0 or 1))
    local kabob=p:GetRecipeSources(6412)
    if side=="Horde" then
        assert(#quest==0 and quest.otherFaction and quest.origin:find("Costly Menace"))
        assert(#kabob==0 and kabob.origin=="Quest reward: Recipe of the Kaldorei (Alliance only)")
        assert(kabob.hint:find("neutral auction house") and not p:RecipeMethod(6412))
        assert(#p:SourceRows(p.data.recipes[6412],1438,nil,true)==0)
        PC.db.showQuestSources=false
        local hidden=p:GetRecipeSources(6412)
        assert(hidden.filtered and not hidden.origin and hidden.hint=="Sources hidden by filters.")
        assert(select(2,p:RecipeMethod(6412))=="—")
        local mixed=p:GetRecipeSources(2542)
        assert(mixed.origin=="Vendor: Kendor Kabonka (Alliance only)" and mixed.hint:find("Booty Bay"))
        PC.db.showQuestSources=true
        assert(not p:GetRecipeSources(3869).hint:find("auction"))
    else
        assert(quest[1].sourceID==564)
        assert(#kabob==1 and kabob[1].sourceID==4161 and kabob[1].mapID and not kabob.origin)
        assert(p:RecipeMethod(6412)=="quest" and not p:GetRecipeSources(1301528).hint:find("auction"))
    end
end
-- An old source record cannot suppress a verified quest giver or supply
-- a Classic coordinate when the Forever quest has no positions.
local old=p.data.sources["quest:4161"]
local quest=PC.Data.Quests[4161]
local starts,locations=quest.starts,old.locations
assert(old.locationReference=="ClassicReference")
quest.starts={}
old.locations={{mapID=1438,x=.9,y=.9}}
p.faction="Alliance"
assert(not p:GetRecipeSources(6412)[1].mapID)
quest.starts,old.locations=starts,locations
p.faction="Horde"
local known=0
for id in pairs(all) do known=known+1 end
assert(known==1988)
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
p.faction="Horde"
ui.search:SetText("Kaldorei Spider Kabob");ui:Refresh()
assert(ui.rows[1].entry.id==6412 and ui.rows[1].method:GetText()=="Neutral AH" and ui.rows[1].methodIcon:IsShown())
ui.selection=6412;ui:Refresh()
assert(ui.status:GetText():find("Booty Bay") and not ui.show:IsEnabled() and not ui.navigate:IsEnabled())
state.tooltipLines={}
ui:ShowEntryTooltip({entry=ui:Selected()})
local tooltip=table.concat(state.tooltipLines," ")
assert(tooltip:find("Recipe of the Kaldorei") and tooltip:find("Alliance only") and tooltip:find("neutral auction house"))
assert(not tooltip:find("No known source"))
ui:Act("show");ui:Act("navigate")
assert(ui.tab=="recipes" and state.calls==0)
p.faction="Alliance";ui:Refresh()
assert(ui.show:IsEnabled() and not ui.status:GetText():find("Booty Bay"))
assert(ui.rows[1].method:GetText()=="Quest")
ui.search:SetText("")
p.faction="Horde"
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

german.Professions.faction="Horde"
assert(select(2,german.Professions:RecipeMethod(6412))=="Neutrales AH")
assert(german.Professions:GetRecipeSources(6412).hint:find("Beutebucht"))

-- The letters start quest chains. A hand-in is not the final recipe reward.
for i,product in ipairs({266144,266145,266146,266147,266149,266150}) do
    local id=1277778+i
    local record=p.data.recipes[id]
    assert(record.requiredSkill==300 and record.craftedItemID==product and record.itemID==266131+i)
    assert(record.sources[1].startItemID==268604+i)
    local choices=p:GetRecipeSources(id)
    assert(#choices==1 and choices[1].sourceID==95355+i and not choices[1].mapID)
    assert(choices[1].kind=="quest" and not choices[1].label:find("Quest reward",1,true))
end
local water=p.data.recipes[1277779]
C_Spell={GetSpellName=function(id)if id==water.id then return "Current name" end end}
assert(p:GetName(water)=="Current name")
C_Spell.GetSpellName=function() error("unavailable") end
assert(p:GetName(water)==water.names.enUS)
