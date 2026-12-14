local checks=0
local function check(v,m)checks=checks+1;assert(v,m)end
local function eq(a,b,m)check(a==b,(m or'mismatch')..': '..tostring(a)..' / '..tostring(b))end
local file=assert(io.open('tests/test_integration.lua'));local source=file:read('*a');file:close()
local finish=assert(source:find('\ndo\n',1,true));local setup=assert(loadstring(source:sub(1,finish-1)..'\nreturn setup'))()
local PC,state,event,flush=setup()
local P=PC.Professions
local original=P.SourceRows;local expansions=0
P.SourceRows=function(...)expansions=expansions+1;return original(...)end
PC:Open();PC.UI:SetTab('recipes');flush()
eq(expansions,0,'opening recipes does not construct locations for every catalog entry')
local first=P:List(false)
check(#first>0,'own recipe list remains complete')
PC.UI:SetTab('quests');PC.UI:SetTab('recipes');flush()
eq(expansions,0,'reopening the tab still performs no source expansion')
eq(P:List(false),first,'unchanged recipe data reuses one bounded snapshot')
local recipe=first[1]
check(P:SetKnown(recipe.id,true,recipe.professionID),'positive learned evidence changes the current recipe')
local learned=P:List(false)
check(learned~=first,'new knowledge invalidates the displayed snapshot')
local found
for _,row in ipairs(learned)do if row.id==recipe.id then found=row;break end end
check(found and found.known==true,'new learned state is visible after invalidation')
local before=expansions
P:GetRecipeSources(recipe.id)
check(expansions>before,'explicit source selection still expands the real locations')
local function cycle()
    for _,tab in ipairs({'quests','recipes','trainers','factions','biomes','settings','dungeons'})do PC.UI:ShowMain();PC.UI:SetTab(tab);flush()end
    PC.UI:ShowMain();flush()
end
cycle()
local frames=state.frames;local rows=#PC.UI.rows;local cards=#PC.DungeonGuide.catalogRows
collectgarbage('collect') -- Test host only; never executed by the addon.
local retained=collectgarbage('count')
for i=1,60 do cycle()end
collectgarbage('collect')
check(collectgarbage('count')-retained<128,'420 additional tab changes retain less than 128 KiB in the host fixture')
eq(state.frames,frames,'repeated tab changes do not create more frames')
eq(#PC.UI.rows,rows,'list widgets are reused')
eq(#PC.DungeonGuide.catalogRows,cards,'Guide cards are reused')
eq(PC.UI.frame.scripts.OnUpdate,nil,'normal tabs have no cooldown display ticker')
local reads=0
C_Spell={GetSpellInfo=function(id)reads=reads+1;return {name='Spell '..id}end}
C_SpellBook={IsSpellKnownOrInSpellBook=function()return false end}
PC.UI:SetTab('trainers');flush()
check(#PC.UI.entries>7 and reads>0,'the native class list is populated')
local baseline=reads
PC.UI:SetTab('quests');PC.UI:SetTab('trainers');flush()
eq(reads,baseline,'switching back does not query the same class spells again')
local firstAnchor=PC.UI.rows[1].point
for i=1,39 do PC.UI.scroll:SetVerticalScroll(i)end
eq(PC.UI.rows[1].point,firstAnchor,'small scroll changes reuse the displayed rows')
PC.UI.scroll:SetVerticalScroll(40)
eq(PC.UI.rows[1].entry,PC.UI.entries[2],'crossing a row boundary displays the next item')
local first=PC.UI.rows[1].entry
event("SPELL_DATA_LOAD_RESULT",first.id,true);flush()
check(reads>baseline and PC.UI.rows[1].entry~=first,'new class spell data refreshes even at the same offset')
eq(state.calls,0,'memory and view changes never write navigation')
eq(#state.errors,0,'repeated complete view cycles stay error-free')
print('Tab memory: '..checks..' assertions passed')
