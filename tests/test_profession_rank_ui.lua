-- Run the rank/recipe/source workflow through actual modules and real data.
local source=assert(io.open("tests/test_integration.lua")):read("*a")
local marker=assert(source:find("return PC,state,event,flush",1,true))
local finish=assert(source:find("\ndo\n",marker,true))
local setup=assert(loadstring(source:sub(1,finish-1).."\nreturn setup"))()
local assertions=0
local function check(v,m)assertions=assertions+1;assert(v,m or"rank UI assertion")end
local function eq(a,b,m)check(a==b,(m or"mismatch")..": "..tostring(a).." / "..tostring(b))end

do
    local PC,state,event,flush=setup()
    PC.Professions.own={[171]=50,[333]=50,[356]=50}
    PC:Open();local UI=PC.UI;UI:SetTab('recipes');flush()
    check(UI.professionRanksButton:IsShown(),"rank view is discoverable in Recipes")
    local mode=PC.db.recipeDisplayMode
    PC.db.showSources=false
    local calls=state.calls
    UI.professionRanksButton.scripts.OnClick();flush()
    eq(UI.recipeView,'ranks',"button opens the requested rank directory")
    eq(#UI.entries,9,"owned professions omit their already learned first rank")
    for _,row in ipairs(UI.entries)do check(PC.Professions.own[row.professionID]~=nil,"no trainer rank for an unlearned profession")end
    eq(PC.db.recipeDisplayMode,mode,"rank view does not change recipe-known filters")
    eq(PC.db.showSources,false,"rank view does not turn on map source layers")
    eq(state.calls,calls,"rank browsing writes no native waypoint or tracking")
    eq(#PC.Waypoints:List(),0,"rank browsing saves no waypoint")
    check(UI.summary:GetText():find('0–300',1,true),"scope is visible in the panel")
    check(UI.rows[1].sub:GetText():find('From skill',1,true),"rank requirements are readable in the list")
    UI.search:SetText('Alchemy');UI:Refresh();flush()
    eq(#UI.entries,3,"English profession name finds the remaining localized ranks")
    UI.search:SetText('Alchemie');UI:Refresh();flush()
    eq(#UI.entries,3,"native localized profession is searchable")
    UI.selection='rank:171:3';UI:Refresh()
    check(UI.navigate.enabled and UI.show.enabled,"known learning sources enable deliberate actions")
    UI:Act('navigate');flush()
    eq(UI.tab,'points',"Choose source opens actual teacher choices")
    check(#UI.entries>0,"source picker contains faction-compatible teachers")
    for _,p in ipairs(UI.entries)do check(p.faction~='Horde',"no hostile faction teacher in Alliance choices")end
    UI:Act('remove');flush()
    eq(UI.tab,'recipes',"Back returns to the profession panel")
    eq(UI.recipeView,'ranks',"Back retains the rank directory")
    eq(UI.search:GetText(),'Alchemie',"Back retains the profession search")
    eq(UI.selection,'rank:171:3',"Back retains the chosen rank")
    UI.search:SetText('');UI:Refresh();flush()
    UI.selection='rank:356:3';UI:Refresh();UI:Act('show');flush()
    eq(PC.Map.preview.npcID,2626,"Expert Fishing previews Old Man Heming")
    eq(PC.Map.preview.kind,'vendor',"rank book is a vendor source")
    eq(PC.Map.preview.serviceType,'profession-rank',"map distinguishes rank acquisition from recipes")
    eq(PC.Map.preview.mapID,1434,"book vendor is on Forever Stranglethorn")
    eq(state.calls,calls,"Show on map sets no waypoint")
    PC:Open();UI:SetTab('recipes');UI:ShowProfessionRanks();flush()
    UI.search:SetText('Annora');UI:Refresh();flush()
    eq(#UI.entries,1,"teacher name can find the specific rank")
    eq(UI.entries[1].id,'rank:333:4',"Annora only teaches Artisan in the rank directory")
    UI.selection='rank:333:4';UI:Refresh();UI:Act('navigate');flush()
    eq(#UI.entries,1,"one exact Annora source")
    UI.selection=UI.entries[1].id;UI:Refresh()
    check(not UI.navigate.enabled,"no navigation to a fabricated Annora coordinate")
    check(UI.show.enabled,"known dungeon location can be browsed")
    eq(UI.show:GetText(),'Open dungeon map',"button identifies a dungeon browse action")
    UI:Act('show');flush()
    eq(PC.Dungeons.selectedID,'uldaman',"Annora opens Uldaman's existing map")
    eq(state.calls,calls,"dungeon browse leaves native waypoints untouched")
    PC:Open();UI:SetTab('recipes');UI:ShowProfessionRanks();flush()
    UI.search:SetText('Annora');UI:Refresh();flush()
    UI.recipeButtons.missing.scripts.OnClick();flush()
    eq(UI.recipeView,'recipes',"Missing returns from ranks even if the global mode is already Missing")
    eq(UI.search:GetText(),'',"rank-only search does not hide the recipe catalogue after returning")
    for _,entry in ipairs(UI.entries)do check(entry.kind~='professionRank',"rank records never pollute native recipe knowledge")end
    eq(#state.errors,0,"rank navigation/UI lifecycle produces no callback errors")
end

do
    local PC,state,event,flush=setup()
    PC:Open();local UI=PC.UI;UI:SetTab('recipes');flush()
    state.combat=true
    check(not UI:ShowProfessionRanks(),"combat preserves the current view")
    eq(UI.recipeView,nil,"combat cannot enter a new rank view")
    state.combat=false;PC.db.enableProfessions=false
    check(not UI:ShowProfessionRanks(),"profession switch applies to the new view")
    PC.db.enableProfessions=true;UI:ShowProfessionRanks();flush()
    PC:SetSetting('enableProfessions',false);flush()
    eq(#UI.entries,0,"disabling professions clears an already open directory")
    check(not UI.navigate.enabled and not UI.show.enabled,"disabled directory has no pending actions")
    eq(#state.errors,0,"disabled/combat lifecycle remains error-free")
end
do
    local PC,state,event,flush=setup()
    PC:Open();local UI=PC.UI
    local teacher={id="trainer:test",npcID=500,sourceID=500,kind="trainer",mapID=37,x=.32,y=.38,label="Selected teacher",confirmed=true,reference=false}
    PC.Professions.ListTrainers=function()return {teacher}end
    PC.Sources.GetEntries=function()return {{id="passive:test",npcID=500,kind="trainer",mapID=37,x=.321,y=.38,label="Same teacher",confirmed=true,reference=false}}end
    UI:SetTab('trainers');UI.trainerButtons.locations.scripts.OnClick();flush()
    UI.selection=teacher.id;UI:Refresh()
    local dispatch=OpenWorldMap;local requested,calls
    calls=state.calls
    C_Map.OpenWorldMap=function(id)requested=id end
    OpenWorldMap=function()error("native map request must take precedence")end
    UI:Act('show');flush()
    eq(requested,37,"trainer Show on map sends the correct native request")
    check(PC.Map.pendingPreview~=nil,"trainer selection remains pending while the native map loads")
    dispatch(requested);PC.Map.provider:OnShow();flush()
    local found=0
    for _,pin in ipairs(state.mapCanvas.acquisitions)do
        if pin.npcID==500 then found=found+1;check(pin.isPreview and pin.isSelected,"teacher remains clearly selected after the UI closes")end
    end
    eq(found,1,"teacher preview replaces the passive duplicate")
    eq(PC.Map.preview.x,.32,"teacher keeps the exact selected source coordinate")
    eq(state.calls,calls,"teacher map inspection does not start navigation")
    eq(#state.errors,0,"teacher selection and delayed map display remain error-free")
end
do
    local PC,state,event,flush=setup()
    state.tailoringCap=150
    C_SkillInfo.GetSkillLineInfoByID=function(id)
        if id==197 then return {skillID=id,rank=140,maxRank=state.tailoringCap,name="Schneiderei"}end
        if id==171 then return {skillID=id,rank=0}end
    end
    event("SKILL_LINES_CHANGED");flush()
    PC:Open();local UI=PC.UI;UI:SetTab("recipes");UI:ShowProfessionRanks();flush()
    eq(PC.Professions:GetSkillCap(197),150,"native cap, not current 140 skill, drives learned ranks")
    eq(#UI.entries,2,"only the remaining Tailoring ranks are displayed")
    eq(UI.entries[1].cap,225,"140/150 shows Expert as next needed rank")
    UI.selection="rank:197:3";UI:Refresh();UI:Act("navigate");flush()
    eq(UI.tab,"points","Expert opens its remaining trainer choices")
    check(#UI.entries>0,"needed rank still has real trainer choices")
    local stale=UI.entries[1]
    UI.selection=stale.id;UI:Refresh();UI:Act("show");flush()
    check(PC.Map.preview and PC.Map.preview.rankID=="rank:197:3","map preview retains exact rank identity")
    local calls=state.calls
    state.inside=true
    state.tailoringCap=225;event("SKILL_LINES_CHANGED");flush()
    eq(PC.Map.preview,nil,"learning this rank removes the old rank-teacher preview")
    eq(PC.Map.pendingPreview,nil,"no delayed old rank-teacher preview survives")
    PahnsCodexMapPinMixin.OnMouseClickAction({record=stale},"LeftButton")
    eq(state.calls,calls,"stale rank-marker click changes no waypoint")
    state.inside=false
    UI.frame:Show();UI:Refresh();flush()
    eq(#UI.entries,0,"already learned trainer disappears from an open source list")
    check(not UI.navigate.enabled and not UI.show.enabled,"stale source actions are disabled")
    UI:Act("remove");flush()
    eq(UI.recipeView,"ranks","Back retains the profession-rank directory")
    eq(#UI.entries,1,"known Expert rank does not return on Back")
    eq(UI.entries[1].cap,300,"remaining Artisan rank is retained")
    state.tailoringCap=300;event("SKILL_LINES_CHANGED");flush()
    eq(#UI.entries,0,"fully learned profession has no obsolete rank teachers")
    eq(#state.errors,0,"rank learning and source/map cleanup generate no runtime errors")
end

print('profession rank UI: '..assertions..' assertions passed')
