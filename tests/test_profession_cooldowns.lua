local checks=0
local function check(v,m)checks=checks+1;assert(v,m)end
local function eq(a,b,m)check(a==b,(m or'mismatch')..': '..tostring(a)..' / '..tostring(b))end
local SECRET={}
local now=100000
local function setup(account,guid,name,own)
    local state={combat=false,remaining={},charges={},reads=0,timers={},events={},callbacks={},itemCount=0,itemStart=0,itemDuration=0,linked=false}
    PahnsCodexDB=account or {characters={}}
    PahnsCodexDB.characters[guid]=PahnsCodexDB.characters[guid]or{}
    local PC={char=PahnsCodexDB.characters[guid],Util={},Professions={own=own or{[197]=300},tradeOpen=true},db={}}
    assert(loadfile("tests/core_fixture.lua"))(PC)
    function PC.Util.IsPublic(v)return v~=SECRET end
    function PC.Util.IsNumber(v)return v~=SECRET and type(v)=='number'and v==v and math.abs(v)~=math.huge end
    function PC.Util.IsInteger(v)return PC.Util.IsNumber(v)and v%1==0 end
    function PC:RegisterModule(k,v)self[k]=v end
    function PC:IsCombat()return state.combat end
    function PC:IsFeatureEnabled(key)return self.db[key]~=false end
    function PC:RegisterEvent(k,v)state.events[k]=v end
    function PC:RegisterCallback(k,v)state.callbacks[k]=v end
    function PC:Fire()state.fires=(state.fires or 0)+1 end
    function PC.Professions:GetName(r)return r.names.enUS end
    GetServerTime=function()return now end
    GetTime=function()return 1000 end
    UnitFullName=function()return name,'Realm' end
    GetRealmName=function()return 'Realm' end
    C_Timer={After=function(_,fn)state.timers[#state.timers+1]=fn end}
    C_TradeSkillUI={GetBaseProfessionInfo=function()return{professionID=own and own[171] and 171 or 197}end,IsTradeSkillLinked=function()return state.linked end,IsTradeSkillGuild=function()return false end,IsNPCCrafting=function()return false end,
        GetRecipeCooldown=function(id)state.reads=state.reads+1;return state.remaining[id],false,state.charges[id]end}
    C_Spell=nil
    C_Item={GetItemCount=function()return state.itemCount end,GetItemCooldown=function()return state.itemStart,state.itemDuration,true end}
    assert(loadfile('PahnsCodex/Professions/ProfessionCooldowns.lua'))('PahnsCodex',PC)
    PC.ProfessionCooldowns:Initialize()
    return PC.ProfessionCooldowns,PC,state,PahnsCodexDB
end
local moon={id=18560,names={enUS='Mooncloth'}}
local arcanite={id=17187,names={enUS='Transmute: Arcanite'}}
local water={id=17559,names={enUS='Transmute: Air to Fire'}}
local other={id=999,names={enUS='Ordinary recipe'}}

do
    local C,P,s,account=setup(nil,'A','Alpha')
    C:ObserveRecipe(moon,{learned=true},197)
    eq(#C:List(),1,'learned ready Mooncloth is recorded before its first use')
    eq(C:Status(C:List()[1]),'Ready','nil cooldown from a positively own learned scan means ready')
    eq(C:List()[1].characterName,'Alpha-Realm','character and realm identify account rows')
    C:ObserveRecipe(other,{learned=true},197)
    eq(#C:List(),1,'ordinary learned recipes do not become cooldowns')
    s.remaining[18560]=3600
    C:ObserveRecipe(moon,{learned=true},197)
    eq(C.store.recipes[18560].readyAt,103600,'persist server time rather than uptime')
    eq(C:Status(C:List()[1]),'Ready in 1h 0m','future readiness is readable')
    local B,PB,sb=setup(account,'B','Beta',{[171]=300})
    sb.remaining[17187],sb.remaining[17559]=7200,1800
    B:ObserveRecipe(arcanite,{learned=true},171);B:ObserveRecipe(water,{learned=true},171)
    eq(#B:List(),3,'one character can see both crafters across the account')
    eq(B.store.recipes[17187].readyAt,107200,'Arcanite keeps its actual individual timer')
    eq(B.store.recipes[17559].readyAt,101800,'another transmute is not assigned the Arcanite timer')
    now=103601
    local rows=B:List();eq(B:Status(rows[1]),'Ready','offline character timer expires using the real clock')
    eq(account.characters.A.professionCooldowns.recipes[18560].readyAt,103600,'viewing an alt never rewrites its saved evidence')
    B:ObserveRecipe(arcanite,{learned=false},171)
    eq(B.store.recipes[17187],nil,'a positively unlearned recipe is removed')
    eq(#B:List(),2,'unlearned ability disappears without deleting another character')
    PB.Professions.own={};B:Refresh();eq(#B:List(),1,'dropping a profession removes only this characters cooldowns')
end

do
    now=200000
    local C,P,s=setup(nil,'C','Gamma')
    s.remaining[18560]=10000;C:ObserveRecipe(moon,{learned=true},197)
    local saved=C.store.recipes[18560].readyAt
    P.Professions.tradeOpen=false;s.remaining[18560]=nil;C:Refresh()
    eq(C.store.recipes[18560].readyAt,saved,'closed-window nil cannot erase an active timer')
    P.Professions.tradeOpen=true;s.linked=true;s.remaining[18560]=5;C:Refresh()
    eq(C.store.recipes[18560].readyAt,saved,'foreign recipe-window cooldown cannot overwrite the player timer')
    s.linked=false;C_TradeSkillUI.IsTradeSkillGuildMember=function()return true end;C:Refresh()
    eq(C.store.recipes[18560].readyAt,saved,'a guild-member recipe window is also foreign evidence')
    C_TradeSkillUI.IsTradeSkillGuildMember=nil
    P.Professions.tradeOpen=false
    C_Spell={GetSpellCooldown=function()return{startTime=999,duration=1.5}end};C:Refresh()
    eq(C.store.recipes[18560].readyAt,saved,'a global cooldown is never stored as a profession timer')
    C_Spell.GetSpellCooldown=function()return{startTime=1000,duration=7200}end;C:Refresh()
    eq(C.store.recipes[18560].readyAt,saved,'a positive spell cooldown cannot overwrite the verified recipe timer')
    C_Spell.GetSpellCooldown=function()return{startTime=SECRET,duration=SECRET}end;C:Refresh()
    eq(C.store.recipes[18560].readyAt,saved,'restricted scalars are never compared or used for arithmetic')
    s.linked=false;s.remaining[18560]=SECRET;P.Professions.tradeOpen=true;C:ObserveRecipe(moon,{learned=true},197)
    eq(C.store.recipes[18560].readyAt,saved,'restricted recipe timer preserves prior positive evidence')
    s.remaining[18560]=100;s.charges[18560]=1;C:ObserveRecipe(moon,{learned=true},197)
    eq(C:Status(C:List()[1]),'Ready','an available charge means it can be used')
    P.Professions.own[165]=250;s.itemCount=1;s.itemStart=900;s.itemDuration=3600;C:Refresh()
    eq(C.store.recipes.salt.readyAt,203500,'owned Salt Shaker uses actual native item timer')
    s.itemStart=1000-5000+2^32/1000;s.itemDuration=95000;C:Refresh()
    eq(C.store.recipes.salt.readyAt,290000,'item started before boot has one day and one hour remaining')
    s.itemStart=1050;C:Refresh()
    eq(C.store.recipes.salt.readyAt,290000,'impossible future tool start is ignored')
    s.itemStart=1000;s.itemDuration=1.5;C:Refresh()
    eq(C.store.recipes.salt.readyAt,290000,'a global item cooldown never replaces the tool timer')
    P.Professions.own[165]=249;C:Refresh();eq(C.store.recipes.salt,nil,'insufficient tool skill removes the tool ability')
    P.Professions.own[165]=250;s.itemDuration=0;C:Refresh();eq(C:Status(C.store.recipes.salt),'Ready','ready owned tool is listed')
    s.itemCount=0;C:Refresh();eq(C.store.recipes.salt,nil,'no owned tool does not invent a ready tool')
    local before=s.reads
    for i=1,20 do C:List()end
    eq(s.reads,before,'reading account rows does not rescan client recipes')
    for i=1,30 do C:ScheduleRefresh()end
    eq(#s.timers,1,'bursts of cooldown events share one pending refresh')
    s.combat=true;s.timers[1]();eq(s.reads,before,'scheduled work does not read cooldowns in combat')
    P.db.enableProfessions=false;eq(#C:List(),0,'disabled profession feature hides the account list')
end

-- Reproduce cross-profession window changes without changing spell identity.
do
    now=300000
    local C,P,s=setup(nil,'Switch','Switch',{[197]=300,[171]=300})
    s.professionID=197
    C_TradeSkillUI.GetBaseProfessionInfo=function()return{professionID=s.professionID}end
    s.remaining[18560]=10000;C:ObserveRecipe(moon,{learned=true},197)
    local expiry=C.store.recipes[18560].readyAt
    s.professionID=171
    local spellReads=0
    C_Spell={GetSpellCooldown=function()spellReads=spellReads+1;return{startTime=1000,duration=7200}end}
    C:Refresh()
    eq(C.store.recipes[18560].readyAt,expiry,'opening another own profession never replaces the Mooncloth timer')
    eq(spellReads,0,'a foreign open profession never triggers the generic spell fallback')
    s.remaining[18560]=100;C:ObserveRecipe(moon,{learned=true},197)
    eq(C.store.recipes[18560].readyAt,expiry,'stale recipe scans cannot cross the active profession')
    s.professionID=197;s.remaining[18560]=nil;C:ObserveRecipe(moon,{learned=true},197)
    eq(C.store.recipes[18560].readyAt,expiry,'temporary missing own cooldown never clears a running timer')
    s.remaining[18560]=0;C:ObserveRecipe(moon,{learned=true},197)
    eq(C.store.recipes[18560].readyAt,expiry,'temporary zero during book loading never marks a running recipe ready')
    s.remaining[18560]=8000;C:ObserveRecipe(moon,{learned=true},197)
    eq(C.store.recipes[18560].readyAt,308000,'a positive exact own recipe observation can correct the timer')
    local prior=C.store.recipes[18560].readyAt
    C_TradeSkillUI.GetRecipeCooldown=function()s.professionID=171;return 2500,false,0 end
    C:ObserveRecipe(moon,{learned=true},197)
    eq(C.store.recipes[18560].readyAt,prior,'profession changes during a native read are rejected')
end

-- An unrelated action cannot start a timer, even for a ready recipe.
do
    local C,P,s=setup(nil,'Actions','Actions',{[171]=300})
    C:ObserveRecipe(arcanite,{learned=true},171)
    s.remaining[17559]=86400;C:ObserveRecipe(water,{learned=true},171)
    local running,reads=C.store.recipes[17559].readyAt,s.reads
    local spellReads=0
    C_Spell={GetSpellCooldown=function()spellReads=spellReads+1;return{startTime=1000,duration=120}end}
    eq(s.events.SPELL_UPDATE_COOLDOWN,nil,'generic spell updates have no recipe listener')
    for _,open in ipairs({true,false}) do
        P.Professions.tradeOpen=open
        s.remaining[17187],s.remaining[17559]=120,120
        s.events.BAG_UPDATE_COOLDOWN();s.events.BAG_UPDATE_DELAYED()
        eq(#s.timers,0,'buff and inventory updates do not queue recipe scans')
        C:Refresh();s.events.PLAYER_LOGOUT()
        eq(C.store.recipes[17187].readyAt,0,'an unrelated action cannot start a ready transmute')
        eq(C.store.recipes[17559].readyAt,running,'unrelated actions cannot change a recorded transmute')
    end
    eq(spellReads,0,'no generic spell timing reads')
    eq(s.reads,reads,'only the own recipe scan reads recipe timers')
end

-- Use the real main window and real module registration for the new subview.
do
    local file=assert(io.open('tests/test_integration.lua'));local source=file:read('*a');file:close()
    local finish=assert(source:find('\ndo\n',1,true));local setup=assert(loadstring(source:sub(1,finish-1)..'\nreturn setup'))()
    UnitFullName=nil;GetRealmName=function()return'Realm'end;GetServerTime=function()return now end
    local PC,state,event,flush=setup()
    local C=PC.ProfessionCooldowns
    PC.Professions.own[197]=300;PC.Professions.tradeOpen=true;PC.Professions.craftOpen=false;state.profession=197
    C_TradeSkillUI.GetRecipeCooldown=function()return 5,false,0 end
    C:ObserveRecipe(PC.ProfessionData.recipes[18560],{learned=true},197)
    PC:Open();PC.UI:SetTab('recipes');check(PC.UI:ShowProfessionCooldowns(),'existing recipe panel opens the cooldown subview');flush()
    eq(#PC.UI.entries,1,'only positively known cooldown is in the actual list')
    eq(PC.UI.rows[1].sub:GetText(),'Ready in 5s','real row shows remaining time')
    check(not PC.UI.actions:IsShown(),'source and map actions are hidden in the cooldown view')
    local nativeReads=0
    C_TradeSkillUI.GetRecipeCooldown=function()nativeReads=nativeReads+1;error('display ticks must not scan recipes')end
    now=now+6;PC.UI.frame.scripts.OnUpdate(PC.UI.frame,1.1)
    eq(PC.UI.rows[1].sub:GetText(),'Ready','visible timer updates without reopening the panel')
    eq(nativeReads,0,'time updates only render saved timestamps')
    PC.UI.selection=PC.UI.entries[1].id;PC.UI:Act('show');PC.UI:Act('navigate')
    eq(state.calls,0,'cooldown rows cannot create a waypoint or start crafting')
    check(PC.UI:ShowProfessionRanks(),'rank tab still works alongside cooldowns')
    check(PC.UI:SetRecipeMode('missing'),'normal recipe mode still works')
    eq(PC.UI.recipeView,'recipes','leaving cooldowns restores the usual recipe mode')
    state.combat=true;check(not PC.UI:ShowProfessionCooldowns(),'opening the subview respects the existing combat guard')
end
do
    local C,P,s=setup(nil,'Locale','Locale',{[171]=300})
    function P.Professions:GetName()return 'Трансмутация: арканит' end
    C:ObserveRecipe(arcanite,{learned=true},171)
    eq(#C:List(),1,'a ready transmute is identified by its stable catalog identity in every client locale')
    eq(C:List()[1].name,'Трансмутация: арканит','display preserves the localized ability name')
end

print('Profession cooldowns: '..checks..' assertions passed')
