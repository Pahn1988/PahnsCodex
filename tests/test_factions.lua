local f=assert(io.open("tests/test_integration.lua"))
local src=f:read("*a");f:close()
local setup=assert(loadstring(src:sub(1,assert(src:find("\ndo\n",1,true))-1).."\nreturn setup"))()
local PC,s,event,flush=setup(nil,nil,"deDE")
local ui,p=PC.UI,PC.Factions
local function click(b)b.scripts.OnClick(b,"LeftButton");flush()end
local received,links,reads,modifier=false,{},0
C_Item={GetItemInfo=function(id)
    reads=reads+1
    if id==20069 and not received then return end
    return "Item "..id,"item:"..id,4,60,55,"Weapon","Staff",1,"INVTYPE_2HWEAPON",135466
end}
local standing=6
C_Reputation={GetFactionDataByID=function(id)
    if id==509 then return {name="Der Bund von Arathor",reaction=standing} end
end}
IsModifiedClick=function(key)return modifier==key end
HandleModifiedItemClick=function(link)links[#links+1]=link end
PC:Open();flush()
assert(not p.frame and not p.catalog)
local before=reads
click(ui.tabButtons.factions)
assert(ui.tab=="factions" and p.side=="Alliance" and #p.items==471)
assert(reads-before<=9 and #p.rows==7)
local art=ui.windowBackground
local flags=art.flags
assert(art.pahnArtPath==[[Windows\Factions.blp]] and flags[1].texture==896593 and flags[2].texture==200298)
assert(p.sides.Alliance.text:find("132067") and p.sides.Horde.text:find("132068"))
assert(not ui.scroll:IsShown() and not ui.actions:IsShown() and not PC.DungeonGuide.frame)
local rep,honor={},{}
for _,side in ipairs({"Horde","Alliance"}) do
    click(p.sides[side])
    assert(art.flags==flags and flags[1]:IsShown() and flags[2]:IsShown())
    local byID={}
    for _,entry in ipairs(p.items) do
        assert(PC.ItemFacts[entry.itemID] and not byID[entry.itemID])
        byID[entry.itemID]=entry
        if entry.group==5 then
            assert(entry.honor>0)
            honor[entry.itemID]=true
        else
            rep[entry.itemID]=true
            assert(entry.rank>=4 and entry.rank<=7)
        end
    end
    for _,entry in ipairs(p.items) do
        if entry.seal and entry.seal>0 then
            local base=byID[entry.base]
            assert(base and base.rank==0 and base.level==55 and entry.level==60)
            assert(PC.ItemFacts[base.itemID].slot==PC.ItemFacts[entry.itemID].slot)
        end
    end
end
local function count(t)local n=0;for _ in pairs(t) do n=n+1 end;return n end
assert(count(rep)==383 and count(honor)==532)
PC.db.windowBackgrounds=false
ui:UpdateBackground()
assert(not art:IsShown() and not art.texture and not flags[1].texture and not flags[2].texture)
PC.db.windowBackgrounds=true
PC.db.backgroundOpacity=.4
ui:UpdateBackground()
assert(art:IsShown() and art.flags==flags and flags[1].alpha==.4 and flags[2].alpha==.4)
PC.db.backgroundOpacity=.25
PC.db.enableProfessions=false
p:Refresh()
assert(not p.recipeButton:IsEnabled())
PC.db.enableProfessions=true
p:Refresh()
C_Spell={GetSpellName=function(id)if id==10660 then return "Stammeslederverarbeitung" end end}
-- Use the same profession records in both tabs. Only the side-specific
-- faction changes, the four neutral factions stay visible on either side.
click(p.recipeButton)
local recipes={}
for _,side in ipairs({"Horde","Alliance"}) do
    click(p.sides[side])
    assert(#p.items==106 and p.sources[5][1]==(side=="Alliance" and 2740 or 2787))
    for _,row in ipairs(p.items) do
        assert(row.recipe==PC.ProfessionData.recipes[row.recipe.id])
        assert(row.recipe.itemID==row.itemID and row.rank>=4 and row.rank<=6)
        p.selected=row;p:Details()
        if row.itemID==12698 then
            assert(not p.point and not p.map:IsShown() and p.merchant:GetText()=="Weltdrop")
        else
            assert(p.point and p.map:IsShown() and p.point.mapID and p.point.x and p.point.y)
            assert(p.amount:GetText():find("Grundpreis",1,true))
        end
        recipes[row.itemID]=true
    end
end
assert(count(recipes)==114 and #p.rows==7)
PC.db.enableProfessions=false
p:Layout(ui,true)
assert(not p.recipes and not p.recipeButton:IsEnabled() and #p.items==471)
PC.db.enableProfessions=true
p:Layout(ui,true)
click(p.recipeButton)
click(p.buttons[2])
assert(#p.items==13)
click(p.rows[2])
assert(p.selected.itemID==20253 and p.selected.product==15064 and p.point.label=="Meilosh")
assert(p.point.mapID==1448 and p.amount:GetText():find("Lederverarbeitung 250",1,true))
assert(p.amount:GetText():find("Stammeslederverarbeitung",1,true))
assert(p.condition:GetText():find("Holzschlundfeste · Freundlich",1,true))
modifier="CHATLINK";click(p.rows[2]);modifier="DRESSUP";click(p.rows[2]);modifier=nil
assert(links[1]=="item:20253" and links[2]=="item:15064")
links={}
p.rows[1]:GetScript("OnMouseWheel")(p.rows[1],-1)
assert(p.rows[1].item.itemID==20253)
p.filters:Change("profession",165)
assert(#p.items==6 and p.scroll:GetVerticalScroll()==0)
p.filters:Change("class",11);p.filters:Change("type",4,2,"Leder");p.filters:Change("slot",5)
assert(#p.items==1 and p.selected.itemID==20253)
click(p.filters.reset);p.filters:Change("profession",333)
assert(#p.items==2 and not p.selected.product)
click(p.gearButton)
assert(#p.items==471 and not p.filters:Active() and not p.filters.professions)
p.filters:Change("type",2,10,"Stab")
assert(#p.items==8 and p.buttons[1].count:GetText()=="5")
assert(p.buttons[2].count:GetText()=="1" and p.buttons[4].count:GetText()=="0")
click(p.rows[4])
assert(p.selected.itemID==20069 and p.point.mapID==1417 and p.point.label=="Samuel Hawke")
assert(p.condition:GetText():find("Ehrfürchtig",1,true) and p.condition:GetText():find("Wohlwollend",1,true))
local filtered=p.items
standing=7
event("UPDATE_FACTION");flush()
assert(p.condition:GetText():find("Respektvoll",1,true) and p.items==filtered)
assert(not p.selected.link)
received=true
event("GET_ITEM_INFO_RECEIVED",20069,true);flush()
assert(p.selected.link=="item:20069" and p.items==filtered)
modifier="CHATLINK";click(p.rows[4]);modifier="DRESSUP";click(p.rows[4]);modifier=nil
assert(#links==2 and links[1]=="item:20069" and links[2]==links[1])
local function wheel(target,delta)
    local handler=assert(target:GetScript("OnMouseWheel"),"missing wheel handler for "..target.kind)
    handler(target,delta)
end
for _,row in ipairs(p.rows) do assert(row:GetScript("OnMouseWheel")==p.scroll:GetScript("OnMouseWheel")) end
local tooltip
GameTooltip.IsOwned=function(_,row)return row==p.rows[4] end
GameTooltip.SetHyperlink=function(_,link)tooltip=link end
wheel(p.rows[4],-1)
assert(tooltip==p.items[5].link)
GameTooltip.IsOwned=function()return false end
assert(p.scroll:GetVerticalScroll()==49 and p.rows[1].item==p.items[2])
wheel(p.scroll,-1)
assert(p.scroll:GetVerticalScroll()==98 and p.rows[6].item==p.items[8])
wheel(p.rows[6],-1)
assert(p.scroll:GetVerticalScroll()==98 and p.selected.itemID==20069)
wheel(p.rows[1],1);wheel(p.scroll,1);wheel(p.scroll,1)
assert(p.scroll:GetVerticalScroll()==0 and p.rows[1].item==p.items[1])
click(p.buttons[4]);assert(#p.items==0 and not p.point and not p.details:IsShown())
wheel(p.scroll,-1);assert(p.scroll:GetVerticalScroll()==0)
click(p.buttons[5]);assert(p.selected.itemID==272850 and p.selected.rank==14 and p.selected.marks==20)
wheel(p.rows[1],-1);assert(p.scroll:GetVerticalScroll()==0)
assert(p.selected.honor==22500 and p.point.mapID==1453)
click(p.sides.Horde);assert(p.selected.itemID==272603 and p.point.mapID==1454)
click(p.buttons[2]);assert(p.selected.itemID==20220 and p.point.label=="Rutherford Twing")
click(p.map)
assert(not flags[1].texture and not flags[2].texture)
assert(s.mapOpened==1417 and not ui.frame:IsShown() and s.calls==0)
ui:ShowMain();flush()
click(p.buttons[0]);click(p.filters.reset)
p.filters:Change("class",11)
for _,item in ipairs(p.items) do
    if item.group==5 and item.seal and item.seal>0 then assert(PC.ItemFacts[item.itemID].mask==1024) end
end
-- A late item load can change a spec match even if it arrives on another tab.
local info,ready=C_Item.GetItemInfo,false
C_Item.GetItemInfo=function(id)if ready or id~=272078 then return info(id) end end
C_Item.RequestLoadItemDataByID=function()end
C_Item.GetItemStats=function(link)
    if ready and link=="item:272078" then return {ITEM_MOD_SPELL_POWER_SHORT=10} end
end
click(p.buttons[4]);p.filters:Change("class",11,1)
local matches,selected=#p.items,p.selected
assert(p.filters.waiting[272078])
for _,item in ipairs(p.items) do assert(item.itemID~=272078) end
click(ui.tabButtons.recipes);assert(not p.frame:IsShown() and not PC.RecipeList.filters:Active())
ready=true
event("ITEM_DATA_LOAD_RESULT",272078,true);flush()
click(ui.tabButtons.factions)
assert(#p.items==matches+1 and p.selected==selected)
local found=false
for _,item in ipairs(p.items) do if item.itemID==272078 then found=true end end
assert(found)
click(ui.tabButtons.quests)
assert(art.texture:find("Quests.blp",1,true) and not flags[1].texture and not flags[2].texture)
local frames=s.frames
for i=1,10 do click(ui.tabButtons.factions);click(ui.tabButtons.quests) end
assert(s.frames==frames and #s.errors==0 and ui.scroll:IsShown() and s.calls==0)
print("Factions: 8 PvP factions, 114 recipes across 6 reputations, 383 reputation items, 532 honor items, filters, map, item links and reuse passed")
