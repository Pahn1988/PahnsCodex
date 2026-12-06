-- Rank acquisition is separate from recipes, native entrances and purchases.
local assertions=0
local function check(v,m)assertions=assertions+1;assert(v,m or"rank assertion")end
local function eq(a,b,m)check(a==b,(m or"mismatch")..": "..tostring(a).." / "..tostring(b))end
local SECRET={}
local function setup()
    local state={faction="Alliance",combat=false,mapCalls=0,opens=0,navigation=0,itemCalls=0}
    GetLocale=function()return "enUS"end
    C_Item={GetItemNameByID=function()state.itemCalls=state.itemCalls+1;return nil end}
    C_QuestLog={GetTitleForQuestID=function()return nil end}
    local PC={db={},Util={},Data={},Professions={own={[171]=50},professionNames={},faction="Alliance"}}
    PC.Util.IsPublic=function(v)return v~=SECRET end
    PC.Util.IsNumber=function(v)return v~=SECRET and type(v)=="number"and v==v and math.abs(v)<math.huge end
    PC.Util.IsInteger=function(v)return PC.Util.IsNumber(v)and v%1==0 end
    function PC:RegisterModule(n,m)self[n]=m end
    function PC:IsFeatureEnabled(key)return self.db.enabled~=false and self.db[key]~=false end
    function PC:IsCombat()return state.combat end
    function PC:GetMapName(id)state.mapCalls=state.mapCalls+1;return "Map "..id end
    PC.Map={ShowPoint=function(_,p)state.shown=p;return true end}
    PC.Dungeons={Get=function(_,id)if id=="uldaman"then return {id=id}end end,
        Open=function(_,id)state.opens=state.opens+1;state.dungeon=id;return true end}
    PC.DungeonMap={OpenDungeon=function(_,id)state.opens=state.opens+1;state.dungeon=id;return true end}
    PC.Waypoints={NavigatePoint=function()state.navigation=state.navigation+1;error("browse must not navigate")end}
    C_Map={SetUserWaypoint=function()error("rank browsing must not set a waypoint")end}
    SetCVar=function()error("rank browsing must not modify native filters")end
    assert(loadfile("PahnsCodex/Data/ProfessionRanks.lua"))("PahnsCodex",PC)
    assert(loadfile("PahnsCodex/Professions/ProfessionRanks.lua"))("PahnsCodex",PC)
    PC.ProfessionRanks:Initialize()
    for id in pairs(PC.Data.ProfessionRanks.professions)do PC.Professions.own[id]=50 end
    return PC,state
end

