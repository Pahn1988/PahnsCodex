-- Test real quest IDs, rank books and map points from the player's examples.
local f=assert(io.open("tests/test_integration.lua"))
local src=f:read("*a");f:close()
local setup=assert(loadstring(src:sub(1,assert(src:find("\ndo\n",1,true))-1).."\nreturn setup"))()
local PC,s,event,flush=setup()
local checks=0
local function check(v,m)checks=checks+1;assert(v,m)end
local Q,P,R,S=PC.Quests,PC.Professions,PC.ProfessionRanks,PC.Sources
s.mapID,s.playerLevel=2652,45
PC.db.showAvailableQuests,PC.db.showQuests=true,true
local done={}
C_QuestLog.IsQuestTrivial=function()return false end
C_QuestLog.IsQuestFlaggedCompleted=function(id)return done[id]==true end
C_QuestLog.IsQuestDisabledForSession=function()return false end
local function offer(id)
    for _,q in ipairs(Q:ListAvailable(s.mapID))do if q.id==id then return q end end
end
local id=93606
check(Q:GetCatalog(id).name=="Not on Squealing Terms")
check(Q:GetCatalog(id).preQuestSingle[1]==93604)
check(not offer(id),"level 45 and the correct giver are not enough")
check(not Q:Select(id),"cannot highlight a locked quest")
check(not Q:Navigate(id),"cannot make a waypoint for a locked quest")
C_QuestLog.GetQuestsOnMap=function()
    return {{questID=id,mapID=2652,x=.726,y=.314,isQuestStart=true}}
end
Q:RefreshNativeMapPoints();check(not offer(id),"map start flag cannot bypass prerequisites")
done[93601]=true
local get=C_QuestLog.GetInfo
C_QuestLog.GetInfo=function(i) if i==1 then return {questID=93604,title="Agamaggan's Blood",level=45} end;return get(i) end
C_QuestLog.IsComplete=function(q)return q==93604 end
Q:Refresh()
check(Q:Get(93604) and not offer(id),"ready for turn-in still locks the follow-up")
done[93604]=true;C_QuestLog.GetInfo=get
event("QUEST_TURNED_IN",93604);flush()
check(offer(id) and Q:IsVisibleQuest(id,2652,"available"),"turned-in predecessor unlocks the actual offer")
C_QuestLog.GetQuestsOnMap=nil;Q:Refresh()
check(offer(id),"a verified chain also works without native map-start data")
C_QuestLog.IsQuestDisabledForSession=function()return true end;Q:Refresh()
check(not offer(id),"session-blocked quest is not an offer")
C_QuestLog.IsQuestDisabledForSession=function()return false end
C_QuestLog.GetInfo=function(i)if i==1 then return {questID=id,title="Not on Squealing Terms",level=45} end;return get(i)end
done[93604]=false
event("QUEST_ACCEPTED",1,id);flush()
check(Q:Get(id) and not offer(id),"accepted quest stays in the log even with missing prereq data")
done[93604]=true;done[id]=true;C_QuestLog.GetInfo=get
event("QUEST_TURNED_IN",id);flush()
check(not offer(id),"completed chain step is not offered twice")
local previous={ [96010]=92914,[96018]=96010,[93016]=96018,[93394]=93016,[93341]=93394,
    [93594]=93341,[93601]=93404,[93450]=93394,[93546]=93450 }
for target,required in pairs(previous)do
    done={};Q:Refresh()
    check(not offer(target),"locked chain "..target)
    done[required]=true;Q:Refresh()
    check(offer(target),"unlocked chain "..target)
end

s.mapID,s.playerLevel=1434,45
PC.db.showSources,PC.db.showMinimapPins=true,true
local limit=75
local skill=60
C_SkillInfo={GetSkillLineInfoByID=function(id)
    if id==356 then return {skillID=id,name="Fishing",rank=skill,maxRank=limit} end
end}
local function update(value,cap)
    skill,limit=value,cap;event("SKILL_LINES_CHANGED");flush()
end
local function marker(npc)
    for _,row in ipairs(S:GetEntries(1434))do if row.npcID==npc then return row end end
end
local function mini(npc)
    PC.Minimap:RefreshCandidates(1434)
    for _,cell in pairs(PC.Minimap.buckets)do for _,row in ipairs(cell)do if row.npcID==npc then return row end end end
end
local teach={name="Fishing",professionID=356,serviceType="available",spellID=7731}
S.store.records["trainer:2834:1434"]={kind="trainer",id="trainer:2834:1434",mapID=1434,npcID=2834,x=.274,y=.770,
    label="Myizz Luckycatch",professionTrainer=true,confirmedRelevant=true,offers={rank=teach}}
update(60,75)
check(R:IsRankNeeded("rank:356:2") and marker(2834) and mini(2834),"Journeyman is still useful")
check(not marker(2626) and not mini(2626),"book only suggested from its actual skill requirement")
update(60,150)
check(not marker(2834) and not mini(2834),"the same skill with a learned rank hides Myizz")
update(124,150);check(not marker(2626),"124 is below the book threshold")
update(125,150);check(marker(2626) and mini(2626),"Expert book is useful")
local book={name="Fishing book",itemID=16083,professionID=356}
S.store.records["vendor:2626:1434"]={kind="vendor",id="vendor:2626:1434",mapID=1434,npcID=2626,
    x=.2742,y=.7716,label="Old Man Heming",offers={book=book}}
update(125,225)
check(P:GetKnown(7732)==true,"native skill cap proves the learned book without recipe-window data")
for _,mode in ipairs({"all","missing"})do
    PC.db.recipeDisplayMode=mode
    check(not marker(2626) and not mini(2626),"learned rank book hidden in both modes")
    check(not marker(2834),"lower rank trainer stays hidden")
end
teach.spellID=nil;PC.db.recipeDisplayMode="all"
check(not marker(2834),"an old visit with no spell ID cannot resurrect a trainer")
P.skillCaps[356]=nil;P.own[356]=150
check(R:IsRankNeeded("rank:356:3"),"reaching the previous limit alone cannot prove the next rank")
P.own[356]=151;check(not marker(2626),"strictly exceeding the previous limit proves the rank")
for _,prof in pairs(R.data.professions)do
    for _,rank in ipairs(prof.ranks)do
        P.own[prof.id]=1;P.skillCaps[prof.id]=rank.cap
        check(not R:IsRankNeeded(rank.id))
        if rank.spellID then check(not R:CanMarkSpell(rank.spellID))end
    end
end
check(not PC.UI.frame and #s.errors==0 and s.calls==0,"no UI, tracking change or callback error")
print("Character-specific world map and minimap: "..checks.." assertions passed")
