-- Exercise actual addon settings and broker callbacks with the LDB public contract.
local assertions=0
local function check(v,m)assertions=assertions+1;assert(v,m)end
local function eq(a,b,m)check(a==b,(m or'mismatch')..': '..tostring(a)..' / '..tostring(b))end
local file=assert(io.open('tests/test_integration.lua'));local source=file:read('*a');file:close()
local finish=assert(source:find('\ndo\n',1,true));local setup=assert(loadstring(source:sub(1,finish-1)..'\nreturn setup'))()
local registry,created,updates={},0,0
local library={}
function library:GetDataObjectByName(name)return registry[name]end
function library:NewDataObject(name,values)
    created=created+1;assert(not registry[name],'one public data object')
    local object=setmetatable({},{__index=values,__newindex=function(_,key,value)values[key]=value;updates=updates+1 end})
    registry[name]=object;return object
end
LibStub=nil
local PC,state,event,flush=setup()
local B=PC.Broker
check(B~=nil and B.object==nil,'missing consumer library is a harmless optional feature')
local now=100000
GetServerTime=function()return now end
local ticks={}
C_Timer.NewTicker=function(seconds,callback)
    eq(seconds,5,'only a slow data display timer is requested')
    local ticker={callback=callback,cancelled=false}
    function ticker:Cancel()self.cancelled=true end
    ticks[#ticks+1]=ticker;return ticker
end
LibStub={GetLibrary=function(_,name,silent)eq(name,'LibDataBroker-1.1');check(silent,'missing library lookup is silent');return library end}
state.combat=true;event('ADDON_LOADED','LUI')
eq(B.object,nil,'late consumer registration waits for combat to end')
state.combat=false;event('PLAYER_REGEN_ENABLED');flush()
check(B.object~=nil,'late-loading LUI can discover the new object')
eq(created,1,'one registered object')
local object=B.object
eq(object.type,'data source','standard LDB source works with host type filtering')
eq(registry.PahnsCodex,object,'display selectors use the current addon name')
eq(registry.PahnMaps,nil,'only one source is offered')
eq(object.label,'PahnsCodex','display label uses the public title')
eq(object.text,'3 quests · 1 tracked','default uses the complete accepted quest snapshot')
PC:SetSetting('questCurrentZoneOnly',true);PC:SetSetting('questDisplayMode','watched');flush()
eq(object.text,'3 quests · 1 tracked','map and list filters cannot silently shrink the accepted count')
for i=1,20 do event('ADDON_LOADED','OtherAddon')end
eq(created,1,'repeated addon events never duplicate registration')
check(not PC:SetSetting('infotextDisplay','invented'),'invalid display values are rejected')
PahnsCodexDB.characters.A={professionCooldowns={name='Alpha',realm='Realm',recipes={[18560]={name='Mooncloth',spellID=18560,professionID=197,readyAt=now+5}}}}
PahnsCodexDB.characters.B={professionCooldowns={name='Beta',realm='Realm',recipes={[17187]={name='Transmute: Arcanite',spellID=17187,professionID=171,readyAt=0}}}}
PC:Fire('PROFESSION_COOLDOWNS_CHANGED')
check(PC:SetSetting('infotextDisplay','cooldowns'),'actual option switches the shared data object')
flush()
eq(object.text,'Cooldowns: 1 ready','account-wide ready count includes only recorded learned abilities')
eq(#B.cooldowns,2,'other recorded character is visible')
eq(#ticks,1,'one countdown timer, never a new timer per refresh')
local rows=B.cooldowns
local writes=updates
C_TradeSkillUI.GetRecipeCooldown=function()error('broker must not query recipe cooldown context')end
local originalList=PC.ProfessionCooldowns.List
PC.ProfessionCooldowns.List=function()error('display ticks must not allocate another account list')end
for i=1,50 do ticks[1].callback()end
eq(updates,writes,'unchanged text emits no attribute writes')
eq(B.cooldowns,rows,'timer reuses the bounded snapshot')
now=now+6;ticks[1].callback()
eq(object.text,'Cooldowns: 2 ready','offline and current timers become ready from real timestamps')
check(ticks[1].cancelled and B.ticker==nil,'all-ready view cancels idle timer')
PC.ProfessionCooldowns.List=originalList
local tooltip={lines={}}
function tooltip:SetText(text)self.title=text end
function tooltip:AddLine(text)table.insert(self.lines,{text})end
function tooltip:AddDoubleLine(left,right)table.insert(self.lines,{left,right})end
object.OnTooltipShow(tooltip)
eq(tooltip.title,'PahnsCodex '..PC.version,'host tooltip includes the installed version')
check(tooltip.lines[1][1]:find('Alpha%-Realm')~=nil,'tooltip identifies the actual crafter')
eq(tooltip.lines[1][2],'Ready','tooltip time is current')
object.OnClick({},'RightButton');flush()
eq(PC.UI.tab,'settings','right-click opens existing own settings')
eq(PC.UI.settingsCategory,'infotext','right-click selects the actual content options')
check(PC.UI.settingsBrokerModes:IsShown(),'requested option panel is visible')
PC.UI.settingsBrokerButtons.quests.scripts.OnClick();flush()
eq(PC.db.infotextDisplay,'quests','real option widget updates saved mode')
eq(object.text,'3 quests · 1 tracked','actual widget changes the displayed text')
object.OnClick({},'LeftButton');flush()
eq(PC.UI.tab,'quests','quest mode opens the existing quest list')
PC:SetSetting('infotextDisplay','cooldowns');flush();object.OnClick({},'LeftButton');flush()
eq(PC.UI.recipeView,'cooldowns','cooldown mode opens the existing account cooldown view')
PC.UI:SetTab('quests');state.combat=true
check(not object.OnClick({},'LeftButton'),'combat rejects own window changes')
eq(PC.UI.tab,'quests','combat click leaves UI selection untouched')
state.combat=false
check(not object.OnClick({},'MiddleButton'),'unassigned mouse buttons have no action')
PC:SetSetting('enableProfessions',false);flush()
eq(object.text,'PahnsCodex','disabled cooldown source displays the addon name')
eq(B.ticker,nil,'disabled cooldown source stops its ticker')
tooltip.lines={}
object.OnTooltipShow(tooltip)
eq(tooltip.lines[1][1],'This feature is disabled. You can enable it under Settings → General.','tooltip names the setting for the disabled source')
eq(state.calls,0,'no broker operation creates a waypoint or starts crafting')
eq(state.chat,0,'no broker operation sends any communication')
eq(#state.errors,0,'all real module callbacks remain error-free')
print('Broker: '..assertions..' assertions passed')
