local f=assert(io.open("tests/test_integration.lua"))
local src=f:read("*a");f:close()
local setup=assert(loadstring(src:sub(1,assert(src:find("\ndo\n",1,true))-1).."\nreturn setup"))()
local PC,s,event,flush=setup(nil,nil,"enUS")
local p,ui,list=PC.Professions,PC.UI,PC.RecipeList
local function click(row)
    row.scripts.OnClick(row,"LeftButton");flush()
end
for _,id in ipairs(PC.professionIDs) do p.own[id]=300 end
for _,side in ipairs({"Alliance","Horde"}) do
    p.faction=side
    local count=0
    local rows=p:List(false)
    assert(#rows==1980)
    for _,r in ipairs(rows) do
        if r.name=="Faction Banner" then
            assert(r.id==(side=="Alliance" and 1263425 or 1229504))
            count=count+1
        end
    end
    assert(count==1)
end
p.faction=nil
local all=p:List(false)
assert(#all==1981)
local count,groups=0,{}
for _,entry in ipairs(all) do
    assert(entry.category and entry.category~="" and entry.category~="SEASON OF DISCOVERY")
    groups[entry.category]=true
end
for _ in pairs(groups) do count=count+1 end
assert(count>90)
local original,expanded=p.SourceRows,0
p.SourceRows=function(self,r,map,kind,passive,...)if not passive then expanded=expanded+1 end;return original(self,r,map,kind,passive,...)end
PC:Open();ui:SetTab("recipes");ui:SetRecipeMode("all");flush()
local seen,total={},0
for i=2,#list.ids+1 do
    local tab=list.tabs[i]
    click(tab)
    assert(list.profession==tab.profession)
    local current,last
    for _,entry in ipairs(list.display) do
        if entry.heading then current,last=entry.name,0 else
            assert(current==entry.category and entry.professionID==tab.profession)
            assert(not seen[entry.id] and (entry.skillRequired or math.huge)>=last)
            seen[entry.id]=true;total=total+1
            last=entry.skillRequired or math.huge
        end
    end
end
assert(total==1981 and expanded==0)
list:Select(197);flush()
local display=list.display
assert(display[1].heading and display[2].id)
local recipe=display[2]
click(ui.rows[1])
assert(#list.display<#display and not ui.selection and list.display[2].heading)
ui.search:SetText(recipe.name);ui:Refresh()
assert(ui.rows[1].entry==recipe,"search reaches folded categories")
ui.search:SetText("");ui:Refresh()
assert(list.display[2].heading,"search preserves folds")
click(ui.rows[1])
assert(list.display[2]==recipe and expanded==0)
local before=expanded
ui:ShowEntryTooltip(ui.rows[2]);click(ui.rows[2])
assert(expanded==before+1 and ui:Selected()==recipe,"one expansion for hover and selection")
ui:Refresh()
assert(expanded==before+1)
local snapshot=p:List(false)
ui:SetRecipeMode("missing");flush()
assert(p:List(false)==snapshot and list.profession==197)
click(list.tabs[1])
assert(not list.profession)
ui:ShowProfessionRanks();flush()
assert(not list.bar:IsShown() and ui.scroll:GetHeight()==220)
ui:SetRecipeMode("all");flush()
assert(list.bar:IsShown() and ui.scroll:GetHeight()==list.viewport)
ui:SetTab("quests");flush()
assert(not list.bar:IsShown() and not ui.rows[1].stripe:IsShown() and not ui.rows[1].method:IsShown())
assert(#s.errors==0 and s.calls==0)
-- Check that source previews and expanded choices agree on both factions.
for _,side in ipairs({"Horde","Alliance"}) do
    p.faction=side
    for id in pairs(p.data.recipes) do
        local kind=p:RecipeMethod(id)
        local choices=p:GetRecipeSources(id)
        assert((kind~=nil)==(#choices>0),id)
        local found=false
        for _,q in ipairs(choices) do if q.kind==kind or kind=="fishing" and q.kind=="drop" then found=true end end
        assert(not kind or found,id)
    end
end
-- Trade skill windows can emit several identical updates in one frame.
do
    local _,state,fire,drain=setup()
    local reads,extra={},0
    C_SpellBook={IsSpellKnown=function() return false end}
    IsPlayerSpell=function() extra=extra+1;return false end
    C_TradeSkillUI.GetRecipeInfo=function(id)
        reads[id]=(reads[id] or 0)+1
        return {recipeID=id,learned=true}
    end
    fire("TRADE_SKILL_SHOW");drain()
    reads,extra={},0
    for i=1,5 do fire("TRADE_SKILL_LIST_UPDATE") end
    drain()
    assert(next(reads) and extra==0 and #state.errors==0)
    for id,n in pairs(reads) do assert(n==1,"repeated recipe read "..id) end
end
print("Recipe tabs, groups, sorting, source types and filters:",total,"recipes")
