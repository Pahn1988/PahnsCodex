local assertions=0
local function check(value,message) assertions=assertions+1;if not value then error(message or "assertion failed",2) end end
local function eq(a,b,message) check(a==b,(message or "mismatch")..": "..tostring(a).." / "..tostring(b)) end
local SECRET={}
local function setup(saved,settings)
    local state={combat=false,inside=false,own=true,linked=false,current=171,rank=50,level=15,recipeInfo={},positive={},fires=0,nativeCalls=0}
    local events,callbacks={},{}
    GetLocale=function() return "deDE" end
    UnitClass=function() state.nativeCalls=state.nativeCalls+1;return "Magier","MAGE",8 end
    UnitRace=function() return "Mensch","Human",1 end
    UnitLevel=function() return state.level end
    UnitFactionGroup=function() return "Alliance" end
    C_SkillInfo={GetSkillLineInfoByID=function(id) state.nativeCalls=state.nativeCalls+1;if id==171 then return {skillID=id,rank=state.own and state.rank or 0,name="Alchemie"} end end}
    GetProfessions,GetProfessionInfo=nil,nil
    C_Spell=nil
    GetNumTradeSkills,GetTradeSkillInfo,GetTradeSkillRecipeLink,GetTradeSkillLine=nil,nil,nil,nil
    C_SpellBook={IsSpellKnown=function(id) state.nativeCalls=state.nativeCalls+1;return state.positive[id] or false end}
    Enum={SpellBookSpellBank={Player=0}}
    C_TradeSkillUI={GetBaseProfessionInfo=function() return {professionID=state.current,skillLevel=state.rank,professionName="Alchemie"} end,
        IsTradeSkillLinked=function() return state.linked end,IsTradeSkillGuild=function() return false end,
        IsNPCCrafting=function() return false end,
        GetRecipeInfo=function(id) return state.recipeInfo[id] end,
        SetShowLearned=function() error("must not change filters") end,SetShowUnlearned=function() error("must not change filters") end}
    C_CurrencyInfo={GetCurrencyInfo=function() return {name="Favor"} end}
    C_Item={GetItemNameByID=function() return "Material" end}
    local PC={db=settings or {},char=saved or {},Util={},Data={Quests={[55]={ends={{mapID=14,x=.4,y=.5}},starts={}}}},ProfessionData={recipes={
        [1]={id=1,professionID=171,professionIDs={171},names={enUS="Healing",deDE="Heilung"},itemID=10,requiredSkill=50,sources={{kind="vendor",sourceID=100,confirmed=true,cost={{g=500},{c=3402,n=5}}}}},
        [2]={id=2,professionID=171,names={enUS="Mana"},borrowed={requiredSkill="Vanilla"},requiredSkill=75,sources={{kind="trainer",sourceID=101,borrowed="Vanilla"},{kind="quest",sourceID=55,borrowed="Vanilla"}}},
        [3]={id=3,professionID=197,names={enUS="Shirt"},sources={{kind="vendor",sourceID=100,confirmed=true}}},
        [4]={id=4,professionID=171,names={enUS="Other"},sources={{kind="vendor",sourceID=102,confirmed=true}}}},
        sources={["npc:100"]={name="Mia",faction="Alliance",approximate=true,locations={{mapID=12,x=.2,y=.3},{mapID=13,x=.4,y=.5}}},
            ["npc:101"]={name="Teacher",locations={{mapID=12,x=.3,y=.4}}},["npc:102"]={name="Hostile",faction="Horde",locations={{mapID=12,x=.1,y=.1}}}},
        classTrainers={[201]={classID=8,name="Mage",faction="Alliance",locations={{mapID=12,x=.1,y=.2}}},[202]={classID=1,name="Warrior",locations={{mapID=12,x=.2,y=.3}}},[203]={classID=8,name="Enemy",faction="Horde",locations={{mapID=12,x=.2,y=.3}}}}}}
    assert(loadfile("tests/core_fixture.lua"))(PC)
    PC.Util.IsPublic=function(v) return v~=SECRET end
    PC.Util.IsNumber=function(v) return v~=SECRET and type(v)=="number" and v==v and math.abs(v)~=math.huge end
    PC.Util.IsInteger=function(v) return PC.Util.IsNumber(v) and v%1==0 end
    PC.Util.CleanLabel=function(v,fallback) return v~=SECRET and type(v)=="string" and v or fallback or "" end
    function PC:IsCombat() return state.combat end
    function PC:IsInInstance() return state.inside end
    function PC:RegisterModule(name,module) self[name]=module end
    function PC:RegisterEvent(name,fn) events[name]=fn end
    function PC:RegisterCallback(name,fn) callbacks[name]=fn end
    function PC:Fire(name) state.fires=state.fires+1;if callbacks[name] then callbacks[name]() end end
    assert(loadfile("PahnsCodex/Professions/Professions.lua"))("PahnsCodex",PC)
    PC.Professions:Initialize()
    return PC,state,events,callbacks
