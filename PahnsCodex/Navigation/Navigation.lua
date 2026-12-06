local addonName,PC=...
local T = PC.Translate or function(text) return text end
local U=PC.Util
local Navigation={}
PC:RegisterModule("Navigation",Navigation)

local function feature(key)
    if type(PC.IsFeatureEnabled)=="function"then return PC:IsFeatureEnabled(key)end
    return PC.db and PC.db.enabled~=false and PC.db[key]~=false
end

local function read(fn,...)
    if type(fn)~="function"then return false end
    return pcall(fn,...)
end

local function label(value,fallback)
    return U.IsPublic(value)and type(value)=="string"and value or fallback or ""
end

local ENGINE_CVAR="showInGameNavigation"
local function engineName(value)
    return U.IsPublic(value)and type(value)=="string"and value:lower()=="showingamenavigation"
end
local function engineValue(api)
    local ok,value=read(api and api.GetCVar,ENGINE_CVAR)
    if ok and U.IsPublic(value)and(value=="0"or value=="1")then return value end
end
local function engineInfo()
    local api=C_CVar
    if not api or type(api.GetCVarInfo)~="function"or type(api.GetCVar)~="function"
        or type(api.SetTempCVar)~="function"or type(api.RemoveTempCVar)~="function"then return end
    local ok,value,_,_,_,locked,secure,readOnly=read(api.GetCVarInfo,ENGINE_CVAR)
    if not ok or not U.IsPublic(value)or(value~="0"and value~="1")then return end
    local writable=U.IsPublic(locked)and locked==false and U.IsPublic(secure)and secure==false
        and U.IsPublic(readOnly)and readOnly==false
    return api,value,writable
end

