local _,PC=...
local T = PC.Translate or function(text) return text end
local Ranks={}
PC:RegisterModule("ProfessionRanks",Ranks)
local U=PC.Util

local tierNames={T("Apprentice"),T("Journeyman"),T("Expert"),T("Artisan")}
local methods={trainer=T("Trainer"),book=T("Book"),quest=T("Quest")}
local function public(value)return U.IsPublic(value)end
local function text(value)return public(value)and type(value)=="string"and value or nil end
local function id(value)return U.IsInteger(value)and value>0 and value or nil end
local function call(fn,...)
    if type(fn)~="function"then return nil end
    local ok,a=pcall(fn,...);if ok then return a end
end
local function enabled()
    return PC:IsFeatureEnabled("enableProfessions")
end
local function owned(professionID)
    local skill=PC.Professions and PC.Professions.own and PC.Professions.own[professionID]
    return U.IsNumber(skill)and skill>0
end
local function point(source)
    return public(source)and type(source)=="table"and id(source.mapID)and U.IsNumber(source.x)and U.IsNumber(source.y)
        and source.x>=0 and source.x<=1 and source.y>=0 and source.y<=1
end
local function copy(t)local result={};for k,v in pairs(t or{})do result[k]=v end;return result end
local function profName(prof)
    return T(prof.names[PC.locale or "enUS"] or prof.names.enUS)