do
    local PC,state=setup();local R=PC.ProfessionRanks
    local rows=R:List();eq(#rows,36,"all twelve owned professions hide their already learned first rank")
    eq(rows[1].professionID,171,"own profession is first")
    local seen={}
    for _,row in ipairs(rows)do
        check(not seen[row.id],"no duplicate rank rows");seen[row.id]=true
        eq(row.cap,row.tier*75,"correct independent skill cap")
        local sources=R:GetSources(row.id);check(#sources>0,"each Alliance rank has an actual learning source")
        local npcs={}
        for _,p in ipairs(sources)do
            check(not npcs[p.npcID],"one source per NPC");npcs[p.npcID]=true
            check(p.faction~="Horde","opposite faction teacher excluded")
            check(p.confirmed and not p.reference,"only reviewed source facts")
            check(p.serviceType=="profession-rank","rank services are not recipes")
        end
    end
    local count=state.mapCalls;R:List();eq(state.mapCalls,count,"reopening the rank list reuses positive map names")
    PC.Professions.faction="Horde"
    for _,row in ipairs(R:List())do
        local sources=R:GetSources(row.id);check(#sources>0,"each Horde rank has an actual learning source")
        for _,p in ipairs(sources)do check(p.faction~="Alliance","Alliance teacher excluded")end
    end
    eq(state.navigation,0,"listing all ranks never navigates")
    eq(state.opens,0,"listing all ranks never opens a dungeon")
end

do
    local PC,state=setup();local R=PC.ProfessionRanks
    for _,prof in ipairs({129,185,356})do
        local rank=R.byID["rank:"..prof..":3"].rank
        eq(rank.method,"book","secondary Expert uses a book")
        eq(rank.requiredSkill,125,"book skill gate is separate from the 225 cap")
        local source=R:GetSources(rank.id)[1];eq(source.kind,"vendor","book comes from a vendor")
        check(source.details[3]:find("Book:",1,true),"book identity is visible")
        local artisan=R.byID["rank:"..prof..":4"].rank
        eq(artisan.method,"quest","secondary Artisan uses a quest")
        eq(artisan.requiredSkill,225,"reward quest is not the spell's internal 200 boundary")
        eq(artisan.requiredLevel,35,"documented quest level")
        local quest=R:GetSources(artisan.id)[1]
        check(quest.learningQuestID and not quest.questID,"learning quest stays separate from accepted quest navigation")
        check(R:ShowSource(quest),"quest NPC can be previewed deliberately")
        eq(state.navigation,0,"previewing a quest NPC sets no waypoint")
    end
    eq(R.byID['rank:185:3'].rank.requiredLevel,nil,"no fabricated level requirement for the cooking book")
    eq(R.byID['rank:129:3'].rank.requiredLevel,nil,"no fabricated level requirement for the first-aid book")
    eq(R.byID['rank:356:3'].rank.requiredLevel,20,"native item level for the fishing book is retained")
end

do
    local PC,state=setup();local R=PC.ProfessionRanks
    local sources=R:GetSources('rank:333:4');eq(#sources,1,"Annora is the exact Artisan Enchanting teacher")
    local annora=sources[1];eq(annora.npcID,11073,"Annora is not Kitta Firewind")
    eq(annora.dungeonID,'uldaman',"known dungeon identity")
    eq(annora.x,nil,"no invented NPC coordinate")
    check(not R:CanNavigateSource(annora),"no automatic route to an unknown NPC point")
    check(R:CanShowSource(annora),"a known dungeon can be browsed")
    check(R:ShowSource(annora),"dungeon browse works without an entrance point")
    eq(state.dungeon,'uldaman',"correct map opened")
    eq(state.shown,nil,"no fake entrance/NPC point preview")
    eq(state.navigation,0,"dungeon browse never navigates")
    PC.db.enableDungeons=false
    check(not R:CanShowSource(annora),"disabled dungeon module is respected")
end

do
    local PC,state=setup();local R=PC.ProfessionRanks
    eq(#R:GetSources(SECRET),0,"secret rank ID rejected")
    eq(#R:GetSources('rank:999:4'),0,"unknown rank rejected")
    check(not R:CanShowSource(SECRET),"secret source rejected")
    check(not R:CanNavigateSource({professionRankSource=SECRET}),"secret source type rejected")
    check(not R:CanShowSource({professionRankSource=true,mapID=37,x=SECRET,y=.5}),"secret coordinate rejected")
    local source=R:GetSources('rank:171:2')[1];state.combat=true
    eq(R:ShowSource(source),nil,"combat blocks map changes")
    eq(state.shown,nil,"combat leaves previous map choice unchanged")
    state.combat=false;PC.db.enableProfessions=false
    local reads=state.itemCalls
    eq(#R:List(),0,"disabled professions suppress rank view")
    eq(#R:GetSources('rank:185:3'),0,"disabled professions suppress book sources")
    eq(state.itemCalls,reads,"disabled view reads no item API")
end
do
    local PC,state=setup();local R=PC.ProfessionRanks
    PC.Professions.own={[171]=50}
    eq(#R:List(),3,"only unlearned ranks for the owned profession are visible")
    for _,row in ipairs(R:List())do eq(row.professionID,171,"other professions are omitted")end
    eq(#R:GetSources('rank:333:4'),0,"unlearned profession teachers cannot leak into source choices")
    PC.Professions.own[333]=1
    local annora=R:GetSources('rank:333:4')[1]
    check(R:CanShowSource(annora),"newly learned professions supply their own teacher locations")
    PC.Professions.own[333]=nil
    check(not R:CanShowSource(annora),"stale teachers disappear after the profession is unlearned")
    PC.Professions.own={}
    eq(#R:List(),0,"an empty owned profession set does not list every profession")
end
do
    local PC,state=setup();local R=PC.ProfessionRanks
    PC.Professions.own={[197]=140};PC.Professions.cap=150
    function PC.Professions:GetSkillCap(id)if self.own[id]then return self.cap end end
    local rows=R:List();eq(#rows,2,"tailoring 140/150 hides both learned ranks")
    eq(rows[1].cap,225,"next needed tailoring rank raises the cap to 225")
    eq(rows[2].cap,300,"later unlearned rank remains available")
    eq(#R:GetSources('rank:197:1'),0,"learned Apprentice teachers are omitted")
    eq(#R:GetSources('rank:197:2'),0,"learned Journeyman teachers are omitted")
    local teacher=R:GetSources('rank:197:3')[1]
    check(teacher and R:CanShowSource(teacher),"Expert teacher is still needed at 140/150")
    PC.Professions.cap=225
    eq(#R:List(),1,"140/225 hides the already learned Expert rank")
    eq(R:List()[1].cap,300,"only the remaining Artisan rank is listed")
    eq(#R:GetSources('rank:197:3'),0,"learned Expert teacher disappears")
    check(not R:CanNavigateSource(teacher)and not R:CanShowSource(teacher),"previous teacher actions become invalid when its rank is learned")
    eq(R:ShowSource(teacher),nil,"stale source cannot reopen a learned teacher")
    PC.Professions.cap=300
    eq(#R:List(),0,"max learned rank leaves no unnecessary rank teachers")
    for id,prof in pairs(R.data.professions)do
        for tier=1,4 do
            PC.Professions.own={[id]=1};PC.Professions.cap=tier*75
            local remaining=R:List();eq(#remaining,4-tier,"every profession hides exactly its learned ranks")
            for _,row in ipairs(remaining)do check(row.cap>PC.Professions.cap,"no old rank survives the shared filter")end
        end
    end
    eq(state.navigation,0,"rank filtering changes no navigation")
end

print('profession ranks: '..assertions..' assertions passed')
