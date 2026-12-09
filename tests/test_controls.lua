-- Click the real controls and deliver UI events in an isolated client fixture.
local f=assert(io.open("tests/test_integration.lua"))
local src=f:read("*a");f:close()
local setup=assert(loadstring(src:sub(1,assert(src:find("\ndo\n",1,true))-1).."\nreturn setup"))()
local saved={characters={["Player-1-Test"]={questNPCNames={locale="enUS",entries={
    [123]={name="A",seen=1},[124]={name="B",seen=1},[125]={name="C",seen=2}}}}},
    recipeVisibilityVersion=1,catalogPresentationVersion=1,settings={includeReferenceSources=true,recipeDisplayMode="skill",
    windowPosition={point="CENTER",relativePoint="CENTER",x=24,y=-7},minimapButtonAngle=300}}
local PC,s,event,flush=setup(saved)
local U,D,J=PC.UI,PC.Dungeons,PC.DungeonGuide
local frames={}
local orig=CreateFrame
CreateFrame=function(kind,name,parent,template,...)
    local w=orig(kind,name,parent,template,...)
    if template=="BasicFrameTemplateWithInset" then w.CloseButton=w.make()end
    frames[#frames+1]=w
    return w
end
local checks=0
local function ok(value,why)checks=checks+1;assert(value,why)end
local function act(b,what,...)
    ok(b and b.scripts[what],"missing "..what)
    b.scripts[what](b,...)
    flush()
    ok(#s.errors==0,s.errors[1])
end
local function click(b)act(b,"OnClick","LeftButton")end
local function hover(b)act(b,"OnEnter");act(b,"OnLeave")end
local function count(t)local n=0;for _ in pairs(t) do n=n+1 end;return n end
ok(PC.db.recipeDisplayMode=="missing" and PC.db.includeReferenceSources==nil,"retired profile options")
ok(not PC:SetSetting("recipeDisplayMode","skill") and not PC:SetSetting("includeReferenceSources",true))
ok(not PC:SetSetting("minimapButtonAngle",0/0) and PC.db.minimapButtonAngle==300)
GetBuildInfo=function()return "1.60.1","71309","",16001 end
event("PLAYER_ENTERING_WORLD");event("ZONE_CHANGED_NEW_AREA");flush()
SlashCmdList.PAHNSCODEX("")
ok(U.frame.point[4]==24 and U.frame.point[5]==-7)
act(U.frame,"OnDragStart");act(U.frame,"OnDragStop")
ok(PC.db.windowPosition.x==24)
hover(U.quiet)
for _,v in ipairs({true,false})do U.quiet:SetChecked(v);click(U.quiet);ok(PC.db.quietView==v)end
click(U.tabButtons.settings)
ok(U.checks.dungeonDistancePosition==nil and U.checks.dungeonMarkerPosition~=nil,"avoid offering unavailable tracking")
ok(PC.PositionSolver==nil and PC.db.dungeonDistancePosition==nil)
ok(U.checks.hideSquareQuestAreas and U.checks.hideSquareQuestAreas:GetChecked())
local sliders={mapScale={.65,1.5},navigationScale={.65,1.5},pinScale={.65,1.75},maxPins={30,250},
    fogOpacity={0,.8},trainerBackgroundBrightness={.35,1},windowBackgroundBrightness={.35,1},
    backgroundSaturation={0,1},backgroundOpacity={0,1}}
for _,key in ipairs({"questAvailablePinScale","questTurninPinScale","questObjectivePinScale",
    "innPinScale","flightPinScale","trainerPinScale","vendorPinScale","dropPinScale",
    "objectPinScale","waypointPinScale","entrancePinScale","bossPinScale"})do sliders[key]={.5,2}end
local seen={}
for _,cat in ipairs(U.settingsCategories)do
    click(U.categoryButtons[cat.id]);ok(U.settingsCategory==cat.id)
    for _,key in ipairs(cat.keys)do
        local b=U.checks[key];local was=PC.db[key]
        ok(b:IsShown() and not seen[key],key);seen[key]=true
        for _,v in ipairs({not was,was})do
            b:SetChecked(v);click(b);ok(PC.db[key]==v and b:GetChecked()==v,key)
        end
    end
    for _,key in ipairs(cat.sliders or {}) do
        local b=U.sliders[key].slider;local limits=sliders[key];local savedValue=PC.db[key]
        for _,v in ipairs({limits[1],limits[2],savedValue})do
            b:SetValue(v);flush()
            ok(PC.db[key]==v and b:GetValue()==v and U.sliders[key].label:GetText()~="",key)
        end
        ok(not PC:SetSetting(key,0/0) and not PC:SetSetting(key,math.huge),key)
    end
end
click(U.categoryButtons.infotext)
for _,m in ipairs({"cooldowns","quests"})do click(U.settingsBrokerButtons[m]);ok(PC.db.infotextDisplay==m)end
click(U.tabButtons.quests)
for _,m in ipairs({"watched","selected","active"})do click(U.modeButtons[m]);ok(PC.db.questDisplayMode==m)end
act(U.search,"OnEscapePressed")
hover(U.rows[1]);click(U.rows[1]);ok(U:Selected())
click(U.remove);click(U.show);U:ShowMain()
click(U.rows[1]);click(U.navigate);click(U.clearQuest);ok(not U.selection)
SlashCmdList.PAHNSCODEX("clear")
click(U.tabButtons.recipes)
hover(U.rows[1]);click(U.professionCooldownsButton);ok(U.recipeView=="cooldowns")
click(U.professionRanksButton);ok(U.recipeView=="ranks")
for _,m in ipairs({"all","missing"})do click(U.recipeButtons[m]);ok(PC.db.recipeDisplayMode==m)end
click(U.tabButtons.trainers)
for _,m in ipairs({"all","locations","missing"})do click(U.trainerButtons[m]);ok(U.trainerMode==m)end
U:ChooseDestination("Source",{{mapID=37,x=.4,y=.6,label="Vendor",kind="vendor"}});flush()
hover(U.rows[1]);click(U.remove);ok(U.tab=="trainers" and not U.tempPoints)
click(U.tabButtons.dungeons)
ok(J.frame:IsShown())
act(J.frame,"OnDragStart");act(J.frame,"OnDragStop");act(J.frame,"OnSizeChanged")
click(J.raidsButton);click(J.catalogButton);click(J.catalogRows[1])
ok(J.view=="details")
click(J.bossRows[1]);ok(J.stop and J.stop.id==J.bossRows[1].boss.id)
if J.lootRows[1]then hover(J.lootRows[1])end
click(J.backButton);click(J.mainButton);ok(U.frame:IsShown())
ok(D:Open("ragefire"));flush()
ok(#D:GetFloors("ragefire")>0 and #D:GetFloors("unknown")==0)
act(WorldMapFrame,"OnSizeChanged");hover(PC.DungeonMap.button)
event("ENCOUNTER_END");event("NAVIGATION_FRAME_CREATED");flush()
PC.DungeonMap:HideForWindow();D:Show("ragefire",1)
act(D.frame,"OnDragStart");act(D.frame,"OnDragStop")
click(D.playerButton);click(D.zoomInButton);ok(D.zoom>1)
act(D.viewport,"OnMouseWheel",1)
GetCursorPosition=function()return 65,110 end
act(D.viewport,"OnMouseDown","LeftButton");ok(D.pan)
act(D.viewport,"OnUpdate",.1)
act(D.viewport,"OnMouseUp","LeftButton");ok(not D.pan)
act(D.viewport,"OnHide");click(D.zoomOutButton)
local listRows={}
for _,w in ipairs(frames)do if w.parent==D.dungeonList.scrollChild and w.kind=="Button" then listRows[#listRows+1]=w end end
ok(#listRows==#D:List())
for i,w in ipairs(listRows)do click(w);ok(D.selectedID==D:List()[i].id,"dungeon selection")end
D:Show("ragefire",1);flush()
for _,mark in ipairs(D.markers)do
    if mark.shown then hover(mark);click(mark);break end
end
PC.DungeonGuide=nil -- legacy clients without guide support
D:Show("ragefire",1)
D:SelectEncounter(D:GetEncounters("ragefire")[1])
click(D.navigateButton);click(D.journalButton)
if D.journalNativeButton then click(D.journalNativeButton)end
PC.DungeonGuide=J
if D.frame.CloseButton then click(D.frame.CloseButton)end
PC.DungeonMap:HideForWindow()
WorldMapFrame:Show()
local choices={}
for i=1,8 do choices[i]={id=i,x=.35,y=.44,mapID=37,label="Row "..i}end
ok(U:OpenMapChooser("Test",choices,WorldMapFrame))
hover(U.mapChoiceRows[1])
click(U.mapChoiceNext);ok(U.mapChoicePage==2);click(U.mapChoicePrevious);ok(U.mapChoicePage==1)
for _,w in ipairs(frames)do if w.parent==U.mapChooser and w.text=="X" then click(w)end end
ok(not U.mapChooser:IsShown())
local messagesBeforePosition=s.chat
SlashCmdList.PAHNSCODEX("position");ok(s.chat==messagesBeforePosition+1)
SlashCmdList.PAHNSCODEX("debug");ok(U.debugFrame.edit:GetText():find(PC.version,1,true))
act(U.debugFrame.edit,"OnEscapePressed");ok(not U.debugFrame:IsShown())
for _,name in ipairs({"CRAFT_SHOW","CRAFT_UPDATE","TRADE_SKILL_DATA_SOURCE_CHANGED","CRAFT_CLOSE","GET_ITEM_INFO_RECEIVED","INPUT_DEVICE_INTERFACE_TRANSITION"})do event(name);flush()end
ok(#s.errors==0,s.errors[1])
PC:RegisterCallback("ERROR_TEST",function()error("controlled test error")end)
PC:Fire("ERROR_TEST")
ok(#s.errors==1 and #PC.errors==1 and PC.errors[1].message:find("controlled test error",1,true))
print(("Controls: %d categories, %d checks, %d sliders, %d mode buttons, %d dungeon buttons, %d assertions passed")
    :format(#U.settingsCategories,count(seen),count(U.sliders),count(U.settingsModeButtons)+count(U.settingsRecipeButtons)+count(U.settingsBrokerButtons),#listRows,checks))
