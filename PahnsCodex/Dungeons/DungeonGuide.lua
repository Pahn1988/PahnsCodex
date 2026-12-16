local _, PC = ...
local T = PC.Translate or function(text) return text end
local Guide = {}
PC:RegisterModule("DungeonGuide", Guide)
local U = PC.Util

local function Text(v) return U.IsPublic(v) and type(v)=="string" and v or nil end
local function ID(v) return U.IsNumber(v) and v>0 and v%1==0 and v or nil end
local function Table(v) return U.IsPublic(v) and type(v)=="table" and v or nil end
local Read = PC.Util.Read
local function Name(v) return type(U.LocalizedName)=="function" and U.LocalizedName(v) or (Text(v.name)) or "" end
local function Enabled()
    return PC:IsFeatureEnabled("enableDungeons") and PC:IsFeatureEnabled("showDungeonJournal")
end
local SHEET="Interface\\EncounterJournal\\UI-EncounterJournalTextures"
local PARCHMENT="Interface\\EncounterJournal\\UI-EJ-JournalBG"
-- Clean interior of the original left page: exclude the fold and all edges.
local PARCHMENT_CROP={60/1024,310/1024,55/512,365/512}
local FRAME_WIDTH=940
local RIGHT_PAGE=508
local PAGE_WIDTH=368
local CONTENT_WIDTH=360
local BOSS_HEIGHT,BOSS_STRIDE=55,63
local INK={.25,.1484375,.02}
local HEADING={1,.84,.55}
local BOSS_NAME={.94,.78,.55}
local CARD_WIDTH,CARD_ART_HEIGHT=174,96
local CATALOG_LEFT_INSET,CATALOG_TOP_INSET=11,8
local FRAME_DARK={74/255,45/255,11/255,1}
local FRAME_GOLD={209/255,163/255,51/255,1}
local FRAME_LIGHT={255/255,227/255,161/255,1}
local FRAME_SHADE={145/255,95/255,27/255,1}

local function PictureFrame(row)
    -- Small native colour strips reproduce the selected raised gold frame;
    -- the original picture keeps its full 174 x 96 pixels and its own hit area.
    local function Edge(layer,sublevel,width,height,point,relativePoint,x,y,color)
        local texture=row:CreateTexture(nil,layer,nil,sublevel)
        texture:SetSize(width,height);texture:SetPoint(point,row.art,relativePoint,x,y)
        texture:SetColorTexture(color[1],color[2],color[3],color[4])
        return texture
    end
    return {
        Edge("BACKGROUND",-3,CARD_WIDTH+12,CARD_ART_HEIGHT+12,"CENTER","CENTER",0,0,FRAME_DARK),
        Edge("BACKGROUND",-2,CARD_WIDTH+10,CARD_ART_HEIGHT+10,"CENTER","CENTER",0,0,FRAME_GOLD),
        Edge("BORDER",0,CARD_WIDTH+8,2,"BOTTOMLEFT","TOPLEFT",-4,2,FRAME_LIGHT),
        Edge("BORDER",0,2,CARD_ART_HEIGHT+8,"TOPRIGHT","TOPLEFT",-2,4,FRAME_LIGHT),
        Edge("BORDER",0,CARD_WIDTH+8,2,"TOPLEFT","BOTTOMLEFT",-4,-2,FRAME_SHADE),
        Edge("BORDER",0,2,CARD_ART_HEIGHT+8,"TOPLEFT","TOPRIGHT",2,4,FRAME_SHADE),
    }
end
-- Installed Blizzard loading screens, checked independently against the
-- native listfile and instance dataset; no foreign addon image is bundled.
-- Provenance and original dimensions: tools/native_loading_art_manifest.json.
local NATIVE_LOADING_ART={
    dalaran={2959,7963775},excavationsite={2998,7963777},ruinsoflordaeron={2999,7963782},
    hallofthanes={3065,7963781},drownedcity={2970,7963741},kroldok={3039,7963780},
    alcazprison={2994,7963734},blackmawhold={2974,7963784},shapersterrace={3001,7963783},
    barrowdeeps={3052,7963774},hyjalsummit={2981,7963778},
}
-- All eleven originals are 2992x1684 with letterboxed scenery. Fill the same
-- card rectangle, preserving aspect ratio and cropping only its outer scenery.
local loadingWidth=(CARD_WIDTH/CARD_ART_HEIGHT)*(.84-.16)/(2992/1684)
local NATIVE_LOADING_CROP={(1-loadingWidth)/2,(1+loadingWidth)/2,.16,.84}

local function ForeverNPC(npcID)
    npcID=ID(npcID)
    local records=PC.Data and Table(PC.Data.GuideNPCs)
    local row=npcID and records and Table(records[npcID])
    return row and row.confirmed==true and ID(row.creatureID)==npcID and row or nil
end

local function Font(parent,text,width,style,color)
    local font=parent:CreateFontString(nil,"OVERLAY",style or "GameFontBlack")
    font:SetWidth(width);font:SetJustifyH("LEFT");font:SetText(text or "")
    color=color or INK
    font:SetTextColor(color[1],color[2],color[3])
    if color~=INK then
        font:SetShadowColor(0,0,0,.85);font:SetShadowOffset(1,-1)
    end
    return font
end

local function SetTitle(frame,title)
    if type(frame.SetTitle)=="function" then frame:SetTitle(title)
    elseif frame.TitleContainer and frame.TitleContainer.TitleText then frame.TitleContainer.TitleText:SetText(title)
    elseif frame.TitleText then frame.TitleText:SetText(title) end
end

-- The legacy native scroll frame keeps its arrow buttons visible even when
-- its child fits. Show that control only when there is something to scroll.
local function UpdateScroll(scroll,child)
    local bar=scroll and scroll.ScrollBar
    if not bar then return end
    local ok,viewport=Read(scroll.GetHeight,scroll)
    local got,height=Read(child.GetHeight,child)
    if ok and got and U.IsNumber(viewport) and U.IsNumber(height) then
        bar:SetShown(height>viewport+1)
    end
end

local function Button(parent,label,width,action)
    local button=CreateFrame("Button",nil,parent,"UIPanelButtonTemplate")
    button:SetSize(width,24);button:SetText(label)
    button:SetScript("OnClick",function()if Enabled() and not PC:IsCombat() then action() end end)
    return button
end

function Guide:GetReference(dungeonID,stop)
    if not Table(stop) then return end
    local catalog=PC.Data and PC.Data.GuideBosses
    local dungeon=Table(catalog) and Table(catalog[dungeonID])
    return dungeon and Table(dungeon[stop.id]) or nil
end

