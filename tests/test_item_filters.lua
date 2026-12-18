-- Real catalog and UI, with the same client stubs as the main integration tests.
local f=assert(io.open("tests/test_integration.lua"))
local src=f:read("*a");f:close()
local setup=assert(loadstring(src:sub(1,assert(src:find("\ndo\n",1,true))-1).."\nreturn setup"))()
local PC,s,event,flush=setup(nil,nil,"deDE")
local ui,g,list=PC.UI,PC.DungeonGuide,PC.RecipeList
local function click(row)
    row.scripts.OnClick(row,"LeftButton");flush()
end
local seen,total,max={},0,0
for _,dungeon in ipairs(PC.Dungeons:List()) do
    assert(g:Open(dungeon.id))
    click(g.allButton)
    local sources={}
    for i,item in ipairs(g.loot) do
        assert(item.bossNames~="" and not sources[item.itemID])
        assert(PC.ItemFacts[item.itemID])
        sources[item.itemID]=true
        if not seen[item.itemID] then seen[item.itemID]=true;total=total+1 end
    end
    if #g.loot>max then
        max=#g.loot
        g.contentScroll:SetVerticalScroll(max*68-402)
        assert(g.lootRows[1].item==g.loot[math.floor((max*68-402)/68)+1])
    end
    assert(#g.lootRows<=8,"raid drops use a bounded pool")
end
assert(total>=1987 and max>100)
local filters=g.filters
filters:Change("type",4,1,"Stoff")
for _,id in ipairs({21524,21525}) do
    assert(PC.ItemFacts[id].sub==5 and not filters:Matches(id,{}),"cosmetic winter hats are not cloth")
end
filters:Change("type")
-- Loot tokens have no equip slot in Item.db2. Test each real drop and
-- ensure choosing a talent tree cannot hide a valid turn-in.
local tokens=0
for _,boss in ipairs({"onyxia","hyjalsummit","barrowdeeps"}) do
    assert(g:Open(boss));g:ToggleAll()
    for _,item in ipairs(g.loot) do
        if filters:TokenLabel(item.itemID) then tokens=tokens+1 end
    end
end
assert(tokens==18)
for _,group in ipairs({{279031,3,8,11},{279032,2,4,5},{279033,1,7,9},
                       {279034,3,8,11},{279035,2,4,5},{279036,1,7,9},
                       {279037,3,8,11},{279038,2,4,5},{279039,1,7,9}}) do
    for _,id in ipairs({1,2,3,4,5,7,8,9,11}) do
        local eligible=id==group[2] or id==group[3] or id==group[4]
        filters:Change("class",id)
        assert(filters:Matches(group[1],{})==eligible)
        filters:Change("class",id,1)
        assert(filters:Matches(group[1],{})==eligible)
    end
end
filters:Change("reset")
filters:Change("class",11)
filters:Change("slot",10)
assert(filters:Matches(279034,{}) and not filters:Matches(279037,{}))
filters:Change("slot",7)
assert(filters:Matches(279037,{}) and not filters:Matches(279034,{}))
assert(g:Open("onyxia"))
filters:Change("class",11)
filters:Change("slot",1)
filters:Change("type",4,2,"Leder")
assert(filters:Matches(279031,{}) and not filters:Matches(279032,{}))
filters:Change("type",4,3,"Mail")
assert(not filters:Matches(279031,{}))
filters:Change("reset")
local function menu()
    local t={}
    function t:CreateButton(label,action)local item=menu();item.click=action;self[label]=item;return item end
    function t:CreateRadio(label,checked,action)local item=self:CreateButton(label,action);item.checked=checked;return item end
    t.CreateCheckbox=t.CreateRadio
    function t:CreateDivider()end
    function t:CreateTitle(label)self.title=label end
    return t
end
local root=menu()
MenuUtil={CreateContextMenu=function(b,populate) populate(b,root) end}
INVTYPE_HEAD="Kopf"
click(filters.button)
local classes=root["Klasse und Spezialisierung"]
local trees=0
for _,c in pairs(classes) do
    if type(c)=="table" and c.title then
        assert(c.title=="Empfehlungen nach Werten")
        for label,spec in pairs(c) do
            if type(spec)=="table" and label~=PC.Translate("All") then
                spec.click();assert(spec.checked() and filters:Describe():find("(Empfehlung)",1,true))
                trees=trees+1
            end
        end
    end
end
assert(trees==27)
classes.Druide.Gleichgewicht.click()
root["Ausrüstungsplatz"].Kopf.click()
assert(filters.slot==1 and filters.spec==1 and filters.classID==11)
click(filters.reset)
local scroll,product
for id,output in pairs(PC.LootProducts) do
    local fact=PC.ItemFacts[output]
    if fact.kind==4 and fact.sub==2 and fact.slot~=16 then scroll,product=id,output;break end
end
assert(scroll and seen[scroll])
root.Rezepte.click()
assert(filters:Matches(scroll,{}) and not filters:Matches(product,{}) and not filters:Matches(16665,{}))
filters:Change("type",4,2,"Leder")
assert(filters:Matches(scroll,{}))
filters:Change("type",4,3,"Schwere Rüstung")
assert(not filters:Matches(scroll,{}))
filters:Change("reset")
g:Close()

local modifier,links,hover=nil,{}
IsModifiedClick=function(action)return action==modifier end
HandleModifiedItemClick=function(link)links[#links+1]={modifier,link} end
C_Item={GetItemInfo=function(id)return "item","item:"..id end}
GameTooltip.SetItemByID=function(_,id)hover=id end
local gear=g:LootRow(1)
gear.item={itemID=scroll,link="item:"..scroll}
modifier="CHATLINK";click(gear)
modifier="DRESSUP";click(gear)
assert(links[1][2]=="item:"..scroll and links[2][2]=="item:"..product)
for _,id in ipairs(PC.professionIDs) do PC.Professions.own[id]=300 end
PC:Open();ui:SetTab("recipes");ui:SetRecipeMode("all");flush()
assert(not list.filters:Active() and ui.search:GetWidth()<575)
for _,entry in ipairs(ui.entries) do
    if entry.craftedItemID then assert(PC.ItemFacts[entry.craftedItemID]) end
end
local before=#ui.entries
list.filters:Change("type",4,2,"Leder")
list.filters:Change("slot",1)
list.filters:Change("class",11,1)
assert(#ui.entries>0 and #ui.entries<before)
for _,entry in ipairs(ui.entries) do
    local info=PC.ItemFacts[entry.craftedItemID]
    assert(info.kind==4 and info.sub==2 and info.slot==1 and info.stats~="")
end
local row=ui.rows[2]
assert(row.entry.craftedItemID and row.preview:IsShown())
row.preview.scripts.OnEnter(row.preview)
assert(hover==row.entry.craftedItemID)
modifier="CHATLINK";click(row)
modifier="DRESSUP";click(row.preview)
assert(#links==4 and links[3][2]=="item:"..hover and links[4][2]==links[3][2])
assert(not ui.selection)
modifier=nil;click(row.preview)
assert(ui:Selected()==row.entry,"normal clicking preserves source selection")
click(list.filters.reset)
assert(#ui.entries==before,"reset restores recipes including those without a product")
-- Request missing product data once. Only the matching event invalidates
-- the filtered display. A delayed response must never replay a chat click.
local delayed
for _,entry in ipairs(ui.entries) do
    local info=PC.ItemFacts[entry.craftedItemID]
    if info and info.kind==4 and info.sub==1 and info.stats==nil then delayed=entry;break end
end
assert(delayed)
local ready,requests=false,0
local id=delayed.craftedItemID
C_Item.GetItemInfo=function(i) if ready or i~=id then return "item","item:"..i end end
C_Item.RequestLoadItemDataByID=function(i) if i==id then requests=requests+1 end end
C_Item.GetItemStats=function(link)
    if ready and link=="item:"..id then return {ITEM_MOD_ARCANE_DAMAGE_DONE_SHORT=15} end
    return {}
end
list.filters:Change("class",11,1)
local display=list.display
assert(requests==1 and list.filters.unrated>0)
event("GET_ITEM_INFO_RECEIVED",999999,true);flush()
assert(display==list.display and requests==1)
modifier="CHATLINK";PC.ItemFilters:ModifiedClick(id)
assert(#links==4)
ready=true
event("ITEM_DATA_LOAD_RESULT",id,true);flush()
assert(display~=list.display and #links==4)
assert(delayed.itemStats=="X")
assert(ui.summary:GetText():find("Gleichgewicht (Empfehlung)",1,true))
modifier=nil
list.filters:Change("reset")
ui:SetTab("quests");flush()
assert(ui.search:GetWidth()==575 and not list.bar:IsShown())
assert(#s.errors==0 and s.calls==0)
print("Item filters:",trees,"talent trees,",total,"drops,",before,"recipes")

-- An item can change after packaging. Reading a filtered row must neither
-- alter the shared DB2 group nor force downloads for the whole catalog.
do
    local id=272403
    local base=PC.ItemFacts[id]
    assert(base.stats=="AS" and base.sub==4)
    local f=setmetatable({recipes=true,classID=1,unrated=0},{__index=PC.ItemFilters})
    local available,reads,loads,instant=false,0,0,0
    C_Item.IsItemDataCachedByID=function(item)return available and item==id end
    C_Item.GetItemInfoInstant=function(item)
        instant=instant+1
        return item,nil,nil,"INVTYPE_WAIST",1,4,4
    end
    C_Item.RequestLoadItemDataByID=function()loads=loads+1 end
    C_Item.GetItemStats=function(link)
        reads=reads+1
        assert(link=="item:"..id)
        return {ITEM_MOD_DODGE_RATING_SHORT=14}
    end
    local row={}
    assert(f:Matches(id,row) and reads==0)
    f.spec=1
    assert(f:Matches(id,row) and reads==0 and loads==0)
    available=true
    assert(f:Received(id) and not f:Received(id))
    assert(not f:Matches(id,row) and reads==1)
    f.spec=3
    assert(f:Matches(id,row) and reads==1 and instant==1)
    assert(base.stats=="AS" and row.itemStats=="T")
    f.spec=1
    for _,value in ipairs({{},false})do
        C_Item.GetItemStats=function()if value then return value end end
        assert(f:Matches(id,{}),"unavailable or empty stats retain DB2 data")
    end
    C_Item.GetItemStats=function()return {ITEM_MOD_STAMINA_SHORT=12} end
    assert(not f:Matches(id,{}),"neutral gear no longer suggests physical damage")
    C_Item.GetItemInfoInstant=function(item)return item,nil,nil,"INVTYPE_HEAD",1,4,2 end
    f.classID,f.spec,f.kind,f.sub,f.slot=nil,nil,4,2,1
    assert(f:Matches(id,{}) and base.sub==4 and base.slot==6)
    C_Item.GetItemInfoInstant=function()error("cache unavailable")end
    f.sub,f.slot=4,6
    assert(f:Matches(id,{}) and loads==0)
end

-- Share client reads between bosses, then retain the teaching item and its
-- product independently when the user changes armor filters.
do
    local reads,instant=0,0
    C_Item={GetItemInfo=function(id)
        reads=reads+1
        if id==scroll then return "Recipe","item:"..id,2,1,1,"","",1,"",12345,0,9,1 end
    end,GetItemInfoInstant=function(id)
        instant=instant+1
        if id==product then return id,"","","INVTYPE_HAND",12345,4,2 end
    end}
    local row=g:ItemRecord(scroll)
    local f=setmetatable({scrolls=true,kind=4,sub=2},{__index=PC.ItemFilters})
    assert(f:Matches(scroll,row))
    f.sub=3
    assert(not f:Matches(scroll,row))
    f.sub=2
    assert(f:Matches(scroll,row) and reads==1 and instant==1)
    assert(row.fact.kind==9 and row.productFact.kind==4)
    assert(g:Open("deadmines"))
    reads=0
    g:ToggleAll();flush()
    assert(reads==#g.loot,"shared boss drops must only be read once")
    local shared=false
    for _,item in ipairs(g.loot) do
        if item.bossNames:find(", ",1,true) then shared=true end
    end
    assert(shared and #s.errors==0)
    g:Close()
end
