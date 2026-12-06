local f=assert(io.open("tests/test_integration.lua"))
local s=f:read("*a");f:close()
local setup=assert(loadstring(s:sub(1,s:find("\ndo\n",1,true)-1).."\nreturn setup"))()
local now, uptime = 1800000000, 900
GetServerTime=function() return now end
GetTime=function()return uptime end
local pc,state,event,flush=setup()
local p,c=pc.Professions,pc.ProfessionCooldowns
local spell, real, wrap = 18560, 90000, 2^32/1000
p.own[197]=300;state.profession=197
state.recipeInfo[spell]={recipeID=spell,learned=true}
C_TradeSkillUI.GetRecipeCooldown=function(id) if id==spell then return real,false,0 end end
C_Spell=C_Spell or {}
C_Spell.GetSpellCooldown=function(id) return {startTime=uptime-real+wrap,duration=2*real} end
event('TRADE_SKILL_SHOW');flush()
assert(c.store.recipes[spell].readyAt==now+real)
-- Simulate the old formula's saved timestamp, including rounding to whole time units.
c.store.recipes[spell].readyAt=now+real+wrap
assert(c:Status(c.store.recipes[spell]):find("50d"))
event('TRADE_SKILL_LIST_UPDATE');flush()
assert(c.store.recipes[spell].readyAt==now+real)
local count=0
for _,open in ipairs({true,false})do
   if not open then event("TRADE_SKILL_CLOSE");flush() end
   for _,uiOpen in ipairs({true,false,true,false}) do
      if uiOpen then pc.UI:ShowMain();pc.UI:SetTab("recipes");pc.UI:ShowProfessionCooldowns() else pc.UI.frame:Hide() end
      for _,e in ipairs({"SPELL_UPDATE_COOLDOWN","BAG_UPDATE_COOLDOWN","BAG_UPDATE_DELAYED","PLAYER_REGEN_ENABLED","SPELLS_CHANGED"}) do
          count=count+1;event(e);flush()
          local label=c:Status(c.store.recipes[spell])
          if c.store.recipes[spell].readyAt~=now+real then
              error(e..' professionOpen='..tostring(open)..' PahnsCodexOpen='..tostring(uiOpen).." : "..label)
          end
          assert(label=="Ready in 1d 1h")
          if uiOpen then assert(pc.UI.rows[1].sub.text==label, tostring(pc.UI.tab).." "..pc.UI.rows[1].sub.text.." - "..label) end
      end
   end
end
event('PLAYER_LOGOUT');assert(c.store.recipes[spell].readyAt==now+real)
assert(#state.errors==0)
print('Stored 50d 18h -> 1d 1h own observation; '..count..' updates, UI and trade open/closed, logout passed')
