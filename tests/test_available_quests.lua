-- Availability uses actual starter records, public completion state and the
-- viewed zone. Rendering never accepts or navigates a quest.
local checks = 0
local function check(value, message) checks=checks+1; assert(value, message) end
local SECRET = {}
local s = {map=37,level=20,completed={},combat=false,inside=false,navigated=0,sets=0,events={},callbacks={}}
local PC = {db={questCurrentZoneOnly=false},char={},Util={},Data={Quests={}}}
assert(loadfile("tests/core_fixture.lua"))(PC)
function PC.Util.IsPublic(v) return v~=SECRET end
function PC.Util.IsNumber(v) return v~=SECRET and type(v)=="number" and v==v and math.abs(v)<math.huge end
function PC:RegisterModule(_,module) self.Quests=module end
function PC:RegisterEvent(event,fn) s.events[event]=fn end
function PC:RegisterCallback(topic,fn) s.callbacks[topic]=fn end
function PC:Fire() end
function PC:IsCombat() return s.combat end
GetLocale=function() return "enUS" end
UnitLevel=function() return s.level end
UnitClass=function() return "Druid","DRUID",11 end
UnitRace=function() return "Tauren","Tauren",6 end
GetQuestGreenRange=function() return 5 end
IsInInstance=function() return s.inside end
C_Map={GetBestMapForUnit=function() return s.map end}
Enum={MinimapTrackingFilter={TrivialQuests=7}}
C_Minimap={IsFilteredOut=function(filter) check(filter==7,"read the native trivial-quest filter");return not s.lowLevel end}
C_QuestLog={
 GetNumQuestLogEntries=function() return 0 end,
 GetInfo=function() end,
 IsQuestFlaggedCompleted=function(id) if s.completed[id]==nil then return false end;return s.completed[id] end,
}
C_SuperTrack={SetSuperTrackedQuestID=function() s.sets=s.sets+1 end}
C_Timer=nil
UnitGUID,UnitName,hooksecurefunc=nil,nil,nil
PC.Waypoints={NavigatePoint=function(_,map,x,y,label,meta)
 s.navigated=s.navigated+1;s.last={map=map,x=x,y=y,meta=meta};return true
end}
local function quest(id,extra)
 local q={name="Quest "..id,level=20,minLevel=18,starts={{mapID=37,x=.2,y=.3,npcID=500}},coverage="observed"}
 for k,v in pairs(extra or {}) do q[k]=v end
 PC.Data.Quests[id]=q