function Guide:ItemRecord(itemID,shared)
    if not ID(itemID) then return end
    -- InstanceLoot already has a full record for drops shared by bosses.
    -- Native journal rows can still need missing fields from the client.
    local prior=shared and shared[itemID]
    if prior and prior.reference~=nil then return prior end
    local itemAPI=C_Item or {}
    local ok,name,link,_,_,_,_,subtype,_,equipLoc,icon,_,kind,sub=Read(itemAPI.GetItemInfo or GetItemInfo,itemID)
    if not ok then name,link,equipLoc,icon,subtype=nil,nil,nil,nil,nil end
    if not ID(icon) or not Text(equipLoc) then
        local instant,id,_,instantType,instantSlot,instantIcon,class,subclass=Read(itemAPI.GetItemInfoInstant or GetItemInfoInstant,itemID)
        if instant and ID(id)==itemID then
            icon=ID(icon) or ID(instantIcon)
            subtype=Text(subtype) or Text(instantType)
            equipLoc=Text(equipLoc) or Text(instantSlot)
            if U.IsNumber(class) and U.IsNumber(subclass) then kind,sub=class,subclass end
        end
    end
    local fact=PC.ItemFilters:ItemFact(itemID,equipLoc,kind,sub)
    local slot=Text(equipLoc)
    local localized=slot and _G[slot]
    if Text(localized) then slot=localized end
    return {itemID=itemID,name=Text(name),link=Text(link),icon=ID(icon),slot=slot,armorType=Text(subtype),
        reference=true,factID=fact and itemID,fact=fact}
end

