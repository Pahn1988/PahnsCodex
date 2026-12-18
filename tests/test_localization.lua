-- Real manifest, UI, account timers and quest filters in every supported locale.
local count=0
local function check(v,m)count=count+1;assert(v,m)end
local function eq(a,b,m)check(a==b,(m or'mismatch')..': '..tostring(a)..' / '..tostring(b))end
local file=assert(io.open('tests/test_integration.lua'));local source=file:read('*a');file:close()
local finish=assert(source:find('\ndo\n',1,true))
local make=assert(loadstring(source:sub(1,finish-1)..'\nreturn setup'))()
local expected={enUS='Quests',enGB='Quests',deDE='Quests',ruRU='Задания',frFR='Quêtes',esES='Misiones',esMX='Misiones',itIT='Missioni',ptBR='Missões',koKR='퀘스트',zhCN='任务',zhTW='任務'}
for locale,label in pairs(expected)do
    local PC,state,event,flush=make(nil,nil,locale)
    GetServerTime=function()return 100000 end
    eq(PC.locale,locale,'actual client locale is retained for native name matching')
    local requirement=PC.Translate("Requires: %s")
    check(requirement:format(label):find(label,1,true),'recipe requirements retain localized quest titles')
    if PC.catalogLocale~="enUS" then check(requirement~="Requires: %s",'translated recipe prerequisite') end
    check(PC.DungeonGuide~=nil and PC.DungeonJournal==nil,'renamed Guide is the one loaded implementation')
    PC.UI:ShowMain();flush()
    eq(PC.UI.tabButtons.quests:GetText(),label,'client-specific main tab')
    eq(PC.Translate('missing-test-key'),'missing-test-key','English fallback')
    local entries=0;for _ in pairs(PC.LocaleStrings)do entries=entries+1 end
    for i=1,1000 do PC.Translate('unknown-'..i)end
    local after=0;for _ in pairs(PC.LocaleStrings)do after=after+1 end
    eq(after,entries,'fallback lookups never grow a cache')
    PC:SetSetting('questDisplayMode','active');PC:SetSetting('questCurrentZoneOnly',true);flush()
    eq(#PC.Quests:ListForDisplay(),3,'all accepted quests remain inspectable under zone filter')
    eq(#PC.Quests:GetEntries(37),2,'current-zone active targets keep stable semantic IDs')
    eq(#PC.Quests:GetEntries(47),0,'current-zone map filter rejects remote targets')
    PC:SetSetting('questDisplayMode','watched');flush()
    eq(#PC.Quests:GetEntries(37),1,'tracked filter works without translated enum values')
    PC.UI:SetTab('recipes');flush()
    check(PC.UI:ShowProfessionCooldowns(),'localized cooldown subview opens')
    eq(PC.ProfessionCooldowns:Status({readyAt=0}),PC.Translate('Ready'),'ready state is localized')
    check(PC.UI:ShowProfessionRanks(),'rank subview opens in every client locale')
    local questCounts=#PC.Quests:List()
    check(PC.DungeonGuide:OpenCatalog('dungeons'),'localized Guide catalog opens')
    eq(#PC.Quests:List(),questCounts,'Guide browsing never changes quest identity')
    PC.DungeonGuide:Close()
    eq(state.calls,0,'localization and browsing never create navigation')
    eq(state.chat,0,'no language lookup sends chat')
    local hint='Enter this command in chat to open PahnsCodex.'
    local notice='Type /pcodex in chat to open PahnsCodex.'
    if locale~='enUS' and locale~='enGB' then
        check(PC.Translate(hint)~=hint and PC.Translate(notice)~=notice,'both command hints follow '..locale)
    end
    local received
    local addMessage=DEFAULT_CHAT_FRAME.AddMessage
    function DEFAULT_CHAT_FRAME:AddMessage(text) received=text; addMessage(self,text) end
    event('PLAYER_ENTERING_WORLD');event('PLAYER_ENTERING_WORLD');flush()
    check(PC.UI.commandHint:IsShown() and received:find(PC.Translate(notice),1,true),'world entry shows the hint in '..locale)
    eq(state.chat,1,'the login hint prints once')
    if locale=="esMX" or locale=="esES" then
        local dungeon=PC.DungeonData.dungeons[1]
        local room=dungeon.rooms[1]
        local id,floor=PC.DungeonPosition:FindRoomFloor({dungeon},assert(room.names.esES))
        eq(id,dungeon.id,"Spanish room name resolves in both regions")
        eq(floor,room.floorIDs[1],"Spanish room floor resolves in both regions")
    end
    eq(state.localeReads,1,'client locale queried once during load and browsing')
    eq(#state.errors,0,'real callbacks remain error-free')
end
-- Unsupported and restricted locale values cannot index or mutate native state.
local PC={};GetLocale=function()return 'unsupported' end
assert(loadfile('PahnsCodex/Core/Localization.lua'))('PahnsCodex',PC)
eq(PC.locale,'enUS','unknown locale uses English')
check(PC.LocaleStrings~=nil,'fallback initializes safely')
GetLocale=function()error('unavailable')end
assert(loadfile('PahnsCodex/Core/Localization.lua'))('PahnsCodex',PC)
eq(PC.locale,'enUS','failed locale API uses English')
print('Localization: '..count..' assertions passed')
