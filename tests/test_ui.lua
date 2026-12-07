-- Main-window workflows against public widget/API stubs; no game-client claim.
local SECRET={}
local assertions,scenarios=0,0
local function check(value,message)
    assertions=assertions+1
    if not value then error(message or "assertion failed",2) end
end
local function equal(actual,expected,message)
    check(actual==expected,(message or "mismatch")..": "..tostring(actual).." ~= "..tostring(expected))
end

local function setup()
    local s={combat=false,timers={},events={},callbacks={},spellReads=0,listReads=0,guideCalls=0,assetReads=0,backgroundLoads=0,windowLoads=0,
        guideOK=true,assetAvailable=true,spellIcons={[1001]=136096,[2001]=136240},
        training={{id=1001,name="Healing Touch",kind="training",known=false,requiredLevel=8}},
        recipes={{id=2001,name="Healing Potion",professionName="Alchemy",known=false}},
        quests={{id=700,title="Quest",level=15,isWatched=false}},
        places={{id="same-npc",mapID=37,x=.2,y=.3,label="Teacher",kind="trainer"},
            {id="same-npc",mapID=38,x=.7,y=.8,label="Teacher",kind="trainer"}}}
    local methods={}
    local function node(kind)
        return setmetatable({kind=kind,shown=true,scripts={},anchors={}}, {__index=methods})
    end
    function methods:SetScript(event,fn) self.scripts[event]=fn end
    function methods:HookScript(event,fn)
        local old=self.scripts[event]
        self.scripts[event]=function(...) if old then old(...) end;fn(...) end
    end
    function methods:Show() local was=self.shown;self.shown=true;if not was and self.scripts.OnShow then self.scripts.OnShow(self) end end
    function methods:Hide() local was=self.shown;self.shown=false;if was and self.scripts.OnHide then self.scripts.OnHide(self) end end
    function methods:IsShown() return self.shown end
    function methods:SetShown(value) if value then self:Show() else self:Hide() end end
    function methods:SetText(text) self.text=text or "";if self.scripts.OnTextChanged then self.scripts.OnTextChanged(self) end end
    function methods:GetText() return self.text or "" end
    function methods:SetEnabled(value) self.enabled=value end
    function methods:SetChecked(value) self.checked=value end
    function methods:GetChecked() return self.checked end
    function methods:SetSize(width,height)
        self.width,self.height=width,height
        if self.scripts.OnSizeChanged then self.scripts.OnSizeChanged(self,width,height) end
    end
    function methods:SetWidth(width) self.width=width end
    function methods:SetHeight(height) self.height=height end
    function methods:GetWidth() return self.width or 100 end
    function methods:GetHeight() return self.height or 100 end
    function methods:SetPoint(...) self.anchors[#self.anchors+1]={...} end
    function methods:GetPoint() return "CENTER",nil,"CENTER",0,0 end
    function methods:ClearAllPoints() self.anchors={} end
    function methods:SetScrollChild(child) self.child=child end
    function methods:GetVerticalScroll() return self.scroll or 0 end
    function methods:SetVerticalScroll(value) self.scroll=value;if self.scripts.OnVerticalScroll then self.scripts.OnVerticalScroll(self,value) end end
    function methods:SetValue(value) self.value=value;if self.scripts.OnValueChanged then self.scripts.OnValueChanged(self,value) end end
    function methods:CreateFontString() return node("FontString") end
    function methods:CreateTexture() return node("Texture") end
    function methods:SetTexture(texture)
        if type(texture)=="string"and texture:find("\\Media\\Classes\\",1,true)then
            s.backgroundLoads=s.backgroundLoads+1
            if not s.assetAvailable then self.texture=nil;return false end
        end
        if type(texture)=="string"and texture:find("\\Media\\Windows\\",1,true)then
            s.windowLoads=s.windowLoads+1
            if not s.assetAvailable then self.texture=nil;return false end
        end
        self.texture=texture
    end
    function methods:SetColorTexture(...) self.fill={...} end
    function methods:GetTextureFileID() s.assetReads=s.assetReads+1;return s.assetAvailable and self.texture and 12345 or 0 end
    function methods:SetTexCoord(...) self.coords={...} end
    function methods:SetAlpha(alpha) self.alpha=alpha end
    function methods:SetVertexColor(...) self.vertexColor={...} end
    function methods:SetDesaturation(value) self.desaturation=value end
    function methods:SetTextColor(...) self.color={...} end
    function methods:IsForbidden() return false end
    for _,name in ipairs({"SetAllPoints","SetJustifyH","SetAutoFocus","SetMaxLetters","ClearFocus","SetFocus","SetWordWrap",
        "SetFrameStrata","SetMovable","SetClampedToScreen","EnableMouse","RegisterForDrag","StartMoving","StopMovingOrSizing",
        "SetHighlightTexture","SetMinMaxValues","SetValueStep","SetObeyStepOnDrag","SetHorizTile","SetVertTile",
        "RegisterForClicks","SetBackdropColor","SetBackdropBorderColor","SetParent","SetFrameLevel","SetIgnoreParentScale","SetHitRectInsets"})do
        methods[name]=function()end
    end
    CreateFrame=function(kind,name,parent,template)
        local result=node(kind);result.name,result.parent,result.template=name,parent,template
        if template=="BasicFrameTemplateWithInset" then
            result.TitleText=node("FontString");result.Bg=node("Texture");result.Inset=node("Frame");result.Inset.Bg=node("Texture")
        end
        return result
    end
    GetLocale=function()return "enUS"end
    UIParent=node("Frame");UISpecialFrames={};WorldMapFrame=nil;GameTooltip=nil
    C_Timer={After=function(_,fn)s.timers[#s.timers+1]=fn end}
    C_Spell={GetSpellTexture=function(id)s.spellReads=s.spellReads+1;return s.spellIcons[id]end}
    GetSpellTexture=nil
    local PC={name="PahnsCodex",db={mapScale=1,navigationScale=1,pinScale=1,maxPins=100,fogOpacity=.35,
        questDisplayMode="active",recipeDisplayMode="missing",trainerClassBackground=true,trainerBackgroundBrightness=.65,
        windowBackgrounds=true,windowBackgroundBrightness=.6,backgroundSaturation=.55,backgroundOpacity=.25},Util={}}
    PC.Util.IsPublic=function(v)return v~=SECRET end
    PC.Util.IsNumber=function(v)return v~=SECRET and type(v)=="number" and v==v and math.abs(v)~=math.huge end
    PC.Util.IsInteger=function(v)return PC.Util.IsNumber(v) and v%1==0 end
    PC.Util.Text=function(v,fallback)return v~=SECRET and type(v)=="string" and v or fallback or "" end
    function PC:RegisterModule(name,module)self[name]=module end
    function PC:RegisterCallback(topic,fn)s.callbacks[topic]=fn end
    function PC:RegisterEvent(event,fn)s.events[event]=fn end
    function PC:IsCombat()return s.combat end
    function PC:IsFeatureEnabled(key)return self.db.enabled~=false and (not key or self.db[key]~=false) end
    function PC:SetSetting(key,value)self.db[key]=value;if s.callbacks.SETTINGS_CHANGED then s.callbacks.SETTINGS_CHANGED(key) end;return true end
    function PC:GetMapName(id)return "Map "..id end
    function PC:StopOwnNavigation()s.active=nil;return true end
    PC.Waypoints={PeekActive=function()return s.active end,GetActive=function()return s.active end,
        IsEntryEnabled=function(_,entry)
            if entry and entry.id==0 and (entry.kind=="vendor" or entry.kind=="trainer") then return PC:IsFeatureEnabled("enableProfessions") end
            return PC:IsFeatureEnabled("enableWaypoints")
        end,List=function()error("removed target catalogue must not be queried")end,
        NavigatePoint=function(_,mapID,x,y,label,metadata)s.navigation={mapID=mapID,x=x,y=y,label=label,kind=metadata.kind};return true end}
    PC.Quests={List=function()s.listReads=s.listReads+1;return s.quests end,Select=function(_,id)s.selectedQuest=id;return true end,
        Navigate=function(_,id)s.questNavigation=id;return true end,ShowOnMap=function(_,id)s.shownQuest=id;return true end,
        Track=function(_,id)s.tracked=id;return true end,Untrack=function(_,id)s.untracked=id;return true end,
        GetNavigationTarget=function()return s.questTarget end}
    PC.Professions={classToken="DRUID",List=function()s.listReads=s.listReads+1;return s.recipes end,
        ListTraining=function()s.listReads=s.listReads+1;return s.training end,ListTrainers=function()return s.places end,
        MatchesRecipe=function()return true end,GetSummary=function()return "Recipes"end,
        GetRecipeSources=function()return s.places end,GetTrainingSources=function()return s.places end}
    PC.Sources={GetEntries=function()error("removed sources catalogue must not be queried")end}
    PC.Dungeons={List=function()error("main window must not create a second dungeon catalogue")end}
    PC.DungeonGuide={OpenCatalog=function()s.guideCalls=s.guideCalls+1;if s.guideOK then return true end;return nil,"Guide disabled"end}
    PC.Map={ShowPoint=function(_,entry)s.shownPoint=entry;return true end}
    assert(loadfile("PahnsCodex/Core/Backgrounds.lua"))("PahnsCodex",PC)
    assert(loadfile("PahnsCodex/Core/UI.lua"))("PahnsCodex",PC)
    PC.UI:Initialize()
    local function flush()
        local steps=0
        while #s.timers>0 do steps=steps+1;if steps>50 then error("unbounded UI timers")end;table.remove(s.timers,1)()end
    end
    return PC,s,flush
end

do
    local PC,s,flush=setup()
    PC:Open();flush()
    local ui=PC.UI
    equal(ui.tab,"quests","main window starts on quests")
    local count=0
    for _,tab in ipairs({"quests","recipes","trainers","dungeons","settings"})do check(ui.tabButtons[tab],"required tab available");count=count+1 end
    local actual=0;for _ in pairs(ui.tabButtons)do actual=actual+1 end
    equal(actual,count,"exactly five visible main tabs")
    equal(ui.tabButtons.waypoints,nil,"targets tab removed")
    equal(ui.tabButtons.sources,nil,"sources tab removed")
    equal(ui.form,nil,"custom coordinate form not constructed")
    equal(ui.nameInput,nil,"no invented prefilled destination name")
    equal(ui.up,nil,"unused up glyph not constructed")
    equal(ui.down,nil,"unused down glyph not constructed")
    equal(ui.background.fill[1],.035,"quiet solid main-window background")
    equal(ui.background.texture,nil,"main background has no smoky image texture")
    equal(ui.frame.Bg.shown,false,"smoky basic background hidden only on own frame")
    equal(ui.frame.Inset.Bg.shown,false,"own smoky inset background hidden")
    equal(ui.frame.Inset.shown,false,"own native inset cannot cover quiet background")
    equal(ui.activeLabel:GetText(),"","no irrelevant no-destination status")
    equal(ui.activeLabel.shown,false,"empty active-target label hidden")
    equal(ui.stop.shown,false,"stop button hidden without navigation")
    check(not ui:SetTab("sources"),"removed tab cannot be reopened through old key")
    equal(ui.tab,"quests","removed tab rejection does not silently change page")
    check(ui:SetTab("dungeons"),"dungeon tab opens unified guide")
    equal(s.guideCalls,1,"guide catalogue opened exactly once")
    equal(ui.frame.shown,false,"main window closes after successful guide handoff")
    equal(ui.tab,"quests","guide has no duplicate main-window catalogue state")
    PC:Open();s.guideOK=false
    check(not ui:SetTab("dungeons"),"failed guide handoff reports failure")
    equal(ui.frame.shown,true,"failed guide handoff preserves main window")
    equal(ui.status:GetText(),"Guide disabled","guide failure remains readable")
    s.combat=true
    local calls=s.guideCalls
    check(not ui:SetTab("dungeons"),"combat blocks guide transition")
    equal(s.guideCalls,calls,"combat does not call guide API")
    s.combat=false;ui:SetTab("settings");flush()
    equal(#ui.settingsCategories,12,"existing settings categories retained with separate background controls")
    check(ui.checks.trainerClassBackground,"class background is optional")
    ui.settingsCategory="appearance";ui:Refresh()
    check(ui.sliders.trainerBackgroundBrightness.slider:IsShown(),"background brightness is reachable beside the existing optional artwork setting")
    equal(ui.settingsRecipeModes.anchors[1][3],-206,"recipe choices stay below the new brightness control")
    for _,category in ipairs(ui.settingsCategories)do check(#category.keys<=6,"settings category remains compact")end
    scenarios=scenarios+1
end

do
    local PC,s,flush=setup()
    PC:Open();local ui=PC.UI;ui:SetTab("trainers");flush()
    equal(ui.rows[1].icon.texture,136096,"trainer spell has its real native spell icon")
    equal(ui.rows[1].icon.shown,true,"spell icon is visible beside name")
    equal(ui.rows[1].label.anchors[1][2],44,"spell name leaves room for icon")
    equal(ui.windowBackground.shown,true,"bundled druid artwork is optional class decoration")
    equal(ui.windowBackground.texture,"Interface\\AddOns\\PahnsCodex\\Media\\Classes\\Druid.blp","druid decoration uses the approved original forest landscape")
    equal(ui.windowBackground.anchors[1][1],"TOPLEFT","class art starts at the whole window interior")
    equal(ui.windowBackground.anchors[1][2],4,"class art covers the former black left edge")
    equal(ui.windowBackground.anchors[1][3],-24,"class art begins below the native title bar")
    equal(ui.windowBackground.anchors[2][1],"BOTTOMRIGHT","class art extends below the spell list to the bottom edge")
    equal(ui.windowBackground.alpha,.25,"class scene uses actual image opacity over the entire interior")
    equal(ui.frame.alpha or 1,1,"image transparency does not fade the window or its children")
    equal(ui.rows[1].label.alpha or 1,1,"spell text remains opaque")
    equal(ui.windowBackground.vertexColor[1],.65,"one uniform tint keeps the text legible")
    equal(ui.windowBackground.coords[2],1,"opaque square production texture has no transparent padding")
    check(ui.windowBackground.coords[3]>0 and ui.windowBackground.coords[4]<1,"wide window crops the square scene proportionally")
    local visibleRatio=(ui.windowBackground.coords[2]-ui.windowBackground.coords[1])/(ui.windowBackground.coords[4]-ui.windowBackground.coords[3])
    check(math.abs(visibleRatio-(650-8)/(560-28))<.0001,"full-window crop preserves the original illustration proportions")
    local reads,assetReads,loads=s.spellReads,s.assetReads,s.backgroundLoads
    for _=1,5 do ui:Refresh()end
    equal(s.spellReads,reads,"unchanged trainer rows reuse cached public spell artwork")
    equal(s.assetReads,assetReads,"unchanged class artwork does not repeat native resource lookups")
    equal(s.backgroundLoads,loads,"unchanged trainer refreshes do not reload the class image")
    equal(s.assetReads,0,"addon-local art never requires a native CASC texture file ID")
    ui:SetTab("quests");flush()
    equal(ui.rows[1].icon.shown,false,"recycled quest row does not retain trainer symbol")
    equal(ui.rows[1].icon.texture,nil,"recycled row clears old spell texture")
    equal(ui.windowBackground.shown,true,"quest page uses its class-neutral decoration")
    equal(ui.windowBackground.texture,"Interface\\AddOns\\PahnsCodex\\Media\\Windows\\Quests.blp","leaving trainers replaces the class binding with the quest landscape")
    ui:SetTab("trainers");PC:SetSetting("trainerClassBackground",false);flush()
    equal(ui.windowBackground.shown,false,"class artwork can be disabled independently")
    PC:SetSetting("trainerClassBackground",true);s.assetAvailable=false;s.events.PLAYER_ENTERING_WORLD();flush()
    equal(ui.windowBackground.shown,false,"explicit texture-load failure stays hidden")
    s.assetAvailable=true;s.events.PLAYER_ENTERING_WORLD();flush()
    equal(ui.windowBackground.shown,true,"a successfully loaded addon texture can appear after world entry")
    loads=s.backgroundLoads
    s.spellIcons[1001]=SECRET;s.events.SPELL_DATA_LOAD_RESULT();flush()
    equal(ui.rows[1].icon.shown,false,"secret texture is never displayed as a spell icon")
    equal(ui.rows[1].label.anchors[1][2],6,"unknown artwork does not leave empty icon space")
    s.spellIcons[1001]=136097;s.events.SPELLS_CHANGED();flush()
    equal(ui.rows[1].icon.texture,136097,"public spell changes invalidate artwork cache")
    equal(s.backgroundLoads,loads,"learning spells refreshes icons without reloading the decorative landscape")
    PC.Professions.classToken=SECRET;s.events.PLAYER_ENTERING_WORLD();flush()
    equal(ui.windowBackground.shown,false,"secret class identity cannot select class artwork")
    scenarios=scenarios+1
end

do
    local PC,s,flush=setup()
    PC:Open();local ui=PC.UI;ui:SetTab("trainers");flush()
    for token,suffix in pairs({DRUID="Druid",WARRIOR="Warrior",PALADIN="Paladin",HUNTER="Hunter",
        ROGUE="Rogue",PRIEST="Priest",SHAMAN="Shaman",MAGE="Mage",WARLOCK="Warlock"})do
        PC.Professions.classToken=token
        ui:Refresh()
        check(ui.windowBackground.shown,"available class scenery is shown: "..token)
        equal(ui.windowBackground.texture,"Interface\\AddOns\\PahnsCodex\\Media\\Classes\\"..suffix..".blp","class mapping selects its own approved environment")
        check(ui.windowBackground.coords[1]>=0 and ui.windowBackground.coords[2]<=1
            and ui.windowBackground.coords[3]>=0 and ui.windowBackground.coords[4]<=1,
            "whole-window scenery stays inside the source's opaque rectangle")
    end
    ui.frame:SetSize(400,700);ui:Refresh()
    local coords=ui.windowBackground.coords
    equal(coords[3],0,"tall window retains the opaque scene's top")
    equal(coords[4],1,"tall window retains the entire opaque scene height")
    check(coords[1]>0 and coords[2]<1,"tall window uses uniform horizontal cropping")
    check(math.abs((coords[2]-coords[1])/(coords[4]-coords[3])-(400-8)/(700-28))<.0001,
        "tall-window crop retains the original scene proportions")
    PC.Professions.classToken="UNKNOWN";ui:Refresh()
    equal(ui.windowBackground.shown,false,"unknown class never borrows another class scene")
    PC.Professions.classToken="DRUID";ui:Refresh()
    PC:SetSetting("enableProfessions",false);flush()
    equal(ui.windowBackground.shown,false,"disabled trainer feature hides its class decoration")
    scenarios=scenarios+1
end

do
    local PC,s,flush=setup()
    PC:Open();local ui=PC.UI;ui:SetTab("trainers");flush()
    equal(s.backgroundLoads,1,"one character loads only one class landscape")
    ui.frame:Hide()
    equal(ui.windowBackground.texture,nil,"closing the window releases the class texture")
    local loads=s.backgroundLoads
    s.events.SPELLS_CHANGED();s.events.PLAYER_ENTERING_WORLD();flush()
    ui:UpdateBackground()
    equal(s.backgroundLoads,loads,"hidden windows and world events do not preload artwork")
    PC:Open();flush()
    equal(s.backgroundLoads,loads+1,"reopening trainers binds only the current class")
    loads=s.backgroundLoads
    PC:SetSetting("trainerBackgroundBrightness",.85);flush()
    equal(ui.windowBackground.vertexColor[1],.85,"brightness updates the existing texture tint")
    equal(s.backgroundLoads,loads,"brightness does not reload the image")
    PC.db.trainerBackgroundBrightness=SECRET;ui:Refresh()
    equal(ui.windowBackground.vertexColor[1],1,"unreadable brightness preserves original image color while opacity controls visibility")
    PC.Professions.classToken="DEATHKNIGHT";ui:Refresh()
    equal(ui.windowBackground.texture,nil,"unsupported classes never receive another class's picture")
    equal(ui.windowBackground.shown,false,"no unapproved tenth class image is invented")
    check(ui.frame.scripts.OnUpdate==nil,"class decoration creates no background polling")
    scenarios=scenarios+1
end

do
    local PC,s,flush=setup()
    PC:Open();local ui=PC.UI;ui:SetTab("recipes");flush()
    equal(ui.rows[1].icon.texture,136240,"recipe row uses actual native recipe-spell artwork")
    ui.selection=2001;ui:Act("navigate");flush()
    equal(ui.tab,"points","recipe detail opens its source choices")
    equal(ui.returnTab,"recipes","source choice remembers recipe context")
    equal(#ui.entries,2,"same NPC with separate maps retains both source choices")
    check(ui.entries[1].id~=ui.entries[2].id,"source rows remain individually selectable")
    equal(ui.entries[2].sourceEntryID,"same-npc","source identity retained separately from row identity")
    ui.selection=ui.entries[2].id;ui:Act("navigate");flush()
    equal(s.navigation.mapID,38,"recipe choice navigates to exact selected source map")
    equal(s.navigation.x,.7,"recipe choice preserves exact destination coordinate")
    ui:Act("show")
    equal(s.shownPoint.mapID,38,"selected source can be previewed on map")
    equal(ui.frame.shown,false,"map preview closes the main window")
    ui.frame:Show();ui:Act("remove");flush()
    equal(ui.tab,"recipes","back returns to recipe list")
    ui:SetTab("trainers");ui.selection=1001;ui:Act("navigate");flush()
    equal(ui.tab,"points","training spell still exposes trainer locations")
    ui.returnTab="sources";ui:Act("remove");flush()
    equal(ui.tab,"quests","stale removed return page normalizes to quests")
    ui:SetTab("quests");ui.selection=700;ui:Act("remove");flush()
    equal(s.tracked,700,"quest tracking remains available")
    ui:Act("navigate");equal(s.questNavigation,700,"quest navigation remains available")
    s.active={label="Chosen source"};ui:Refresh()
    check(ui.activeLabel:GetText():find("Chosen source",1,true),"real navigation target remains visible")
    equal(ui.stop.shown,true,"real navigation can still be stopped")
    ui.frame:Hide();local reads=s.listReads
    s.callbacks.PROFESSIONS_CHANGED();s.events.SPELLS_CHANGED();flush()
    equal(s.listReads,reads,"hidden main window does not scan catalogue rows")
    ui.tab="waypoints";PC:Open();flush()
    equal(ui.tab,"quests","reopening a stale removed page starts on quests")
    scenarios=scenarios+1
end

do
    local PC,s,flush=setup()
    s.training={}
    for index=1,20 do
        local id=3000+index
        s.training[index]={id=id,name="Training "..index,kind="training",known=false}
        s.spellIcons[id]=140000+index
    end
    PC:Open();local ui=PC.UI;ui:SetTab("trainers");flush()
    equal(#ui.rows,7,"large spell list uses bounded row pool")
    equal(ui.rows[1].icon.texture,140001,"first visible row has matching spell artwork")
    ui.scroll:SetVerticalScroll(40)
    equal(#ui.rows,7,"scrolling reuses existing rows")
    equal(ui.rows[1].entry.id,3002,"scrolled row represents correct spell")
    equal(ui.rows[1].icon.texture,140002,"scrolled row receives correct artwork")
    ui:SetTab("quests");flush()
    equal(ui.rows[2].entry,nil,"unused rows release previous spell record")
    equal(ui.rows[2].icon.texture,nil,"unused rows release prior artwork")
    equal(ui.rows[2].shown,false,"unused rows remain hidden")
    scenarios=scenarios+1
end

do
    local PC,s,flush=setup()
    PC:Open();local ui=PC.UI;ui:SetTab("recipes");ui.selection=2001;ui:Act("navigate");flush()
    ui.selection=ui.entries[1].id;ui:Refresh()
    equal(ui.navigate.enabled,true,"selected source navigation initially enabled")
    equal(ui.show.enabled,true,"selected source map preview initially enabled")
    PC:SetSetting("enableWaypoints",false);flush()
    equal(ui.navigate.enabled,true,"unsaved profession source does not depend on saved-route toggle")
    equal(ui.show.enabled,true,"unsaved source preview stays available without saved routes")
    PC:SetSetting("enableProfessions",false);flush()
    equal(ui.navigate.enabled,false,"disabled source parent disables navigation button")
    equal(ui.show.enabled,false,"disabled source parent disables map button")
    equal(ui.remove.enabled,true,"back remains available when source parent is disabled")
    check(not ui:NavigateDestination(ui:Selected()),"direct source navigation shares button feature gate")
    equal(s.navigation,nil,"disabled source action starts no navigation")
    PC:SetSetting("enabled",false);flush()
    equal(ui.navigate.enabled,false,"master switch disables source navigation")
    equal(ui.show.enabled,false,"master switch disables source map preview")
    equal(ui.remove.enabled,true,"back stays available with master switch off")
    ui:Act("remove");flush()
    equal(ui.tab,"recipes","back leaves disabled source detail")
    PC:SetSetting("enabled",true);PC:SetSetting("enableProfessions",true);flush()
    local source={id="transient",waypointID=0,kind="vendor",mapID=37,x=.2,y=.3}
    check(ui:IsDestinationEnabled(source),"transient source ID zero is independent of saved-route toggle")
    source.waypointID=123
    equal(ui:IsDestinationEnabled(source),false,"saved source waypoint follows saved-route toggle")
    scenarios=scenarios+1
end

do
    local PC,s,flush=setup()
    equal(s.windowLoads,0,"initializing the UI does not load neutral backgrounds")
    PC:Open();flush()
    local ui=PC.UI
    local art=ui.windowBackground
    equal(art.texture,"Interface\\AddOns\\PahnsCodex\\Media\\Windows\\Quests.blp","quests has its approved neutral scene")
    equal(s.windowLoads,1,"opening quests binds only that scene")
    local loads=s.windowLoads
    ui:Refresh();ui.frame:SetSize(700,580);flush()
    equal(s.windowLoads,loads,"list refresh and proportional crop do not reload the background")
    PC:SetSetting("windowBackgroundBrightness",.8);flush()
    equal(art.vertexColor[1],.8,"neutral scene has its own brightness control")
    equal(s.windowLoads,loads,"neutral brightness tints the existing image")
    check(math.abs(art.desaturation-.45)<.0001,"all backgrounds start with reduced color strength")
    PC:SetSetting("backgroundSaturation",.25);flush()
    equal(art.desaturation,.75,"color strength adjusts existing texture rendering")
    equal(s.windowLoads,loads,"color strength does not reload or blur the artwork")
    ui:SetTab("recipes");flush()
    equal(art.desaturation,.75,"recipe tab inherits the common color strength")
    equal(art.texture,"Interface\\AddOns\\PahnsCodex\\Media\\Windows\\Recipes.blp","recipes uses the workshop")
    loads=s.windowLoads
    ui.selection=2001;ui:Act("navigate");flush()
    equal(ui.tab,"points","recipe still opens actual source choices")
    equal(s.windowLoads,loads,"source choices retain the parent recipe image without a reload")
    ui:Act("remove");flush()
    equal(s.windowLoads,loads,"returning from sources retains the same texture")
    PC.Professions.classToken="MAGE";ui:SetTab("settings");flush()
    equal(art.texture,"Interface\\AddOns\\PahnsCodex\\Media\\Windows\\Settings.blp","settings stays class-neutral")
    PC.Professions.classToken="ROGUE";ui:Refresh()
    equal(art.texture,"Interface\\AddOns\\PahnsCodex\\Media\\Windows\\Settings.blp","class changes cannot select another settings image")
    PC:SetSetting("windowBackgrounds",false);flush()
    equal(art.texture,nil,"neutral scenery can be disabled")
    ui:SetTab("trainers");flush()
    equal(art.texture,"Interface\\AddOns\\PahnsCodex\\Media\\Classes\\Rogue.blp","neutral opt-out leaves class art independent")
    equal(art.desaturation,.75,"trainer tab uses the same muted color strength")
    PC:SetSetting("trainerClassBackground",false);flush()
    equal(art.texture,nil,"trainer opt-out remains respected")
    PC:SetSetting("windowBackgrounds",true);ui:SetTab("quests");flush()
    equal(art.texture,"Interface\\AddOns\\PahnsCodex\\Media\\Windows\\Quests.blp","trainer opt-out leaves neutral scenery available")
    equal(ui.windowBackground,art,"all main pages share exactly one artwork texture")
    PC:SetSetting("enableQuests",false);flush()
    equal(art.texture,nil,"disabled quest feature releases its decoration")
    ui:SetTab("settings");flush()
    check(art:IsShown(),"settings remains accessible while individual features are off")
    PC:SetSetting("enabled",false);flush()
    equal(art.texture,nil,"master opt-out releases the visible scenery")
    PC:SetSetting("enabled",true);flush()
    ui.frame:Hide();loads=s.windowLoads
    s.events.PLAYER_ENTERING_WORLD();s.events.SPELLS_CHANGED();flush()
    equal(s.windowLoads,loads,"closed windows never preload neutral scenes on world or spell events")
    equal(art.texture,nil,"closed window has no bound image")
    check(ui.frame.scripts.OnUpdate==nil,"window backgrounds add no polling")
    scenarios=scenarios+1
end

do
    local PC,s,flush=setup()
    PC:Open();local ui=PC.UI
    for _,tab in ipairs({"quests","recipes","trainers","settings"}) do
        ui:SetTab(tab);flush()
        local loads=s.backgroundLoads+s.windowLoads
        PC:SetSetting("backgroundOpacity",.15);flush()
        equal(ui.windowBackground.alpha,.15,"same image opacity applies to "..tab)
        equal(ui.frame.alpha or 1,1,"window and controls remain opaque on "..tab)
        equal(s.backgroundLoads+s.windowLoads,loads,"changing opacity never reloads "..tab.." artwork")
    end
    local loads=s.windowLoads
    PC:SetSetting("backgroundOpacity",0);flush()
    equal(ui.windowBackground.texture,nil,"zero opacity releases the unused image")
    equal(ui.windowBackground.shown,false,"zero opacity hides only the decorative image")
    PC:SetSetting("backgroundOpacity",.25);flush()
    check(ui.windowBackground:IsShown(),"restoring opacity shows the same approved scene")
    equal(s.windowLoads,loads+1,"restoring a released image binds it exactly once")
    scenarios=scenarios+1
end

do
    local PC,s,flush=setup()
    PC:Open();local ui=PC.UI;ui:SetTab("recipes");flush()
    PC.Professions.MatchesRecipe=function()return false end
    ui:Refresh()
    check(ui.empty:IsShown() and ui.empty.text:find("already learned",1,true),"empty normal view explains that all catalog recipes are learned")
    PC.db.recipeDisplayMode="all";PC.Professions.MatchesRecipe=function()return true end
    s.recipes[1].known=nil;ui:Refresh()
    equal(#ui.entries,1,"All keeps recipe with unconfirmed knowledge visible")
    check(not ui.rows[1].sub.text:find("unconfirmed",1,true) and not ui.rows[1].sub.text:find("not confirmed",1,true)
        and not ui.rows[1].sub.text:find("Unknown",1,true) and not ui.rows[1].sub.text:find("Not learned",1,true),"unknown recipe stays visible without a misleading knowledge label")
    scenarios=scenarios+1
end

do
    local PC,s,flush=setup()
    PC:Open();local ui=PC.UI;ui:SetTab("trainers");flush()
    ui.search:SetText("Healing");ui.selection=1001
    local closes=0
    PC.DungeonGuide.Close=function()closes=closes+1 end
    check(ui:OpenDungeonGuide(),"dungeon tab opens the existing guide")
    check(not ui.frame:IsShown(),"guide replaces the main window")
    check(ui:ShowMain(),"explicit return opens main window")
    check(ui.frame:IsShown(),"return never toggles the main window closed")
    equal(ui.tab,"trainers","return preserves the originating main tab")
    equal(ui.search:GetText(),"Healing","return preserves search text")
    equal(ui.selection,1001,"return preserves selected entry")
    equal(closes,1,"return closes the guide before displaying main window")
    check(ui:ShowMain() and ui.frame:IsShown(),"repeat return remains an open operation")
    s.combat=true
    check(not ui:ShowMain(),"combat rejects a return mutation")
    scenarios=scenarios+1
end

do
    local PC,state,flush=setup()
    PC:Open();local ui=PC.UI;ui:SetTab("recipes");flush();ui.selection=2001
    state.places={};ui:Refresh()
    check(not ui.navigate.enabled and not ui.show.enabled,"recipe source/map actions are disabled without a mapped source")
    equal(ui.status.color[2],.85,"an absent source is neutral information, not a red error")
    ui:Act("show");equal(state.shownPoint,nil,"stale disabled Show cannot open a blank map")
    state.places={{id="unmapped",kind="vendor",label="No coordinates"}};ui:Refresh()
    check(not ui.navigate.enabled and not ui.show.enabled,"a known vendor name alone cannot enable map actions")
    state.places={{id="mapped",kind="vendor",mapID=37,x=.2,y=.3,label="Real source"}};ui:Refresh()
    check(ui.navigate.enabled and ui.show.enabled,"a real mapped source enables both deliberate actions")
    equal(ui.status:GetText(),"","a valid selection clears an earlier absent-source notice")
    ui:Act("show");equal(state.shownPoint.id,"mapped","one-source Show opens the exact source directly")
    equal(state.navigation,nil,"Show creates no waypoint")
    equal(ui.frame:IsShown(),false,"Show closes the main panel to reveal the selected map")
    scenarios=scenarios+1
end
print(string.format("UI: %d scenarios, %d assertions passed",scenarios,assertions))