end
quest(1,{startItems={600}})
quest(23,{startItems={601},starts={}})
quest(15,{coverage="reference"})
quest(2,{minLevel=21})
quest(3,{requiredClasses=1})
quest(4,{requiredRaces=1})
quest(5,{requiredClasses=1024,requiredRaces=32})
quest(6,{hidden="retired"})
quest(7,{preQuestSingle={90}})
quest(8,{preQuestGroup={90,91}})
quest(9,{exclusiveTo={92}})
quest(10,{level=10,minLevel=1})
quest(11,{minLevel=nil})
PC.Data.Quests[11].minLevel=nil
quest(12,{starts={{mapID=47,x=.5,y=.6}}})
quest(13,{requiredSkill={skill=171,value=100}})
quest(14,{requiredMinRep={faction=1,value=3000}})
s.completed[9]=true
s.completed[90]=true
s.completed[91]=false
assert(loadfile("PahnsCodex/Quests/Quests.lua"))("PahnsCodex",PC)
PC.Quests:Initialize()
local list=PC.Quests:ListAvailable()
check(PC.Quests:GetAvailable(15)==nil,"unconfirmed reference giver is excluded")
check(not PC.Quests:GetAvailable(23),"item link alone does not offer a quest")
check(PC.Quests:GetAvailable(1),"alternative item retains an eligible giver")
check(#list==3,"only level-appropriate, eligible current-zone starters: 1,5,7")
check(list[1].id==1 and list[2].id==5 and list[3].id==7,"deterministic eligible quest list")
check(#PC.Quests:GetEntries(37)==3,"current-zone map includes available markers")
check(#PC.Quests:GetEntries(47)==1 and PC.Quests:GetEntries(47)[1].questID==12,"browsing another zone shows that zone's eligible giver")
check(PC.Quests:GetEntries(37)[1].stage=="available","available stage differs from objective and turn-in")
check(s.navigated==0 and s.sets==0,"rendering starts neither navigation nor native tracking")
s.lowLevel=true
check(PC.Quests:GetAvailable(10)~=nil,"native low-level filter includes trivial available quests immediately")
s.lowLevel=false
check(PC.Quests:GetAvailable(10)==nil,"native filter off hides trivial available quests again")
check(PC.db.showLowLevelQuests==nil,"no duplicate addon low-level filter is created")
check(PC.Quests:Select(1),"available quest can be inspected")
check(PC.Quests:GetActive().id==1,"local inspection selects the available quest")
check(s.sets==0,"inspection never supertracks an unaccepted quest")
check(not PC.Quests:Track(1),"cannot add unaccepted quest to quest watch")
check(PC.Quests:Navigate(1),"deliberate click can navigate to the recorded giver")
check(s.last.map==37 and s.last.x==.2 and s.last.y==.3,"navigation uses exact existing starter coordinates")
check(s.last.meta.stage=="available" and s.last.meta.questID==1,"starter navigation retains its own stage and quest")
check(s.sets==0,"starter navigation never invents native quest tracking")
local point=PC.Quests:GetDestinations(1)[1]
point.x=.9
check(not PC.Quests:Navigate(1,point),"tampered or stale giver position rejected")
check(s.navigated==1,"rejected coordinate creates no waypoint")
s.map=47
check(#PC.Quests:ListAvailable()==1 and PC.Quests:ListAvailable()[1].id==12,"zone transition changes available quests")
check(#PC.Quests:GetEntries(37)==3,"viewed-zone starters remain available after the player changes zones")
s.map=37;s.completed[91]=true;PC.Quests:Refresh()
check(PC.Quests:GetAvailable(8)~=nil,"all prerequisite quests must be completed")
s.completed[92]=true;PC.Quests:Refresh()
check(PC.Quests:GetAvailable(9)==nil,"exclusive or previously completed quest omitted")
C_SkillInfo={GetSkillLineInfoByID=function() return {skillID=171,rank=100} end};PC.Quests:Refresh()
check(PC.Quests:GetAvailable(13)~=nil,"known profession threshold can be met")
PC.db.showAvailableQuests=false
check(#PC.Quests:ListAvailable()==0,"available-quest switch takes immediate effect")
PC.db.showAvailableQuests=true;s.level=SECRET
check(#PC.Quests:ListAvailable()==0,"unreadable player level produces no assumed eligibility")
s.level=20;s.map=SECRET
check(#PC.Quests:ListAvailable()==0,"unreadable current zone is not inferred from the viewed map")
s.map=37;s.combat=true
check(#PC.Quests:ListAvailable()==0,"no availability reads in combat")
s.combat=false;s.inside=true
check(#PC.Quests:ListAvailable()==0,"no outdoor questgiver assumptions in an instance")
s.inside=false;s.completed[1]=SECRET;PC.Quests:Refresh()
check(PC.Quests:GetAvailable(1)==nil,"unknown completion state is not treated as incomplete")
check(type(s.events.PLAYER_LEVEL_UP)=="function","level updates invalidate cached availability")
check(type(s.events.QUEST_TURNED_IN)=="function","quest completion updates invalidate eligibility")
-- Alternative prerequisites, viewed-zone layers and native public offers.
s.completed[1]=false;s.completed[90]=true;s.completed[91]=false
quest(16,{preQuestSingle={90,91}})
PC.Quests.starterCatalog=nil;PC.Quests:Refresh()
check(PC.Quests:GetAvailable(16)~=nil,"one completed alternative prerequisite is sufficient")
check(PC.Quests:GetAvailable(8)==nil,"an incomplete AND group is still blocked")
C_QuestLog.IsQuestTrivial=function()return nil end;PC.Quests:Refresh()
check(PC.Quests:GetAvailable(16)~=nil,"an absent trivial-state response falls back to native green range")
PC.db.showQuests=false
check(#PC.Quests:GetEntries(37)>0,"available questgivers have their own map switch")
PC.db.showAvailableQuests=false
check(#PC.Quests:GetEntries(37)==0,"both switches off leave no own quest pins")
PC.db.showAvailableQuests=true
local offerID=900
C_QuestLog.GetQuestsOnMap=function(map)
 return {{questID=offerID,x=.25,y=.35,isQuestStart=true},
     {questID=offerID,x=.25,y=.35,isQuestStart=true},
     {questID=901,mapID=47,x=.3,y=.4,isQuestStart=true},
     {questID=902,mapID=map,x=SECRET,y=.4,isQuestStart=true}}
end
C_QuestLog.GetTitleForQuestID=function(id)return "Native offer "..id end
local offers=PC.Quests:ListAvailable(37);local count=0
for _,q in ipairs(offers)do if q.id==900 then count=count+1;check(q.title=="Native offer 900","native offer keeps its exact public identity") end end
check(count==1,"native giver missing from bundled metadata is displayed once")
check(PC.Quests:GetAvailable(900)~=nil,"viewed-map native offer is selectable outside the player's zone")
offerID=903;PC.Quests:RefreshNativeMapPoints()
check(PC.Quests:GetAvailable(900)==nil and PC.Quests:GetAvailable(903)~=nil,"POI changes invalidate old native offers")
check(s.navigated==1 and s.sets==0,"passive native offer changes never navigate or track")
quest(17,{requiredRaceIDs={95},requiredFaction="Alliance"})
UnitRace=function()return "Skyborne","Skyborne",95 end
UnitFactionGroup=function()return "Alliance"end
PC.Quests.starterCatalog=nil;PC.Quests:Refresh()
check(PC.Quests:GetAvailable(17)~=nil,"race IDs above the exact numeric bitmask range use a literal race list")
UnitRace=function()return "Skyborne","Skyborne",SECRET end
PC.Quests:Refresh()
check(PC.Quests:GetAvailable(17)==nil,"a restricted race cannot qualify for a race-specific quest")
UnitRace=function()return "Skyborne","Skyborne",95 end
UnitFactionGroup=function()return "Horde"end;PC.Quests:Refresh()
check(PC.Quests:GetAvailable(17)==nil,"published faction restriction cannot be bypassed by a race match")
UnitFactionGroup=function()return "Alliance"end;UnitRace=function()return "Tauren","Tauren",6 end;PC.Quests:Refresh()
check(PC.Quests:GetAvailable(17)==nil,"a race-specific class quest is not offered to another race")
s.map=37;PC.Quests.explicitQuestID=nil;PC.Quests:ListAvailable(47)
check(PC.Quests:Select(12),"a remote-zone giver can be inspected")
local remoteFound=false
for _,q in ipairs(PC.Quests:ListForDisplay())do if q.id==12 then remoteFound=true end end
check(remoteFound,"quest-details fallback retains the selected remote giver instead of switching zones")
quest(18,{coverage="text-only",startItems={602},starts={}})
quest(19,{coverage="observed",source="LibQuestDB"})
quest(20,{breadcrumbForQuestId=90})
PC.Quests.starterCatalog=nil;PC.Quests:Refresh();PC.Quests:ListAvailable(37)
check(not PC.Quests:GetAvailable(18) and not PC.Quests:GetAvailable(19),"text and captured objectives alone cannot confirm an unlock")
check(not PC.Quests:GetAvailable(20),"breadcrumb is obsolete once its target has been handed in")
local function line(id)
 return {questID=id,startMapID=37,isQuestStart=true,isHidden=false,inProgress=false,x=.2,y=.3}
end
local lines={line(18),line(19),line(8),line(21),line(3),line(2),line(22)}
lines[2].isHidden=true;lines[4].startMapID=47;lines[7].inProgress=true
C_QuestLine={GetAvailableQuestLines=function()return lines end}
s.events.QUESTLINE_UPDATE();PC.Quests:ListAvailable(37)
check(PC.Quests:GetAvailable(18).destinations[1].nativeMethod=="GetAvailableQuestLines","a client-confirmed start can fill a catalogue gap")
for _,id in ipairs({19,8,21,3,2,22}) do check(not PC.Quests:GetAvailable(id),"a hidden or locked quest cannot leak through the map-line path") end
lines[1].isHidden=SECRET;s.events.QUESTLINE_UPDATE()
check(not PC.Quests:GetAvailable(18),"a private flag is no evidence of availability")
print(string.format("available quests: %d assertions passed",checks))
