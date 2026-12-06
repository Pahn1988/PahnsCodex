-- Real Grom'gol cooking and Booty Bay fishing offers, both map renderers.
local f=assert(io.open("tests/test_integration.lua"))
local src=f:read("*a");f:close()
local setup=assert(loadstring(src:sub(1,assert(src:find("\ndo\n",1,true))-1).."\nreturn setup"))()
local checks=0
local function check(v,m)checks=checks+1;assert(v,m)end
local PC,s,event,flush=setup(nil,{id=11,token="DRUID"})
local p,S,F=PC.Professions,PC.Sources,PC.MapFilters
p.faction="Horde"
s.mapID,s.playerLevel=1434,45
s.mapPosition={mapID=1434,x=.314,y=.28}
PC.db.showSources,PC.db.showMinimapPins=true,true
local skill,cap=55,75
C_SkillInfo.GetSkillLineInfoByID=function(id)
    if id==185 then return {skillID=id,name="Cooking",rank=skill,maxRank=cap} end
    if id==356 then return {skillID=id,name="Fishing",rank=60,maxRank=75} end
    if id==171 then return {skillID=id,rank=0} end
end
local function update(v,c)
    skill,cap=v,c;event("SKILL_LINES_CHANGED");flush()
end
update(skill,cap)
OpenWorldMap(1434)
local native=CreateFrame("Frame","WorldMapFrame",UIParent)
native.ScrollContainer=CreateFrame("Frame",nil,native)
function native:GetMapID()return 1434 end
native:Show();F:TryAttach();F:Open();F:SetTab("professions")
PC.Map:RefreshPins();flush()
local function want(npc,expected)
    local world,mini=0,0
    for _,r in ipairs(s.mapCanvas.acquisitions)do
        for _,pin in ipairs(r.members or {r})do
            if pin.npcID==npc then world=world+1 end
        end
    end
    for _,bucket in pairs(PC.Minimap.buckets)do
        for _,pin in ipairs(bucket)do if pin.npcID==npc then mini=mini+1 end end
    end
    check(world==expected,"world map for "..npc.." expected "..expected.." got "..world)
    check(mini==expected,"minimap for "..npc.." expected "..expected.." got "..mini)
end
local function click(key,show)
    local b=assert(F.checks[key])
    b:SetChecked(show);b.scripts.OnClick(b);flush()
    check(p:MapFilter(key)==show and b:GetChecked()==show,"preference survives the click")
end
check(F.checks[185].Label:GetText()=="Cooking" and F.checks[356].Label:GetText()=="Fishing")
check(not F.checks[171] and not F.checks[333],"only learned professions")
check(not p:SetMapFilter(333,false),"reject unowned profession")
check(p:MapFilter(185) and not p:MapFilter("vendorSkill"),"existing visibility preserved")
want(1382,1);want(1149,1);want(2834,1)
local stale
for _,bucket in pairs(PC.Minimap.buckets)do
    for _,pin in ipairs(bucket)do if pin.npcID==1382 then stale=pin end end
end
check(stale.rankID=="rank:185:2","the second cooking rank is confirmed")
click(185,false);want(1382,0);want(1149,0);want(2834,1)
click(356,false);want(2834,0);check(PC.db.showFishing,"zone fishing levels are still shown")
click(185,true);want(1382,1);want(2834,0)
-- The client has a higher limit, but its skill event has not arrived yet.
skill,cap=214,225
s.trainerNPCID=1382
Enum={TrainerType={Tradeskills=2}}
C_Trainer={GetTrainerType=function()return 2 end}
GetNumTrainerServices=function()return 1 end
GetTrainerServiceInfo=function()return "Journeyman Cook","used",1,10,"" end
GetTrainerServiceSkillLine=function()return "Cooking" end
GetTrainerServiceSkillReq=function()return "Cooking",50 end
event("TRAINER_SHOW");flush()
check(p.own[185]==214 and p:GetSkillCap(185)==225,"opening the trainer refreshes the current rank")
want(1382,0);want(1149,1)
event("TRAINER_CLOSED");flush()
want(1382,0);want(1149,1)
PC.Minimap:Click(stale)
check(s.calls==0,"a stale learned rank cannot start navigation")
local recipe=p.data.recipes[15915]
check(recipe.itemID==16111 and recipe.requiredSkill==225)
click("trainerSkill",true);want(1149,1)
click("vendorSkill",true);want(1149,0)
-- A recorded visit must not reinstate a filtered catalog marker.
S.store.records["vendor:1149:1434"]={kind="vendor",id="vendor:1149:1434",npcID=1149,mapID=1434,
    label="Uthok",x=.3155,y=.2795,offers={crab={name="Spiced Chili Crab",itemID=16111,professionID=185}}}
PC:Fire("SOURCES_CHANGED");flush();want(1149,0)
check(p:MatchesRecipe(recipe) and #p:GetRecipeSources(15915)>0,"future recipe and manual preview remain available")
update(224,225);want(1149,0)
update(225,225);want(1149,1)
click(185,false);want(1149,0)
click(185,true);want(1149,1)
event("NEW_RECIPE_LEARNED",15915);flush();want(1149,0)
local mixed={kind="trainer",professionTrainer=true,npcID=123,mapID=1434,offers={
    a={name="Cook",requiredRank=275,serviceType="unavailable",professionID=185},
    b={name="Fish",requiredRank=50,serviceType="available",professionID=356}}}
S.trainerOpen,S.currentTrainerID,S.liveTrainerRecord=true,123,mixed
check(#S:RelevantOffers(mixed,true)==0,"both offers filtered")
click(356,true)
check(#S:RelevantOffers(mixed,true)==1 and S:RelevantOffers(mixed,true)[1].name=="Fish","one usable offer keeps a mixed teacher visible")
click("trainerSkill",false)
check(#S:RelevantOffers(mixed,true)==2,"independent trainer skill preference")
check(p:CanMarkOffer("vendor",185,{professionID=185}),"unknown skill alone does not hide a source")
check(not p:CanMarkOffer("vendor",185,{professionID=185,requiredLevel=46}),"known level shortfall")
click(356,false)
s.combat=true
check(not p:SetMapFilter(356,true) and not F:SetOption("vendorSkill",false),"combat cannot change these preferences")
s.combat=false
local character=PC.char
PC.char={}
check(p:MapFilter(356) and not p:MapFilter("vendorSkill"),"another character starts with their own defaults")
PC.char=character
check(not p:MapFilter(356) and p:MapFilter("vendorSkill"),"original character retains their choices")
check(not PC.UI.frame and #s.errors==0 and s.calls==0,"no popup, navigation writes or callback errors")
print("Profession map filters: "..checks.." assertions passed")
