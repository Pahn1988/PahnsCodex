-- Actual Forever quest catalog, trainer dialog, and passive map preview.
local f=assert(io.open("tests/test_integration.lua"))
local s=f:read("*a");f:close()
local setup=assert(loadstring(s:sub(1,s:find("\ndo\n",1,true)-1).."\nreturn setup"))()
for _,locale in ipairs({'enUS','deDE'}) do
  local pc,state,event,flush=setup(nil,{token='DRUID',id=11},locale)
  C_Spell={
     GetSpellInfo=function(id)
       if id==2893 or id==8946 then return {name=id==8946 and 'Cure Poison' or 'Abolish Poison'} end
     end,
     GetSpellLevelLearned=function(id) return id==8946 and 14 or 26 end}
  state.spellKnown[2893]=true
  C_SpellBook={IsSpellKnownOrInSpellBook=function(id) return state.spellKnown[id] or false end}
  pc:Open();local ui=pc.UI
  local asked
  C_QuestLog.GetTitleForQuestID=function(id) asked=id;return locale=='deDE' and 'Macht über das Gift' or nil end
  for _,race in ipairs({4,6,95,96}) do
     pc.Professions.raceID=race
     ui:SetTab("trainers");ui:Refresh();flush()
     local row=ui.rows[1]
     assert(#ui.entries==1 and row.entry.id==8946 and row.entry.known==false)
     assert(row.entry.name=='Cure Poison' and row.label.text=='Cure Poison · '..pc.Translate('Quest reward'))
     assert(row.entry.requiredLevel==14 and row.entry.cost==nil and #row.entry.sources==0)
     assert(asked==((race==4 or race==95) and 6125 or 6130))
     assert(row.entry.details[2]==(locale=='deDE' and 'Macht über das Gift' or 'Power over Poison'))
     local first=(race==4 or race==95) and 6121 or 6126
     local city=first==6121 and 1457 or 1456
     C_QuestLog.IsQuestFlaggedCompleted=function()return false end
     C_Map.GetMapInfo=function(id)return {mapID=id} end
     ui.selection=8946;ui:Refresh()
     local hint=ui:Selected().questHint
     assert(ui.navigate.text==pc.Translate('Choose source'))
     ui:Act('navigate')
     assert(ui.tab=='points' and #ui.tempPoints==1)
     assert(ui.tempPoints[1].mapID==city and ui.tempPoints[1].sourceID==first)
     ui:SetTab("trainers");ui.selection=8946;ui:Refresh()
     local ok,why=ui:Act('show')
     assert(ok,why)
     local p=pc.Map.pendingPreview and pc.Map.pendingPreview.record or pc.Map.preview
     assert(p and p.mapID==city and p.npcID==(city==1457 and 4217 or 3033))
     assert(not pc.Waypoints:PeekActive())
     pc:Open()
     local function source()return pc.Professions:GetClassQuestSources(hint)[1] end
     local maps={city,1450,first==6121 and 1439 or 1413,first==6121 and 1439 or 1413,1450,city}
     for i=1,6 do
        C_QuestLog.IsQuestFlaggedCompleted=function(id)return id==first+i-2 end
        assert(source().mapID==maps[i])
     end
     local get,choose=pc.Quests.Get,pc.Quests.ChooseDestination
     pc.Quests.Get=function(_,id)if id==first+4 then return {isComplete=true}end end
     pc.Quests.ChooseDestination=function()end
     assert(source().mapID==city and source().sourceID==first+4)
     local native={confirmed=true,stage='turnin'}
     pc.Quests.ChooseDestination=function()return native end
     assert(source()==native)
     pc.Quests.Get,pc.Quests.ChooseDestination=get,choose
     pc.db.showQuestSources=false
     assert(not source())
     pc.db.showQuestSources=true
  end
  state.spellKnown[8946]=true
  event('SPELLS_CHANGED');ui:Refresh();flush()
  assert(#ui.entries==0)
  ui.trainerButtons.all.scripts.OnClick();flush()
  assert(#ui.entries==2 and ui.entries[2].id==2893 and ui.entries[2].cost==4400 and not ui.entries[2].label)
  assert(#state.errors==0 and not (state.forbiddenCalls>0))
  print(locale,ui.rows[1].label.text,ui.rows[1].sub.text)
end

do
    local pc,state=setup(nil,{token="PALADIN",id=2},"deDE")
    local mounts={[13819]=1661,[23214]=7647,[1279399]=94971,[1296534]=97185}
    C_Spell={GetSpellInfo=function(id) if mounts[id] then return {name="Mount"} end end}
    C_SpellBook={IsSpellKnownOrInSpellBook=function(id) return false end}
    for _,race in ipairs({5,1,3}) do
        pc.Professions.raceID=race
        pc.Professions.faction=race==5 and "Horde" or "Alliance"
        local rows=pc.Professions:ListTraining()
        assert(#rows==2)
        for _,row in ipairs(rows) do
            assert((row.id>1000000)==(race==5))
            assert(row.questHint.quests[1]==mounts[row.id])
            assert(row.cost==nil and not row.learnable and #row.sources==0)
            if race==5 then assert(row.requiredLevel==(row.id==1279399 and 40 or 60)) end
        end
    end
end
