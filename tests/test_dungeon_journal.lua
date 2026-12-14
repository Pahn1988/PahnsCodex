-- Target-addressed data and own journal UI; no native EJ selection/filter writes.
local scenarios,assertions=0,0
local SECRET={}
local sessions={}
local function check(value,message)
    assertions=assertions+1
    if not value then error(message or "assertion failed",2)end
end
local function equal(actual,expected,message)
    check(actual==expected,(message or "value mismatch")..": "..tostring(actual).." ~= "..tostring(expected))
end

local function setup(locale)
    local state={frames=0,dataReads=0,itemReads=0,lootReads=0,instanceReads=0,instanceInfoReads=0,
        timers={},events={},callbacks={},combat=false,nativePortrait=false,
        nativeLoot={},shared={},specs={},classMatches={},failDetails=false,nativeOpens=0,nativeWrites=0}
    sessions[#sessions+1]=state
    local Methods={}
    function Methods:SetScript(name,callback)self.scripts[name]=callback end
    function Methods:HookScript(name,callback)
        local old=self.scripts[name]
        self.scripts[name]=function(...)if old then old(...)end;callback(...)end
    end
    function Methods:SetText(value)self.text=value end
    function Methods:SetTitle(value)self.TitleContainer.TitleText:SetText(value)end
    function Methods:SetTextColor(...)self.color={...}end
    function Methods:SetShadowColor(...)self.shadowColor={...}end
    function Methods:SetShadowOffset(...)self.shadowOffset={...}end
    function Methods:SetButtonState(value,locked)self.buttonState,self.buttonLocked=value,locked end
    function Methods:GetText()return self.text or ""end
    function Methods:SetSize(w,h)self.width,self.height=w,h end
    function Methods:SetWidth(w)self.width=w end
    function Methods:SetHeight(h)self.height=h end
    function Methods:GetWidth()return self.width or 495 end
    function Methods:GetHeight()return self.height or 386 end
    function Methods:SetPoint(...)
        self.point={...};self.points=self.points or {};self.points[#self.points+1]=self.point
    end
    function Methods:ClearAllPoints()self.point=nil;self.points={}end
    function Methods:SetTexture(texture)
        if type(texture)=="string" and texture:find("\\Media\\Windows\\",1,true) then
            state.backgroundLoads=(state.backgroundLoads or 0)+1
            if state.backgroundUnavailable then self.texture=nil;return false end
        end
        self.texture=texture;self.portraitDisplay=nil
    end
    function Methods:SetAlpha(value)self.alpha=value end
    function Methods:SetVertexColor(...)self.vertexColor={...}end
    function Methods:AddMaskTexture(mask)self.mask=mask end
    function Methods:SetAllPoints(target)self.allPointsTarget=target end
    function Methods:SetColorTexture(...)self.colorTexture={...}end
    function Methods:SetTexCoord(...)self.texCoord={...}end
    function Methods:SetDrawLayer(layer,sublevel)self.drawLayer,self.sublevel=layer,sublevel end
    function Methods:SetClipsChildren(value)self.clipsChildren=value end
    function Methods:SetFrameLevel(value)self.frameLevel=value end
    function Methods:GetFrameLevel()return self.frameLevel or 1 end
    function Methods:SetEnabled(value)self.enabled=value end
    function Methods:IsEnabled()return self.enabled~=false end
    function Methods:Show()
        local old=self.shown;self.shown=true
        if not old and self.scripts.OnShow then self.scripts.OnShow(self)end
    end
    function Methods:Hide()
        local old=self.shown;self.shown=false
        if old and self.scripts.OnHide then self.scripts.OnHide(self)end
    end
    function Methods:IsShown()return self.shown end
    function Methods:SetShown(value)if value then self:Show()else self:Hide()end end
    function Methods:SetScrollChild(child)self.child=child end
    function Methods:SetVerticalScroll(value)self.scroll=value end
    function Methods:GetVerticalScroll()return self.scroll or 0 end
    function Methods:GetStringHeight()return math.max(15,math.ceil(#tostring(self.text or "")/60)*15)end
    for _,name in ipairs({"SetJustifyH","SetJustifyV","SetWordWrap","SetClampedToScreen",
        "SetFrameStrata","SetMovable","EnableMouse","RegisterForDrag","StartMoving","StopMovingOrSizing",
        "SetPortraitZoom","SetFacing","SetNormalTexture","SetHighlightTexture"})do
        Methods[name]=function()end
    end
    local function make(kind)
        return setmetatable({kind=kind,scripts={},shown=true},{__index=Methods})
    end
    function Methods:CreateFontString(_,_,style)local font=make("font");font.style=style;return font end
    function Methods:CreateTexture()return make("texture")end
    function Methods:CreateMaskTexture()return make("mask")end
    UIParent=make("parent")
    CreateFrame=function(kind,name,parent,template)
        check(kind~="PlayerModel","Dungeon Guide never allocates a removed model view")
        state.frames=state.frames+1
        local frame=make(kind);frame.name=name;frame.parent=parent;frame.template=template
        if template=="PortraitFrameTemplate" then frame.TitleContainer={TitleText=make("font")};frame.PortraitContainer={portrait=make("texture")}end
        if template=="UIPanelScrollFrameTemplate" then frame.ScrollBar=make("slider")end
        return frame
    end
    GetLocale=function()return locale or "enUS"end
    UISpecialFrames={}
    GameTooltip=nil
    SetPortraitTextureFromCreatureDisplayID=function(texture,displayID)
        if state.portraitFails then return false end
        texture.portraitDisplay=displayID
    end
    GetClassInfo=function(id)return id==1 and "Warrior"or id==11 and"Druid"or"Class "..tostring(id)end
    GetDifficultyInfo=function(id)return "Difficulty "..tostring(id)end
    C_Timer={After=function(_,callback)state.timers[#state.timers+1]=callback end}
    local function forbidden()
        state.nativeWrites=state.nativeWrites+1
        error("native journal mutation is forbidden in own browsing")
    end
    EJ_SelectEncounter,EJ_SelectInstance,EJ_SetDifficulty,EJ_SetLootFilter=forbidden,forbidden,forbidden,forbidden
    EJ_GetLootFilter=function()return 11,0 end
    EJ_GetDifficulty=function()return 2 end
    state.instances={[389]=41,[36]=42,[409]=43}
    state.instanceArt={[41]=12345,[43]="Interface\\EncounterJournal\\UI-EJ-Instance-Example"}
    EJ_GetInstanceInfo=function(id)
        state.instanceInfoReads=state.instanceInfoReads+1
        return "Native instance","Native description",9001,9002,9003,state.instanceArt[id],9999
    end
    EJ_GetNumLoot=function()return #state.nativeLoot end
    EJ_GetNumEncountersForLootByIndex=function(index)return state.shared[index]and#state.shared[index]or 1 end
    C_EncounterJournal={
        SetSlotFilter=forbidden,ResetSlotFilter=forbidden,
        GetInstanceForGameMap=function(id)
            state.instanceReads=state.instanceReads+1
            return state.instances[id]
        end,
        GetLootInfoByIndex=function(index,attribution)
            state.lootReads=state.lootReads+1
            return attribution and state.shared[index]and state.shared[index][attribution]or state.nativeLoot[index]
        end,
    }
    INVTYPE_WEAPON,INVTYPE_HEAD,INVTYPE_HAND,INVTYPE_FEET="Weapon","Head","Hands","Feet"
    local items={
        [101]={name="Reference axe",slot="INVTYPE_WEAPON",icon=1101},
        [102]={name="Reference helm",slot="INVTYPE_HEAD",icon=1102},
        [103]={name="Reference gloves",slot="INVTYPE_HAND",icon=1103},
        [104]={name="Reference boots",slot="INVTYPE_FEET",icon=1104},
    }
    C_Item={GetItemInfo=function(id)
        state.itemReads=state.itemReads+1
        local v=items[id]
        if not v then return end
        return v.name,"item:"..id,3,60,40,"Armor","Type",1,v.slot,v.icon,1,4,1
    end,
    GetItemInfoInstant=function(id)
        local v=items[id]
        if v then return id,"Armor","Type",v.slot,v.icon,4,1 end
    end,
    GetItemSpecInfo=function(value)
        state.specReads=(state.specReads or 0)+1
        local id=type(value)=="number"and value or tonumber(tostring(value):match("item:(%d+)"))
        return state.specs[id]
    end,
    DoesItemContainSpec=function(value,classID,specID)
        state.classReads=(state.classReads or 0)+1
        equal(classID,1,"class filter reads the chosen character class")
        equal(specID,0,"all specializations of that class are queried")
        local id=type(value)=="number"and value or tonumber(tostring(value):match("item:(%d+)"))
        return state.classMatches[id]
    end}
    GetItemInfo,GetItemInfoInstant=nil,nil
    GetLFDChoiceOrder,GetLFGDungeonInfo,C_LFGInfo,LE_LFG_CATEGORY_LFD=nil,nil,nil,nil
    local PC={Util={},db={enableDungeons=true,showDungeonBosses=true,showDungeonJournal=true},Data={}}
    assert(loadfile("tests/core_fixture.lua"))(PC)
    PC.Util.IsPublic=function(v)return v~=SECRET end
    PC.Util.IsNumber=function(v)return v~=SECRET and type(v)=="number"and v==v and v~=math.huge and v~=-math.huge end
    function PC:RegisterModule(name,module)self[name]=module end
    function PC:RegisterCallback(name,callback)state.callbacks[name]=callback end
    function PC:RegisterEvent(name,callback)state.events[name]=callback end
    function PC:IsFeatureEnabled(key)return self.db[key]~=false end
    function PC:IsCombat()return state.combat end
    state.a={id="boss-a",floorID=10,name="Boss A",x=.2,y=.3}
    state.b={id="boss-b",floorID=11,name="Boss B",x=.7,y=.8}
    state.catalog={
        {id="one",name="Example dungeon",floorIDs={10,11},instanceID=389,levels={13,19},raid=false},
        {id="two",name="Second dungeon",floorIDs={11},instanceID=36,levels={18,24},raid=false},
        {id="raid",name="Example raid",floorIDs={11},instanceID=409,levels={60,60},raid=true},
    }
    PC.Data.GuideBosses={one={
        ['boss-a']={creatureID=12345,itemIDs={101,102,103},confirmed=true,confirmedLoot=true,sourceKey="Confirmed observation"},
        ['boss-b']={creatureID=23456,itemIDs={104},confirmed=true,confirmedLoot=true,sourceKey="Confirmed observation"},
    }}
    PC.Dungeons={
        List=function()state.dataReads=state.dataReads+1;return state.catalog end,
        Get=function(_,id)
            state.dataReads=state.dataReads+1
            for _,dungeon in ipairs(state.catalog)do if dungeon.id==id then return dungeon end end
        end,
        GetName=function(_,id)
            for _,dungeon in ipairs(state.catalog)do if dungeon.id==id then return dungeon.name end end
            return ""
        end,
        GetBosses=function(_,id,floor)
            state.dataReads=state.dataReads+1
            return floor==10 and{state.a,state.a}or{state.b}
        end,
        GetEncounterDetails=function(_,id,boss)
            state.dataReads=state.dataReads+1
            if state.failDetails then return nil end
            return {name=boss.name,note="Reference note",description="Client overview",journalEncounterID=boss.id=="boss-a"and 501 or 502,
                journalInstanceID=41,displayInfo=state.nativePortrait and boss.id=="boss-a"and 777 or nil,
                abilities={{title="Ability A",description="Description A",icon=1200},{title="Ability B",description="Description B"}}}
        end,
        OpenNativeJournal=function()state.nativeOpens=state.nativeOpens+1;return true end,
        Open=function()return true end,
    }
    PC.DungeonMap=nil
    assert(loadfile("PahnsCodex/Core/Portraits.lua"))("PahnsCodex",PC)
    assert(loadfile("PahnsCodex/Core/ItemFilters.lua"))("PahnsCodex",PC)
    assert(loadfile("PahnsCodex/Dungeons/DungeonGuide.lua"))("PahnsCodex",PC)
    PC.DungeonGuide:Initialize()
    return PC.DungeonGuide,PC,state
end

local function flush(state,limit)
    for _=1,limit or 20 do
        local callback=table.remove(state.timers,1)
        if not callback then return end
        callback()
    end
    check(#state.timers==0,"deferred content refreshes remain bounded")
end

local function shownLoot(J)
    local result={}
    for _,row in ipairs(J.lootRows or{})do if row:IsShown()then result[#result+1]=row.item end end
    return result
end


do
    local J,PC,s=setup()
    equal(s.frames,0,"file load and initialization allocate no Guide frames")
    equal(s.dataReads+s.itemReads+s.lootReads+s.instanceReads,0,"idle initialization performs no catalog/API scan")
    check(not J:Open("missing"),"unknown dungeon rejected")
    check(not J:Open("one",{id="fake",floorID=10}),"unknown boss rejected")
    check(not J:Open("one",42),"invalid explicit selection cannot silently become the first boss")
    check(not J:Open("one",SECRET),"secret selection rejected")
    equal(s.frames,0,"invalid opening builds no UI")
    check(J:Open("one",{id="boss-a",floorID=10,name="Untrusted alias"}),"valid canonical selection opens")
    equal(J.stop,s.a,"canonical boss wins supplied noncanonical fields")
    equal(#J.bosses,2,"duplicate boss/floor references merge")
    equal(J.view,"details","direct boss opening selects the details surface")
    equal(J.tab,nil,"Guide has no hidden detail-tab state")
    equal(#J.loot,3,"default loot page shows the selected boss's stored reference drops")
    equal(J.frame.TitleContainer.TitleText.text,"Dungeon Guide","visible feature is named Dungeon Guide")
    equal(J.CheckModel,nil,"removed model controller is absent")
    equal(J.tabButtons,nil,"removed detail tabs are never constructed")
    equal(J.SetTab,nil,"removed views have no controller")
    equal(J.abilityRows,nil,"removed abilities have no pooled rows")
    equal(#s.timers,0,"opening the Guide starts no model loading/retry timers")
    scenarios=scenarios+1
end

do
    local J,PC,s=setup();check(J:OpenCatalog(),"catalog opens directly")
    equal(J.view,"catalog","catalog is the active surface")
    equal(#J.catalogEntries,2,"all actual dungeon records are listed")
    equal(J.catalogRows[1].name.text,"Example dungeon","catalog uses the known instance name")
    equal(J.catalogRows[1].art.texture,12345,"native overview art uses EJ_GetInstanceInfo return six")
    equal(J.catalogRows[1].art.width,174,"native overview artwork keeps its original width")
    equal(J.catalogRows[1].art.height,96,"native overview artwork keeps its original height")
    equal(J.catalogRows[1].height,96,"click target ends exactly at the image rather than its level label")
    check(J.catalogRows[1].point[2]>=6,"first-column gold frame fits inside the scrollable left edge")
    check(-J.catalogRows[1].point[3]>=6,"first-row gold frame fits below the scrollable top edge")
    equal(J.catalogRows[1].highlight.allPointsTarget,J.catalogRows[1].art,"hover highlight covers only the actual dungeon picture")
    equal(J.catalogRows[1].art.texCoord[2],.68359375,"native overview crop is preserved")
    check(J.catalogRows[1].pictureFrame[1].shown,"selected gold frame surrounds available native artwork")
    equal(J.catalogRows[1].levels.text,"13–19","known level range remains factual")
    check(not J.catalogRows[2].art:IsShown(),"missing native instance artwork has a text-only entry")
    equal(J.catalogRows[2].art.texture,nil,"missing art is never replaced with invented pictures")
    check(not J.catalogRows[2].pictureFrame[1].shown,"missing artwork does not leave an empty gold panel")
    check(not J.bossScroll:IsShown()and not J.contentScroll:IsShown(),"catalog does not overlap the boss/detail pages")
    check(not J.lootHeading:IsShown()and not J.mapButton:IsShown()and not J.backButton:IsShown(),"boss actions are absent from catalog")
    equal(s.itemReads+s.lootReads,0,"catalog performs no boss/item/loot enumeration")
    local frame=J.frame
    J.catalogRows[1].scripts.OnClick(J.catalogRows[1])
    equal(J.frame,frame,"selecting an instance reuses the same Guide window")
    equal(J.view,"details","instance card opens its boss list and detail page")
    equal(J.breadcrumb.text,">  Example dungeon","breadcrumb identifies the selected instance")
    check(J.bossScroll:IsShown()and not J.catalogScroll:IsShown(),"details replace catalog within the same frame")
    J.catalogButton.scripts.OnClick()
    equal(J.view,"catalog","Dungeons breadcrumb returns to the catalog")
    equal(J.stop,nil,"returning to catalog clears stale selected boss actions")
    check(J:OpenCatalog("raids"),"actual raid category can be opened")
    equal(#J.catalogEntries,1,"raid category uses the actual raid flag")
    equal(J.catalogRows[1].levels.text,"60","single-level raid range is not duplicated")
    check(J.raidsButton:IsShown(),"Raid selector exists only when raids are in the catalog")
    J.catalogRows[1].scripts.OnClick(J.catalogRows[1])
    equal(J.dungeonID,"raid","real raid entry is selectable without a synthetic catalog")
    equal(s.nativeWrites,0,"catalog browsing never changes Blizzard's journal owner or filters")
    scenarios=scenarios+1
end

do
    local J,PC,s=setup()
    s.instances[389]=SECRET;s.instanceArt[42]=SECRET
    check(J:OpenCatalog(),"catalog remains usable with unavailable native mappings/art")
    check(not J.catalogRows[1].art:IsShown()and not J.catalogRows[2].art:IsShown(),"restricted values cannot become artwork or inferred assets")
    equal(s.instanceInfoReads,1,"restricted native instance ID is never used for another API call")
    local original=s.catalog[1]
    s.catalog={original}
    for index=2,29 do s.catalog[index]={id="known-"..index,name="Known dungeon "..index,levels={20,30},floorIDs={11},instanceID=1000+index}end
    J:OpenCatalog()
    equal(#J.catalogEntries,29,"catalog includes every supplied Forever dungeon, beyond the viewport")
    check(J.catalogScroll.ScrollBar:IsShown(),"catalog overflow has a native scrollbar")
    check(not J.raidsButton:IsShown(),"no synthetic raid section appears without real raid data")
    s.catalog={original};J:OpenCatalog()
    check(not J.catalogScroll.ScrollBar:IsShown(),"short catalog hides redundant scroll controls")
    check(not J.catalogRows[2]:IsShown()and J.catalogRows[2].dungeon==nil,"reused hidden cards release old instance targets")
    scenarios=scenarios+1
end

do
    local J,PC,s=setup();assert(J:Open("one",s.a))
    local before=J.stop
    local ok,selected=pcall(J.SelectBoss,J,nil)
    check(ok and selected==false,"invalid public boss selection fails without a Lua error")
    s.failDetails=true
    check(not J:SelectBoss(s.b),"failed detail lookup does not commit selection")
    equal(J.stop,before,"selected boss remains coherent after failure")
    check(not J:Open("one",s.b),"opening propagates failed detail lookup")
    equal(J.bossTitle.text,"Boss A","failed opening cannot relabel stale content")
    scenarios=scenarios+1
end

do
    local J,PC,s=setup();assert(J:Open("one",s.a))
    equal(J.SetTab,nil,"ability view cannot be reopened programmatically")
    equal(J.abilityRows,nil,"ability rows are never allocated")
    equal(J.tabButtons,nil,"no redundant loot or ability toggle remains")
    equal(J.lootHeading.text,"Loot","loot has a plain heading instead of a one-page toggle")
    J.details.abilities=nil
    J:RenderContent()
    equal(#shownLoot(J),3,"loot display does not depend on an ability list")
    equal(J.context.text,"","removed ability instructions cannot appear")
    scenarios=scenarios+1
end

do
    local J,PC,s=setup()
    s.nativeLoot={
        {itemID=101,encounterID=501,name="Native axe",link="item:101:native",icon=9001,slot="Weapon"},
        {itemID=999,encounterID=999,name="Wrong boss",slot="Head"},
        {itemID=104,encounterID=502,name="Shared boots",slot="Feet"},SECRET,
    }
    s.shared[3]={s.nativeLoot[3],{itemID=104,encounterID=501,name="Shared boots",slot="Feet"}}
    assert(J:Open("one",s.a))
    equal(#J.loot,4,"exact native loot, shared attribution and static references join")
    local byID={};for _,row in ipairs(J.loot)do byID[row.itemID]=row end
    equal(byID[101].name,"Native axe","exact native item replaces static duplicate")
    check(not byID[101].reference,"native provenance is preserved")
    check(not byID[102].reference and not byID[103].reference,"confirmed observations carry no unconfirmed marker")
    check(byID[104]and not byID[104].reference,"secondary shared-boss attribution is supported")
    equal(byID[999],nil,"another boss's currently loaded loot is never shown")
    equal(J.status.text,"","native context does not add a persistent footer")
    check(J.lootContext:find("Confirmed drops",1,true),"guide identifies the confirmed displayed data")
    equal(s.nativeOpens,0,"own loot browsing never opens or selects the native journal")
    J.nativeButton.scripts.OnClick()
    equal(s.nativeOpens,1,"only explicit native action opens Blizzard's journal")
    scenarios=scenarios+1
end

do
    local J,PC,s=setup()
    PC.Data.GuideBosses.one["boss-a"].sourceKey="ATT:ragefire chasm.lua:n:11517"
    assert(J:Open("one",s.a))
    check(J.filters.button:IsShown() and J.allButton:IsShown(),"item filters and instance scope share the loot header")
    check(not J.filters.reset:IsShown(),"the initial view has no active filters")
    equal(J.status.text,"","loot has no reference coverage footer")
    check(J.lootContext:find("Confirmed drops",1,true),"only confirmed drops enter item tooltips")
    J.filters:Change("slot",1)
    equal(#shownLoot(J),1,"slot selects a single helmet without a name")
    equal(shownLoot(J)[1].itemID,102,"uses the inventory slot, not localized display text")
    J.filters:Change("reset")
    equal(#shownLoot(J),3,"reset restores the full boss list")
    equal(s.specReads or 0,0,"no Retail spec queries")
    equal(s.classReads or 0,0,"no native class filter changes")
    for _,row in ipairs(J.lootRows)do
        if row:IsShown()then check(not row.slot.text:find("Reference",1,true),"ordinary item rows show no repetitive reference suffix")end
    end
    local lines={}
    GameTooltip={SetOwner=function()end,SetHyperlink=function()end,SetText=function(_,v)lines[#lines+1]=v end,
        AddLine=function(_,v)lines[#lines+1]=v end,Show=function()end,Hide=function()end}
    J.lootRows[1].scripts.OnEnter(J.lootRows[1])
    local text=table.concat(lines,"\n")
    check(not text:find("Unconfirmed reference drop",1,true),"shown item is not an unconfirmed reference")
    check(not text:find("ATT:",1,true),"item hover omits raw ATT source identifiers")
    equal(J.lootRows[1].item.sourceKey,"ATT:ragefire chasm.lua:n:11517","source attribution remains in internal metadata")
    scenarios=scenarios+1
end

do
    local J,PC,s=setup()
    PC.ItemFacts={
        [101]={kind=2,sub=0,slot=13,mask=79,stats="S"},
        [102]={kind=4,sub=2,slot=1,mask=1103},
        [103]={kind=4,sub=2,slot=10,mask=1103},
        [104]={kind=4,sub=3,slot=8,mask=71},
    }
    s.nativeLoot={{itemID=104,encounterID=501,name="Boots"},{itemID=199,encounterID=900}}
    s.shared[1]={s.nativeLoot[1],{itemID=104,encounterID=502,name="Boots"}}
    local calls=0
    C_Item.GetItemStats=function(link)
        calls=calls+1
        if link=="item:102" then return {ITEM_MOD_NATURE_DAMAGE_DONE_SHORT=12} end
        if link=="item:103" then return {ITEM_MOD_SPELL_HEALING_DONE_SHORT=24,ITEM_MOD_INTELLECT_SHORT=5} end
    end
    assert(J:Open("one"))
    s.lootReads=0;J.allButton.scripts.OnClick()
    equal(s.lootReads,3,"one native list read including a shared attribution")
    equal(#J.loot,4,"the instance view coalesces shared drops without unrelated encounters")
    equal(J.loot[1].bossNames,"Boss A, Boss B","both sources are listed")
    equal(calls,0,"no stats read without a spec")
    J.filters:Change("class",11)
    equal(#shownLoot(J),2,"druid proficiencies exclude axes and mail")
    equal(calls,0,"class alone uses proficiencies")
    J.filters:Change("class",11,1)
    equal(shownLoot(J)[1].itemID,102,"nature damage suggests Balance")
    equal(#shownLoot(J),1,"pure healing is not suggested for Balance")
    check(J.status.text:find("Balance (suggested)",1,true),"the filter identifies recommendations")
    J.filters:Change("class",11,3)
    equal(shownLoot(J)[1].itemID,103,"healing suggests Restoration")
    equal(calls,2,"switching talent trees reuses stats")
    C_Item.GetItemStats=function()return {ITEM_MOD_STAMINA_SHORT=2} end
    s.events.GET_ITEM_INFO_RECEIVED("GET_ITEM_INFO_RECEIVED",103,true);flush(s)
    equal(#shownLoot(J),0,"updated neutral gear has no specific recommendation")
    equal(J.filters.unrated,1,"unrated gear is counted")
    J.bossRows[2].scripts.OnClick(J.bossRows[2])
    check(not J.allBosses and J.filters.spec==3,"boss selection narrows scope and retains filters")
    J.filters:Change("reset")
    equal(#shownLoot(J),1,"reset keeps the boss selection")
    equal(s.nativeWrites,0,"instance browsing never mutates the journal")
    scenarios=scenarios+1
end

do
    local J,PC,s=setup()
    PC.Data.GuideBosses.one['boss-a']={creatureID=12345,itemIDs={},lootUnavailable=true,sourceKey="NPC-only reference"}
    local previous=PC.Dungeons.GetEncounterDetails
    PC.Dungeons.GetEncounterDetails=function(...)
        local details=previous(...);details.journalEncounterID=nil;return details
    end
    assert(J:Open("one",s.a))
    equal(#J.loot,0,"an NPC-only reference cannot invent boss loot")
    check(J.body.text:find("No loot data is recorded",1,true),"missing loot remains explicitly unknown")
    check(J.body.text:find("remain unknown",1,true),"missing records do not claim a boss has no drops")
    check(not J.nativeButton:IsShown(),"missing native entry leaves no dead open action")
    equal(J.status.text,"","missing loot has no fictitious reference-drop caption")
    PC.Dungeons.GetEncounterDetails=previous
    PC.Data.GuideBosses.one['boss-a']=nil
    J:SelectBoss(s.a)
    check(J.body.text:find("No matching loot is currently loaded",1,true),"native unloaded state is distinguished from absent reference data")
    scenarios=scenarios+1
end

do
    local J,PC,s=setup();assert(J:Open("one",s.a))
    local reads=s.itemReads+s.lootReads+s.dataReads
    s.events.GET_ITEM_INFO_RECEIVED("GET_ITEM_INFO_RECEIVED",9999,true)
    s.events.GET_ITEM_INFO_RECEIVED("GET_ITEM_INFO_RECEIVED",101,false)
    equal(s.itemReads+s.lootReads+s.dataReads,reads,"unrelated or failed item updates perform no work")
    s.events.GET_ITEM_INFO_RECEIVED("GET_ITEM_INFO_RECEIVED",101,true)
    s.events.EJ_LOOT_DATA_RECIEVED()
    equal(#s.timers,1,"current loot refreshes coalesce")
    flush(s)
    check(s.itemReads+s.lootReads+s.dataReads>reads,"current item's useful metadata refreshes")
    local previous=s.itemReads
    s.events.GET_ITEM_INFO_RECEIVED("GET_ITEM_INFO_RECEIVED",101,true)
    s.events.GET_ITEM_INFO_RECEIVED("GET_ITEM_INFO_RECEIVED",101,true)
    flush(s)
    equal(s.itemReads,previous+1,"duplicate item notifications refresh only the affected item once")
    J:SelectBoss(s.b);reads=s.itemReads+s.lootReads+s.dataReads
    s.events.GET_ITEM_INFO_RECEIVED("GET_ITEM_INFO_RECEIVED",101,true);flush(s)
    equal(s.itemReads+s.lootReads+s.dataReads,reads,"old boss item cannot refresh another boss")
    s.events.EJ_LOOT_DATA_RECIEVED()
    J:OpenCatalog();reads=s.itemReads+s.lootReads+s.dataReads
    flush(s);s.events.GET_ITEM_INFO_RECEIVED("GET_ITEM_INFO_RECEIVED",104,true)
    equal(s.itemReads+s.lootReads+s.dataReads,reads,"returning to catalog cancels pending boss work")
    J:Open("one",s.a);J:Close();reads=s.itemReads+s.lootReads+s.dataReads
    s.events.EJ_LOOT_DATA_RECIEVED();flush(s)
    equal(s.itemReads+s.lootReads+s.dataReads,reads,"closed Guide performs no loot refresh")
    scenarios=scenarios+1
end

do
    local J,PC,s=setup();assert(J:OpenCatalog())
    PC.db.showDungeonJournal=false;s.callbacks.SETTINGS_CHANGED("showDungeonJournal")
    check(not J.frame:IsShown(),"independent Guide switch closes the same surface")
    local reads=s.itemReads+s.lootReads+s.dataReads+s.instanceReads
    check(not J:OpenCatalog()and not J:Open("one",s.a),"disabled Guide cannot open either surface")
    s.events.EJ_LOOT_DATA_RECIEVED();flush(s)
    equal(s.itemReads+s.lootReads+s.dataReads+s.instanceReads,reads,"disabled Guide has no data/art work")
    PC.db.showDungeonJournal=true;s.combat=true
    check(not J:OpenCatalog()and not J:Open("one",s.a),"combat blocks either Guide surface")
    equal(s.itemReads+s.lootReads+s.dataReads+s.instanceReads,reads,"blocked actions do not scan anything")
    scenarios=scenarios+1
end

do
    local J,PC,s=setup();s.a.iconImage=98765;assert(J:Open("one",s.a))
    equal(J.body.style,"GameFontBlack","paper text uses native book body font")
    equal(J.bossRows[1].width,325,"boss row preserves native artwork width")
    equal(J.bossRows[1].height,55,"boss row preserves native artwork height")
    equal(J.bossRows[1].portrait.width,52,"native boss illustration uses its square face crop")
    equal(J.bossRows[1].portrait.height,52,"face crop remains square inside the circle")
    equal(J.bossRows[1].portrait.texCoord[1],.25,"rectangular illustration has a centered square crop")
    equal(J.bossRows[1].portrait.texCoord[2],.75,"center crop keeps the original image aspect ratio")
    equal(J.bossRows[1].portrait.point[1],"CENTER","portrait uses explicit circle-center alignment")
    equal(J.bossRows[1].portrait.point[3],"TOPLEFT","portrait center uses native row coordinates")
    equal(J.bossRows[1].portrait.point[4],36,"portrait aligns to the native recess center horizontally")
    equal(J.bossRows[1].portrait.point[5],-36,"portrait aligns to the native recess center vertically")
    equal(J.bossRows[1].portrait.mask,J.bossRows[1].portraitMask,"actual portrait has a circular mask")
    equal(J.bossRows[1].portraitMask.allPointsTarget,J.bossRows[1].portrait,"mask follows the portrait exactly")
    check(not J.bossRows[2].portrait:IsShown(),"unknown boss has a name-only row rather than a made-up portrait")
    equal(J.bossRows[2].portrait.texture,nil,"unknown portrait has no placeholder picture")
    check(J.bossRows[1].name.color[1]>.8 and J.bossRows[2].name.color[1]>.8,"brown boss rows retain readable gold labels")
    s.nativePortrait=true;J:SelectBoss(s.a)
    equal(J.bossRows[1].portrait.portraitDisplay,777,"addressed native display wins over its illustration")
    equal(J.bossRows[1].portrait.texCoord[2],1,"generated portrait uses its complete square image")
    s.portraitFails=true;J:SelectBoss(s.a)
    equal(J.bossRows[1].portrait.portraitDisplay,777,"refresh retains a successfully bound portrait instead of clearing the loading surface")
    SetPortraitTextureFromCreatureDisplayID=function()return false end
    J:SelectBoss(s.a)
    equal(J.bossRows[1].portrait.texture,98765,"a failed display renderer can still use the actual native illustration")
    equal(J.bossRows[1].portrait.texCoord[2],.75,"illustration fallback restores its own center crop")
    scenarios=scenarios+1
end

do
    local J,PC,s=setup();assert(J:Open("one",s.a))
    local title=J.bossTitle.point
    equal(title[1],"TOPLEFT","boss heading has an explicit page anchor")
    equal(title[2],J.frame,"right page heading anchors to the book itself")
    check(title[4]>J.frame.width/2+20,"boss heading begins on the right page beyond the crease")
    local top=J.contentScroll.points[1]
    equal(top[2],J.frame,"loot viewport uses the book coordinate system")
    equal(top[4],title[4],"loot column aligns with its right-page boss heading")
    check(top[4]+J.contentScroll.width<J.frame.width-20,"loot viewport remains inside right book margin")
    check(J.content.width<=J.contentScroll.width,"loot child fits its right-page viewport")
    for _,row in ipairs(J.lootRows)do
        check(row.width<=J.content.width,"loot row cannot cross the right page edge")
        check(row.name.width+55<=row.width,"item name remains inside its own row")
    end
    for _,row in ipairs(J.bossRows)do
        equal(row.name.point[2],row,"boss name anchors to its own row")
        equal(row.name.point[4],70,"boss name always clears the reserved portrait slot")
    end
    scenarios=scenarios+1
end

do
    local J,PC,s=setup()
    s.instances={}
    PC.Data.GuideArt={instances={one={texture="Interface\\LFGFrame\\Known-Dungeon",texCoord={.1,.9,.2,.8}}},
        bosses={[12345]={displayID=6789,confirmed=true},[23456]={confirmed=true,texture=45678,texCoord={.2,.8,.1,.9}}}}
    J:OpenCatalog()
    equal(J.catalogRows[1].art.texture,"Interface\\LFGFrame\\Known-Dungeon","verified static client art fills absent native journal mapping")
    equal(J.catalogRows[1].art.texCoord[1],.1,"static instance artwork uses its source crop")
    check(not J.catalogRows[2].art:IsShown(),"missing static and native artwork never invents a picture")
    J:Open("one",s.a)
    equal(J.bossRows[1].portrait.portraitDisplay,6789,"NPC identity joins to an actual creature display ID")
    equal(J.bossRows[2].portrait.texture,45678,"verified static portrait texture is supported")
    equal(J.bossRows[2].portrait.width,52,"static square portrait keeps the reserved face dimensions")
    equal(J.bossRows[2].portrait.texCoord[1],.2,"static portrait crop is retained")
    s.nativePortrait=true;J:SelectBoss(s.a)
    equal(J.bossRows[1].portrait.portraitDisplay,777,"native addressed portrait wins an existing static reference")
    PC.Data.GuideArt.bosses[23456]={displayID=SECRET,texture=SECRET}
    J:RenderBosses()
    check(not J.bossRows[2].portrait:IsShown(),"restricted artwork metadata never becomes a display query")
    equal(J.bossRows[2].name.point[4],70,"missing portrait never moves its name into the decorative image slot")
    scenarios=scenarios+1
end

do
    local J,PC,s=setup();s.instances={}
    PC.Data.GuideArt={instances={one={mapFloorID=77}}}
    PC.DungeonData={floors={[77]={tiles={
        {9001,100,50,200,100,0,0,0,1,1,0,1,1,0},
        {9002,300,50,100,100,.1,.2,.3,.4,.5,.6,.7,.8,2},
        {SECRET,0,0,10,10,0,0,0,1,1,0,1,1,0},
    }}}}
    J:OpenCatalog()
    local row=J.catalogRows[1]
    check(row.mapPreview and row.mapPreview:IsShown(),"custom instance shows its actual floor map thumbnail")
    equal(row.mapPreview.width,174,"map thumbnail uses the real card artwork width")
    equal(row.mapPreview.height,96,"map thumbnail uses the real card artwork height")
    check(row.mapPreview.clipsChildren,"map tiles are clipped within their own card")
    equal(row.mapPreviewFloorID,77,"thumbnail retains its actual floor identity")
    equal(#row.mapTextures,2,"invalid file identifiers never allocate fake map tiles")
    equal(row.mapTextures[1].texture,9001,"first map thumbnail tile uses its original client file ID")
    equal(row.mapTextures[2].texture,9002,"second map thumbnail tile uses its original client file ID")
    local first,second=row.mapTextures[1],row.mapTextures[2]
    check(math.abs(first.width-116)<.0001,"uniform map fit uses actual tile-rectangle union")
    check(math.abs(first.height-58)<.0001,"map fit preserves aspect ratio")
    check(math.abs(second.width-58)<.0001,"adjacent map tile shares the exact same scale")
    check(math.abs(first.point[4])<.0001,"map thumbnail starts at the left card edge")
    check(math.abs(first.point[5]+19)<.0001,"vertical free space is centered without stretching")
    check(math.abs(second.point[4]-116)<.0001,"adjacent tile keeps its relative source offset")
    equal(second.texCoord[1],.1,"source UVs are copied without a guessed crop")
    equal(second.texCoord[8],.8,"all eight rotated source UV values are preserved")
    equal(second.sublevel,2,"source tile ordering is retained")
    check(row.labelLayer:GetFrameLevel()>row.mapPreview:GetFrameLevel(),"card labels stay above the clipped map child")
    local frameCount=s.frames
    J:RenderCatalog()
    equal(s.frames,frameCount,"reopening a map card reuses its frame pool")
    equal(#row.mapTextures,2,"reopening a map card reuses its texture pool")
    s.instanceArt[42]=12346;PC.Data.GuideArt.instances.one=nil
    J:OpenCatalog()
    check(not row.mapPreview:IsShown(),"a reused card without a map releases its old preview")
    equal(row.mapTextures[1].texture,nil,"released map tiles retain no stale image")
    equal(row.mapPreviewFloorID,nil,"released card retains no stale floor")
    PC.Data.GuideArt.instances.one={mapFloorID=88};PC.DungeonData.floors[88]={tiles={{0,0,0,20,20,0,0,0,1,1,0,1,1,0}}}
    J:OpenCatalog()
    check(not row.mapPreview:IsShown(),"missing actual map files leave an honest text-only card")
    equal(s.nativeWrites,0,"thumbnail never opens or mutates any native map or journal")
    scenarios=scenarios+1
end

do
    local J,PC,s=setup();s.instances={}
    assert(loadfile("PahnsCodex/Data/Dungeons.lua"))("PahnsCodex",PC)
    assert(loadfile("PahnsCodex/Data/GuideArt.lua"))("PahnsCodex",PC)
    s.catalog=PC.DungeonData.dungeons
    local seen,scenic,maps={},0,0
    local expectedLoading={hallofthanes=7963781,dalaran=7963775,excavationsite=7963777,ruinsoflordaeron=7963782,
        drownedcity=7963741,kroldok=7963780,alcazprison=7963734,blackmawhold=7963784,shapersterrace=7963783,barrowdeeps=7963774,hyjalsummit=7963778}
    for _,category in ipairs({"dungeons","raids"})do
        check(J:OpenCatalog(category),"actual instance category opens with original client representations")
        for index=1,#J.catalogEntries do
            local row=J.catalogRows[index]
            local preview=row.mapPreview and row.mapPreview:IsShown()
            check(row.art:IsShown() or preview,"every actual instance has a real client representation: "..row.dungeon.id)
            equal(row.art.width,174,"every dungeon and raid image uses one common width")
            equal(row.art.height,96,"every dungeon and raid image uses one common height")
            if expectedLoading[row.dungeon.id] then
                equal(row.art.texture,expectedLoading[row.dungeon.id],"exact Forever dungeon uses its own installed loading screen")
                local crop=row.art.texCoord
                check(crop[3]>.159 and crop[4]<.841,"native loading-screen letterboxes are outside the preview")
                check(math.abs((crop[2]-crop[1])*2992/((crop[4]-crop[3])*1684)-174/96)<.000001,
                    "native scene fills uniform card without stretching")
            end
            if row.art:IsShown() then scenic=scenic+1 else maps=maps+1 end
            seen[row.dungeon.id]=true
            if preview then
                for _,texture in ipairs(row.mapTextures)do
                    if texture:IsShown() then
                        check(texture.width>0 and texture.height>0,"actual map tile has positive fitted size")
                        check(texture.point[4]>=-.0001 and texture.point[4]+texture.width<=174.0001,"actual tile stays within thumbnail horizontal bounds")
                        check(-texture.point[5]>=-.0001 and -texture.point[5]+texture.height<=96.0001,"actual tile stays within thumbnail vertical bounds")
                    end
                end
            end
        end
    end
    equal(scenic,43,"verified scenic cards cover every classic and Forever dungeon and raid")
    equal(maps,0,"all eleven new Forever instances have their own genuine loading screen")
    local count=0;for _ in pairs(seen)do count=count+1 end
    equal(count,43,"both categories collectively retain all actual instance identities")
    equal(s.nativeWrites,0,"actual map thumbnails never change native journal selection")
    equal(J:GetInstanceArt({id="hallofthanes",instanceID=99999}),nil,"a reused label cannot bind a different instance to Thanes artwork")
    scenarios=scenarios+1
end

do
    local J,PC,s=setup();s.instances={}
    PC.Data.GuideArt={instances={one={texture="Interface\\LFGFrame\\Verified-Scenic",mapFloorID=10}}}
    PC.DungeonData={floors={[10]={tiles={{9901,0,0,256,128,0,0,0,1,1,0,1,1,0}}}}}
    J:OpenCatalog()
    local row=J.catalogRows[1]
    check(row.art:IsShown(),"resolved scenic client texture remains the preferred card image")
    equal(row.art.texture,"Interface\\LFGFrame\\Verified-Scenic","preferred scenic image is unchanged")
    check(not row.mapPreview or not row.mapPreview:IsShown(),"valid scene does not allocate or draw a map preview")
    row.art.GetTextureFileID=function()return 0 end
    J:RenderCatalog()
    check(not row.art:IsShown(),"a client-unregistered scenic image is not treated as an available picture")
    check(row.mapPreview:IsShown(),"missing scenic client image falls back to the same dungeon's actual map")
    equal(row.mapPreviewFloorID,10,"fallback uses the descriptor's real first floor")
    equal(row.mapTextures[1].texture,9901,"fallback draws the original map tile rather than a placeholder")
    row.art.GetTextureFileID=function()return 23456 end
    J:RenderCatalog()
    check(row.art:IsShown()and not row.mapPreview:IsShown(),"a subsequently available scene replaces the map cleanly")
    equal(row.mapTextures[1].texture,nil,"scene restoration releases unused map imagery")
    PC.Data.GuideArt.instances.one=nil;s.instances[389]=41
    row.art.GetTextureFileID=function()return 0 end
    J:RenderCatalog()
    check(row.mapPreview:IsShown(),"an unavailable native-journal image also falls back to the actual first floor")
    equal(row.mapPreviewFloorID,10,"native-art fallback never borrows a different dungeon floor")
    equal(s.nativeWrites,0,"missing client art never changes native map or journal state")
    scenarios=scenarios+1
end


do
    local J,PC,s=setup()
    -- Both catalog categories overflow, so returning must retain each list's
    -- actual position instead of merely reopening a short first page.
    for index=2,20 do
        s.catalog[#s.catalog+1]={id="dungeon-"..index,name="Dungeon "..index,floorIDs={11},levels={20,30}}
        s.catalog[#s.catalog+1]={id="raid-"..index,name="Raid "..index,raid=true,floorIDs={11},levels={60,60}}
    end
    assert(J:OpenCatalog())
    J.catalogScroll:SetVerticalScroll(123)
    J.catalogRows[1].scripts.OnClick(J.catalogRows[1])
    equal(J.backButton.text,"Back","details have an explicit localized return action")
    check(J.backButton:IsShown(),"Back is visible while viewing a dungeon")
    equal(J.backButton.point[1],"BOTTOMLEFT","Back remains outside the scrolling boss list")
    J.backButton.scripts.OnClick()
    equal(J.view,"catalog","Back returns to the actual instance catalog")
    equal(J.catalogKind,"dungeons","dungeon return selects Dungeons")
    equal(J.catalogScroll:GetVerticalScroll(),123,"dungeon return restores its catalog position")
    check(not J.backButton:IsShown(),"catalog itself has no dead Back action")
    equal(J.currentItemIDs,nil,"return releases pending loot targets")
    J.raidsButton.scripts.OnClick()
    J.catalogScroll:SetVerticalScroll(127)
    J.catalogRows[1].scripts.OnClick(J.catalogRows[1])
    equal(J.returnCatalogKind,"raids","selected raid defines the return category")
    equal(J.catalogButton.text,"Raids","upper breadcrumb also identifies raid catalog")
    J.backButton.scripts.OnClick()
    equal(J.catalogKind,"raids","raid Back never jumps to dungeon list")
    equal(J.catalogScroll:GetVerticalScroll(),127,"raid return restores its own catalog position")
    J.catalogButton.scripts.OnClick()
    equal(J.catalogKind,"dungeons","catalog Dungeons selector still changes category")
    equal(J.catalogScroll:GetVerticalScroll(),123,"switching categories restores their independent positions")
    assert(J:Open("raid"))
    s.combat=true;J.backButton.scripts.OnClick()
    equal(J.view,"details","combat does not run a catalog mutation through Back")
    s.combat=false;J.catalogButton.scripts.OnClick()
    equal(J.catalogKind,"raids","direct raid opening has the same correct return breadcrumb")
    scenarios=scenarios+1
end

do
    local J,PC,s=setup("deDE")
    assert(J:Open("one"))
    equal(J.backButton.text,"Back","German client still receives the English addon Back label")
    equal(J.lootHeading.text,"Loot","loot-only heading remains English")
    scenarios=scenarios+1
end

do
    local J,PC,s=setup()
    PC.Data.GuideArt={bosses={
        [12345]={displayID=11,confirmed=true},[56789]={displayID=22,confirmed=true}},
        routeBosses={one={['boss-b']={displayID=33,creatureID=23456,confirmed=true}}}}
    local previous=PC.Dungeons.GetEncounterDetails
    PC.Dungeons.GetEncounterDetails=function(...)
        local details=previous(...)
        local _,_,boss=...
        if boss==s.a then details.creatureID=56789 else details.journalEncounterID=nil end
        return details
    end
    assert(J:Open("one",s.a))
    equal(J.bossRows[1].portrait.portraitDisplay,22,"explicit current creature identity precedes historical reference identity")
    equal(J.bossRows[2].portrait.portraitDisplay,33,"exact route identity supplies a verified missing portrait")
    PC.Data.GuideArt.routeBosses.one['boss-b']={displayID=SECRET,texture=SECRET}
    J:RenderBosses()
    check(not J.bossRows[2].portrait:IsShown(),"restricted route portrait cannot trigger a display render")
    PC.Data.GuideArt.routeBosses.one['boss-b']={displayID=33,creatureID=23456,confirmed=true}
    s.b.creatureID=999999
    J:RenderBosses()
    check(not J.bossRows[2].portrait:IsShown(),"a differing explicit creature identity cannot borrow the route's historical portrait")
    s.b.creatureID=nil
    s.portraitFails=true;SetPortraitTextureFromCreatureDisplayID=function()return false end;J:RenderBosses()
    check(not J.bossRows[2].portrait:IsShown(),"renderer rejection leaves unknown art empty rather than showing a stale portrait")
    equal(J.bossRows[2].portrait.texture,nil,"failed portrait has no placeholder or old image")
    scenarios=scenarios+1
end

do
    local J,PC,s=setup()
    equal(s.backgroundLoads,nil,"initializing the guide loads no decorative image")
    assert(J:OpenCatalog())
    equal(J.windowBackground,nil,"guide allocates no replacement artwork layer")
    equal(J.parchment.texture,"Interface\\EncounterJournal\\UI-EJ-JournalBG","guide reuses the original parchment's colour and grain")
    check(J.parchment.texCoord[1]>0 and J.parchment.texCoord[2]<.33,"paper crop excludes outer edges and the central fold")
    check(J.parchment.points[1][3]>J.catalogButton.point[3],"parchment extends above the tabs to the title strip")
    equal(J.parchment.shown,true,"dungeon parchment remains visible")
    assert(J:OpenCatalog("raids"))
    equal(J.catalogKind,"raids","raid catalogue remains available")
    equal(J.parchment.shown,true,"raid catalogue uses the same parchment")
    J:RenderCatalog()
    PC.db.windowBackgroundBrightness=.85;s.callbacks.SETTINGS_CHANGED("windowBackgroundBrightness")
    equal(J.parchment.shown,true,"window-art brightness cannot replace guide parchment")
    assert(J:Open("one",s.a))
    equal(J.parchment.shown,true,"boss and loot details retain the same light background")
    assert(J:Back())
    equal(J.parchment.shown,true,"back to catalogue retains parchment")
    PC.db.windowBackgrounds=false;s.callbacks.SETTINGS_CHANGED("windowBackgrounds")
    equal(J.parchment.shown,true,"neutral backgrounds opt-out leaves guide parchment unchanged")
    PC.db.windowBackgrounds=true;s.callbacks.SETTINGS_CHANGED("windowBackgrounds")
    equal(J.parchment.shown,true,"re-enabling other backgrounds cannot add guide scenery")
    J:Close();assert(J:OpenCatalog("raids"))
    equal(J.parchment.shown,true,"reopening raids retains parchment")
    equal(s.backgroundLoads,nil,"guide never requests a bundled window image")
    equal(s.events.PLAYER_ENTERING_WORLD,nil,"guide needs no decorative-image reload event")
    check(J.frame.scripts.OnUpdate==nil,"guide backdrop has no background polling")
    scenarios=scenarios+1
end

do
    local J,PC,s=setup()
    PC.Data.GuideBosses.one['boss-a'].creatureID=7711
    PC.Data.GuideNPCs={[7711]={creatureID=7711,displayID=144475,confirmed=true,itemIDs={101,105},sourceURL="https://www.wowhead.com/forever/npc=7711"}}
    assert(J:Open("one",s.a))
    equal(J.bossRows[1].portrait.portraitDisplay,144475,"verified Forever NPC display is rendered in the actual boss row")
    local seen={}
    for _,row in ipairs(J.loot) do check(not seen[row.itemID],"observed drops deduplicate native and reference items");seen[row.itemID]=true end
    check(seen[105],"previously absent observed Forever drop appears beside existing loot")
    local _,display=J:GetBossArt(s.a,{creatureID=999999,reference=PC.Data.GuideBosses.one['boss-a']})
    check(display~=144475,"an explicit differing NPC cannot borrow another observed model")
    scenarios=scenarios+1
end

do
    local J,PC,s=setup()
    GetLFDChoiceOrder=function()return {77,78}end
    GetLFGDungeonInfo=function(id)
        s.lfgReads=(s.lfgReads or 0)+1
        return id==77 and "Unrelated place" or "Second dungeon",1,1,1,60,1,1,60,0,0,id==77 and 55555 or 88888
    end
    local texture=J:GetInstanceArt(PC.Dungeons:Get("two"))
    equal(texture,88888,"missing scenic card uses exact native dungeonfinder artwork")
    equal(s.lfgReads,2,"native card discovery reads the available choices once")
    J:GetInstanceArt(PC.Dungeons:Get("two"))
    equal(s.lfgReads,2,"repeated cards reuse the explicit-catalogue lookup")
    J.lfgArtCache=nil
    GetLFGDungeonInfo=function(id)return "Second dungeon",1,1,1,60,1,1,60,0,0,id==77 and 11111 or 22222 end
    equal(J:GetInstanceArt(PC.Dungeons:Get("two")),nil,"ambiguous same-name native pictures are not guessed")
    scenarios=scenarios+1
end

do
    local J,PC,s=setup()
    local returns=0
    PC.UI={ShowMain=function()returns=returns+1;J:Close();return true end}
    assert(J:OpenCatalog())
    check(J.mainButton:IsShown(),"catalog offers a direct return to PahnsCodex")
    equal(J.mainButton.point[1],"BOTTOMRIGHT","main-window return stays outside the scrolling catalog")
    J.mainButton.scripts.OnClick()
    equal(returns,1,"return action opens PahnsCodex directly")
    check(not J.frame:IsShown(),"return closes the guide")
    assert(J:Open("one",s.a))
    check(J.mainButton:IsShown(),"boss details also offer a direct main-window return")
    s.combat=true;J.mainButton.scripts.OnClick()
    equal(returns,1,"combat does not switch windows through the return action")
    scenarios=scenarios+1
end

for _,state in ipairs(sessions)do equal(state.nativeWrites,0,"own Guide browsing never mutates native selection/filter ownership")end
do
    local J,PC,s=setup();check(J:Open("one",s.a),"Guide map handoff keeps the selected dungeon")
    PC.Dungeons.Open=function()error("Guide must not use a standalone fallback")end
    local id
    PC.DungeonMap={OpenDungeon=function(_,selected)id=selected;return nil,"Map is disabled"end}
    J.mapButton.scripts.OnClick()
    equal(id,"one","Guide forwards its exact selected dungeon")
    check(J.frame:IsShown(),"failed shared map action leaves Guide available")
    equal(J.status.text,"Map is disabled","native-host failure stays visible")
    PC.DungeonMap.OpenDungeon=function(_,selected)id=selected;return true end
    J.mapButton.scripts.OnClick()
    check(not J.frame:IsShown(),"accepted shared-map request closes the Guide")
    equal(s.nativeWrites,0,"map handoff never changes journal selection")
    scenarios=scenarios+1
end

print("DungeonGuide: "..scenarios.." scenarios, "..assertions.." assertions passed")
