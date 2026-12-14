-- Use the full event dispatcher and real window controls with a simulated character.
local f=assert(io.open("tests/test_integration.lua"))
local src=f:read("*a");f:close()
local setup=assert(loadstring(src:sub(1,assert(src:find("\ndo\n",1,true))-1).."\nreturn setup"))()
local PC,s,event,flush=setup(nil,nil,"enUS")
local B,ui,P=PC.Biomes,PC.UI,PC.BiomePanel
local gear,bag,bank={},{},{}
local slots,reads,checks=0,0,0
local function check(x,message)
    checks=checks+1;assert(x,message)
end
local function eq(actual,expected,message)
    check(actual==expected,message.." ("..tostring(actual).." vs "..tostring(expected)..")")
end
local function has(str,part) return str and str:find(part,1,true) end
GetInventoryItemID=function(who,i)
    eq(who,"player","only current character inspected")
    slots=slots+1;return gear[i]
end
C_Item={GetItemCount=function(id,personalBank,uses,reagents,accountBank)
    if id==15846 then return 0 end
    check(personalBank and uses==false and reagents==false and accountBank==false,"personal storage only")
    reads=reads+1
    for _,v in pairs(gear) do if id==v then return 1 end end
    return bag[id] or bank[id] or 0
end}
local function equip(i,id)
    gear[i]=id;event("PLAYER_EQUIPMENT_CHANGED",i,id~=nil);flush()