end
local function requirements(rank)
    local parts={}
    if U.IsInteger(rank.requiredSkill)and rank.requiredSkill>=0 then
        parts[#parts+1]=string.format(T("From skill %d"),rank.requiredSkill)
    end
    if id(rank.requiredLevel)then parts[#parts+1]=string.format(T("Level %d"),rank.requiredLevel)end
    return table.concat(parts," · ")
end
local function itemName(rank)
    local name=rank.itemID and C_Item and call(C_Item.GetItemNameByID,rank.itemID)
    return text(name)or rank.itemName
end

function Ranks:Initialize()
    self.data=PC.Data and PC.Data.ProfessionRanks or {professions={},sources={}}
    self.byID={};self.bySpell={};self.mapNames={}
    for _,prof in pairs(self.data.professions)do
        for _,rank in ipairs(prof.ranks)do
            local entry={profession=prof,rank=rank}
            self.byID[rank.id]=entry
            if rank.spellID then self.bySpell[rank.spellID]=entry end
        end
    end
end

function Ranks:IsRankNeeded(rankID)
    if not enabled() or not text(rankID) then return false end
    local entry=self.byID and self.byID[rankID]
    if not entry or not owned(entry.profession.id) then return false end
    local p,rank,prof=PC.Professions,entry.rank,entry.profession
    local learned=p.store and p.store.knowledge and p.store.knowledge[rank.spellID]
    if learned and learned.known==true and learned.professionID==prof.id then return false end
    local cap=call(p.GetSkillCap,p,prof.id)
    if id(cap) then return rank.cap>cap end
    -- When the cap is unavailable, a base skill strictly above the
    -- previous limit proves that rank. Merely reaching the limit does not.
    local previous=prof.ranks[rank.tier-1]
    return previous~=nil and p.own[prof.id]<=previous.cap
end

-- Rank books also occur in the recipe catalogue. Only suggest them on
-- the map while useful. The rank directory can still preview future ranks.
function Ranks:CanMarkSpell(spell)
    local entry=self.bySpell and self.bySpell[spell]
    if not entry then return true end
    local rank=entry.rank
    if not self:IsRankNeeded(rank.id) then return false end
    if rank.requiredSkill and PC.Professions.own[entry.profession.id]<rank.requiredSkill then return false end
    local level=rank.requiredLevel and call(UnitLevel,"player")
    return not id(level) or level>=rank.requiredLevel
end

function Ranks:GetSources(rankID,mapID)
    if not enabled()or not text(rankID)then return {}end
    local entry=self.byID and self.byID[rankID]
    if not entry then return {}end
    local prof,rank=entry.profession,entry.rank
    if not self:IsRankNeeded(rankID)then return {}end
    local faction=PC.Professions and text(PC.Professions.faction)
    local result,seen={},{}
    for _,ref in ipairs(rank.sourceRefs or{})do
        local source=self.data.sources[ref.npcID]
        if source and(not mapID or source.mapID==mapID and point(source))
            and(not source.faction or not faction or source.faction==faction)
            and(not PC.Availability or PC.Availability:IsAvailable(source.npcID))then
            local key=source.npcID..":"..tostring(source.mapID or 0)
            if not seen[key]then
                seen[key]=true
                local p=copy(source)
                p.id=rankID..":"..key;p.professionRankSource=true;p.rankID=rankID
                p.professionID=prof.id;p.serviceType="profession-rank";p.confirmed=true;p.reference=false
                local location=text(source.zoneName)
                if not location and id(source.mapID)then
                    location=self.mapNames[source.mapID]
                    if not location then location=PC:GetMapName(source.mapID);self.mapNames[source.mapID]=location end
                end
                p.label=source.name..(location and" · "..location or"")
                p.details={profName(prof).." · "..tierNames[rank.tier].." · "..string.format(T("up to %d"),rank.cap),requirements(rank)}
                if rank.method=="book"then p.details[#p.details+1]=T("Book: ")..(itemName(rank)or"")
                elseif rank.method=="quest"then
                    local native=C_QuestLog and call(C_QuestLog.GetTitleForQuestID,ref.questID)
                    p.details[#p.details+1]=T("Quest: ")..(text(native)or ref.questName or"")
                    p.learningQuestID=ref.questID
                else p.details[#p.details+1]=T("Learn the profession rank at this trainer.")end
                if source.note=="annora"then
                    p.details[#p.details+1]=T("Uldaman: between the Map Chamber and Temple Hall. Clear the scorpions so Annora appears.")
                end
                if not faction and source.faction then p.details[#p.details+1]=source.faction end
                result[#result+1]=p
            end
        end
    end
    table.sort(result,function(a,b)if a.name==b.name then return a.npcID<b.npcID end;return a.name<b.name end)
    return result
end

-- For automatic teacher pins require a known current cap and the exact
-- next rank. The directory can still list future ranks and dungeon sources.
function Ranks:AppendMapTrainers(entries,mapID)
    local p=PC.Professions
    for professionID in pairs(p.own or {}) do
        local prof=self.data.professions[professionID]
        local cap=p:GetSkillCap(professionID)
        if prof and cap and p:MapFilter(professionID) then
            for i=2,#prof.ranks do
                local rank=prof.ranks[i]
                if prof.ranks[i-1].cap==cap and rank.method=="trainer" and self:CanMarkSpell(rank.spellID) then
                    for _,teacher in ipairs(self:GetSources(rank.id,mapID)) do entries[#entries+1]=teacher end
                    break
                end
            end
        end
    end
end

function Ranks:List()
    if not enabled()then return {}end
    local result={}
    for _,entry in pairs(self.byID or{})do
        local prof,rank=entry.profession,entry.rank
        if self:IsRankNeeded(rank.id)then
        local name=profName(prof)
        local row={id=rank.id,kind="professionRank",professionID=prof.id,spellID=rank.spellID,tier=rank.tier,cap=rank.cap,
            professionName=name,method=rank.method,requiredSkill=rank.requiredSkill,requiredLevel=rank.requiredLevel,
            label=name.." · "..tierNames[rank.tier].." ("..string.format(T("up to %d"),rank.cap)..")",
            description=(methods[rank.method]or"").." · "..requirements(rank),details={requirements(rank)},confirmed=true,reference=false}
        local own=PC.Professions and PC.Professions.own and PC.Professions.own[prof.id]
        row.isOwn=U.IsNumber(own)and own>0 or false
        if rank.method=="book"then row.details[#row.details+1]=T("Book: ")..(itemName(rank)or"")end
        local sources=self:GetSources(rank.id)
        local search={row.label,prof.names.enUS,prof.names.deDE}
        for i,source in ipairs(sources)do
            search[#search+1]=source.label
            for _,line in ipairs(source.details)do search[#search+1]=line end
            if i<=6 then row.details[#row.details+1]=source.label end
        end
        row.searchText=table.concat(search," ")
        if #sources>6 then row.details[#row.details+1]=string.format(T("%d more learning locations"),#sources-6)end
        if #sources==1 then
            for _,line in ipairs(sources[1].details)do
                if line~=requirements(rank)then row.details[#row.details+1]=line end
            end
        end
        result[#result+1]=row
        end
    end
    table.sort(result,function(a,b)
        if a.isOwn~=b.isOwn then return a.isOwn end
        if a.professionName~=b.professionName then return a.professionName<b.professionName end
        return a.tier<b.tier
    end)
    return result
end

function Ranks:GetSummary()
    return T("Profession ranks 0–300 · Your professions. Search for a profession or trainer.")
end

function Ranks:CanNavigateSource(source)
    return enabled()and public(source)and type(source)=="table" and public(source.professionRankSource)and source.professionRankSource==true and owned(source.professionID)and self:IsRankNeeded(source.rankID)and point(source)and true or false
end

function Ranks:CanShowSource(source)
    if not enabled()or not public(source)or type(source)~="table"or not public(source.professionRankSource)or source.professionRankSource~=true then return false end
    if not owned(source.professionID)or not self:IsRankNeeded(source.rankID)then return false end
    if point(source)then return true end
    return text(source.dungeonID)and PC:IsFeatureEnabled("enableDungeons")and PC.Dungeons and PC.Dungeons:Get(source.dungeonID)~=nil or false
end

function Ranks:ShowSource(source)
    if PC:IsCombat()then return nil,T("Please try again after combat.")end
    if not self:CanShowSource(source)then return nil,T("This learning location is unavailable.")end
    if point(source)then return PC.Map:ShowPoint(source)end
    -- A known dungeon location is a browse action, not an NPC/entrance point.
    -- Open the existing dungeon map without fabricating coordinates or a route.
    local ok,reason
    if PC.DungeonMap and PC.DungeonMap.OpenDungeon then
        ok,reason=PC.DungeonMap:OpenDungeon(source.dungeonID)
    end
    return ok,reason or (not ok and T("The world map is unavailable.")or nil)
end