function Guide:GetBosses(dungeonID)
    if not Enabled() then return {} end
    local dungeon=PC.Dungeons and PC.Dungeons:Get(dungeonID)
    local rows,seen,memberNPCs={},{},{}
    local sharedPins
    for _,floorID in ipairs(dungeon and dungeon.floorIDs or {}) do
        for _,boss in ipairs(PC.Dungeons:GetBosses(dungeonID,floorID,true)) do
            local reference=self:GetReference(dungeonID,boss)
            if reference and reference.separateNPCs then
                sharedPins=sharedPins or {}
                for _,member in ipairs(reference.memberCreatureIDs or {}) do sharedPins[member]=boss end
            else
                -- Bosses in the same encounter can have different loot.
                local npc=reference and ID(reference.creatureID) or ID(boss.creatureID) or ID(boss.npcID)
                local encounter=boss.encounterIDs and boss.encounterIDs[1]
                local key=npc or (encounter and "encounter:"..encounter) or boss.name or boss.id
                if not seen[key] then
                    seen[key]=true
                    rows[#rows+1]=boss
                    for _,member in ipairs(reference and reference.memberCreatureIDs or {}) do memberNPCs[member]=true end
                end
            end
        end
    end
    local extra=PC.Data and Table(PC.Data.GuideExtraBosses)
    for _,boss in ipairs(extra and Table(extra[dungeonID]) or {}) do
        local npc=ID(boss.creatureID)
        local reference=self:GetReference(dungeonID,boss)
        if npc and not memberNPCs[npc] and reference and reference.confirmed==true then
            local pin=sharedPins and sharedPins[npc]
            local row=boss
            if pin then
                -- A shared pin does not establish individual spawn coordinates.
                row={mapStopID=pin.id,mapFloorID=pin.floorID}
                for field,value in pairs(boss) do row[field]=value end
            end
            rows[#rows+1]=row;memberNPCs[npc]=true
        end
    end
    return rows
end

function Guide:GetNativeBossDetails(boss)
    self.nativeBossDetails=self.nativeBossDetails or {}
    local key=tostring(boss.id)..":"..tostring(boss.floorID)
    if self.nativeBossDetails[key]~=nil then return self.nativeBossDetails[key] or nil end
    local details=PC.Dungeons:GetEncounterDetails(self.dungeonID,boss,true)
    if Table(details) and ID(details.journalEncounterID) then
        self.nativeBossDetails[key]=details
        return details
    end
    self.nativeBossDetails[key]=false
end

function Guide:Close()
    self.contentPending=nil
    if self.frame then self.frame:Hide() end
end

-- Loot enumeration belongs to the current native journal selection and filter.
-- Inspect it only on explicit request; matching encounter IDs prove which boss
-- each positive row describes. Empty results never prove an empty loot table.
local function NativeLoot(wanted)
    local loot={}
    local api=C_EncounterJournal
    local canReadNative=next(wanted) and api and type(api.GetLootInfoByIndex)=="function"
    local ok,count
    if canReadNative then ok,count=Read(EJ_GetNumLoot) end
    if not ok or not U.IsNumber(count) or count<0 or count%1~=0 then count=0 end
    for index=1,math.min(count,500) do
        local sharedOK,shared=Read(EJ_GetNumEncountersForLootByIndex,index)
        if not sharedOK or not U.IsNumber(shared) or shared<1 then shared=1 end
        for attribution=1,math.min(math.floor(shared),16) do
            local got,row
            if attribution==1 then got,row=Read(C_EncounterJournal.GetLootInfoByIndex,index)
            else got,row=Read(C_EncounterJournal.GetLootInfoByIndex,index,attribution) end
            row=got and Table(row)
            local itemID=row and ID(row.itemID)
            local encounter=row and ID(row.encounterID)
            if encounter and itemID and wanted[encounter] then
                local result=loot[encounter] or {}
                loot[encounter]=result
                result[#result+1]={itemID=itemID,name=Text(row.name),link=Text(row.link),icon=ID(row.icon),
                    slot=Text(row.slot),armorType=Text(row.armorType),filterType=U.IsNumber(row.filterType) and row.filterType or nil}
            end
        end
    end
    return loot
end

function Guide:GetLoot(details,native,shared)
    local result,seen={},{}
    if not details then return result end
    local encounter=ID(details.journalEncounterID)
    if encounter then
        native=native or NativeLoot({[encounter]=true})
        for _,item in ipairs(native[encounter] or {}) do
            if not seen[item.itemID] then
                local row={}
                for k,v in pairs(item) do row[k]=v end
                if not row.link then
                    local info=self:ItemRecord(item.itemID,shared)
                    row.name,row.icon,row.link=row.name or info.name,row.icon or info.icon,info.link
                    row.slot,row.armorType=row.slot or info.slot,row.armorType or info.armorType
                    row.factID,row.fact=info.factID,info.fact
                end
                result[#result+1]=row;seen[item.itemID]=true
            end
        end
    end
    local reference=details.reference
    if Table(reference) and reference.confirmedLoot==true then
        for index,itemID in ipairs(Table(reference.itemIDs) or {}) do
            if index>500 then break end
            if ID(itemID) and not seen[itemID] then
                local row=self:ItemRecord(itemID,shared)
                if row.reference then row.sourceKey=reference.sourceKey;row.reference=false;row.confirmed=true end
                seen[itemID]=true;result[#result+1]=row
            end
        end
    end
    local observed=ForeverNPC(ID(details.creatureID) or Table(reference) and ID(reference.creatureID))
    if observed and reference and reference.confirmedLoot and reference.itemIDs==observed.itemIDs then observed=nil end
    for index,itemID in ipairs(observed and Table(observed.itemIDs) or {}) do
        if index>500 then break end
        if ID(itemID) and not seen[itemID] then
            local row=self:ItemRecord(itemID,shared)
            if row.reference then row.sourceURL=observed.sourceURL;row.foreverObserved=true;row.reference=false;row.confirmed=true end
            seen[itemID]=true;result[#result+1]=row
        end
    end
    local requirements=Table(reference) and Table(reference.itemRequirements)
    for _,row in ipairs(result)do
        local requirement=requirements and Table(requirements[tostring(row.itemID)])
        if not row.sourceRequirement and requirement and requirement.method=="skinning" and ID(requirement.professionID)==393 and ID(requirement.requiredSkill) then
            row.sourceRequirement=T("Requires %s %d"):format(T("Skinning"),requirement.requiredSkill)
        end
    end
    self.currentItemIDs=seen
    return result
end

-- Read the native list once per instance. Keep the first occurrence in boss
-- order and attribute shared drops to every matching encounter.
function Guide:InstanceLoot()
    local details,wanted={},{}
    for index,boss in ipairs(self.bosses) do
        local data=boss==self.stop and self.details or self:GetNativeBossDetails(boss)
        local encounter=data and ID(data.journalEncounterID)
        if encounter then wanted[encounter]=true end
        details[index]={journalEncounterID=encounter,reference=self:GetReference(self.dungeonID,boss),
            creatureID=data and data.creatureID or boss.creatureID or boss.npcID}
    end
    local native=NativeLoot(wanted)
    local result,seen={},{}
    for index,boss in ipairs(self.bosses) do
        local name=Name(boss)
        for _,item in ipairs(self:GetLoot(details[index],native,seen)) do
            local row=seen[item.itemID]
            if not row then
                item.bossNames=name
                seen[item.itemID]=item
                result[#result+1]=item
            else
                row.bossNames=row.bossNames..", "..name
                if row~=item then
                    row.link,row.icon,row.name=row.link or item.link,row.icon or item.icon,row.name or item.name
                    row.sourceRequirement=row.sourceRequirement or item.sourceRequirement
                    if not row.fact then row.factID,row.fact=item.factID,item.fact end
                end
            end
        end
    end
    self.currentItemIDs=seen
    return result
end

function Guide:ToggleAll()
    if not Enabled() or PC:IsCombat() or self.view~="details" then return end
    self.contentPending=nil
    self.allBosses=not self.allBosses
    self:RenderBosses();self:RenderContent()
end

function Guide:GetFilterContext()
    if #(self.loot or {})>0 then return T("Confirmed drops") end
    return ""
end

function Guide:SelectBoss(stop,prepared)
    if not Enabled() or PC:IsCombat() or not Table(stop) then return false end
    local match
    for _,boss in ipairs(self.bosses or {}) do
        if boss.id==stop.id and boss.floorID==stop.floorID then match=boss;break end
    end
    if not match then return false end
    local details=Table(prepared) or PC.Dungeons:GetEncounterDetails(self.dungeonID,match,true)
    if not Table(details) then return false end
    self.stop,self.details=match,details
    self.contentPending=nil
    self.details.reference=self:GetReference(self.dungeonID,match)
    self.allBosses=false
    self:RenderBosses();self:RenderContent()
    return true
end

function Guide:GetCatalog(kind)
    local ok,list=Read(PC.Dungeons and PC.Dungeons.List,PC.Dungeons)
    if not ok or not Table(list) then return end
    local rows,seen,hasRaids={},{},false
    for _,dungeon in ipairs(list) do
        if Table(dungeon) and Text(dungeon.id) and dungeon.id~="" and not seen[dungeon.id] and Name(dungeon)~="" then
            seen[dungeon.id]=true
            local raid=U.IsPublic(dungeon.raid) and dungeon.raid==true
            if raid then hasRaids=true end
            if raid==(kind=="raids") then rows[#rows+1]=dungeon end
        end
    end
    return rows,hasRaids
end

-- Read only the explicitly addressed instance. The sixth native return is the
-- overview button artwork; no EJ selection or filter is changed to obtain it.
local function Artwork(value)
    return ID(value) or (Text(value) and value~="" and value or nil)
end

local function Crop(value,fallback)
    value=Table(value)
    if value and U.IsNumber(value[1]) and U.IsNumber(value[2]) and U.IsNumber(value[3]) and U.IsNumber(value[4])
        and value[1]>=0 and value[2]<=1 and value[3]>=0 and value[4]<=1
        and value[1]<value[2] and value[3]<value[4] then return value end
    return fallback or {0,1,0,1}
end

local function InstanceNameKey(value)
    value=Text(value)
    return value and value:lower():gsub("^the%s+",""):gsub("%s+"," ") or nil
end

function Guide:GetLFGInstanceArt(dungeon)
    if self.lfgArtCache==nil then
        self.lfgArtCache={}
        local ok,choices
        if ID(LE_LFG_CATEGORY_LFD) then ok,choices=Read(C_LFGInfo and C_LFGInfo.GetAllEntriesForCategory,LE_LFG_CATEGORY_LFD) end
        if not ok or not Table(choices) then ok,choices=Read(GetLFDChoiceOrder) end
        if ok and Table(choices) then
            for index,dungeonID in ipairs(choices) do
                if index>512 then break end
                if ID(dungeonID) then
                    local got,name,_,_,_,_,_,_,_,_,_,texture=Read(GetLFGDungeonInfo,dungeonID)
                    local key=got and InstanceNameKey(name)
                    texture=got and Artwork(texture)
                    if key and texture then
                        local old=self.lfgArtCache[key]
                        if old==nil then self.lfgArtCache[key]={texture=texture}
                        elseif old~=false and old.texture~=texture then self.lfgArtCache[key]=false end
                    end
                end
            end
        end
    end
    local native=self.lfgArtCache[InstanceNameKey(Name(dungeon))] or self.lfgArtCache[InstanceNameKey(dungeon.name)]
    if native then return native.texture,{.046875,.953125,0,1} end
end

function Guide:GetInstanceArt(dungeon)
    if not Table(dungeon) then return end
    local floorIDs=Table(dungeon.floorIDs)
    local firstFloor=floorIDs and ID(floorIDs[1])
    if ID(dungeon.instanceID) then
        local ok,journalID=Read(C_EncounterJournal and C_EncounterJournal.GetInstanceForGameMap,dungeon.instanceID)
        if ok and ID(journalID) then
            local got,_,_,_,_,_,art=Read(EJ_GetInstanceInfo,journalID)
            art=got and Artwork(art)
            if art then return art,{0,.68359375,0,.7421875},firstFloor end
        end
    end
    -- Check the instance ID before using the client's loading screen.
    local original=Text(dungeon.id) and NATIVE_LOADING_ART[dungeon.id]
    if original and dungeon.instanceID==original[1] then return original[2],NATIVE_LOADING_CROP,firstFloor end
    local catalog=PC.Data and Table(PC.Data.GuideArt)
    local entry=catalog and Table(catalog.instances) and Table(catalog.instances[dungeon.id])
    local fallback = entry and ID(entry.mapFloorID) or firstFloor
    if entry then
        local art=Artwork(entry.texture)
        if art then return art,Crop(entry.texCoord),fallback end
    end
    local native,crop=self:GetLFGInstanceArt(dungeon)
    if native or fallback then return native,crop,fallback end
end

function Guide:HideMapPreview(row)
    if row.mapPreview then row.mapPreview:Hide() end
    for _,texture in ipairs(row.mapTextures or {}) do texture:Hide();texture:SetTexture(nil) end
    row.mapPreviewFloorID=nil
end

local function MapTile(tile)
    if not Table(tile) or not ID(tile[1]) or not U.IsNumber(tile[2]) or not U.IsNumber(tile[3])
        or not U.IsNumber(tile[4]) or not U.IsNumber(tile[5]) or tile[4]<=0 or tile[5]<=0
        or math.abs(tile[2])>8192 or math.abs(tile[3])>8192 or tile[4]>8192 or tile[5]>8192
        or not U.IsNumber(tile[14]) then return nil end
    for index=6,13 do
        if not U.IsNumber(tile[index]) or math.abs(tile[index])>16 then return nil end
    end
    return tile
end

-- New Forever instances do not all have scenic LFG cards. Show a small view
-- of their actual installed first-floor map instead; this is original map art,
-- not a generic instance picture or a newly drawn replacement. Tiles share one
-- uniform fit and their original UVs. No native map/window is opened or changed.
function Guide:RenderMapPreview(row,floorID)
    self:HideMapPreview(row)
    if not ID(floorID) then return false end
    local floors=PC.DungeonData and Table(PC.DungeonData.floors)
    local floor=floors and Table(floors[floorID])
    local source=floor and Table(floor.tiles)
    if not source or #source==0 or #source>128 then return false end
    local tiles={}
    local left,top,right,bottom=math.huge,math.huge,-math.huge,-math.huge
    for _,candidate in ipairs(source) do
        local tile=MapTile(candidate)
        if tile then
            tiles[#tiles+1]=tile
            left,top=math.min(left,tile[2]),math.min(top,tile[3])
            right,bottom=math.max(right,tile[2]+tile[4]),math.max(bottom,tile[3]+tile[5])
        end
    end
    if #tiles==0 or right<=left or bottom<=top then return false end
    local scale=math.min(CARD_WIDTH/(right-left),CARD_ART_HEIGHT/(bottom-top))
    local x=(CARD_WIDTH-(right-left)*scale)/2-left*scale
    local y=(CARD_ART_HEIGHT-(bottom-top)*scale)/2-top*scale
    if not U.IsNumber(scale) or scale<=0 or not U.IsNumber(x) or not U.IsNumber(y) then return false end
    if not row.mapPreview then
        local preview=CreateFrame("Frame",nil,row)
        preview:SetPoint("TOPLEFT",row,"TOPLEFT",0,0);preview:SetSize(CARD_WIDTH,CARD_ART_HEIGHT)
        preview:SetClipsChildren(true);preview:EnableMouse(false)
        row.mapPreview,row.mapTextures=preview,{}
    end
    local _,effectiveScale=Read(row.mapPreview.GetEffectiveScale,row.mapPreview)
    local overlap=floor.artKind=="minimap" and 1/(U.IsNumber(effectiveScale) and effectiveScale>0 and effectiveScale or 1) or 0
    local shown=0
    for index,tile in ipairs(tiles) do
        local texture=row.mapTextures[index]
        if not texture then
            texture=row.mapPreview:CreateTexture(nil,"ARTWORK")
            if texture.SetSnapToPixelGrid then texture:SetSnapToPixelGrid(false) end
            if texture.SetTexelSnappingBias then texture:SetTexelSnappingBias(0) end
            row.mapTextures[index]=texture
        end
        texture:ClearAllPoints();texture:SetPoint("TOPLEFT",row.mapPreview,"TOPLEFT",x+tile[2]*scale-overlap,-(y+tile[3]*scale)+overlap)
        texture:SetSize(tile[4]*scale+2*overlap,tile[5]*scale+2*overlap)
        texture:SetDrawLayer("ARTWORK",math.max(-8,math.min(7,math.floor(tile[14]))))
        local wrap=floor.artKind=="minimap" and "CLAMPTOBLACKADDITIVE" or nil
        local ok,result=Read(texture.SetTexture,texture,tile[1],wrap,wrap,"TRILINEAR")
        local available=ok and U.IsPublic(result) and result~=false
        texture:SetTexCoord(unpack(tile,6,13));texture:SetShown(available)
        if available then shown=shown+1 end
    end
    row.mapPreview:SetShown(shown>0)
    if shown>0 then row.mapPreviewFloorID=floorID end
    return shown>0
end

function Guide:GetBossArt(boss,details)
    -- Generated display portraits are square. Native EJ illustrations are
    -- rectangular; center-crop those only as a fallback, never stretch their
    -- complete 2:1 image into the circular portrait recess.
    local displayID=Table(details) and ID(details.displayInfo) or ID(boss.displayInfo)
    local art=Table(details) and Artwork(details.iconImage) or Artwork(boss.iconImage)
    local illustrationCrop={.25,.75,0,1}
    if displayID then return art,displayID,illustrationCrop end
    local reference=self:GetReference(self.dungeonID,boss)
    local explicitNPC=Table(details) and ID(details.creatureID) or ID(boss.creatureID) or ID(boss.npcID)
    local npcID=explicitNPC or reference and (ID(reference.portraitCreatureID) or ID(reference.creatureID))
    local current=ForeverNPC(npcID)
    if current and ID(current.displayID) then return art,current.displayID,illustrationCrop end
    local catalog=PC.Data and Table(PC.Data.GuideArt)
    local entry=npcID and catalog and Table(catalog.bosses) and Table(catalog.bosses[npcID])
    if not entry then
        local routes=catalog and Table(catalog.routeBosses)
        local dungeon=routes and Table(routes[self.dungeonID])
        entry=dungeon and Table(dungeon[boss.id])
        if entry and (not ID(entry.creatureID) or npcID and ID(entry.creatureID)~=npcID) then entry=nil end
    end
    if entry and entry.confirmed==true then
        local texture=Artwork(entry.texture)
        displayID=ID(entry.displayID)
        if displayID then return art or texture,displayID,art and illustrationCrop or Crop(entry.texCoord) end
        if art then return art,nil,illustrationCrop end
        if texture then return texture,nil,Crop(entry.texCoord) end
    end
    if art then return art,nil,illustrationCrop end
end

function Guide:RememberCatalogScroll()
    if self.view~="catalog" or not self.catalogScroll then return end
    local ok,value=Read(self.catalogScroll.GetVerticalScroll,self.catalogScroll)
    if ok and U.IsNumber(value) and value>=0 then
        self.catalogScrollPositions=self.catalogScrollPositions or {}
        self.catalogScrollPositions[self.catalogKind or "dungeons"]=value
    end
end

function Guide:Back()
    if self.view~="details" then return false end
    return self:OpenCatalog(self.returnCatalogKind or self.catalogKind)
end

function Guide:ReturnToPahnsCodex()
    if PC:IsCombat() then return nil end
    if PC.UI and type(PC.UI.ShowMain)=="function" then return PC.UI:ShowMain() end
    return nil
end

function Guide:ShowView(view)
    local catalog=view=="catalog"
    self.catalogScroll:SetShown(catalog)
    self.catalogStatus:SetShown(catalog)
    self.breadcrumb:SetShown(not catalog)
    self.bossScroll:SetShown(not catalog);self.bossTitle:SetShown(not catalog)
    self.contentScroll:SetShown(not catalog);self.context:SetShown(not catalog)
    self.status:SetShown(not catalog)
    self.nativeButton:Hide();self.mapButton:SetShown(not catalog)
    self.lootHeading:SetShown(not catalog)
    self.allButton:SetShown(not catalog)
    self.filters.button:SetShown(not catalog)
    if catalog then self.filters.reset:Hide() else self.filters:Update() end
    self.backButton:SetShown(not catalog)
    self.catalogButton:SetText(not catalog and self.returnCatalogKind=="raids" and T("Raids") or T("Dungeons"))
    self.raidsButton:SetShown(catalog and self.hasRaids==true)
    self.catalogButton:SetButtonState(catalog and self.catalogKind~="raids" and "PUSHED" or "NORMAL",catalog and self.catalogKind~="raids")
    self.raidsButton:SetButtonState(catalog and self.catalogKind=="raids" and "PUSHED" or "NORMAL",catalog and self.catalogKind=="raids")
end

function Guide:OpenCatalog(kind)
    if not Enabled() then return nil,T("Dungeon Guide is disabled.") end
    if PC:IsCombat() then return nil,T("Please try again after combat.") end
    kind=Text(kind)=="raids" and "raids" or "dungeons"
    local entries,hasRaids=self:GetCatalog(kind)
    if not entries then return nil,T("The dungeon catalogue is unavailable.") end
    if not self.frame then self:Build() end
    self:RememberCatalogScroll()
    self.view,self.catalogKind,self.catalogEntries,self.hasRaids="catalog",kind,entries,hasRaids
    self.lfgArtCache=nil
    self.contentPending,self.currentItemIDs=nil,nil
    self.allBosses,self.filteredLoot,self.filters.waiting=nil,nil,nil
    self.dungeonID,self.stop,self.details,self.bosses,self.loot=nil,nil,nil,nil,nil
    self.frame:Show();self:ShowView("catalog")
    self.instanceTitle:SetText(kind=="raids" and T("Raids") or T("Dungeons"))
    self.catalogStatus:SetText(#entries==0 and (kind=="raids" and
        T("No raid records are available.") or
        T("No dungeon records are available.")) or "")
    self:RenderCatalog()
    return true
end

function Guide:RenderCatalog()
    for index,dungeon in ipairs(self.catalogEntries or {}) do
        local row=self.catalogRows[index]
        if not row then
            -- Only the picture is interactive. Level text and row spacing
            -- must not become a yellow clickable strip above the next image.
            row=CreateFrame("Button",nil,self.catalogChild);row:SetSize(CARD_WIDTH,CARD_ART_HEIGHT)
            row.art=row:CreateTexture(nil,"BACKGROUND");row.art:SetSize(CARD_WIDTH,CARD_ART_HEIGHT);row.art:SetPoint("TOPLEFT")
            row.art:SetTexCoord(0,.68359375,0,.7421875)
            row.pictureFrame=PictureFrame(row)
            row.highlight=row:CreateTexture(nil,"HIGHLIGHT");row.highlight:SetAllPoints(row.art);row.highlight:SetColorTexture(1,.82,0,.12)
            row.labelLayer=CreateFrame("Frame",nil,row);row.labelLayer:SetAllPoints(row);row.labelLayer:EnableMouse(false)
            if type(row.GetFrameLevel)=="function" and type(row.labelLayer.SetFrameLevel)=="function" then
                row.labelLayer:SetFrameLevel(row:GetFrameLevel()+2)
            end
            row.name=Font(row.labelLayer,"",170,"QuestTitleFontBlackShadow");row.name:SetJustifyH("CENTER");row.name:SetWordWrap(true);row.name:SetHeight(34)
            row.levels=Font(row.labelLayer,"",174,"GameFontHighlightSmall");row.levels:SetJustifyH("CENTER")
            row:SetScript("OnClick",function(button)
                if not Enabled() or PC:IsCombat() or not button.dungeon then return end
                local ok,reason=self:Open(button.dungeon.id)
                if not ok then self.catalogStatus:SetText(reason or "") end
            end)
            self.catalogRows[index]=row
        end
        row.dungeon=dungeon;row:ClearAllPoints();row:SetPoint("TOPLEFT",CATALOG_LEFT_INSET+((index-1)%4)*224,-CATALOG_TOP_INSET-math.floor((index-1)/4)*136)
        local art,crop,mapFloorID=self:GetInstanceArt(dungeon)
        row.art:SetTexture(art)
        crop=Crop(crop)
        row.art:SetTexCoord(crop[1],crop[2],crop[3],crop[4])
        if art and type(row.art.GetTextureFileID)=="function" then
            local ok,fileID=Read(row.art.GetTextureFileID,row.art)
            if not ok or not ID(fileID) then art=nil end
        end
        row.art:SetShown(art~=nil)
        local mapShown=false
        if not art then mapShown=self:RenderMapPreview(row,mapFloorID) else self:HideMapPreview(row) end
        local hasArt=art~=nil or mapShown
        for _,edge in ipairs(row.pictureFrame)do edge:SetShown(hasArt)end
        row.name:SetText(Name(dungeon));row.name:ClearAllPoints()
        row.name:SetPoint("TOP",row,"TOP",0,hasArt and -58 or -30)
        local color=hasArt and HEADING or INK
        row.name:SetTextColor(color[1],color[2],color[3])
        row.levels:ClearAllPoints();row.levels:SetPoint("TOP",row,"TOP",0,hasArt and -106 or -72)
        local levels=Table(dungeon.levels)
        local minimum,maximum=levels and ID(levels[1]),levels and ID(levels[2])
        row.levels:SetText(minimum and maximum and maximum>=minimum and
            (minimum==maximum and tostring(minimum) or string.format("%d–%d",minimum,maximum)) or "")
        row:Show()
    end
    for index=#(self.catalogEntries or {})+1,#self.catalogRows do
        local row=self.catalogRows[index];row.dungeon=nil;self:HideMapPreview(row);row:Hide()
    end
    self.catalogChild:SetHeight(math.max(1,math.ceil(#(self.catalogEntries or {})/4)*136+CATALOG_TOP_INSET))
    local saved=self.catalogScrollPositions and self.catalogScrollPositions[self.catalogKind] or 0
    local ok,viewport=Read(self.catalogScroll.GetHeight,self.catalogScroll)
    local height=math.max(1,math.ceil(#(self.catalogEntries or {})/4)*136+CATALOG_TOP_INSET)
    if not U.IsNumber(saved) or saved<0 then saved=0 end
    if ok and U.IsNumber(viewport) and viewport>0 then saved=math.min(saved,math.max(0,height-viewport)) end
    self.catalogScroll:SetVerticalScroll(saved)
    UpdateScroll(self.catalogScroll,self.catalogChild)
end

function Guide:Open(dungeonID,stop)
    if not Enabled() then return nil,T("Dungeon Guide is disabled.") end
    if PC:IsCombat() then return nil,T("Please try again after combat.") end
    local dungeon=PC.Dungeons and PC.Dungeons:Get(dungeonID)
    if not Table(dungeon) then return nil,T("Unknown dungeon.") end
    if not U.IsPublic(stop) or (stop~=nil and not Table(stop)) then return nil,T("Invalid boss selection.") end
    local bosses=self:GetBosses(dungeonID)
    local selected,selectedIndex
    if Table(stop) then
        local ref=self:GetReference(dungeonID,stop)
        local pinNPC=ref and ref.portraitCreatureID
        if ref and ref.separateNPCs and PC.DungeonRares then
            local _,visibleNPC=PC.DungeonRares:Status(stop.id)
            pinNPC=visibleNPC or pinNPC
        end
        for index,boss in ipairs(bosses) do
            local matchesPin=boss.mapStopID and boss.mapStopID==stop.id and boss.mapFloorID==stop.floorID
                and pinNPC and boss.creatureID==pinNPC
            if matchesPin or (boss.id==stop.id and boss.floorID==stop.floorID) then
                selected,selectedIndex=boss,index
                break
            end
        end
    else selected,selectedIndex=bosses[1],1 end
    if not selected then return nil,T("No boss is available for this selection.") end
    local details=PC.Dungeons:GetEncounterDetails(dungeonID,selected,true)
    if not Table(details) then return nil,T("Boss information is unavailable.") end
    self:RememberCatalogScroll()
    self.dungeonID,self.bosses=dungeonID,bosses
    self.nativeBossDetails=nil
    self.returnCatalogKind=U.IsPublic(dungeon.raid) and dungeon.raid==true and "raids" or "dungeons"
    self.view="details"
    if not self.frame then self:Build() end
    self.frame:Show()
    self:ShowView("details")
    self.instanceTitle:SetText(PC.Dungeons:GetName(dungeonID))
    self.breadcrumb:SetText(">  "..PC.Dungeons:GetName(dungeonID))
    if not self:SelectBoss(selected,details) then self:Close();return nil,T("Boss information is unavailable.") end
    local height=self.bossScroll:GetHeight()
    local offset=(selectedIndex-1)*BOSS_STRIDE - (height-BOSS_HEIGHT)/2
    self.bossScroll:SetVerticalScroll(math.max(0,math.min(offset,self.bossChild:GetHeight()-height)))
    return true
end

function Guide:Build()
    local frame=CreateFrame("Frame","PahnsCodexDungeonJournal",UIParent,"PortraitFrameTemplate")
    self.frame=frame
    frame:SetSize(FRAME_WIDTH,600);frame:SetPoint("CENTER");frame:SetClampedToScreen(true);frame:SetFrameStrata("DIALOG")
    frame:SetMovable(true);frame:EnableMouse(true);frame:RegisterForDrag("LeftButton")
    frame:SetScript("OnDragStart",function()if not PC:IsCombat() then frame:StartMoving() end end)
    frame:SetScript("OnDragStop",function()frame:StopMovingOrSizing() end)
    SetTitle(frame,T("Dungeon Guide"))
    if frame.PortraitContainer and frame.PortraitContainer.portrait then frame.PortraitContainer.portrait:SetTexture("Interface\\Icons\\INV_Misc_Book_09") end
    if UISpecialFrames then table.insert(UISpecialFrames,"PahnsCodexDungeonJournal") end
    local paper=frame:CreateTexture(nil,"BACKGROUND")
    paper:SetTexture(PARCHMENT,nil,nil,"TRILINEAR")
    paper:SetTexCoord(PARCHMENT_CROP[1],PARCHMENT_CROP[2],PARCHMENT_CROP[3],PARCHMENT_CROP[4])
    paper:SetPoint("TOPLEFT",8,-28);paper:SetPoint("BOTTOMRIGHT",-8,8)
    self.parchment=paper
    self.catalogButton=Button(frame,T("Dungeons"),116,function()
        if self.view=="details" then self:Back() else self:OpenCatalog() end
    end)
    self.catalogButton:SetPoint("TOPLEFT",74,-40)
    self.raidsButton=Button(frame,T("Raids"),116,function()self:OpenCatalog("raids")end)
    self.raidsButton:SetPoint("TOPLEFT",198,-40)
    self.breadcrumb=Font(frame,"",290,"GameFontNormal",HEADING)
    self.breadcrumb:SetWordWrap(false)
    self.breadcrumb:SetPoint("TOPLEFT",202,-44)
    self.instanceTitle=Font(frame,"",325,"GameFontNormalLarge",HEADING)
    self.instanceTitle:SetPoint("TOPLEFT",26,-76)
    self.bossTitle=Font(frame,"",PAGE_WIDTH,"GameFontNormalLarge",HEADING)
    self.bossTitle:SetPoint("TOPLEFT",frame,"TOPLEFT",RIGHT_PAGE,-76)
    self.bossScroll=CreateFrame("ScrollFrame",nil,frame,"UIPanelScrollFrameTemplate")
    self.bossScroll:SetPoint("TOPLEFT",24,-116);self.bossScroll:SetSize(325,412)
    self.bossScroll:SetPoint("BOTTOMLEFT",frame,"BOTTOMLEFT",24,72)
    self.bossChild=CreateFrame("Frame",nil,self.bossScroll);self.bossChild:SetSize(325,1);self.bossScroll:SetScrollChild(self.bossChild)
    self.contentScroll=CreateFrame("ScrollFrame",nil,frame,"UIPanelScrollFrameTemplate")
    self.contentScroll:SetPoint("TOPLEFT",frame,"TOPLEFT",RIGHT_PAGE,-116);self.contentScroll:SetSize(PAGE_WIDTH,402)
    self.contentScroll:SetPoint("BOTTOMRIGHT",frame,"BOTTOMRIGHT",-64,82)
    self.content=CreateFrame("Frame",nil,self.contentScroll);self.content:SetSize(CONTENT_WIDTH,1);self.contentScroll:SetScrollChild(self.content)
    self.catalogScroll=CreateFrame("ScrollFrame",nil,frame,"UIPanelScrollFrameTemplate")
    self.catalogScroll:SetPoint("TOPLEFT",24,-116);self.catalogScroll:SetSize(868,430)
    self.catalogScroll:SetPoint("BOTTOMRIGHT",frame,"BOTTOMRIGHT",-48,54)
    self.catalogChild=CreateFrame("Frame",nil,self.catalogScroll);self.catalogChild:SetSize(868,1);self.catalogScroll:SetScrollChild(self.catalogChild)
    self.catalogStatus=Font(frame,"",680,"GameFontHighlightSmall");self.catalogStatus:SetPoint("BOTTOMLEFT",24,22)
    self.body=Font(self.content,"",CONTENT_WIDTH,"GameFontBlack")
    self.body:SetPoint("TOPLEFT",0,0);self.body:SetWordWrap(true)
    self.context=Font(frame,"",PAGE_WIDTH,"GameFontHighlightSmall");self.context:SetPoint("TOPLEFT",frame,"TOPLEFT",RIGHT_PAGE,-97);self.context:SetWordWrap(false)
    self.context:SetHeight(16)
    self.nativeButton=Button(frame,T("Open in Blizzard journal"),222,function()
        if not self.stop then return end
        local ok,reason=PC.Dungeons:OpenNativeJournal(self.dungeonID,self.stop)
        if not ok then self.status:SetText(reason or "") end
    end)
    self.nativeButton:SetPoint("BOTTOMLEFT",216,18)
    self.backButton=Button(frame,T("Back"),88,function()self:Back()end)
    self.backButton:SetPoint("BOTTOMLEFT",24,18)
    self.mapButton=Button(frame,T("Map"),88,function()
        local opened,reason
        if PC.DungeonMap and PC.DungeonMap.OpenDungeon then
            opened,reason=PC.DungeonMap:OpenDungeon(self.dungeonID,{
                dungeonID=self.dungeonID, boss=self.stop, allBosses=self.allBosses,
                bossScroll=self.bossScroll:GetVerticalScroll(), lootScroll=self.contentScroll:GetVerticalScroll(),
            })
        end
        if opened then self:Close() else self.status:SetText(reason or T("The world map is unavailable.")) end
    end)
    self.mapButton:SetPoint("BOTTOMLEFT",120,18)
    self.mainButton=Button(frame,T("Back to PahnsCodex"),198,function()self:ReturnToPahnsCodex()end)
    self.mainButton:SetPoint("BOTTOMRIGHT",-24,18)
    self.status=Font(frame,"",PAGE_WIDTH,"GameFontHighlightSmall");self.status:SetPoint("BOTTOMLEFT",frame,"BOTTOMLEFT",RIGHT_PAGE,50);self.status:SetHeight(30);self.status:SetWordWrap(true)
    self.bossRows,self.lootRows,self.catalogRows={},{},{}
    self.lootHeading=Font(frame,T("Loot"),70,"GameFontNormal",HEADING)
    self.lootHeading:SetPoint("TOPLEFT",RIGHT_PAGE,-44)
    self.allButton=Button(frame,T("All bosses"),122,function()self:ToggleAll()end)
    self.allButton:SetPoint("TOPLEFT",582,-40)
    self.filters=PC.ItemFilters:Create(frame,false,144,function()self:RenderContent(true)end)
    self.filters.button:SetPoint("TOPLEFT",710,-40)
    self.contentScroll:HookScript("OnVerticalScroll",function()self:RenderLootRows(true)end)
    frame:HookScript("OnSizeChanged",function()
        UpdateScroll(self.bossScroll,self.bossChild);UpdateScroll(self.contentScroll,self.content)
        UpdateScroll(self.catalogScroll,self.catalogChild)
    end)
    frame:SetScript("OnHide",function()
        self.contentPending=nil
        if GameTooltip and GameTooltip.IsOwned and GameTooltip:IsOwned(frame) then GameTooltip:Hide() end
    end)
    frame:Hide()
end

function Guide:RenderBosses()
    for index,boss in ipairs(self.bosses) do
        local row=self.bossRows[index]
        if not row then
            row=CreateFrame("Button",nil,self.bossChild)
            row:SetSize(325,BOSS_HEIGHT);row:SetPoint("TOPLEFT",0,-(index-1)*BOSS_STRIDE)
            row.paper=row:CreateTexture(nil,"BACKGROUND");row.paper:SetAllPoints();row.paper:SetTexture(SHEET)
            row.paper:SetTexCoord(.00195313,.63671875,.21386719,.26757813)
            row.selected=row:CreateTexture(nil,"BORDER");row.selected:SetAllPoints();row.selected:SetTexture(SHEET)
            row.selected:SetTexCoord(.00195313,.63671875,.15820313,.21191406)
            row.portrait=row:CreateTexture(nil,"ARTWORK")
            -- The native paper row's circular recess is centered 36px from
            -- its left and top edges. A square portrait must use that center,
            -- rather than the authored illustration's offset/transparent half.
            row.portrait:SetSize(52,52);row.portrait:SetPoint("CENTER",row,"TOPLEFT",36,-36)
            if type(row.CreateMaskTexture)=="function" and type(row.portrait.AddMaskTexture)=="function" then
                row.portraitMask=row:CreateMaskTexture(nil,"ARTWORK")
                row.portraitMask:SetTexture("Interface\\CharacterFrame\\TempPortraitAlphaMask","CLAMPTOBLACKADDITIVE","CLAMPTOBLACKADDITIVE")
                row.portraitMask:SetAllPoints(row.portrait)
                row.portrait:AddMaskTexture(row.portraitMask)
            end
            row.name=Font(row,"",246,"GameFontNormal",BOSS_NAME);row.name:SetPoint("LEFT",row,"LEFT",70,0);row.name:SetWordWrap(true)
            row:SetScript("OnClick",function(button)if button.boss then self:SelectBoss(button.boss)end end)
            self.bossRows[index]=row
        end
        row.boss=boss;row.name:SetText(Name(boss));row.portrait:ClearAllPoints()
        local selected=not self.allBosses and self.stop and boss.id==self.stop.id and boss.floorID==self.stop.floorID or false
        local details=selected and Table(self.details)
        local art,displayID,crop=self:GetBossArt(boss,details)
        if not selected and not art and not displayID then
            details=self:GetNativeBossDetails(boss)
            art,displayID,crop=self:GetBossArt(boss,details)
        end
        row.portrait:SetSize(52,52);row.portrait:SetPoint("CENTER",row,"TOPLEFT",36,-36)
        PC.Portraits:Apply(row.portrait,row,displayID,art,Crop(crop))
        -- The row artwork reserves a portrait slot even while its actual image
        -- is unavailable. Names always begin after that slot, never inside it.
        row.name:ClearAllPoints();row.name:SetPoint("LEFT",row,"LEFT",70,0)
        row.name:SetWidth(246)
        row.selected:SetShown(selected)
        local color=selected and HEADING or BOSS_NAME
        row.name:SetTextColor(color[1],color[2],color[3])
        row:Show()
    end
    for index=#self.bosses+1,#self.bossRows do self.bossRows[index].boss=nil;self.bossRows[index]:Hide() end
    self.bossChild:SetHeight(math.max(1,(#self.bosses-1)*BOSS_STRIDE+BOSS_HEIGHT))
    UpdateScroll(self.bossScroll,self.bossChild)
end

function Guide:LootRow(index)
    if self.lootRows[index] then return self.lootRows[index] end
    local row=CreateFrame("Button",nil,self.content)
    row.icon=row:CreateTexture(nil,"ARTWORK");row.icon:SetSize(46,46);row.icon:SetPoint("LEFT",0,0)
    row.name=Font(row,"",CONTENT_WIDTH-55,"GameFontNormal");row.name:SetPoint("TOPLEFT",55,-7)
    row.slot=Font(row,"",CONTENT_WIDTH-55,"GameFontHighlightSmall");row.slot:SetPoint("TOPLEFT",55,-27)
    row.source=Font(row,"",CONTENT_WIDTH-55,"GameFontHighlightSmall");row.source:SetPoint("TOPLEFT",55,-44)
    row.name:SetWordWrap(false);row.slot:SetWordWrap(false);row.source:SetWordWrap(false)
    row:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight","ADD")
    row:SetScript("OnEnter",function(button)
        local item=button.item
        if not item or not GameTooltip then return end
        PC.ItemFilters:Tooltip(button,item.itemID,item.link,item.name)
        if item.bossNames then GameTooltip:AddLine(item.bossNames,1,.82,0,true) end
        if item.reference then
            GameTooltip:AddLine(T("Unconfirmed reference drop; current availability may differ."),1,.82,0,true)
        end
        if Text(item.sourceRequirement) then GameTooltip:AddLine(item.sourceRequirement,1,.82,0,true) end
        if self.lootContext~="" then GameTooltip:AddLine(self.lootContext,.75,.75,.75,true) end
        GameTooltip:Show()
    end)
    row:SetScript("OnLeave",function()if GameTooltip then GameTooltip:Hide()end end)
    row:SetScript("OnClick",function(button)
        if button.item and Enabled() then PC.ItemFilters:ModifiedClick(button.item.itemID,button.item.link) end
    end)
    self.lootRows[index]=row
    return row
end

-- Long raid lists use the same few buttons as a single boss.
function Guide:RenderLootRows(scrolling)
    local items=self.filteredLoot
    if not items then return end
    local stride=self.allBosses and 68 or 58
    local offset=math.floor(self.contentScroll:GetVerticalScroll()/stride)
    if scrolling and offset==self.lootOffset then return end
    self.lootOffset=offset
    local count=math.min(math.ceil(self.contentScroll:GetHeight()/stride)+1,math.max(0,#items-offset))
    for i=1,count do
        local item=items[i+offset]
        local row=self:LootRow(i)
        if row.item~=item and GameTooltip and GameTooltip.IsOwned and GameTooltip:IsOwned(row) then GameTooltip:Hide() end
        row:ClearAllPoints();row:SetPoint("TOPLEFT",0,-(offset+i-1)*stride);row:SetSize(CONTENT_WIDTH,stride-4)
        row.item=item;row.icon:SetTexture(item.icon or "Interface\\Icons\\INV_Misc_QuestionMark")
        row.name:SetText(item.link or item.name or (T("Item ")..item.itemID))
        local line=item.slot or ""
        if item.armorType and item.armorType~=line then line=(line~="" and line.." · " or "")..item.armorType end
        row.slot:SetText(self.filters:TokenLabel(item.itemID) or line);row.source:SetText(item.bossNames or "");row:Show()
    end
    for i=count+1,#self.lootRows do
        local row=self.lootRows[i]
        row.item=nil;row:Hide()
    end
end

function Guide:RenderContent(reuseLoot,offset)
    if not Enabled() or PC:IsCombat() or not self.details then return end
    local details=self.details
    self.allButton:SetButtonState(self.allBosses and "PUSHED" or "NORMAL",self.allBosses)
    self.bossTitle:SetText(self.allBosses and T("All bosses") or details.name or Name(self.stop))
    local hasNative=not self.allBosses and ID(details.journalEncounterID)~=nil
    self.nativeButton:SetEnabled(hasNative);self.nativeButton:SetShown(hasNative)
    local dungeon=PC.Dungeons:Get(self.dungeonID)
    self.mapButton:SetEnabled(dungeon and #dungeon.floorIDs>0 and (self.allBosses or not dungeon.raid or self.stop.floorID~=nil or self.stop.mapFloorID~=nil))
    self.body:SetText("");self.body:Show()
    self.context:SetText(not self.allBosses and self.stop.creatureID and details.note or "")
    if not reuseLoot then
        self.filters.waiting=nil
        self.loot=self.allBosses and self:InstanceLoot() or self:GetLoot(details)
    end
    self.lootContext=self:GetFilterContext()
    local items=self.loot
    self.filters.unrated=0
    local status=""
    if self.filters:Active() then
        items={}
        for _,item in ipairs(self.loot) do
            if self.filters:Matches(item.itemID,item) then items[#items+1]=item end
        end
        status=self.filters:Summary(#items,#self.loot)
    end
    self.status:SetText(status)
    if #items==0 then
        if #self.loot>0 or self.allBosses then self.body:SetText(T("No matching entries."))
        elseif not ID(details.journalEncounterID) or (Table(details.reference) and U.IsPublic(details.reference.lootUnavailable) and details.reference.lootUnavailable==true) then
            self.body:SetText(T("No loot data is recorded for this boss yet. Its drops remain unknown."))
        else self.body:SetText(T("No matching loot is currently loaded for this boss. This does not mean the boss has no loot. Open the Blizzard journal to load its data.")) end
    end
    self.filteredLoot=items
    self.content:SetHeight(math.max(#items*(self.allBosses and 68 or 58),self.body:GetStringHeight()+16))
    self.contentScroll:SetVerticalScroll(offset or 0)
    self:RenderLootRows()
    UpdateScroll(self.contentScroll,self.content)
end

function Guide:Initialize()
    PC:RegisterCallback("SETTINGS_CHANGED",function(key)
        if key==nil or key=="enableDungeons" or key=="showDungeonBosses" or key=="showDungeonJournal" then
            if not Enabled() then self:Close() end
        end
    end)
    PC:RegisterEvent("EJ_LOOT_DATA_RECIEVED",function()
        self:ScheduleContentRefresh()
    end)
    local function loaded(event,itemID,success)
        if not self.currentItemIDs or not U.IsPublic(success) or success~=true or not ID(itemID) then return end
        if self.filters:Received(itemID) or (event=="GET_ITEM_INFO_RECEIVED" and self.currentItemIDs[itemID]) then
            self:ScheduleContentRefresh(itemID)
        end
    end
    PC:RegisterEvent("GET_ITEM_INFO_RECEIVED",loaded)
    PC:RegisterEvent("ITEM_DATA_LOAD_RESULT",loaded)
end

function Guide:ScheduleContentRefresh(itemID)
    if not Enabled() or not self.frame or not self.frame:IsShown() or self.view~="details" or PC:IsCombat() then return end
    local ticket=self.contentPending
    if ticket then
        if not itemID then ticket.full=true else ticket[itemID]=true end
        return
    end
    ticket={}
    if itemID then ticket[itemID]=true else ticket.full=true end
    self.contentPending=ticket
    local function refresh()
        if self.contentPending~=ticket then return end
        self.contentPending=nil
        if not Enabled() or not self.frame:IsShown() or self.view~="details" or PC:IsCombat() then return end
        if ticket.full then self:RenderContent();return end
        -- An item cache notification only changes the named items. Keep the
        -- encounter, native attribution and all other item data intact.
        for _,row in ipairs(self.loot or {}) do
            if ticket[row.itemID] then
                local info=self:ItemRecord(row.itemID)
                row.name,row.link=info.name or row.name,info.link or row.link
                row.slot,row.icon=info.slot or row.slot,info.icon or row.icon
                row.armorType=info.armorType or row.armorType
                row.factID,row.fact=info.factID,info.fact
                row.itemStats,row.allowedClasses=nil,nil
            end
        end
        self:RenderContent(true,self.contentScroll:GetVerticalScroll())
    end
    if C_Timer and type(C_Timer.After)=="function" then C_Timer.After(0,refresh) else refresh() end
end