function Navigation:MutateEngine(api,method,value)
    local mutation={method=method,value=value,seen={}}
    local previousMutation=self.engineMutation
    self.engineMutation=mutation
    local ok,result
    if method=="RemoveTempCVar"then ok,result=read(api[method],ENGINE_CVAR)
    else ok,result=read(api[method],ENGINE_CVAR,value)end
    self.engineMutation=previousMutation
    local expected=method=="RemoveTempCVar"and"0"or"1"
    if not mutation.foreign and not mutation.eventObserved and engineValue(api)==expected then
        self.enginePendingEvents=self.enginePendingEvents or{}
        self.enginePendingEvents[#self.enginePendingEvents+1]=expected
    end
    return ok and U.IsPublic(result)and result~=false,mutation
end

function Navigation:YieldEngine(value)
    self.engineOwned=nil
    self.engineYielded,self.engineAttempted=true,true
    self.enginePendingEvents=nil
    if value=="0"then self.engineOptedOut=true end
    if value=="1"then self.engineOptedOut=nil end
end

function Navigation:ObserveEngineChoices(api)
    if type(hooksecurefunc)~="function"then return false end
    self.engineHooks=self.engineHooks or{}
    for _,definition in ipairs({{api,"SetCVar"},{api,"SetTempCVar"},{api,"RemoveTempCVar"},{_G,"SetCVar"}})do
        local owner,method=definition[1],definition[2]
        local installed=self.engineHooks[owner]
        if type(owner[method])=="function"and not(installed and installed[method])then
            local token={}
            local ok,result=read(hooksecurefunc,owner,method,function(name,value)
                if not engineName(name)then return end
                local mutation=self.engineMutation
                if mutation and mutation.method==method and not mutation.seen[token]
                    and(method=="RemoveTempCVar"or(U.IsPublic(value)and value==mutation.value))then
                    mutation.seen[token]=true;return
                end
                local owned=self.engineOwned
                local desired=U.IsPublic(value)and(value=="0"or value==0)and"0"or nil
                if not desired then desired=engineValue(api)end
                if mutation then mutation.foreign=true;mutation.foreignValue=desired end
                self:YieldEngine(desired)
                -- A normal setter changes the saved/base value beneath our
                -- temporary override. Release our layer for both on and off;
                -- a foreign temporary setter instead owns its replacement.
                if owned and method=="SetCVar"and engineValue(api)=="1"then
                    self:MutateEngine(api,"RemoveTempCVar")
                    self:YieldEngine(engineValue(api))
                end
            end)
            if not ok or not U.IsPublic(result)or result==false then return false end
            installed=installed or{};installed[method]=token;self.engineHooks[owner]=installed
        end
    end
    return true
end

function Navigation:RestoreEngine(force)
    local owned=self.engineOwned
    if not owned then return true end
    if PC:IsCombat()and not force then return false end
    local current=engineValue(owned.api)
    if current==nil then return false end
    if current~="1"then self:YieldEngine(current);return true end
    local api,_,writable=engineInfo()
    if api~=owned.api or not writable then return false end
    local _,mutation=self:MutateEngine(api,"RemoveTempCVar")
    if mutation.foreign then return false end
    if engineValue(api)==owned.previous then
        self.engineOwned=nil;self.engineAttempted=false;return true
    end
    return false
end

function Navigation:BootstrapEngine()
    if self.engineOwned or self.engineYielded or self.engineAttempted or self.engineMutation or PC:IsCombat()then return end
    self.engineAttempted=true
    local api,value,writable=engineInfo()
    if api then self.engineObservedAPI=api end
    if not api or value=="1"or not writable or not self:ObserveEngineChoices(api)then return end
    if engineValue(api)~="0"then return end
    self.engineOwned={api=api,previous=value}
    local ok,mutation=self:MutateEngine(api,"SetTempCVar","1")
    local current=engineValue(api)
    if mutation.foreign then
        self:YieldEngine(mutation.foreignValue)
        if mutation.foreignValue=="0"and current=="1"then self:MutateEngine(api,"RemoveTempCVar")end
        return
    end
    if not ok or current~="1"then
        if current=="0"then self.engineOwned=nil
        else self:RestoreEngine()end
        self.engineAttempted=true -- A rejected bootstrap is not retried every frame.
    end
end

local function usableAnchor(region)
    if not U.IsPublic(region)or not region or(type(region)~="table"and type(region)~="userdata")then return false end
    if type(region.IsForbidden)=="function"then
        local ok,value=read(region.IsForbidden,region)
        if not ok or not U.IsPublic(value)or value~=false then return false end
    end
    return true
end

-- The engine positions this documented ScriptRegion in the game world. Our
-- own unprotected frame only anchors to it; no screen/world coordinates are
-- extracted and no native frame, CVar or tracking target is changed here.
function Navigation:GetWorldAnchor(verifiedTarget)
    local api=C_Navigation
    if not api then return end
    local got,valid=read(api.HasValidScreenPosition)
    if not got or not U.IsPublic(valid)or valid~=true then return end
    local frameOK,region=read(api.GetFrame)
    if not frameOK or not usableAnchor(region)then return end
    local stateOK,state=read(api.GetTargetState)
    local states=Enum and Enum.NavigationState
    if not stateOK or not U.IsNumber(state)or not states or state==states.Disabled then return end
    local distance
    if not PC:IsInInstance() then
        local ok,value=read(api.GetDistance)
        if ok and U.IsNumber(value) and value>=0 then distance=value end
    end
    -- Forever 71037 can label an otherwise publicly positioned target Invalid.
    -- Only our artwork may use that engine position, with a verified current
    -- native goal and a fresh public distance. No stock alpha/state is changed.
    if state~=states.InRange and state~=states.Occluded
        and not(state==states.Invalid and verifiedTarget==true and distance~=nil)then return end
    local clampedOK,clamped=read(api.WasClampedToScreen)
    if not clampedOK or not U.IsPublic(clamped)or type(clamped)~="boolean"then clamped=nil end
    return region,distance,clamped
end

function Navigation:GetTarget()
    local active,blockedWaypoint
    if PC.Waypoints and type(PC.Waypoints.GetActive)=="function"then
        local allowed=feature("enableWaypoints")
        if type(PC.Waypoints.PeekActive)=="function"and type(PC.Waypoints.IsEntryEnabled)=="function"then
            local localTarget=PC.Waypoints:PeekActive()
            allowed=localTarget and PC.Waypoints:IsEntryEnabled(localTarget)
            blockedWaypoint=localTarget and not allowed
        end
        if allowed then active=PC.Waypoints:GetActive()end
    end
    if active and C_SuperTrack and feature("enableQuests") then
        local enums=Enum and Enum.SuperTrackingType
        local kindOK,kind=read(C_SuperTrack.GetHighestPrioritySuperTrackingType)
        local questOK,questID=read(C_SuperTrack.GetSuperTrackedQuestID)
        if enums and kindOK and U.IsNumber(kind) and kind==enums.Quest
            and questOK and U.IsInteger(questID) and questID>0 then
            -- A newly clicked native quest takes display priority over a stale
            -- addon waypoint. This read does not alter or claim either target.
            active=nil
        end
    end
    if active then return active,false,true end
    if feature("enableQuests")and PC.Quests and type(PC.Quests.GetNavigationTarget)=="function"then
        local quest=PC.Quests:GetNavigationTarget()
        if U.IsPublic(quest)and type(quest)=="table"then
            local questID=U.IsInteger(quest.id)and quest.id>0 and quest.id
                or U.IsInteger(quest.questID)and quest.questID>0 and quest.questID or nil
            return {id=0,label=label(quest.title,quest.label),nativeKind="quest",questID=questID},true,true
        end
    end
    -- Native tracking chosen through Blizzard/another addon may be displayed
    -- read-only. It is never added to Waypoints, adopted for Stop, or changed.
    if not C_SuperTrack or(not feature("enableQuests")and not feature("enableWaypoints"))then return end
    local kind
    local enums=Enum and Enum.SuperTrackingType
    if type(C_SuperTrack.GetHighestPrioritySuperTrackingType)=="function"then
        if not enums then return end
        local ok,value=read(C_SuperTrack.GetHighestPrioritySuperTrackingType)
        if not ok or not U.IsNumber(value)then return end
        if value==enums.Quest then kind="quest"elseif value==enums.UserWaypoint then kind="waypoint"else return end
    else
        local questOK,quest=read(C_SuperTrack.IsSuperTrackingQuest)
        local pointOK,point=read(C_SuperTrack.IsSuperTrackingUserWaypoint)
        if questOK and U.IsPublic(quest)and quest==true and(not pointOK or(U.IsPublic(point)and point==false))then kind="quest"
        elseif pointOK and U.IsPublic(point)and point==true and(not questOK or(U.IsPublic(quest)and quest==false))then kind="waypoint"end
    end
    if kind=="quest"and feature("enableQuests")then
        local ok,questID=read(C_SuperTrack.GetSuperTrackedQuestID)
        if not ok or not U.IsInteger(questID)or questID<=0 then return end
        local got,title=read(C_QuestLog and C_QuestLog.GetTitleForQuestID,questID)
        if not got or not U.IsPublic(title)or type(title)~="string"then
            got,title=read(C_SuperTrack.GetSuperTrackedItemName)
        end
        return {id=0,label=label(title,T("Tracked quest")),nativeKind="quest",questID=questID,readOnly=true},true,true
    elseif kind=="waypoint"and not blockedWaypoint and feature("enableWaypoints")then
        local _,title=read(C_SuperTrack.GetSuperTrackedItemName)
        return {id=0,label=label(title,T("Tracked waypoint")),nativeKind="waypoint",readOnly=true},true,true
    end
end

local function visibleHUD(frame)
    if not U.IsPublic(frame)or not frame or(type(frame)~="table"and type(frame)~="userdata")then return false end
    if type(frame.IsForbidden)=="function"then
        local ok,forbidden=read(frame.IsForbidden,frame)
        if not ok or not U.IsPublic(forbidden)or forbidden~=false then return false end
    end
    local ok,visible=read(frame.IsVisible or frame.IsShown,frame)
    if not ok or not U.IsPublic(visible)or visible~=true then return false end
    local alphaGetter=frame.GetEffectiveAlpha or frame.GetAlpha
    if type(alphaGetter)=="function"then
        local got,alpha=read(alphaGetter,frame)
        if not got or not U.IsNumber(alpha)or alpha<=0 then return false end
    end
    return true
end

local function field(frame,key)
    if not U.IsPublic(frame)or not frame then return end
    local ok,value=pcall(function()return frame[key]end)
    if ok and U.IsPublic(value)then return value end
end

local function visibleArtwork(region)
    if not visibleHUD(region)then return false end
    for _,method in ipairs({"GetTexture","GetAtlas"})do
        if type(region[method])=="function"then
            local ok,value=read(region[method],region)
            if ok and U.IsPublic(value)and((type(value)=="string"and value~="")or(U.IsNumber(value)and value>0))then return true end
        end
    end
    return false
end

function Navigation:HasVisibleNativeHUD()
    -- The engine anchor is not the visual HUD. The stock XML's SuperTrackedFrame
    -- has Icon/Arrow artwork; a named InGameNavigationFrame must prove that too.
    for _,frame in ipairs({SuperTrackedFrame or false,InGameNavigationFrame or false})do
        if visibleHUD(frame)and(visibleArtwork(field(frame,"Icon"))or visibleArtwork(field(frame,"Arrow")))then return true end
    end
    -- These public frame/texture names are from Waypoint UI 1.7.5's original
    -- Waypoint_UI.lua/Waypoint_Templates.lua. A shown empty parent is not art.
    local waypoint=WUIWaypointFrame
    if visibleHUD(waypoint)then
        local context=field(waypoint,"ContextIcon")
        if visibleArtwork(field(context,"ImageTexture"))or visibleArtwork(field(context,"BackgroundTexture"))
            or visibleArtwork(field(field(waypoint,"Beam"),"BackgroundTexture"))then return true end
    end
    local pinpoint=WUIPinpointFrame
    if visibleHUD(pinpoint)then
        local context=field(field(pinpoint,"Background"),"ContextIcon")
        if visibleArtwork(field(context,"ImageTexture"))or visibleArtwork(field(context,"BackgroundTexture"))
            or visibleArtwork(field(field(pinpoint,"Foreground"),"BackgroundTexture"))then return true end
    end
    local navigator=WUINavigatorFrame
    if visibleHUD(navigator)then
        local context=field(navigator,"ContextIcon")
        if visibleArtwork(field(context,"ImageTexture"))or visibleArtwork(field(context,"BackgroundTexture"))
            or visibleArtwork(field(navigator,"ArrowTexture"))then return true end
    end
    return false
end

local function validPoint(mapID,x,y)
    return U.IsInteger(mapID) and mapID>0 and U.IsNumber(x) and U.IsNumber(y)
        and x>=0 and x<=1 and y>=0 and y<=1
end

local function xy(vector)
    if not U.IsPublic(vector) or not vector then return end
    -- Native vector2 payloads may be plain coordinate tables instead of having
    -- Vector2DMixin methods. Read either documented representation, validating
    -- every scalar before comparison/arithmetic and never converting secrets.
    local fieldsOK,x,y=pcall(function()return vector.x,vector.y end)
    if fieldsOK and U.IsNumber(x) and U.IsNumber(y) then return x,y end
    if fieldsOK and (not U.IsPublic(x) or not U.IsPublic(y)) then return end
    local ok,mx,my=pcall(function()return vector:GetXY()end)
    if ok and U.IsNumber(mx) and U.IsNumber(my) then return mx,my end
end

-- Public map positions belong to separate continent/world coordinate spaces.
-- A native route point on another continent is a real target, but cannot
-- provide a local bearing. Keep looking for a same-space native handoff.
function Navigation:PointWorldState(point,playerMapID,x,y)
    if point.mapID==playerMapID then return true,false end
    if not C_Map or type(C_Map.GetWorldPosFromMapPos)~="function" or type(CreateVector2D)~="function" then return nil,false end
    local vectorOK,playerVector=read(CreateVector2D,x,y)
    local targetOK,targetVector=read(CreateVector2D,point.x,point.y)
    if not vectorOK or not targetOK or not U.IsPublic(playerVector) or not U.IsPublic(targetVector)
        or not playerVector or not targetVector then return nil,true end
    local ok,world,position=read(C_Map.GetWorldPosFromMapPos,playerMapID,playerVector)
    local got,targetWorld,targetPosition=read(C_Map.GetWorldPosFromMapPos,point.mapID,targetVector)
    if not ok or not got then return nil,false end
    if not U.IsPublic(world) or not U.IsPublic(targetWorld) or not U.IsPublic(position) or not U.IsPublic(targetPosition) then return nil,true end
    if not U.IsNumber(world) or not U.IsNumber(targetWorld) or not position or not targetPosition then return nil,false end
    local px,py=xy(position)
    local tx,ty=xy(targetPosition)
    if not px or not tx then return nil,true end
    return world==targetWorld,false
end

function Navigation:Measure(entry)
    self.geometryReason="position-unavailable"
    if PC:IsCombat() then self.geometryReason="combat";return end
    if PC:IsInInstance() then self.geometryReason="instance";return end
    if not U.IsPublic(entry) or type(entry)~="table" or not validPoint(entry.mapID,entry.x,entry.y) then return end
    local mapID,x,y=PC:GetPlayerPosition()
    if not validPoint(mapID,x,y) then self.geometryReason="player-position-unavailable";return end
    if not C_Map or type(C_Map.GetWorldPosFromMapPos)~="function" or type(CreateVector2D)~="function" then
        self.geometryReason="world-conversion-unavailable";return
    end
    local vectorOK,playerVector=pcall(CreateVector2D,x,y)
    local targetVectorOK,targetVector=pcall(CreateVector2D,entry.x,entry.y)
    if not vectorOK or not targetVectorOK or not U.IsPublic(playerVector) or not U.IsPublic(targetVector)
        or not playerVector or not targetVector then return end
    local ok,continent,position=pcall(C_Map.GetWorldPosFromMapPos,mapID,playerVector)
    local targetOK,targetContinent,targetPosition=pcall(C_Map.GetWorldPosFromMapPos,entry.mapID,targetVector)
    if not ok or not targetOK or not U.IsNumber(continent) or not U.IsNumber(targetContinent) then
        self.geometryReason="world-position-unavailable";return
    end
    if continent~=targetContinent then self.geometryReason="different-world";return end
    local px,py=xy(position)
    local tx,ty=xy(targetPosition)
    if not px or not tx then self.geometryReason="world-vector-unavailable";return end
    -- WoW world x points north and world y west. Never use instance data.
    local north,west=tx-px,ty-py
    local distance=math.sqrt(north*north+west*west)
    if not U.IsNumber(distance) then return end
    local got,facing=read(GetPlayerFacing)
    if not got or not U.IsNumber(facing) then self.geometryReason="facing-unavailable";return distance end
    if distance==0 then self.geometryReason="arrived";return distance end
    local bearing
    if type(math.atan2)=="function" then bearing=math.atan2(west,north)
    elseif type(math.atan)=="function" then
        -- Equivalent quadrant calculation when a client omits atan2. Inputs
        -- are the same validated public north/west vector, never a default heading.
        if north>0 then bearing=math.atan(west/north)
        elseif north<0 then bearing=math.atan(west/north)+(west>=0 and math.pi or -math.pi)
        else bearing=west>0 and math.pi/2 or -math.pi/2 end
    else self.geometryReason="bearing-function-unavailable";return distance end
    self.geometryReason="ready"
    -- Facing and texture rotation both run counterclockwise from north.
    local angle=(bearing-facing+math.pi)%(2*math.pi)-math.pi
    return distance,angle
end

function Navigation:InvalidateDirectionCache()
    self.questMapCandidates,self.poiReadCache=nil,nil
    self.catalogueDirectionCache=nil
    self.continentPair=nil
end

-- Native distances can describe a travel handoff rather than the quest's
-- continent. Check map identities without inventing target coordinates.
function Navigation:IsQuestOnOtherContinent(questID)
    if PC:IsCombat() or PC:IsInInstance() or type(GetQuestUiMapID)~="function" then return end
    local got,target=read(GetQuestUiMapID,questID)
    local ok,player=read(C_Map and C_Map.GetBestMapForUnit,"player")
    if not got or not ok or not U.IsInteger(target) or target<=0 or not U.IsInteger(player) or player<=0 then return end
    if target==player then return false end
    local getter=C_Map and C_Map.GetMapInfo
    local cached=self.continentPair
    if cached and cached.player==player and cached.target==target and cached.getter==getter then return cached.remote end
    local function continent(mapID)
        for _=1,8 do
            local valid,info=read(getter,mapID)
            if not valid or not U.IsPublic(info) or type(info)~="table" then return end
            if U.IsNumber(info.mapType) and info.mapType==(Enum and Enum.UIMapType and Enum.UIMapType.Continent or 2) then return mapID end
            local parent=info.parentMapID
            if not U.IsInteger(parent) or parent<=0 or parent==mapID then return end
            mapID=parent
        end
    end
    local a,b=continent(player),continent(target)
    if a and b then
        self.continentPair={player=player,target=target,getter=getter,remote=a~=b}
        return a~=b
    end
end

function Navigation:GetCatalogDirectionPoint(questID,playerMapID,x,y)
    local quests=PC.Quests
    local getter=quests and quests.GetDestinations
    if type(getter)~="function" then return end
    local cached=self.catalogueDirectionCache
    if cached and cached.questID==questID and cached.mapID==playerMapID and cached.getter==getter then return cached.point or nil end
    local ok,entries=read(getter,quests,questID)
    if not ok or not U.IsPublic(entries) or type(entries)~="table" then return end
    local best,bestScore,worlds
    worlds={}
    for index=1,math.min(#entries,5000) do
        local candidate=entries[index]
        if U.IsPublic(candidate) and type(candidate)=="table" and U.IsPublic(candidate.questID) and candidate.questID==questID
            and U.IsPublic(candidate.stage) and (candidate.stage=="objective" or candidate.stage=="turnin")
            and validPoint(candidate.mapID,candidate.x,candidate.y) then
            local score
            if candidate.mapID==playerMapID then score=(candidate.x-x)^2+(candidate.y-y)^2
            else
                local same=worlds[candidate.mapID]
                if same==nil then
                    local usable,blocked=self:PointWorldState(candidate,playerMapID,x,y)
                    same=usable and not blocked or false;worlds[candidate.mapID]=same
                end
                score=same and 3 or 4
            end
            if not bestScore or score<bestScore then best,bestScore=candidate,score end
        end
    end
    local point=best and {mapID=best.mapID,x=best.x,y=best.y,questID=questID,stage=best.stage,
        reference=U.IsPublic(best.reference) and best.reference==true,destinationID=best.destinationID}
    self.catalogueDirectionCache={questID=questID,mapID=playerMapID,getter=getter,point=point or false}
    return point
end

function Navigation:GetQuestCandidateMaps(questID)
    local getter=PC.Quests and PC.Quests.GetDestinations
    local nativeGetter=GetQuestUiMapID
    local cached=self.questMapCandidates
    if cached and cached.questID==questID and cached.getter==getter and cached.nativeGetter==nativeGetter then
        return cached.maps,cached.blocked
    end
    local maps,seen={},{}
    -- Blizzard's quest-map panel uses this global helper, not a C_QuestLog
    -- method. It identifies the selected quest's map without changing the UI.
    if type(nativeGetter)=="function" then
        local got,mapID=read(nativeGetter,questID)
        if not got or not U.IsPublic(mapID) or (mapID~=nil and mapID~=0 and (not U.IsInteger(mapID) or mapID<0)) then
            self.questMapCandidates={questID=questID,getter=getter,nativeGetter=nativeGetter,maps=maps,blocked=true}
            return maps,true
        end
        if U.IsInteger(mapID) and mapID>0 then maps[1]=mapID;seen[mapID]=true end
    end
    -- Map identities help find this exact quest's public POI. The independent
    -- catalogue fallback accepts only actual objective/turn-in records.
    local ok,entries=read(getter,PC.Quests,questID)
    if ok and U.IsPublic(entries) and type(entries)=="table" then
        for index=1,math.min(#entries,256) do
            local entry=entries[index]
            if U.IsPublic(entry) and type(entry)=="table" and U.IsInteger(entry.mapID) and entry.mapID>0
                and U.IsPublic(entry.questID) and (entry.questID==nil or entry.questID==questID) and not seen[entry.mapID] then
                maps[#maps+1]=entry.mapID;seen[entry.mapID]=true
                if #maps==8 then break end
            end
        end
    end
    self.questMapCandidates={questID=questID,getter=getter,nativeGetter=nativeGetter,maps=maps}
    return maps,false
end

function Navigation:GetQuestPOI(questID,mapID)
    local api=C_QuestLog and C_QuestLog.GetQuestsOnMap
    if type(api)~="function" then return nil,false,"poi-api-unavailable" end
    local timeOK,clock=read(GetTime)
    local key=questID..":"..mapID
    local cached=self.poiReadCache and self.poiReadCache[key]
    if timeOK and U.IsNumber(clock) and cached and cached.api==api and clock<cached.expires then
        return cached.point,cached.blocked,cached.reason
    end
    local function result(point,blocked,reason)
        if timeOK and U.IsNumber(clock) then
            self.poiReadCache=self.poiReadCache or{}
            self.poiReadCache[key]={api=api,point=point,blocked=blocked,reason=reason,expires=clock+.5}
        end
        return point,blocked,reason
    end
    local ok,entries=read(api,mapID)
    if not ok or not U.IsPublic(entries) then return result(nil,true,"quest-poi-unavailable") end
    if entries==nil then return result(nil,false,"quest-poi-missing") end
    if type(entries)~="table" or #entries>512 then return result(nil,true,"quest-poi-invalid") end
    local point
    for _,entry in ipairs(entries) do
        if not U.IsPublic(entry) or type(entry)~="table" or not U.IsPublic(entry.questID) then
            return result(nil,true,"quest-poi-restricted")
        end
        if entry.questID==questID then
            if not validPoint(mapID,entry.x,entry.y) then return result(nil,true,"quest-poi-invalid") end
            -- Multiple distinct native objective points are not a licence to
            -- guess which one the engine selected or average a false location.
            if point and (point.x~=entry.x or point.y~=entry.y) then return result(nil,true,"quest-poi-ambiguous") end
            point={mapID=mapID,x=entry.x,y=entry.y}
        end
    end
    return result(point,false,point and "quest-poi" or "quest-poi-missing")
end

-- Native next-waypoint APIs expose route handoffs. The native QuestDataProvider
-- separately reads GetQuestsOnMap for actual quest POIs; an ordinary objective
-- can therefore have a public distance/POI and no next waypoint at all.
function Navigation:GetDirectionPoint(entry)
    self.directionReason="position-unavailable"
    if not U.IsPublic(entry) or type(entry)~="table" then return end
    if PC:IsCombat() then self.directionReason="combat";return end
    if PC:IsInInstance() then self.directionReason="instance";return end
    local questID=U.IsInteger(entry.questID) and entry.questID>0 and entry.questID
    local questAPI=C_QuestLog and C_QuestLog.GetNextWaypointForMap
    local exact=questID and type(questAPI)=="function"
    local globalQuestAPI=questID and C_QuestLog and C_QuestLog.GetNextWaypoint
    local generic=C_Navigation and C_Navigation.GetNextWaypointForMap
    local forMap=exact and questAPI or generic
    local hasQuestPOI=questID and C_QuestLog and type(C_QuestLog.GetQuestsOnMap)=="function"
    local hasCatalogue=questID and PC.Quests and type(PC.Quests.GetDestinations)=="function"
    if not validPoint(entry.mapID,entry.x,entry.y) and entry.nativeKind~="waypoint"
        and type(forMap)~="function" and type(globalQuestAPI)~="function" and not hasQuestPOI and not hasCatalogue then
        self.directionReason="quest-api-unavailable";return
    end
    local playerMapID,x,y=PC:GetPlayerPosition()
    if not validPoint(playerMapID,x,y) then self.directionReason="player-position-unavailable";return end
    local deferred,deferredReason
    local function consider(point,reason)
        local usable,blocked=self:PointWorldState(point,playerMapID,x,y)
        if blocked then self.directionReason="world-position-unavailable";return nil,true end
        if usable then self.directionReason=reason;return point,false end
        if not deferred then deferred,deferredReason=point,usable==false and "different-continent-no-handoff" or reason end
        return nil,false
    end
    local function fallback()
        if not deferred and hasCatalogue then
            local point=self:GetCatalogDirectionPoint(questID,playerMapID,x,y)
            if point then
                local chosen,blocked=consider(point,"quest-catalogue")
                if chosen or blocked then return chosen end
            end
        end
        self.directionReason=deferredReason or "quest-position-unavailable"
        return deferred
    end
    if validPoint(entry.mapID,entry.x,entry.y) then
        local point,blocked=consider(entry,"saved-map-point")
        if point or blocked then return point end
    elseif entry.nativeKind=="waypoint" then
        local ok,point=read(C_Map and C_Map.GetUserWaypoint)
        if not ok or not U.IsPublic(point) or type(point)~="table" then self.directionReason="user-waypoint-unavailable";return end
        local px,py=xy(point.position)
        if not validPoint(point.uiMapID,px,py) then self.directionReason="user-waypoint-unavailable";return end
        local chosen,blocked=consider({mapID=point.uiMapID,x=px,y=py},"user-waypoint")
        if chosen or blocked then return chosen end
    end
    if type(forMap)~="function" and type(globalQuestAPI)~="function"
        and not (questID and C_QuestLog and type(C_QuestLog.GetQuestsOnMap)=="function") then
        return fallback()
    end
    local function route(targetMap)
        if type(forMap)~="function" then return nil,false end
        local ok,tx,ty
        if exact then ok,tx,ty=read(forMap,questID,targetMap) else ok,tx,ty=read(forMap,targetMap) end
        if ok and validPoint(targetMap,tx,ty) then return{mapID=targetMap,x=tx,y=ty},false end
        return nil,not ok or not U.IsPublic(tx) or not U.IsPublic(ty) or tx~=nil or ty~=nil
    end
    local point,blocked=route(playerMapID)
    if blocked then self.directionReason="quest-route-unavailable";return end
    if point then
        local chosen,hidden=consider(point,"quest-route-current")
        if chosen or hidden then return chosen end
    end
    if type(globalQuestAPI)=="function" then
        local ok,targetMap,tx,ty=read(globalQuestAPI,questID)
        if ok and validPoint(targetMap,tx,ty) then
            local chosen,hidden=consider({mapID=targetMap,x=tx,y=ty},"quest-route-next")
            if chosen or hidden then return chosen end
        elseif not ok or not U.IsPublic(targetMap) or not U.IsPublic(tx) or not U.IsPublic(ty)
            or targetMap~=nil or tx~=nil or ty~=nil then self.directionReason="quest-route-unavailable";return end
    end
    local mapID=playerMapID
    local maps,visited={mapID},{[mapID]=true}
    if type(forMap)=="function" or (questID and C_QuestLog and type(C_QuestLog.GetQuestsOnMap)=="function") then
        for _=1,3 do
            local got,info=read(C_Map and C_Map.GetMapInfo,mapID)
            if not got or not U.IsPublic(info) or type(info)~="table" then break end
            local parent=info.parentMapID
            if not U.IsInteger(parent) or parent<=0 or visited[parent] then break end
            visited[parent],mapID=true,parent;maps[#maps+1]=parent
            point,blocked=route(parent)
            if blocked then self.directionReason="quest-route-unavailable";return end
            if point then
                local chosen,hidden=consider(point,"quest-route-parent")
                if chosen or hidden then return chosen end
            end
        end
    end
    if questID and C_QuestLog and type(C_QuestLog.GetQuestsOnMap)=="function" then
        local candidates,mapBlocked=self:GetQuestCandidateMaps(questID)
        if mapBlocked then self.directionReason="quest-map-unavailable";return end
        for _,candidate in ipairs(candidates) do
            if not visited[candidate] then maps[#maps+1]=candidate;visited[candidate]=true end
        end
        for _,candidate in ipairs(maps) do
            local reason
            point,blocked,reason=self:GetQuestPOI(questID,candidate)
            if blocked then self.directionReason=reason;return end
            if point then
                local chosen,hidden=consider(point,reason)
                if chosen or hidden then return chosen end
            end
        end
    end
    return fallback()
end

function Navigation:GetDebugState()
    -- These values describe our last presentation decision. No additional
    -- native geometry/HUD reads, secret values, coordinates or labels leak.
    return {status=self.compassStatus or "idle",point=self.directionReason or "none",
        geometry=self.geometryReason or "none",artwork=self.arrowStyled==true,
        arrowVisible=self.compassStatus=="ready"}
end

function Navigation:SetArrowDirection(angle)
    if self.lastArrowAngle==angle then return end
    self.lastArrowAngle=angle
    if self.arrowArtwork~="native-high-resolution" then
        self.arrow:SetRotation(angle)
        return
    end
    -- Rotate the sampling quad rather than rotating a padded non-square image.
    -- The original arrow points right. Its 56x28px artwork fits the 64px square
    -- at every angle (diagonal <64), with black additive border sampling outside.
    local theta=angle+math.pi/2
    local c,s=math.cos(theta),math.sin(theta)
    local half=4/7
    self.arrow:SetTexCoord(
        .5+half*(-c+s),.5-2*half*(s+c),
        .5-half*(c+s),.5-2*half*(s-c),
        .5+half*(c+s),.5-2*half*(-s+c),
        .5+half*(c-s),.5+2*half*(s+c))
end

function Navigation:GetPublicDistance(verifiedTarget)
    if verifiedTarget~=true or not C_Navigation or PC:IsInInstance() then return end
    local ok,state=read(C_Navigation.GetTargetState)
    local states=Enum and Enum.NavigationState
    if not ok or not states or not U.IsNumber(state)
        or(state~=states.InRange and state~=states.Occluded and state~=states.Invalid)then return end
    if state==states.Invalid then
        local validOK,valid=read(C_Navigation.HasValidScreenPosition)
        if not validOK or not U.IsPublic(valid)or valid~=true then return end
    end
    local got,distance=read(C_Navigation.GetDistance)
    if got and U.IsNumber(distance)and distance>=0 then return distance end
end

function Navigation:FormatDistance(yards)
    -- Public map world coordinates use yards. Do not label raw yards as metres
    -- or divide them by 1,000 and claim kilometres.
    if not U.IsNumber(yards) or yards<0 then return "" end
    
    return string.format(T("%d yd"),math.floor(yards+.5))
end

local ARRIVAL_DISTANCE=10
-- A quest POI can mark the centre of a large search area. If the client
-- reports zero distance for this unfinished quest, pause while there. Do
-- not turn an area into a permanent arrival or infer its radius from a pin.
local function AtQuestObjective(entry)
    if entry.nativeKind~="quest" or not U.IsInteger(entry.questID) or entry.questID<=0
        or not C_QuestLog or type(C_QuestLog.GetDistanceSqToQuest)~="function"
        or PC:IsCombat() or PC:IsInInstance() then return false end
    local ok,squared,localTarget=read(C_QuestLog.GetDistanceSqToQuest,entry.questID)
    if not ok or not U.IsNumber(squared) or squared~=0 or not U.IsPublic(localTarget) or localTarget~=true then return false end
    local got,done=read(C_QuestLog.IsComplete,entry.questID)
    return got and U.IsPublic(done) and done==false
end

local ARRIVAL_FIELDS={"id","nativeKind","questID","kind","mapID","x","y","stage","destinationID","objectiveType","objectiveID"}
local function arrivalValue(entry,key)
    local value=field(entry,key)
    if type(value)=="string"or U.IsNumber(value)then return value end
end

-- Remember just the reached target, not a history of visited coordinates. A
-- changed selection or actual route/objective point makes the display eligible
-- again. Reaching a point changes no native waypoint, quest or watch state.
function Navigation:UpdateArrival(entry,point,distance)
    local arrived=self.arrivedGoal
    if arrived then
        for _,key in ipairs(ARRIVAL_FIELDS)do
            if arrived[key]~=arrivalValue(entry,key)then arrived=nil;break end
        end
        if arrived and point and(arrived.pointMapID~=point.mapID or arrived.pointX~=point.x
            or arrived.pointY~=point.y or arrived.pointStage~=arrivalValue(point,"stage"))then arrived=nil end
        self.arrivedGoal=arrived
    end
    if not arrived and U.IsNumber(distance)and distance>=0 and distance<=ARRIVAL_DISTANCE then
        arrived={}
        for _,key in ipairs(ARRIVAL_FIELDS)do arrived[key]=arrivalValue(entry,key)end
        if point then
            arrived.pointMapID,arrived.pointX,arrived.pointY=point.mapID,point.x,point.y
            arrived.pointStage=arrivalValue(point,"stage")
        end
        self.arrivedGoal=arrived
    end
    return arrived
end

function Navigation:ApplySettings()
    if PC:IsCombat() then self.pending=true;return end
    if not self.frame then self:CreateFrame() end
    local frame=self.frame
    local scale=U.IsNumber(PC.db.navigationScale) and U.Clamp(PC.db.navigationScale,.65,1.5) or 1
    frame:SetScale(scale)
    if self.worldMarker then self.worldMarker:SetScale(scale)end
    frame:SetMovable(not PC.db.navigationLocked)
    frame:EnableMouse(not PC.db.navigationLocked)
    local pos=PC.db.navigationPosition
    local anchors={TOP=true,TOPLEFT=true,TOPRIGHT=true,CENTER=true,LEFT=true,RIGHT=true,BOTTOM=true,BOTTOMLEFT=true,BOTTOMRIGHT=true}
    if type(pos)=="table" and anchors[pos.point] and anchors[pos.relativePoint] and U.IsNumber(pos.x) and U.IsNumber(pos.y) then
        frame:ClearAllPoints();frame:SetPoint(pos.point,UIParent,pos.relativePoint,pos.x,pos.y)
    end
    self.pending=nil
    self:Update()
end

function Navigation:UpdatePresentation()
    if not self.frame then return end
    local worldEnabled=PC.db.showWorldMarker~=false
    local arrowEnabled=PC.db.showDirectionArrow~=false
    if self.engineShuttingDown or not feature("showNavigation")or not PC.db.showNavigation or PC.db.quietView
        or(not worldEnabled and not arrowEnabled)then
        self.compassStatus="disabled"
        self:RestoreEngine(self.engineShuttingDown)
        self.frame:Hide();if self.worldMarker then self.worldMarker:Hide()end;if self.driver then self.driver:Hide()end;return
    end
    local active,isQuest,verifiedTarget=self:GetTarget()
    if not active then
        self.arrivedGoal=nil
        self.compassStatus="no-target"
        if self:RestoreEngine()and not self.engineYielded then self.engineAttempted=false end
        self.frame:Hide();if self.worldMarker then self.worldMarker:Hide()end;if self.driver then self.driver:Hide()end;return
    end
    if self.driver then self.driver:Show()end
    local inCombat=PC:IsCombat()
    local distance,angle,point
    self.geometryReason,self.directionReason=nil,nil
    if arrowEnabled then
        point=self:GetDirectionPoint(active)
        if point then distance,angle=self:Measure(point)end
    elseif not isQuest and PC.db.autoAdvance and active.id~=0 then
        point=active;distance=self:Measure(active)
    end
    local measuredDistance=distance
    local remotePoint=self.geometryReason=="different-world" or self.directionReason=="different-continent-no-handoff"
        or isQuest and self:IsQuestOnOtherContinent(active.questID)==true
    if remotePoint then self.arrivedGoal=nil end
    local arrived=self:UpdateArrival(active,point,nil)
    local atObjective=not arrived and not remotePoint and AtQuestObjective(active)
    local nativeHUD=false
    if worldEnabled and not arrived and not atObjective then
        nativeHUD=self:HasVisibleNativeHUD()
        if not nativeHUD then self:BootstrapEngine();nativeHUD=self:HasVisibleNativeHUD()end
    elseif not worldEnabled then
        self:RestoreEngine()
    end
    self.title:SetText(active.label)
    local region,nativeDistance,clamped
    local questMarker=active.nativeKind=="quest" or U.IsInteger(active.questID) and active.questID>0
    if worldEnabled and not arrived and not atObjective and not nativeHUD and not self.engineOptedOut then
        region,nativeDistance,clamped=self:GetWorldAnchor(verifiedTarget)
        -- At the screen edge the anchor no longer represents a visible point.
        -- Keep the independent compass and the engine's public distance.
        if questMarker and clamped~=false then region=nil end
    end
    if arrowEnabled and not distance and not arrived and not atObjective and not remotePoint then distance=nativeDistance or self:GetPublicDistance(verifiedTarget)end
    if remotePoint then distance,nativeDistance=nil,nil end
    local arrivalDistance=not remotePoint and measuredDistance or nil
    -- The engine may be showing a route handoff while a known destination is
    -- still on another continent or unavailable. That is not endpoint arrival.
    if not point and not remotePoint then arrivalDistance=distance or nativeDistance end
    if point and self.directionReason and self.directionReason:match("^quest%-route%-")
        and nativeDistance and nativeDistance>ARRIVAL_DISTANCE then arrivalDistance=nil end
    if not arrived and not atObjective then arrived=self:UpdateArrival(active,point,arrivalDistance)end
    if arrived or atObjective then
        self.compassStatus=atObjective and "at-quest-objective" or "arrived"
        self.frame:Hide();self.arrow:Hide();self.detail:SetText("")
        if self.worldMarker then self.worldMarker:Hide()end
        if arrived and not arrived.advanced and not isQuest and measuredDistance and measuredDistance<=ARRIVAL_DISTANCE
            and PC.db.autoAdvance and active.id~=0 and not self.advancing then
            arrived.advanced=true
            self.advancing=true;PC.Waypoints:Next();self.advancing=nil
        end
        return
    end
    self.frame:SetShown(arrowEnabled and not inCombat and (distance~=nil or angle~=nil))
    if distance then
        self.detail:SetText(self:FormatDistance(distance))
    else
        self.detail:SetText("")
    end
    self.compassStatus=not arrowEnabled and "disabled" or inCombat and "combat"
        or not self.arrowStyled and "artwork-unavailable" or angle~=nil and "ready"
        or self.geometryReason or self.directionReason or "position-unavailable"
    self.arrow:SetShown(arrowEnabled and self.arrowStyled and angle~=nil)
    if angle then self:SetArrowDirection(angle) end
    if self.worldMarker then
        local anchored=false
        if region then
            if self.questMarker~=questMarker then
                self.worldMarker:SetClampedToScreen(not questMarker)
                self.questMarker=questMarker
            end
            if self.nativeAnchor==region then anchored=true
            else
                local ok=pcall(function()
                    self.worldMarker:ClearAllPoints()
                    self.worldMarker:SetPoint("CENTER",region,"CENTER",0,0)
                end)
                if ok then self.nativeAnchor=region;anchored=true else self.nativeAnchor=nil end
            end
        else self.nativeAnchor=nil end
        self.worldMarker:SetShown(anchored)
        if anchored then
            self.worldTitle:SetText(active.label)
        end
    end
    if inCombat then self.frame:Hide()end -- outdoor compass geometry pauses; public native marker can remain.
end

function Navigation:Update()
    if self.updating then return end
    self.updating=true
    local ok,reason=pcall(self.UpdatePresentation,self)
    self.updating=nil
    if not ok then error(reason,0)end
end

function Navigation:CreateFrame()
    local frame=CreateFrame("Frame","PahnsCodexNavigation",UIParent)
    frame:SetSize(100,78);frame:SetPoint("TOP",UIParent,"TOP",0,-160)
    frame:SetClampedToScreen(true)
    frame:RegisterForDrag("LeftButton")
    frame:SetScript("OnDragStart",function(self)if not PC:IsCombat() and not PC.db.navigationLocked then self:StartMoving()end end)
    frame:SetScript("OnDragStop",function(self)
        self:StopMovingOrSizing()
        if not PC:IsCombat() then
            local point,_,relativePoint,x,y=self:GetPoint()
            PC.db.navigationPosition={point=point,relativePoint=relativePoint,x=x,y=y}
        end
    end)
    local arrow=frame:CreateTexture(nil,"ARTWORK")
    local art=PC.Data and PC.Data.NavigationArt
    local ownArrow=art and art.arrow
    local customArrow=false
    if ownArrow and type(ownArrow.texture)=="string" then
        local ok,result=read(arrow.SetTexture,arrow,ownArrow.texture,nil,nil,"TRILINEAR")
        customArrow=ok and U.IsPublic(result) and result~=false
        if customArrow then
            arrow:SetTexCoord(0,1,0,1);arrow:SetVertexColor(1,1,1);arrow:SetBlendMode("BLEND")
            if type(arrow.SetSnapToPixelGrid)=="function" then arrow:SetSnapToPixelGrid(false) end
            if type(arrow.SetTexelSnappingBias)=="function" then arrow:SetTexelSnappingBias(0) end
        end
    end
    -- This original client arrow is 128x64, so a 64px compass does not enlarge
    -- a tiny navigation sprite. Square additive UV sampling preserves its
    -- 2:1 artwork aspect ratio while rotating freely in every direction.
    local highResolution=false
    if not customArrow and type(arrow.GetTextureFileID)=="function" and type(arrow.SetTexCoord)=="function"
        and type(arrow.SetVertexColor)=="function" and type(arrow.SetBlendMode)=="function" then
        local set,result=read(arrow.SetTexture,arrow,"Interface\\Vehicles\\Arrow","CLAMPTOBLACKADDITIVE","CLAMPTOBLACKADDITIVE","TRILINEAR")
        local got,fileID=read(arrow.GetTextureFileID,arrow)
        if set and U.IsPublic(result) and result~=false and got and U.IsInteger(fileID) and fileID>0 then
            local uv=read(arrow.SetTexCoord,arrow,0,1,-.5,1.5)
            local tint=read(arrow.SetVertexColor,arrow,1,.22,.16)
            local blend=read(arrow.SetBlendMode,arrow,"ADD")
            highResolution=uv and tint and blend or false
        end
    end
    local width,height=64,64
    self.arrowArtwork=customArrow and "pahnscodex-alpha" or highResolution and "native-high-resolution" or "native-navigation-atlas"
    self.arrowStyled=customArrow or highResolution
    if not customArrow and not highResolution then
        if type(arrow.SetTexCoord)=="function" then arrow:SetTexCoord(0,1,0,1) end
        if type(arrow.SetVertexColor)=="function" then arrow:SetVertexColor(1,1,1) end
        if type(arrow.SetBlendMode)=="function" then arrow:SetBlendMode("BLEND") end
        -- Clients without that resource retain the already working native atlas.
        local atlas="Navigation-Tracked-Arrow"
        local available=true
        width,height=42,42
        if C_Texture and type(C_Texture.GetAtlasInfo)=="function" then
            local ok,info=read(C_Texture.GetAtlasInfo,atlas)
            available=ok and U.IsPublic(info) and type(info)=="table"
            if available and U.IsNumber(info.width) and info.width>0 and U.IsNumber(info.height) and info.height>0 then
                local scale=42/math.max(info.width,info.height)
                width,height=info.width*scale,info.height*scale
            end
        end
        local styled,result
        if available then styled,result=read(arrow.SetAtlas,arrow,atlas) end
        self.arrowStyled=styled and U.IsPublic(result) and result~=false or false
    end
    if customArrow then width,height=ownArrow.width,ownArrow.height;frame:SetSize(width+8,height+24) end
    arrow:SetSize(width,height);arrow:SetPoint("TOP",0,-2)
    if highResolution then frame:SetSize(100,92) end
    self.lastArrowAngle=nil
    local title=frame:CreateFontString(nil,"OVERLAY","GameFontNormal")
    title:SetPoint("TOP",frame,"BOTTOM",0,-2);title:SetWidth(210);title:SetWordWrap(false);title:Hide()
    local detail=frame:CreateFontString(nil,"OVERLAY","GameFontNormal")
    detail:SetPoint("TOP",arrow,"BOTTOM",0,-4);detail:SetWidth(100);detail:SetJustifyH("CENTER")
    self.frame,self.arrow,self.title,self.detail=frame,arrow,title,detail
    local function onUpdate(_,elapsed)
        self.elapsed=(self.elapsed or 0)+elapsed
        if self.elapsed>=.15 then self.elapsed=0;self:Update()end
    end
    frame:Hide()
    local marker=CreateFrame("Frame","PahnsCodexWorldWaypoint",UIParent)
    marker:SetSize(38,38);marker:EnableMouse(false);marker:SetClampedToScreen(true)
    -- A windowed map covers only the part of the world it occupies.
    -- Keep the diamond live on a lower layer without touching the map.
    if marker.SetFrameStrata then marker:SetFrameStrata("LOW")end
    if marker.SetFrameLevel then marker:SetFrameLevel(0)end
    local icon=marker:CreateTexture(nil,"ARTWORK")
    icon:SetSize(38,38);icon:SetPoint("CENTER")
    local styled=false
    -- Always prefer the original client diamond, including when an older art
    -- configuration still names the previously generated PahnsCodex sprite.
    for _,atlas in ipairs({"Navigation-Tracked-Icon","Waypoint-MapPin-Tracked"})do
        local available=true
        local info
        if C_Texture and type(C_Texture.GetAtlasInfo)=="function"then
            local ok;ok,info=read(C_Texture.GetAtlasInfo,atlas)
            available=ok and U.IsPublic(info)and type(info)=="table"
        end
        if available and type(icon.SetAtlas)=="function"then
            local ok,result=read(icon.SetAtlas,icon,atlas,true)
            styled=ok and U.IsPublic(result)and result~=false
        end
        if styled then
            self.worldArtwork=atlas
            if info and U.IsNumber(info.width)and info.width>0 and U.IsNumber(info.height)and info.height>0 then
                icon:SetSize(info.width,info.height);marker:SetSize(info.width,info.height)
            end
            break
        end
    end
    if not styled then icon:SetTexture("Interface\\Minimap\\MinimapArrow")end
    local worldTitle=marker:CreateFontString(nil,"OVERLAY","GameFontNormal")
    worldTitle:SetPoint("TOP",marker,"BOTTOM",0,-3);worldTitle:SetWidth(240);worldTitle:SetWordWrap(false);worldTitle:Hide()
    local worldDistance=marker:CreateFontString(nil,"OVERLAY","GameFontHighlightSmall")
    worldDistance:SetPoint("TOP",marker,"BOTTOM",0,-3);worldDistance:SetWidth(180)
    worldDistance:SetText("");worldDistance:Hide()
    self.worldMarker,self.worldIcon,self.worldTitle,self.worldDistance=marker,icon,worldTitle,worldDistance
    marker:Hide()
    self.driver=CreateFrame("Frame",nil,UIParent)
    self.driver:EnableMouse(false);self.driver:SetScript("OnUpdate",onUpdate);self.driver:Hide()
end

function Navigation:Initialize()
    PC:RegisterCallback("WAYPOINTS_CHANGED",function()self:ApplySettings()end)
    PC:RegisterCallback("NAVIGATION_CHANGED",function()self:ApplySettings()end)
    PC:RegisterCallback("SETTINGS_CHANGED",function(key,value)
        if(key=="showNavigation"or key=="showWorldMarker")and value==true then
            self.engineYielded,self.engineOptedOut,self.engineAttempted=nil,nil,nil
        end
        self:ApplySettings()
    end)
    PC:RegisterEvent("PLAYER_REGEN_DISABLED",function()
        self:Update()
    end)
    PC:RegisterEvent("PLAYER_REGEN_ENABLED",function()self:ApplySettings()end)
    PC:RegisterEvent("ZONE_CHANGED_NEW_AREA",function()self:InvalidateDirectionCache();self:ApplySettings()end)
    for _,event in ipairs({"QUEST_LOG_UPDATE","QUEST_POI_UPDATE","PLAYER_ENTERING_WORLD","ZONE_CHANGED","ZONE_CHANGED_INDOORS"})do
        PC:RegisterEvent(event,function()self:InvalidateDirectionCache();self:Update()end)
    end
    PC:RegisterCallback("QUESTS_CHANGED",function()self:InvalidateDirectionCache();self:Update()end)
    PC:RegisterEvent("CVAR_UPDATE",function(_,name,eventValue)
        if not engineName(name)then return end
        if self.engineMutation then self.engineMutation.eventObserved=true;return end
        local api=self.engineOwned and self.engineOwned.api or self.engineObservedAPI
        local value=engineValue(api)
        local notification=U.IsPublic(eventValue)and(eventValue=="0"or eventValue=="1")and eventValue or value
        for index,expected in ipairs(self.enginePendingEvents or{})do
            if notification==expected then table.remove(self.enginePendingEvents,index);self:Update();return end
        end
        if value=="0"then self:YieldEngine(value)
        elseif value=="1"and self.engineYielded then self.engineOptedOut=nil end
        self:Update()
    end)
    PC:RegisterEvent("PLAYER_LOGOUT",function()
        self.engineShuttingDown=true;self:Update()
    end)
    for _,event in ipairs({"USER_WAYPOINT_UPDATED","SUPER_TRACKING_CHANGED","SUPER_TRACKING_PATH_UPDATED","QUEST_WATCH_LIST_CHANGED","NAVIGATION_FRAME_CREATED","NAVIGATION_FRAME_DESTROYED"})do
        PC:RegisterEvent(event,function()
            if event=="USER_WAYPOINT_UPDATED"or event=="SUPER_TRACKING_CHANGED"or event=="SUPER_TRACKING_PATH_UPDATED"then self.arrivedGoal=nil end
            self:InvalidateDirectionCache();self:Update()
        end)
    end
    self:ApplySettings()
end