end
do
    local PC,state,events,callbacks=setup()
    local p=PC.Professions
    local a,b,c=p.data.recipes[1],p.data.recipes[2],p.data.recipes[4]
    state.recipeInfo[1]={recipeID=1,learned=false};state.recipeInfo[2]={recipeID=2,learned=false}
    events.TRADE_SKILL_SHOW()
    eq(p:GetSkillReady(a),true,"exact skill boundary is ready")
    eq(p:GetSkillReady(b),nil,"a borrowed requirement cannot establish current readiness")
    eq(p:GetSkillReady(c),nil,"absent requirement remains unknown")
    check(p:MatchesRecipe(a) and p:MatchesRecipe(b),"missing mode retains confirmed missing recipes above the skill rank")
    check(p:MatchesRecipe(c),"unknown learned state remains visible")
    PC.db.recipeDisplayMode="skill"
    check(p:MatchesRecipe(a),"skill mode retains confirmed missing skill-ready recipe")
    check(p:MatchesRecipe(b) and p:MatchesRecipe(c),"old skill mode cannot hide recipes by unknown requirements")
    a.requiredLevel=16
    eq(p:GetSkillReady(a),false,"documented character level is also required")
    state.level=16;eq(p:GetSkillReady(a),true,"exact character-level boundary")
    state.level=SECRET;eq(p:GetSkillReady(a),nil,"secret character level is not readiness")
    state.level=16;a.requiredLevel=SECRET;eq(p:GetSkillReady(a),nil,"secret required level is not inspected")
    a.requiredLevel=nil
    state.rank=49;p:RefreshProfessions();eq(p:GetSkillReady(a),false,"skill changes update readiness")
    state.rank=50;p:RefreshProfessions();eq(p:GetSkillReady(a),true,"new rank restores readiness")
    local row
    for _,value in ipairs(p:List()) do if value.id==1 then row=value end end
    eq(row.skillReady,true,"catalog exposes independent readiness")
    eq(row.learnable,nil,"matching skill does not claim purchasability or trainability")
    check(row.details[1]:find("other conditions",1,true),"readiness includes an additional-conditions explanation")
    p:SetKnown(1,true,171)
    check(not p:MatchesRecipe(row),"a stale UI missing row cannot override current positive knowledge")
    PC.db.recipeDisplayMode="all"
    check(p:MatchesRecipe(a) and p:MatchesRecipe(c),"all mode includes known and unknown own recipes")
    check(not p:MatchesRecipe(p.data.recipes[3]),"all mode excludes another profession")
    check(not p:SetKnown(3,true,171),"one profession cannot mark another profession's recipe known")
    check(not p:MatchesRecipe({professionID=SECRET,known=false,requiredSkill=1}),"secret profession identity rejected")
    p.own[197]=80
    eq(p:GetSkillReady({professionIDs={171,197},requiredSkill=75}),true,"either documented owning profession can meet a shared recipe's skill")
    local reads=state.nativeCalls
    callbacks.SETTINGS_CHANGED("recipeDisplayMode")
    eq(state.nativeCalls,reads,"display-mode refresh does not scan native recipe knowledge")
    PC.db.enableProfessions=false
    check(not p:MatchesRecipe(a),"profession setting hides recipe relevance")
    eq(p:GetSkillReady(a),nil,"profession setting suppresses readiness")
    eq(#p:ListTrainers(),0,"profession setting suppresses reference trainer roles")
    eq(state.nativeCalls,reads,"disabled filter queries do not call native APIs")
end
do
    local PC,state=setup()
    local p=PC.Professions
    for _,row in ipairs(p:GetEntries(12)) do check(row.npcID~=201,"unvisited trainer role is excluded") end
    eq(#p:GetNPCOffers(201),0,"a role reference cannot claim an actual offer")
    PC.db.includeReferenceSources=true
    for _,row in ipairs(p:ListTrainers()) do check(row.npcID~=201,"old preferences cannot restore uncertain trainers") end
end
do
    local PC,state=setup()
    local p=PC.Professions
    GetProfessions=function() return 1,nil,3 end
    GetProfessionInfo=function(index)
        if index==1 then return "Alchemie",136240,50,nil,nil,nil,171 end
        return "Schneiderei",SECRET,80,nil,nil,nil,197
    end
    p:RefreshProfessions()
    eq(p.professionIcons[171],136240,"public native profession icon cached with character metadata")
    eq(p.professionIcons[197],nil,"secret native profession texture is not retained")
    PC.db.recipeDisplayMode="all"
    p:SetKnown(1,false,171);p:SetKnown(3,false,197)
    local rows=p:GetEntries(12)
    local vendor
    for _,entry in ipairs(rows) do if entry.npcID==100 then vendor=entry end end
    check(vendor,"mixed-profession vendor emitted")
    eq(#vendor.professionIDs,2,"vendor retains both own profession identities")
    eq(vendor.professionID,nil,"mixed vendor has no falsely singular profession")
    eq(vendor.professionIDs[1],171,"mixed professions have stable order")
    eq(vendor.professionIDs[2],197,"second profession retained")
    eq(vendor.serviceType,"recipe-vendor","recipe purchase differs from teaching")
    eq(#p:GetRecipeSources(2),0,"historical teacher does not become a confirmed service")
end
do
    local PC,state=setup()
    local p=PC.Professions
    IsInInstance=function() return state.inside,"none" end
    assert(loadfile("PahnsCodex/Professions/Sources.lua"))("PahnsCodex",PC)
    local s=PC.Sources
    s.store={knownRecipes={},records={}};s.professions=p.own;s.professionNames={Alchemie=171}
    local vendor={npcID=100,kind="vendor",mapID=12,x=.2,y=.3,id="vendor:100:12",label="Mia",offers={
        exact={itemID=10,name="Known teaching item",professionID=171},
        unknown={itemID=999,name="Uncataloged recipe",professionID=171},
        wrong={itemID=10,name="Wrong profession",professionID=197},
        product={itemID=888,name="Crafted product is not a teaching link",professionID=171}}}
    p.data.recipes[1].craftedItemID=888
    p:SetKnown(1,false,171)
    eq(#s:RelevantOffers(vendor),1,"missing observed vendor filter joins exact teaching item identity")
    PC.db.recipeDisplayMode="skill"
    eq(#s:RelevantOffers(vendor),1,"observed and catalog skill modes agree")
    state.rank=49;p:RefreshProfessions();s.professions=p.own
    eq(#s:RelevantOffers(vendor),1,"a skill boundary does not hide an observed unlearned recipe")
    state.rank=50;p:RefreshProfessions();s.professions=p.own
    s.store.knownRecipes[888]=true;p:ScanObservedKnowledge()
    eq(p:GetKnown(1),false,"crafted product knowledge is not recipe teaching-item evidence")
    s.store.knownRecipes[10]=true
    eq(#s:RelevantOffers(vendor),0,"positive teaching-item knowledge prevents false missing source")
    PC.db.recipeDisplayMode="all"
    eq(#s:RelevantOffers(vendor),3,"all keeps own known and unknown references, never another profession")
    p:SetKnown(1,true,171)
    eq(#p:GetNPCOffers(100),0,"all mode never changes known recipes into NPC missing badges")
    PC.db.recipeDisplayMode="missing"
    s.store.knownRecipes={};p.store.knowledge[1]=nil
    eq(#s:RelevantOffers(vendor),1,"unknown personal knowledge does not hide a positively observed recipe")
    local offer={spellID=1,name="A recipe service",professionID=171,requiredRank=75,requiredLevel=10,serviceType="available"}
    local trainer={npcID=100,kind="trainer",professionTrainer=true,offers={service=offer}}
    s.trainerOpen=true;s.currentTrainerID=100;s.liveTrainerRecord={npcID=100,offers={service=offer}}
    eq(#s:RelevantOffers(trainer),1,"exact currently visible unused native service proves missing at this trainer")
    PC.db.recipeDisplayMode="skill"
    eq(#s:RelevantOffers(trainer),1,"higher training requirements do not hide an unlearned recipe")
    offer.requiredRank=50
    eq(#s:RelevantOffers(trainer),1,"current exact trainer skill boundary")
    s.liveTrainerRecord.kind="trainer"
    eq(#s:GetLiveTrainerOffers(100),1,"actual visible unused service remains a live native offer")
    eq(s:GetLiveTrainerOffers(100)[1].learnable,true,"native available state remains separate from skill readiness")
    PC.db.recipeDisplayMode="all";offer.serviceType="used"
    eq(#s:RelevantOffers(trainer),1,"all may show a known professional trainer offer")
    s.liveTrainerRecord.kind="trainer"
    eq(#s:GetLiveTrainerOffers(100),0,"all never exposes used native services as missing badges")
    s.trainerOpen=false;PC.db.recipeDisplayMode="missing"
    eq(#s:RelevantOffers(trainer),1,"a real trainer recipe is retained without claiming current learnability")
    trainer.professionTrainer=false;trainer.confirmedRelevant=true;offer.serviceType="available"
    eq(#s:RelevantOffers(trainer),1,"an identified unlearned recipe remains on a mixed trainer")
end

do
    local PC,state,events=setup()
    local p=PC.Professions
    eq(#p:List(),3,"all native-client recipes remain listed before knowledge comparison")
    eq(p:GetKnown(1),nil,"no missing inference at startup")
    eq(#p:GetEntries(),2,"confirmed vendor positions remain usable before personal knowledge comparison")
    state.recipeInfo[1]={recipeID=1,learned=false};state.recipeInfo[2]={recipeID=2,learned=true}
    events.TRADE_SKILL_SHOW()
    eq(p:GetKnown(1),false,"direct native unlearned evidence")
    eq(p:GetKnown(2),true,"direct native learned evidence")
    eq(p:GetKnown(4),nil,"absent recipe remains unknown")
    eq(#p:GetEntries(12),1,"only the confirmed missing vendor has a marker")
    eq(#p:GetEntries(),2,"both confirmed vendor observations retain their actual map positions")
    eq(#p:GetNPCOffers(100),1,"missing own vendor offer")
    eq(p:GetNPCOffers(100)[1].learnable,nil,"skill rank does not claim learnable")
    eq(p:GetNPCOffers(100)[1].name,"Healing","catalog recipe names remain English on a German client")
    local source=p:GetRecipeSources(1)[1]
    eq(source.approximate,true,"captured nearby location labeled")
    check(source.details[2]:find("5 × Favor",1,true),"captured price displayed")
    eq(#p:GetRecipeSources(2),0,"borrowed trainer and quest sources are excluded")
    eq(#p:GetRecipeSources(4),0,"opposite faction vendor excluded")
    eq(#p:ListTrainers(),0,"unvisited historical trainer is excluded")
    state.recipeInfo[1]={recipeID=1,learned=true};events.NEW_RECIPE_LEARNED("NEW_RECIPE_LEARNED",1)
    eq(#p:GetNPCOffers(100),0,"learned recipe badge removed")
end
do
    local PC,state,events=setup()
    state.recipeInfo[1]={recipeID=1,learned=false};state.linked=true;events.TRADE_SKILL_SHOW()
    eq(PC.Professions:GetKnown(1),nil,"linked window not character evidence")
    state.linked=SECRET;events.TRADE_SKILL_LIST_UPDATE()
    eq(PC.Professions:GetKnown(1),nil,"secret window identity rejected")
    state.linked=false;state.current=197;events.TRADE_SKILL_LIST_UPDATE()
    eq(PC.Professions:GetKnown(1),nil,"foreign profession response ignored")
    state.current=171;state.recipeInfo[1]={recipeID=9,learned=false};events.TRADE_SKILL_LIST_UPDATE()
    eq(PC.Professions:GetKnown(1),nil,"wrong recipe identity rejected")
    state.recipeInfo[1]={recipeID=1,learned=SECRET};events.TRADE_SKILL_LIST_UPDATE()
    eq(PC.Professions:GetKnown(1),nil,"secret learned status rejected")
end
do
    local PC,state,events=setup({professions={knowledge={[1]={known=false,professionID=171},[2]={known=true,professionID=171},[3]={known=true,professionID=197},[4]=SECRET}}})
    eq(PC.Professions:GetKnown(1),nil,"negative evidence not persisted between sessions")
    eq(PC.Professions:GetKnown(2),true,"positive evidence retained for own profession")
    eq(PC.Professions:GetKnown(3),true,"missing skill response preserves previous positive evidence until loss is explicit")
    state.positive[1]=true;events.SPELLS_CHANGED()
    eq(PC.Professions:GetKnown(1),true,"positive native spell knowledge used")
    state.own=false;events.SKILL_LINES_CHANGED()
    eq(PC.Professions:GetKnown(1),nil,"unlearning profession clears knowledge")
    eq(#PC.Professions:List(),0,"removed profession catalog filtered")
end
do
    local PC,state,events=setup()
    state.recipeInfo[1]={recipeID=1,learned=false};state.combat=true;events.TRADE_SKILL_SHOW()
    eq(PC.Professions:GetKnown(1),nil,"combat read deferred")
    state.combat=false;state.inside=true;events.PLAYER_REGEN_ENABLED()
    eq(PC.Professions:GetKnown(1),nil,"instance read deferred")
    state.inside=false;events.PLAYER_ENTERING_WORLD()
    eq(PC.Professions:GetKnown(1),false,"public outdoor read resumes")
    events.TRADE_SKILL_CLOSE();events.SPELLS_CHANGED()
    eq(PC.Professions:GetKnown(1),nil,"stale missing invalidated after learning event")
    PC.Sources={store={knownRecipes={[10]=true}}};PC.Professions:ScanObservedKnowledge()
    eq(PC.Professions:GetKnown(1),true,"observed teaching-item already-known evidence")
end
do
    local PC,state,events,callbacks=setup({professions={knowledge={[1]={known=true,professionID=171}}}},{enableProfessions=false})
    eq(state.nativeCalls,0,"disabled startup does not query character/professions/spellbook")
    events.TRADE_SKILL_SHOW();events.SKILL_LINES_CHANGED();events.SPELLS_CHANGED()
    eq(state.nativeCalls,0,"disabled events perform no native reads")
    eq(#PC.Professions:List(),0,"disabled recipe browser")
    eq(#PC.Professions:ListTraining(),0,"disabled training browser")
    eq(#PC.Professions:GetEntries(),0,"disabled pins")
    eq(PC.char.professions.knowledge[1].known,true,"toggle preserves positive evidence")
    PC.db.enableProfessions=true;callbacks.SETTINGS_CHANGED("enableProfessions")
    check(state.nativeCalls>0,"enabling resumes explicit read-only comparison")
    state.recipeInfo[1]={recipeID=1,learned=false};state.recipeInfo[2]={recipeID=2,learned=false};events.TRADE_SKILL_LIST_UPDATE()
    PC.db.includeReferenceSources=false;callbacks.SETTINGS_CHANGED("includeReferenceSources")
    eq(#PC.Professions:GetRecipeSources(2),0,"optional historical references hidden")
    eq(#PC.Professions:GetRecipeSources(1),2,"confirmed sources retained")
    eq(#PC.Professions:ListTrainers(),0,"historical class trainer refs hidden")
    PC.db.enableProfessions=false;local before=state.nativeCalls;events.TRADE_SKILL_LIST_UPDATE();PC.Professions:GetNPCOffers(100)
    eq(state.nativeCalls,before,"profession setting gates native profession reads")
end
do
    local PC,state,events,callbacks=setup()
    state.recipeInfo[1]={recipeID=1,learned=false};state.recipeInfo[2]={recipeID=2,learned=false}
    local recipe=PC.ProfessionData.recipes[1]
    recipe.sources[#recipe.sources+1]={kind="drop",sourceID=103,borrowed="Vanilla"}
    recipe.sources[#recipe.sources+1]={kind="container",sourceID=400,borrowed="Vanilla"}
    PC.ProfessionData.sources["npc:103"]={name="Mob",locations={{mapID=12,x=.6,y=.7}}}
    PC.ProfessionData.sources["item:400"]={name="",locations={}}
    events.TRADE_SKILL_SHOW()
    eq(#PC.Professions:GetRecipeSources(1),2,"only confirmed sources are listed")
    PC.db.showVendorSources=false;callbacks.SETTINGS_CHANGED("showVendorSources")
    eq(#PC.Professions:GetRecipeSources(1),0,"vendor filter leaves no unconfirmed alternatives")
    eq(#PC.Professions:GetNPCOffers(100),0,"vendor display filter applies to tooltip/badge offers")
    PC.db.showTrainerSources=false;PC.db.showQuestSources=false
    eq(#PC.Professions:GetRecipeSources(2),0,"trainer and quest references filtered independently")
    eq(#PC.Professions:ListTrainers(),0,"class trainer references follow trainer filter")
    PC.db.showDropSources=false
    eq(#PC.Professions:GetRecipeSources(1),0,"unconfirmed container remains hidden")
    PC.db.showObjectSources=false
    eq(#PC.Professions:GetRecipeSources(1),0,"object filter includes openable item containers")
    eq(#PC.Professions:GetEntries(),0,"all hidden source kinds produce no map points")
    eq(#PC.Professions:List(),3,"native recipes remain independent of source and personal knowledge visibility")
    PC.IsSourceEnabled=function(_,kind) return kind=="vendor" end
    eq(#PC.Professions:GetRecipeSources(1),2,"core shared helper takes precedence over fixture fallback")
end
do
    local PC,state=setup()
    PC.ProfessionData.training={MAGE={
        [1000]={id=1000,requiredLevel=10,cost=100,requiredIds={999}},
        [1001]={id=1001,requiredLevel=20,cost=200},
        [1002]={id=1002,requiredLevel=10,requiredTalentId=998},
        [1003]={id=1003,requiredLevel=10,race=2},
        [1004]={id=1004,requiredLevel=10,faction="Horde"},
        [1005]={id=1005,requiredLevel=10},
        [1006]={id=1006,questHints={{races={1},level=10,quests={55}}}},
    }}
    PC.ProfessionData.trainingOverrides={MAGE={{1000,1005}}}
    C_Spell={GetSpellInfo=function(id) if id~=1002 then return {spellID=id,name="Spellname"..id} end end,
        GetSpellLevelLearned=function(id) if id==1001 then return 18 end end,
        GetSpellSubtext=function(id) if id==1000 then return "Rank 1" end end}
    state.positive[1005]=true;state.positive[999]=true
    local rows=PC.Professions:ListTraining()
    eq(#rows,4,"native identified known and unlearned class spells remain visible")
    local byID={};for _,row in ipairs(rows)do byID[row.id]=row end;check(byID[1000] and byID[1005] and byID[1001] and byID[1006],"own-class native spells include the unlearned rank and quest spell")
    check(byID[1000].known==true and byID[1001].known==false,"native learned states and replaced ranks remain distinct");eq(byID[1001].cost,200,"catalog base training price is retained");eq(byID[1001].costKind,"base","base price is not claimed as current discounted price")
    eq(#PC.Professions:GetTrainingSources(1000),0,"historical training source is excluded")
    PC.db.includeReferenceSources=true
    eq(#PC.Professions:ListTraining(),4,"legacy reference preference never alters native class spell identities")
end
do
    local PC,state,events=setup()
    GetNumTradeSkills=function() return 4 end
    GetTradeSkillInfo=function(index) return "Recipe",index==4 and "unlearned" or "optimal" end
    GetTradeSkillRecipeLink=function(index) return ({"|Henchant:1|hA|h", "|Hitem:10|hItem|h",nil,"|Henchant:4|hUnknown|h"})[index] end
    events.TRADE_SKILL_SHOW()
    eq(PC.Professions:GetKnown(1),true,"legacy enchant recipe positive evidence")
    eq(PC.Professions:GetKnown(2),nil,"legacy absent recipe not missing")
    eq(PC.Professions:GetKnown(4),nil,"legacy unlearned type not positive evidence")
end
do
    local PC={}
    assert(loadfile("PahnsCodex/Data/Professions.lua"))("PahnsCodex",PC)
    local count,memberships,confirmed=0,0,0
    for id,row in pairs(PC.ProfessionData.recipes) do
        count=count+1;memberships=memberships+#row.professionIDs
        check(id==row.id and row.names.enUS and row.names.deDE,"complete recipe identities/locales")
        for _,source in ipairs(row.sources) do if source.confirmed then confirmed=confirmed+1 else eq(source.borrowed,"Vanilla","historical source provenance") end end
    end
    eq(count,1979,"base recipes with a confirmed way to learn them")
    eq(memberships,1979,"no duplicate seasonal membership")
    eq(confirmed,318,"pinned verified Forever vendor offers")
    local requirementItems={[1219579]=274393,[1219580]=274394,[1219587]=274399,[1220624]=274401}
    local supplement=PC.ProfessionData.supplements.recipeRequirements
    eq(supplement.name,"Blizzard ItemSparse","client teaching item ranks")
    eq(supplement.sha256.ItemSparse,"ee39b661e1d932df33a8833bb4fb515ebd393e1672e6881fca7bdb6b0ac024e7","pinned client table")
    eq(supplement.clientBuild,"1.60.1.71346","supplement does not relabel base snapshot")
    eq(PC.ProfessionData.build,"1.60.1.70938","base snapshot remains separately identified")
    eq(#supplement.requirements,4,"four requirement references, no recipe count inflation")
    for spell,item in pairs(requirementItems) do
        local row=PC.ProfessionData.recipes[spell]
        eq(row.itemID,item,"exact teaching item identity")
        eq(row.professionID,333,"Enchanting identity")
        eq(row.requiredSkill,300,"client item-learning requirement")
        eq(row.requiredSkillProvenance.previousRequiredSkill,320,"previous differing value retained")
        eq(row.requiredSkillProvenance.reference,true,"static requirement is not live learnability")
        eq(row.learnable,nil,"requirements do not invent learnability")
        eq(row.known,nil,"catalog supplement does not invent character knowledge")
        local vendor
        for _,source in ipairs(row.sources) do if source.sourceID==256732 and source.kind=="vendor" then vendor=source end end
        check(vendor and vendor.confirmed,"existing captured vendor evidence survives requirement update")
        eq(vendor.cost[1].c,3402,"captured currency evidence survives")
        eq(vendor.cost[1].n,240,"captured cost evidence survives")
    end
    local training=0
    for _,class in pairs(PC.ProfessionData.training) do for _ in pairs(class) do training=training+1 end end
    eq(training,1449,"pinned class spell references")
    for _,source in pairs(PC.ProfessionData.sources) do
        for _,point in ipairs(source.locations) do check(point.mapID>0 and point.x>=0 and point.x<=1 and point.y>=0 and point.y<=1,"valid coordinates only") end
    end
end
do
    local PC,state,events,callbacks=setup()
    local p=PC.Professions
    local reads=state.nativeCalls
    events.PLAYER_REGEN_ENABLED();events.TRADE_SKILL_LIST_UPDATE()
    eq(state.nativeCalls,reads,"clean combat ends and closed profession list events do not rescan recipes")
    p:SetKnown(1,false,171);state.combat=true
    events.NEW_RECIPE_LEARNED("NEW_RECIPE_LEARNED",1)
    eq(p:GetKnown(1),false,"restricted event preserves state until it can apply positive evidence")
    eq(state.nativeCalls,reads,"restricted learning event performs no native scan")
    state.combat=false;events.PLAYER_REGEN_ENABLED()
    eq(p:GetKnown(1),true,"public learned recipe id survives combat even when the spellbook does not expose it")
    check(p.pendingLearned==nil and not p.refreshPending,"pending learning is consumed once")
    reads=state.nativeCalls;events.PLAYER_REGEN_ENABLED()
    eq(state.nativeCalls,reads,"a consumed pending event causes no later combat rescan")
    PC.db.enableProfessions=false
    local signals=state.fires
    events.SPELLS_CHANGED();events.SKILL_LINES_CHANGED();events.PLAYER_LEVEL_UP();events.PLAYER_REGEN_ENABLED()
    eq(state.nativeCalls,reads,"disabled professions perform no native event queries")
    eq(state.fires,signals,"disabled learning events do not trigger display refresh chains")
end
do
    local PC,state=setup()
    local p=PC.Professions
    PC.Sources={store={knownRecipes={}}}
    local originalPairs=pairs
    local traversals=0
    pairs=function(value) if value==p.data.recipes then traversals=traversals+1 end;return originalPairs(value) end
    local ok,message=pcall(function()
        p:ScanObservedKnowledge()
        PC.Sources.store.knownRecipes[10]=true;p:ScanObservedKnowledge()
        p:ScanObservedKnowledge();p:GetNPCOffers(100);p:GetNPCOffers(101);p:GetNPCOffers(999)
    end)
    pairs=originalPairs
    check(ok,message)
    eq(traversals,1,"positive-item and NPC lookups build one shared static reverse index")
    eq(p:GetKnown(1),true,"indexed item join retains exact positive knowledge")
    state.own=false;p:RefreshProfessions()
    PC.Sources.store.knownRecipes={};p:ScanObservedKnowledge()
    eq(p:GetKnown(1),nil,"profession loss and replaced item evidence do not leave indexed stale knowledge")
end

do
    local PC=setup()
    local p=PC.Professions
    local rows=p:List()
    p.List=function() error("summary must reuse the supplied unfiltered recipe rows") end
    check(p:GetSummary(rows)~=nil,"summary reuses the current filtered recipe snapshot")
end

do
    local PC=setup()
    PC.Availability={IsAvailable=function(_,id)return id~=100 end,Reason=function(_,id) if id==100 then return "Winter Veil is inactive" end end}
    local rows=PC.Professions:SourceRows(PC.Professions.data.recipes[1])
    eq(#rows,1,"inactive seasonal source retains its recorded name")
    eq(rows[1].mapID,nil,"inactive seasonal source has no navigation coordinate")
    eq(rows[1].available,false,"source status remains explicitly inactive")
    check(table.concat(rows[1].details,"\n"):find("Winter Veil is inactive",1,true),"source explains its calendar status")
    eq(#PC.Professions:GetNPCOffers(100),0,"inactive vendor has no missing-recipe nameplate badge")
    PC.db.recipeDisplayMode="all"
    for _,entry in ipairs(PC.Professions:GetEntries()) do check(entry.npcID~=100,"inactive source has no world or minimap marker") end
end
do
    local PC=setup()
    local record=PC.Professions.data.recipes[1]
    local all=PC.Professions:SourceRows(record)
    local ownMap=PC.Professions:SourceRows(record,12)
    eq(#all,2,"explicit recipe view retains every documented source location")
    eq(#ownMap,1,"map consumers build only source rows on the requested map")
    eq(ownMap[1].id,all[1].id,"map filtering retains source identity")
    eq(ownMap[1].mapID,12,"filtered source remains its genuine recorded map")
    eq(table.concat(ownMap[1].details,"\n"),table.concat(all[1].details,"\n"),"local source details are unchanged")
    eq(#PC.Professions:SourceRows(record,99),0,"foreign source rows are not built then discarded")
end
do
    local PC,state=setup()
    PC.ProfessionData.training={MAGE={[1000]={id=1000,requiredLevel=10,cost=100}}}
    C_Spell={GetSpellInfo=function(id)return {spellID=id,name="Exact spell"}end,GetSpellSubtext=function()return "Rank 1"end}
    local offer={name="Exact spell",subText="Rank 1",price=75,serviceType="available"}
    local record={id="trainer:100",npcID=100,kind="trainer",label="Observed trainer",offers={exact=offer}}
    PC.Sources={store={records={[record.id]=record}},trainerOpen=true,liveTrainerRecord=record}
    local row=PC.Professions:ListTraining()[1]
    eq(row.cost,75,"exact live trainer price overrides base price")
    eq(row.costKind,"current","discounted live price is labelled current")
    check(row.costText:find("75c",1,true),"training row has readable coin cost")
    offer.price=0
    eq(PC.Professions:ListTraining()[1].cost,0,"a free training service is still a valid current price")
    PC.Sources.trainerOpen=false
    row=PC.Professions:ListTraining()[1]
    eq(row.cost,100,"closing the trainer falls back to documented base cost")
    eq(row.costKind,"base","base price is explicitly different from current discounted cost")
    PC.Sources.trainerOpen=true;offer.subText="Rank 2"
    eq(PC.Professions:ListTraining()[1].cost,100,"another rank never supplies this rank's price")
    offer.subText="Rank 1";offer.price=SECRET
    eq(PC.Professions:ListTraining()[1].cost,100,"restricted native price never reaches money formatting")
end

do
    local PC,state,events=setup()
    local p=PC.Professions
    p:SetKnown(1,true,171)
    local saved=PC.char
    C_SkillInfo.GetSkillLineInfoByID=function()return nil end
    p:RefreshProfessions()
    eq(p:GetKnown(1),true,"transient missing skill data cannot erase positive recipe knowledge")
    eq(p.own[171],50,"last positive own profession remains during a transient read gap")
    assert(loadfile("PahnsCodex/Professions/Professions.lua"))("PahnsCodex",PC)
    PC.Professions:Initialize();p=PC.Professions
    eq(p:GetKnown(1),true,"positive recipe evidence survives reload before native skill data arrives")
    eq(p.own[171],50,"validated profession snapshot survives that reload")
    C_SkillInfo.GetSkillLineInfoByID=function(id)return {skillID=999,rank=100,name="Other skill"}end
    p:RefreshProfessions()
    eq(p.own[171],50,"a mismatched native skill identity cannot overwrite the profession")
    eq(p.own[197],nil,"one unrelated skill result cannot grant every profession")
    C_SkillInfo.GetSkillLineInfoByID=function(id)if id==171 then return {skillID=id,rank=0}end end
    p:RefreshProfessions()
    eq(p:GetKnown(1),nil,"explicit rank-zero profession loss clears positive knowledge")
    eq(p.own[171],nil,"explicit profession loss removes the cached profession")
end
do
    local PC,state,events=setup()
    C_TradeSkillUI.IsNPCCrafting=function()return true end
    state.recipeInfo[1]={recipeID=1,learned=true}
    events.TRADE_SKILL_SHOW()
    eq(PC.Professions:GetKnown(1),nil,"an NPC crafting service cannot establish personal recipe knowledge")
end
do
    local PC,state,events=setup()
    local p=PC.Professions
    local native=_G.Professions
    local own,changing=false,false
    _G.Professions={InLocalCraftingMode=function()return own end}
    C_TradeSkillUI.IsTradeSkillLinked=function()return nil end
    C_TradeSkillUI.IsDataSourceChanging=function()return changing end
    state.recipeInfo[1]={recipeID=1,learned=true}
    events.TRADE_SKILL_SHOW()
    eq(p:GetKnown(1),nil,"a linked profession cannot set personal knowledge")
    own,changing=true,true
    events.TRADE_SKILL_LIST_UPDATE()
    eq(p:GetKnown(1),nil,"incomplete data during a profession switch is ignored")
    changing=false
    events.TRADE_SKILL_LIST_UPDATE()
    eq(p:GetKnown(1),true,"the local profession supplies knowledge once its data is ready")
    state.positive[1]=true
    state.recipeInfo[1].learned=false
    events.TRADE_SKILL_LIST_UPDATE()
    eq(p:GetKnown(1),true,"a known player spell stays learned while the recipe window updates")
    check(not p:MatchesRecipe(p.data.recipes[1]),"Missing excludes the confirmed player recipe")
    _G.Professions=native
end
do
    local PC,state,events=setup()
    local p=PC.Professions
    C_SkillInfo.GetSkillLineInfoByID=function(id)
        if id==171 and state.own then return {skillID=id,rank=state.rank,name="Alchemy",maxRank=state.cap}end
        if id==171 then return {skillID=id,rank=0}end
    end
    state.rank=140;state.cap=150
    check(p:RefreshProfessions(),"new native skill cap changes profession state")
    eq(p:GetSkillCap(171),150,"actual learned cap is distinct from skill 140")
    eq(p.store.professions[171].maxRank,150,"positive skill limit is retained with the owning profession")
    state.cap=225
    check(p:RefreshProfessions(),"rank upgrade is detected without a skill-value change")
    eq(p:GetSkillCap(171),225,"rank learned early is recognized")
    local saved=PC.char
    C_SkillInfo.GetSkillLineInfoByID=function()return nil end
    p:RefreshProfessions()
    eq(p:GetSkillCap(171),225,"temporary API gap retains known cap")
    assert(loadfile("PahnsCodex/Professions/Professions.lua"))("PahnsCodex",PC);PC.Professions:Initialize();p=PC.Professions
    eq(p:GetSkillCap(171),225,"learned cap survives reload before native skill data arrives")
    C_SkillInfo.GetSkillLineInfoByID=function(id)return {skillID=999,rank=140,maxRank=300}end
    p:RefreshProfessions();eq(p:GetSkillCap(171),225,"wrong skill identity cannot raise a learned cap")
    C_SkillInfo.GetSkillLineInfoByID=function(id)if id==171 then return {skillID=id,rank=140,maxRank=SECRET}end end
    p:RefreshProfessions();eq(p:GetSkillCap(171),225,"restricted cap does not erase positive evidence")
    C_SkillInfo.GetSkillLineInfoByID=function(id)if id==171 then return {skillID=id,rank=140,maxRank=75}end end
    p:RefreshProfessions();eq(p:GetSkillCap(171),225,"invalid cap below the current skill is rejected")
    C_SkillInfo.GetSkillLineInfoByID=function(id)if id==171 then return {skillID=id,rank=0}end end
    p:RefreshProfessions();eq(p:GetSkillCap(171),nil,"explicit unlearning removes old cap")
    eq(p.store.professions[171],nil,"unlearned profession leaves no persisted cap")
    C_SkillInfo.GetSkillLineInfoByID=function(id)if id==171 then return {skillID=id,rank=1,maxRank=75}end end
    p:RefreshProfessions();eq(p:GetSkillCap(171),75,"relearning starts with its actual lower limit")
    C_SkillInfo.GetSkillLineInfoByID=function()return nil end
    GetProfessions=function()return 1 end
    GetProfessionInfo=function()return "Alchemy",123,140,150,nil,nil,171 end
    p:RefreshProfessions();eq(p:GetSkillCap(171),150,"legacy profession API supplies its documented maximum")
    GetProfessions,GetProfessionInfo=nil,nil
    C_TradeSkillUI.GetBaseProfessionInfo=function()return {professionID=171,skillLevel=140,maxSkillLevel=225,professionName="Alchemy"}end
    C_TradeSkillUI.IsNPCCrafting=function()return false end
    state.linked=true;events.TRADE_SKILL_SHOW();eq(p:GetSkillCap(171),150,"linked professions cannot change own skill cap")
    state.linked=false;events.TRADE_SKILL_SHOW();eq(p:GetSkillCap(171),225,"own open profession supplies its native cap")
    C_TradeSkillUI.GetBaseProfessionInfo=function()return {professionID=171,skillLevel=140,maxSkillLevel=300,professionName="Alchemy"}end
    C_TradeSkillUI.IsNPCCrafting=function()return true end
    events.TRADE_SKILL_SHOW();eq(p:GetSkillCap(171),225,"NPC crafting cannot grant a higher rank")
    C_TradeSkillUI.IsNPCCrafting=function()return false end
    C_TradeSkillUI.IsTradeSkillGuild=function()return true end
    events.TRADE_SKILL_SHOW();eq(p:GetSkillCap(171),225,"guild professions cannot grant a higher rank")
    C_TradeSkillUI.IsTradeSkillGuild=nil;IsTradeSkillGuild=nil
    C_TradeSkillUI.GetBaseProfessionInfo=function()return {professionID=171,skillLevel=300,maxSkillLevel=300,professionName="Alchemy"}end
    events.TRADE_SKILL_SHOW();eq(p:GetSkillCap(171),225,"unknown window ownership cannot grant a higher rank")
    eq(p.own[171],140,"unknown external skill cannot invalidate the retained own cap")
end

do
    local PC=setup()
    local p=PC.Professions
    PC.Data.Quests={};C_QuestLog={};C_Item.GetItemNameByID=function()return nil end
    p.data.recipes[1].sources={{kind="quest",sourceID=900,confirmed=true},{kind="container",sourceID=901,confirmed=true}}
    p.data.sources["quest:900"]={name="Recorded quest",locations={}}
    p.data.sources["item:901"]={name="Recorded crate",locations={}}
    local rows=p:GetRecipeSources(1)
    eq(rows[1].name,"Recorded quest","uncached quest titles retain their recorded source name")
    eq(rows[2].name,"Recorded crate","uncached containers retain their recorded source name")
end

print("Professions: "..assertions.." assertions passed")