end
local ids,names,links={},{},0
for _,a in ipairs(B.catalog.areas) do
    check(not ids[a.id] and #a>0,"one entry per assigned area ID")
    check(not names[a.name] or names[a.name]==a.parent,"only a named subzone can share its parent's name")
    names[a.name]=a;ids[a.id]=true;links=links+#a
    if a.map then eq(B.catalog.maps[a.map],a,"lookup by map") end
    if a.instance then eq(B.catalog.instances[a.instance],a,"lookup by instance") end
end
eq(#B.catalog.areas,115,"all named biome records")
eq(links,251,"all reviewed biome assignments")
for _,item in ipairs(B.catalog.gear) do
    eq(B.catalog.items[item.id],item,"one entry per item")
    check(item.icon>0 and B:Effect(item) and #item>0,"item has icon, effect and region")
    for _,id in ipairs(item) do check(B.types[id],"valid biome") end
end
s.mapID=2548;event("PLAYER_ENTERING_WORLD");flush()
eq(#s.errors,0,s.errors[1] or "zone change")
eq(B.current.name,"Riverglades","zone on entry")
eq(B.strip:GetWidth(),40,"two terrain icons without gear")
local atlas="Interface\\AddOns\\PahnsCodex\\Media\\BiomeIcons.blp"
local function inline(size,rect,y)
    return "|T"..atlas..":"..size..":"..size..":0:"..(y or 0)..":256:128:"..rect.."|t"
end
local function gap(px)
    if px==0 then return "" end
    return "|T"..atlas..":8:"..px..":0:0:256:128:120:128:108:116|t"
end
local world=B:WorldCaption(2548)
eq(world,inline(0,"0:48:0:48",1)..gap(4)..inline(0,"48:96:0:48",1),"leaf and reeds follow the map font")
eq(#B.types,10,"ten distinct biome icons")
for i,biome in ipairs(B.types) do
    local left,top=(i-1)%5*48,math.floor((i-1)/5)*48
    local expected=table.concat({left,left+48,top,top+48},":")
    eq(B:Caption({i},true,false,18),inline(18,expected),"matching inline symbol "..i)
    eq(B:Caption({i},true,false,0),inline(0,expected,1),"same map baseline for symbol "..i)
    local sample=B.strip:CreateTexture()
    B:SetIcon(sample,biome)
    eq(sample.texture,atlas,"shared texture "..i)
    eq(table.concat(sample.uv,":"),table.concat({left/256,(left+48)/256,top/128,(top+48)/128},":"),"matching region "..i)
end
eq(B.strip.textures[1].texture,atlas,"atlas on the minimap")
eq(B.strip.textures[2].uv[1],48/256,"reeds after leaf")
eq(slots,17,"read each relevant slot once")
eq(reads,0,"no bag checks on login")
PC:Open();ui:SetTab("biomes");flush()
check(P.frame:IsShown() and not ui.scroll:IsShown() and not ui.search:IsShown(),"dedicated panel")
check(has(P.zone:GetText(),inline(18,"0:48:0:48")),"leaf in the panel")
P.buttons[2].scripts.OnClick()
eq(P.areas:GetText(),"Areas (18)","area list remains available without items")
eq(P.equipment:GetText(),"Equipment (0)","no collectibles from database displayed")
check(P.empty:IsShown() and not P.rows[1].item,"placeholder in place of unknown equipment")
local before=reads
P:Select(2);ui:Refresh();event("ZONE_CHANGED");flush()
eq(reads,before,"unchanged list reuses counts")
eq(slots,17,"no gear queries on area change")
bag[12930]=2;event("BAG_UPDATE_DELAYED");flush()
eq(reads,before+2,"only two marsh candidates checked")
eq(P.equipment:GetText(),"Equipment (1)","duplicate items in bags count once")
eq(P.rows[1].item.id,12930,"owned trinket")
check(not has(B:WorldCaption(2548),"×2") and not has(P.zone:GetText(),"Reed"),"bag item inactive")
eq(B.strip:GetWidth(),40,"no trinket below minimap while in bag")
bank[278250]=1;event("PLAYERBANKSLOTS_CHANGED");flush()
eq(P.equipment:GetText(),"Equipment (2)","personal bank item visible")
check(not has(B:WorldCaption(2548),"132611"),"bank item never active")
bag[12930]=nil;equip(13,12930)
eq(slots,18,"only changed slot checked")
eq(B.strip:GetWidth(),62,"one equipped bonus")
check(has(B:WorldCaption(2548),"×2") and not has(B:WorldCaption(1429),"×2"),"matching zones only")
check(has(P.zone:GetText(),"Briarwood Reed"),"active trinket named in guide")
B.strip.scripts.OnEnter(B.strip)
local lines=table.concat(s.tooltipLines," ")
check(has(lines,inline(18,"48:96:0:48")),"reeds in tooltip")
check(has(lines,"Forest and Grassland") and has(lines,"Marsh and Swamp") and has(lines,"Briarwood Reed") and not has(lines,"Sporebloom"),"tooltip shows active bonus only")
local old=PC.Map.frame
Enum={UIMapType={Continent=2,Zone=3}}
PC.Map.frame={GetMapID=function()return 1415 end,IsCanvasMouseFocus=function()return true end,
    GetNormalizedCursorPosition=function()return .5,.5 end}
C_Map.GetMapInfo=function(id)return {mapID=id,mapType=2}end
C_Map.GetMapInfoAtPosition=function()return {name="Riverglades",mapType=3,mapID=2548}end
local fishing=PC.Map.GetFishingCaption
PC.Map.GetFishingCaption=function()return "Fishing 126–225" end
PC.db.showFishing=true
local fishingRow="Fishing 126–225 |cffffd21a|||r "
local bonus="|T134413:0:0:0:1|t|cff8bf56c×2|r"
local function riverglades() return PC.Map:CaptionPayload({},"Riverglades").fishing end
eq(riverglades(),fishingRow..world..gap(4)..bonus,"one line with leaf, reeds and equipped bonus")
PC.db.showBiomeItems=false
eq(riverglades(),fishingRow..world,"no placeholder for disabled bonus")
PC.db.showBiomes=false
eq(riverglades(),"Fishing 126–225","no dangling separator when both options are off")
PC.db.showBiomeItems=true
eq(riverglades(),fishingRow..bonus,"equipment alone follows text height")
PC.db.showBiomes=true
PC.Map.GetFishingCaption=fishing
PC.db.showFishing,PC.db.showLevels=false,false
local cache={}
eq(PC.Map:CaptionPayload(cache,"Riverglades").fishing,world..gap(4)..bonus,"no leading separator without fishing")
PC.Map.frame=old
before=reads
local unrelated=0
PC:RegisterCallback("SETTINGS_CHANGED",function()unrelated=unrelated+1 end)
P.sliders.biomeIconSize.slider:SetValue(21);P.sliders.biomeGap.slider:SetValue(9);flush()
eq(B.strip:GetHeight(),21,"size applied")
eq(B.strip:GetWidth(),81,"two nine-pixel gaps between three icons")
eq(B.strip.textures[2].point[4],30,"gap after the first symbol")
eq(B.strip.textures[3].point[4],60,"same gap before equipment")
eq(B.strip.point[5],-4,"gap never moves the row down")
-- Exercise the controls, including template hit boxes and initial thumb state.
for _,group in ipairs({{"biomeIconSize","biomeGap","biomeX","biomeY"},
        {"worldBiomeIconSize","worldBiomeGap","worldBiomeX","worldBiomeY"}}) do
    local last
    for _,key in ipairs(group) do
        local bar=P.sliders[key].slider
        check(bar:GetThumbTexture():IsShown(),"visible thumb on first open "..key)
        local top=-bar.point[3]+bar.hitInsets[3]
        check(not last or top>last,"no overlap with previous slider "..key)
        last=-bar.point[3]+bar:GetHeight()-bar.hitInsets[4]
    end
    local x,y=P.sliders[group[3]].slider,P.sliders[group[4]].slider
    local originalY=PC.db[group[4]]
    local mid=(x.lo+x.hi)/2
    eq(x:GetValue(),mid,"zero initialises the centre thumb")
    x.scripts.OnMouseDown(x,"LeftButton")
    for step=-24,24 do
        x:SetValue(mid+step)
        eq(PC.db[group[3]],step,"one pixel near centre")
        eq(PC.db[group[4]],originalY,"horizontal drag preserves vertical offset")
    end
    y.scripts.OnMouseWheel(y,1)
    y:SetValue(y.hi)
    eq(PC.db[group[4]],originalY,"no adjacent wheel or drag writes")
    eq(y:GetValue(),mid+originalY,"adjacent thumb stays at the stored position")
    x.scripts.OnMouseUp(x,"LeftButton")
    x:SetValue(x.lo)
    eq(PC.db[group[3]],-320,"far left")
    x:SetValue(x.hi)
    eq(PC.db[group[3]],320,"far right")
    x.scripts.OnMouseWheel(x,-1)
    eq(PC.db[group[3]],319,"wheel stays precise at a distant offset")
    y:SetValue(y.hi)
    eq(PC.db[group[4]],320,"far up")
    y:SetValue(y.lo)
    eq(PC.db[group[4]],-320,"far down")
    y.scripts.OnMouseWheel(y,1)
    eq(PC.db[group[4]],-319,"negative fine adjustment")
    x:SetValue(mid)
    y:SetValue(mid+originalY)
end
PC:SetSetting("biomeX",-87);PC:SetSetting("biomeY",113)
eq(B.strip.point[4],-87,"minimap row left")
eq(B.strip.point[5],113,"minimap row up")
local sy=P.sliders.biomeY.slider
sy.scripts.OnMouseWheel(sy,-1)
eq(B.strip.point[5],112,"one pixel wheel adjustment")
P.sliders.biomeGap.slider:SetValue(0)
eq(B.strip:GetWidth(),63,"zero gap keeps all three icons adjacent")
P.sliders.biomeIconSize.slider:SetValue(48)
P.sliders.biomeGap.slider:SetValue(160)
eq(B.strip:GetWidth(),464,"large gaps do not shrink icons")
eq(B.strip:GetHeight(),48,"larger minimap size")
eq(P.sliders.worldBiomeIconSize.label:GetText(),"Auto","map follows caption by default")
P.sliders.worldBiomeIconSize.slider:SetValue(35)
P.sliders.worldBiomeGap.slider:SetValue(12)
local custom=inline(35,"0:48:0:48",1)..gap(12)..inline(35,"48:96:0:48",1)..gap(12).."|T134413:35:35:0:1|t|cff8bf56c×2|r"
eq(B:WorldCaption(2548),custom,"world icon size and gap independent of minimap")
eq(B.strip:GetWidth(),464,"world settings do not move minimap icons")
P.reset.scripts.OnClick();flush()
eq(B.strip:GetHeight(),18,"size restored")
eq(B.strip.point[5],-4,"default vertical position restored")
eq(B.strip.point[4],0,"centred under the minimap")
eq(B.strip:GetWidth(),62,"default gap restored")
eq(B:WorldCaption(2548),custom,"minimap reset preserves world settings")
do
    local label=CreateFrame("Frame",nil,UIParent)
    label.Description=label:CreateFontString()
    label.Description.GetFont=function()return "map.ttf",20,"OUTLINE" end
    local make=label.CreateFontString
    label.CreateFontString=function(self)
        local row=make(self)
        row.SetFont=function(_,_,height)eq(height,20,"row matches the map font")end
        return row
    end
    local state={label=label}
    local payload={icons=custom,prefix=fishingRow,fishing=fishingRow..custom}
    local native=B:PositionCaption(state,payload)
    local anchored=state.biomeRow
    local baseX,baseY=anchored.point[4],anchored.point[5]
    for i=-2,2 do
        P.sliders.worldBiomeX.slider:SetValue(60+i)
        eq(B:PositionCaption(state,payload),native,"no native caption change across zero")
        eq(anchored.point[4],baseX+i,"exact horizontal movement across zero")
        eq(anchored.point[5],baseY,"no vertical jump across zero")
    end
    PC:SetSetting("worldBiomeX",60)
    PC:SetSetting("worldBiomeY",-25)
    local moved=B:PositionCaption(state,payload)
    local row=state.biomeRow
    check(has(moved,fishingRow) and not has(moved,"×2"),"native fishing text stays in place")
    eq(row:GetText(),custom,"item and multiplier move with terrain")
    local x,y=row.point[4],row.point[5]
    PC:SetSetting("worldBiomeY",30)
    PC:SetSetting("worldBiomeX",-60)
    eq(B:PositionCaption(state,payload),moved,"moving row leaves fishing line unchanged")
    eq(row.point[4],x-120,"world icons move left")
    eq(row.point[5],y+55,"world icons move up")
    eq(state.biomeRow,row,"reuse the row")
    eq(B:PositionCaption(state,{fishing="Fishing"}),"Fishing","no stale row for areas without icons")
    check(not row:IsShown(),"unused row hidden")
    B:PositionCaption(state,payload)
    check(row:IsShown(),"reused row visible")
    P.sliders.worldBiomeGap.slider:SetValue(0)
    eq(B:WorldCaption(2548),custom:gsub("|T[^|]+:8:12:0:0:256:128:120:128:108:116|t",""),"no gap before, between or after icons")
    P.worldReset.scripts.OnClick()
    eq(B:WorldCaption(2548),world..gap(4)..bonus,"world reset restores auto size and gap")
    eq(B:PositionCaption(state,payload),native,"reset keeps the same layout")
    check(row==anchored and row:IsShown(),"same anchor at zero")
    eq(row.point[4],baseX,"reset returns to initial horizontal position")
    eq(row.point[5],baseY,"reset returns to initial vertical position")
    eq(B.strip:GetWidth(),62,"world reset preserves minimap")
end
eq(unrelated,0,"dragging layout controls avoids unrelated setting callbacks")
PC:SetSetting("showMinimapBiomeItems",false);flush()
eq(B.strip:GetWidth(),40,"hide minimap equipment independently")
check(has(B:WorldCaption(2548),"×2"),"world map still shows gear")
PC:SetSetting("showMinimapBiomes",false);flush()
check(not B.strip:IsShown(),"no empty strip")
PC:SetSetting("showMinimapBiomeItems",true);flush()
eq(B.strip:GetWidth(),18,"can show just the trinket")
eq(B.strip.textures[1].texture,B.catalog.items[12930].icon,"one native trinket texture")
eq(table.concat(B.strip.textures[1].uv,":"),"0:1:0:1","item uses full texture after terrain")
PC:SetSetting("showMinimapBiomes",true);flush()
eq(B.strip.textures[1].uv[2],48/256,"restore first region after item")
eq(slots,18,"display settings and hover reuse equipment")
eq(reads,before,"no bag queries on settings changes")
PC:Open();flush()
bank[278250]=nil;event("BAG_UPDATE_DELAYED");event("BANKFRAME_CLOSED");flush()
eq(reads,before,"closed tab does not query bags")
PC:Open();flush()
eq(P.equipment:GetText(),"Equipment (1)","bank changes while hidden clear stale rows")
equip(13,nil)
eq(P.equipment:GetText(),"Equipment (0)","last copy removed")
check(not P.rows[1].item and not P.rows[1].icon:IsShown(),"recycled row has no item")
eq(B.strip:GetWidth(),40,"removed item disappears from map")
check(not B.strip.textures[3]:IsShown(),"pooled texture hidden")
s.mapID=1458;event("ZONE_CHANGED_NEW_AREA");flush();equip(13,11302);equip(14,11302)
eq(#B.equipped,1,"multiple slots do not duplicate one item")
eq(B.strip:GetWidth(),106,"four biomes plus one item matching two")
P:Select(7)
eq(P.equipment:GetText(),"Equipment (1)","no other matching gear")
local set=B.catalog.items[286978]
for i=2,4 do equip(i+4,set.pieces[i]) end
eq(#B.equipped,1,"three pieces insufficient")
bank[set.pieces[5]]=1;event("BANKFRAME_OPENED");flush()
eq(P.equipment:GetText(),"Equipment (2)","four owned pieces unlock list entry")
eq(#B.equipped,1,"bank piece does not activate set")
bank[set.pieces[5]]=nil;equip(5,set.pieces[5])
eq(#B.equipped,2,"four equipped pieces grant one bonus")
local shownItem
GameTooltip.SetItemByID=function(_,id)shownItem=id end
P.rows[2].scripts.OnEnter(P.rows[2])
eq(shownItem,nil,"set tooltip never exposes a missing piece")
s.combat=true;event("PLAYER_REGEN_DISABLED");flush()
check(not B.strip:IsShown() and not P.reset:IsEnabled(),"combat hides overlay and locks controls")
check(not P.worldReset:IsEnabled(),"combat locks the world reset too")
for key,entry in pairs(P.sliders) do check(not entry.slider:IsEnabled(),"combat locks "..key) end
equip(5,nil)
s.combat=false;event("PLAYER_REGEN_ENABLED");flush()
eq(#B.equipped,1,"equipment resynced after combat")
s.inside=true;s.instanceID=2970;event("ZONE_CHANGED_NEW_AREA");flush()
eq(B.current.name,"The Drowned City","instance takes priority over outdoor map")
local beforeZone=slots
s.instanceID=2981;event("ZONE_CHANGED_NEW_AREA");flush()
eq(B.current.id,16597,"Hyjal Summit")
s.subZone="Gebiet 16587";event("ZONE_CHANGED");flush()
eq(B.current.id,16587,"localized subzone without changing map")
eq(table.concat(B.current,","),"5","snow replaces the parent biomes")
s.subZone="The Undergrove";event("ZONE_CHANGED_INDOORS");flush()
eq(table.concat(B.current,","),"2,7,8","English subzone and multiple bonuses")
s.subZone="Dreambound Pinnacle";event("ZONE_CHANGED");flush()
check(not B.current,"no assumed bonus in Dreambound Pinnacle")
s.subZone="The Undergrove"
s.instanceID=3049;event("ZONE_CHANGED_NEW_AREA");flush()
eq(B.current.id,16870,"no subzone carried into Archimonde's Fall")
s.instanceID=3052;s.subZone=nil;event("ZONE_CHANGED_NEW_AREA");flush()
eq(table.concat(B.current,","),"8","The Barrow Deeps entrance")
s.subZone="The Barrow Deeps";event("ZONE_CHANGED");flush()
eq(table.concat(B.current,","),"7,8","same-name subzone has its own bonus")
for _,biome in ipairs({7,8}) do
    P:Select(biome)
    local count=0
    for _,row in ipairs(P.rows) do
        if row:IsShown() and (row.name:GetText()=="Gebiet 16871" or row.name:GetText()=="Gebiet 17180") then
            check(row.selected:IsShown(),"active Barrow Deeps row highlighted")
            count=count+1
        end
    end
    eq(count,1,"one Barrow Deeps entry per biome")
end
s.subZone="Gebiet 17189";event("ZONE_CHANGED");flush()
check(not B.current and not B.strip:IsShown(),"no assumed bonus in The Shadow Expanse")
s.subZone=nil;event("ZONE_CHANGED");flush()
eq(B.current.id,16871,"parent restored after leaving a subzone")
eq(slots,beforeZone,"no equipment rescans on subzone changes")
s.instanceID=99999;event("ZONE_CHANGED_NEW_AREA");flush()
check(not B.current and not B.strip:IsShown(),"unsupported instance has no inferred biome")
s.inside=false;s.subZone="Gebiet 17184"
eq(B:Locate(2548).id,16591,"instance subzones never override an outdoor map")
s.inside=true;s.subZone=nil
ui:SetTab("recipes");flush()
PC:SetSetting("showMinimapBiomeItems",false);PC:SetSetting("showBiomeItems",false);flush()
local oldSlots=slots
equip(13,nil);equip(14,nil)
eq(slots,oldSlots,"disabled gear displays do not query equipment")
PC:SetSetting("showBiomeItems",true);flush()
eq(#B.equipped,0,"no stale matches after reenabling")
check(not P.frame:IsShown() and ui.scroll:IsShown(),"normal view restored")
eq(#s.errors,0,s.errors[1] or "no callback errors")
-- The next character uses the same saved settings but an empty inventory.
s.inside=false;s.mapID=2548;event("ZONE_CHANGED_NEW_AREA");flush()
PC:SetSetting("showMinimapBiomeItems",true);flush()
equip(13,12930)
check(has(B:WorldCaption(2548),"×2"),"main character has an equipped marsh bonus")
local saved=PahnsCodexDB
saved.settings.biomeY=nil
saved.settings.biomeGap=36
saved.settings.worldBiomeIconSize=99
saved.settings.worldBiomeGap=27
saved.settings.worldBiomeY=-91
saved.settings.worldBiomeX=65
gear,bank,bag={},{},{}
local alt,state,send,drain=setup(saved,nil,"deDE","Player-2-Other")
state.mapID=2548
send("PLAYER_ENTERING_WORLD");drain()
alt:Open();alt.UI:SetTab("biomes");drain();alt.BiomePanel:Select(2)
eq(alt.BiomePanel.equipment:GetText(),"Ausrüstung (0)","main's gear does not appear on an alt")
eq(alt.Biomes.strip:GetWidth(),40,"alt minimap has terrain only")
eq(alt.Biomes.strip.point[5],-36,"earlier minimap gap migrates to vertical position")
eq(alt.db.biomeGap,4,"existing users retain original spacing")
eq(alt.db.worldBiomeIconSize,48,"stored sizes are bounded")
eq(alt.db.worldBiomeY,-91,"stored world Y retained")
eq(alt.db.worldBiomeX,65,"stored world X retained")
eq(alt.db.worldBiomeGap,27,"stored world gap retained")
alt:SetSetting("biomeGap",14)
alt:InitializeDatabase()
eq(alt.db.biomeY,-36,"migration does not run twice")
eq(alt.db.biomeGap,14,"new spacing persists")
check(not has(alt.Biomes:WorldCaption(2548),"×2"),"no shared equipment on world map")
check(alt.BiomePanel.empty:IsShown(),"unavailable inventory counts never produce item suggestions")
C_Item={GetItemCount=function(id)if id==278250 then return 1 end return 0 end}
send("BAG_UPDATE_DELAYED");drain()
eq(alt.BiomePanel.equipment:GetText(),"Ausrüstung (1)","only alt's new item shown")
eq(alt.BiomePanel.rows[1].item.id,278250,"alt's own bracers")
check(not has(alt.BiomePanel.zone:GetText(),"Briarwood"),"no stale trinket in zone summary")
eq(#state.errors,0,state.errors[1] or "no errors on second character")
print(("Biomes: %d named areas, %d equipment entries, %d assertions passed"):format(#B.catalog.areas,#B.catalog.gear,checks))
