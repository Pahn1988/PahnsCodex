local addonName, PC = ...
local T = PC.Translate or function(text) return text end

-- Original PahnsCodex implementation, copyright 2026 Pahn (MIT).
-- Opt-in measurements use public screen coordinates. No secret
-- value is converted, and no character movement or gameplay action is issued.
-- Marker estimation never changes Blizzard frames or runs in combat.
local Locator = {}
PC:RegisterModule("DungeonLocator", Locator)
local U = PC.Util
local FIX_LIFETIME = .6
local MAX_SWEEP = .8
local MAX_ANCHORS = 168

local Public = U.IsPublic
local Number = U.IsNumber
local function ID(value) return Number(value) and value > 0 and value % 1 == 0 and value <= 2147483647 end
local Read = U.Read
local function Enabled()
    if not PC.db or PC.db.enableDungeons==false or PC.db.showDungeonPlayer==false then return end
    if Public(PC.db.dungeonMarkerPosition) and PC.db.dungeonMarkerPosition==true then return "markers" end
end
function Locator:Method() return Enabled() end
local function Bool(fn, ...)
    local ok, value = Read(fn, ...)
    if ok and Public(value) and type(value) == "boolean" then return value end
end
local function Text(value)
    return Public(value) and type(value) == "string" and value or nil
end
local function InCombat()
    if PC:IsCombat() then return true end
    if UnitAffectingCombat then
        local ok,combat=Read(UnitAffectingCombat,"player")
        return not ok or not Public(combat) or combat==true
    end
    return false
end

function Locator:Now()
    local ok, now = Read(GetTime)
    return ok and Number(now) and now >= 0 and now or self.clock or 0
end

function Locator:ReadTracking()
    local api = C_SuperTrack
    if not api or type(api.GetSuperTrackedMapPin) ~= "function"
        or type(api.IsSuperTrackingAnything) ~= "function"
        or type(api.GetHighestPrioritySuperTrackingType) ~= "function"
        or type(api.IsSuperTrackingMapPin) ~= "function" then return end
    local anything, mapPin = Bool(api.IsSuperTrackingAnything), Bool(api.IsSuperTrackingMapPin)
    local got, highest = Read(api.GetHighestPrioritySuperTrackingType)
    local pinOK, kind, nodeID = Read(api.GetSuperTrackedMapPin)
    if anything == nil or mapPin == nil or not got or not pinOK
        or not Public(highest) or not Public(kind) or not Public(nodeID)
        or (highest ~= nil and not Number(highest))
        or (kind ~= nil and not Number(kind)) or (nodeID ~= nil and not ID(nodeID)) then return end
    return {anything=anything,mapPin=mapPin,highest=highest,kind=kind,nodeID=nodeID}
end

function Locator:Owns(state)
    if not ID(self.ownedPin) or not Number(self.pinType) then return false end
    state = state or self:ReadTracking()
    local mapType = Enum and Enum.SuperTrackingType and Enum.SuperTrackingType.MapPin
    return state and state.anything == true and state.mapPin == true and Number(mapType)
        and state.highest == mapType and state.kind == self.pinType and state.nodeID == self.ownedPin
        or false
end

local function NavigationFree(state)
    if not state or state.mapPin or state.kind ~= nil or state.nodeID ~= nil then return false end
    if PC.Waypoints and PC.Waypoints.PeekActive and PC.Waypoints:PeekActive() then return false end
    for _, method in ipairs({"IsSuperTrackingUserWaypoint","IsSuperTrackingContent","IsSuperTrackingCorpse"}) do
        if type(C_SuperTrack[method]) == "function" and Bool(C_SuperTrack[method]) ~= false then return false end
    end
    if type(C_SuperTrack.GetSuperTrackedVignette) == "function" then
        local ok, vignette = Read(C_SuperTrack.GetSuperTrackedVignette)
        if not ok or not Public(vignette) or (vignette ~= nil and vignette ~= "") then return false end
    end
    if type(C_SuperTrack.GetSuperTrackedContent) == "function" then
        local ok, kind, id = Read(C_SuperTrack.GetSuperTrackedContent)
        if not ok or not Public(kind) or not Public(id) or kind ~= nil or id ~= nil then return false end
    end
    return true
end

function Locator:IsIdle(state)
    if not state or state.anything or state.highest ~= nil or not NavigationFree(state) then return false end
    if C_SuperTrack.IsSuperTrackingQuest and Bool(C_SuperTrack.IsSuperTrackingQuest) ~= false then return false end
    if type(C_SuperTrack.GetSuperTrackedQuestID) == "function" then
        local ok, questID = Read(C_SuperTrack.GetSuperTrackedQuestID)
        if not ok or not Public(questID) or (questID ~= nil and (not Number(questID) or questID ~= 0)) then return false end
    end
    return true
end

-- Only an existing quest can share navigation. Waypoints, corpse runs and
-- another addon's map pins always take precedence.
local function TrackedQuest(state)
    local types = Enum and Enum.SuperTrackingType
    if not state or not types or not state.anything or state.highest ~= types.Quest
        or type(C_SuperTrack.SetSuperTrackedQuestID) ~= "function" or not NavigationFree(state)
        or Bool(C_SuperTrack.IsSuperTrackingQuest) ~= true then return end
    local ok, id = Read(C_SuperTrack.GetSuperTrackedQuestID)
    if ok and ID(id) then return id end
end

local function Available(self, state)
    if self.questID then return TrackedQuest(state) == self.questID end
    return self:IsIdle(state)
end

local function Unprotected(frame)
    if not Public(frame) or (type(frame) ~= "table" and type(frame) ~= "userdata") then return false end
    local ok, forbidden = Read(frame.IsForbidden, frame)
    if not ok or not Public(forbidden) or forbidden~=false then return false end
    local got, protected = Read(frame.IsProtected, frame)
    return got and Public(protected) and protected==false
end

function Locator:DeferCleanup()
    -- A failed/secret native cleanup is retried only by a later explicit
    -- request or lifecycle event, never once per visible update.
    self.pendingCleanup,self.cleanupBlocked=true,true
    self.status=T("Navigation cleanup is unavailable. Choose My position to retry.")
    return false
end

local function ConfirmRelease(self)
    if not self.pendingCleanup then return end
    self.ownedPin, self.pendingCleanup, self.cleanupBlocked = nil, nil, nil
    if self.active and self.fix then self.status=T("Estimated position") end
end

function Locator:Cleanup(retry)
    if not ID(self.ownedPin) then
        self.ownedPin,self.pendingCleanup,self.cleanupBlocked=nil,nil,nil
        if not self.active then self.questID=nil end
        return true
    end
    if InCombat() then
        self.pendingCleanup,self.cleanupBlocked=true,true
        return false
    end
    if self.cleanupBlocked and not retry then return false end
    self.cleanupBlocked=nil
    -- Keep observers armed while getters/clearers run. Another addon can select
    -- a target from a getter posthook even after Stop has disabled sampling.
    self.pendingCleanup=true
    local state = self:ReadTracking()
    if not state then return self:DeferCleanup() end
    if self:Owns(state) then
        local method = "ClearSuperTrackedMapPin"
        local clear = C_SuperTrack[method]
        if type(clear) ~= "function" then return self:DeferCleanup() end
        self.settingPin = true
        self.mutatingMethod = method
        Read(clear)
        self.settingPin, self.mutatingMethod = nil, nil
        local after = self:ReadTracking()
        -- A setter may change state before raising an error. Its fresh public
        -- result, with external setter hooks still armed, determines ownership.
        if ID(self.ownedPin) and (not after or self:Owns(after)) then return self:DeferCleanup() end
        -- Clearing the pin can restore the quest automatically. Only fill an
        -- empty slot if nobody selected another target during the clear.
        local quest = self.questID
        if quest and ID(self.ownedPin) and self:IsIdle(after) and self.questID == quest and not InCombat() then
            self.settingPin, self.mutatingMethod = true, "SetSuperTrackedQuestID"
            Read(C_SuperTrack.SetSuperTrackedQuestID, quest)
            self.settingPin, self.mutatingMethod = nil, nil
        end
    end
    self.ownedPin, self.pendingCleanup, self.cleanupBlocked = nil, nil, nil
    if not self.active then self.questID = nil end
    return true
end

function Locator:Stop(reason, preserveForeign)
    self.active, self.fix, self.current, self.instanceID = nil, nil, nil, nil
    self.checkingStart=nil
    self.pauseUntil,self.stationary,self.stoppedAt=nil,nil,nil
    self.anchorCount=self.anchors and #self.anchors or self.anchorCount
    self.view,self.anchors,self.discovery,self.nextPin=nil,nil,nil,nil
    self.switchedFrames,self.authorized=nil,nil
    if Text(reason) then self.status = reason
    elseif not self.pendingCleanup then self.status=nil end
    if preserveForeign then
        self.questID, self.manualTarget = nil, true
        self.ownedPin, self.pendingCleanup, self.cleanupBlocked = nil, nil, nil
        return true
    end
    return self:Cleanup()
end

function Locator:Yield()
    self:Stop(T("Position estimate paused during navigation."), true)
end

function Locator:Resume(automatic)
    if not Enabled() then return end
    if self.blocked then return nil,T("WoW blocked an action. Position tracking stopped.") end
    if InCombat() then return nil,T("Please try again after combat.") end
    if self.pendingCleanup and not self:Cleanup(true) then return nil,self.status end
    if not self.active then
        self.visibleCount,self.anchorCount=nil,nil
        self.checkingStart=true
        local state=self:ReadTracking()
        local quest
        if not automatic or not self.manualTarget then quest = TrackedQuest(state) end
        local available = quest or self:IsIdle(state)
        if not self.checkingStart then return nil,self.status end
        self.checkingStart=nil
        if not available then
            local types=Enum and Enum.SuperTrackingType
            self.authorized=nil
            if not state then self.status=T("Navigation state is unavailable.")
            elseif types and state.highest and state.highest==types.Quest then
                self.status=T("Position estimate paused during quest navigation.")
            elseif types and state.highest and state.highest==types.UserWaypoint then
                self.status=T("Position estimate paused while tracking a waypoint.")
            else self.status=T("Position estimate paused during navigation.") end
            return nil,self.status
        end
        self.questID, self.manualTarget = quest, nil
    end
    if self.pauseUntil then self.pauseUntil=0;self.stationary=nil end
    self.authorized,self.status = true,nil
    return true
end

function Locator:TryAutoResume()
    local d=PC.Dungeons
    if not Enabled() or self.active or self.authorized or self.blocked or self.pendingCleanup or InCombat()
        or not d or not d.frame or not d.frame:IsShown() or not d.estimateNeeded or not ID(d.positionInstanceID) then return end
    if type(UnitIsDeadOrGhost)=="function" and Bool(UnitIsDeadOrGhost,"player")~=false then return end
    self:Resume(true)
end

function Locator:GetSummary()
    if self.blocked then return T("WoW blocked an action. Position tracking stopped.") end
    return self.status or T("Choose My position in the map filter.")
end

function Locator:IsBusy() return self.active == true or self.pendingCleanup == true end

function Locator:GetFix(instanceID)
    if not self.active or self.blocked or InCombat() then return end
    if not Enabled() or not ID(instanceID) or not Public(self.fix) or type(self.fix) ~= "table"
        or not ID(self.fix.instanceID) or self.fix.instanceID ~= instanceID or not Number(self.fix.time)
        or not Number(self.fix.north) or not Number(self.fix.west) or not Number(self.fix.error) then return end
    local age = self:Now()-self.fix.time
    if not Number(age) or age < 0 or (age > FIX_LIFETIME and not self.stationary) then self.fix=nil;return end
    return self.fix
end

local function Table(value)
    if Public(value) and type(value)=="table" then return value end
end

function Locator:SelectAnchors()
    local types=Enum.SuperTrackingMapPinType
    local taxi,poi=types.TaxiNode,types.AreaPOI
    local _,faction=Read(UnitFactionGroup,"player")
    faction=Text(faction)
    local anchors,seen={},{}
    local d = PC.Dungeons
    local preferred = self.preferred
    if preferred and preferred.dungeon == d.selectedID and preferred.floor == d.floorIndex then
        for _, anchor in ipairs(preferred) do
            if not anchor.faction or anchor.faction == "Neutral" or anchor.faction == faction then
                anchors[#anchors+1] = anchor
                seen[anchor.nodeID] = true
            end
        end
    end
    for _,a in ipairs(PC.Data.NavigationAnchors or {}) do
        if not seen[a.nodeID] and (not a.faction or a.faction=="Neutral" or a.faction==faction) then
            anchors[#anchors+1]=a
        end
        seen[a.nodeID]=true -- keep native nodes separate from landmark IDs
    end
    if #anchors<4 then return end
    self.fixedCount=#anchors
    if C_Map and C_Map.GetWorldPosFromMapPos and (C_TaxiMap or C_AreaPoiInfo) then
        -- Zone maps avoid continent inset offsets. Only world IDs 0 and 1
        -- are accepted. Continent maps supply any remaining public points.
        local maps={}
        for mapID in pairs(PC.Data.ZoneLevels or {}) do maps[#maps+1]=mapID end
        table.sort(maps)
        maps[#maps+1]=1414
        maps[#maps+1]=1415
        self.discovery={maps=maps,index=1,seen={[taxi]=seen}}
        if Number(poi) and poi~=taxi then self.discovery.seen[poi]={} end
    end
    return anchors
end

-- Read at most one zone per scan step, only for an authorized session.
-- The client lists public map positions, with no height information.
function Locator:AddMapAnchors()
    local list,anchors=self.discovery,self.anchors
    if not list then return end
    local mapID=list.maps[list.index]
    if not mapID or #anchors>=MAX_ANCHORS then self.discovery=nil;return end
    list.index=list.index+1
    local types=Enum.SuperTrackingMapPinType
    local function add(kind,id,info)
        if #anchors>=MAX_ANCHORS or not ID(id) or list.seen[kind][id] or not Table(info) then return end
        local p=info.position
        if not Public(p) or not (Table(p) or type(p)=="userdata") then return end
        local got,x,y=Read(p.GetXY,p)
        if not got or not Number(x) or not Number(y) or x<=0 or x>=1 or y<=0 or y>=1 then return end
        local world,n,w=PC.DungeonPosition:MapToWorld(mapID,x,y)
        if (world~=0 and world~=1) or not Number(n) or not Number(w)
            or math.abs(n)>20000 or math.abs(w)>20000 or (n==0 and w==0) then return end
        list.seen[kind][id]=true
        anchors[#anchors+1]={kind=kind,nodeID=id,north=n,west=w}
    end
    local ok,nodes=Read(C_TaxiMap and C_TaxiMap.GetTaxiNodesForMap,mapID)
    if ok and Table(nodes) then
        for i=1,math.min(#nodes,64) do
            local node=Table(nodes[i])
            if node then add(types.TaxiNode,node.nodeID,node) end
        end
    end
    if not C_AreaPoiInfo or not Number(types.AreaPOI) or not list.seen[types.AreaPOI] then return end
    local got,ids=Read(C_AreaPoiInfo.GetAreaPOIForMap,mapID)
    if got and Table(ids) then
        for i=1,math.min(#ids,32) do
            local id=ids[i]
            if ID(id) and not list.seen[types.AreaPOI][id] then
                local found,info=Read(C_AreaPoiInfo.GetAreaPOIInfo,mapID,id)
                if found and Table(info) and Public(info.isCurrentEvent) and not info.isCurrentEvent then
                    add(types.AreaPOI,id,info)
                end
            end
        end
    end
end

function Locator:Switch(index, now)
    if not self.active then return false end
    if self.blocked or InCombat() then return false end
    local anchor=self.anchors[index]
    local oldID,oldType=self.ownedPin,self.pinType
    self.ownedPin,self.pinType=anchor.nodeID,anchor.kind or Enum.SuperTrackingMapPinType.TaxiNode
    self.current,self.switchedAt,self.nextPin=index,now,nil
    self.switchedFrames=0
    self.settingPin=true
    self.mutatingMethod="SetSuperTrackedMapPin"
    local ok=Read(C_SuperTrack.SetSuperTrackedMapPin,self.pinType,anchor.nodeID)
    self.settingPin,self.mutatingMethod=nil,nil
    if not self.active then return false end
    local state=self:ReadTracking()
    if not self.active then return false end
    if state and self:Owns(state) then
        if ok then return true end
    elseif state then
        self.ownedPin,self.pinType=oldID,oldType
        if not self:Owns(state) then
            local idle=Available(self,state)
            if not self.active then return false end
            if not idle then self:Yield();return false end
            self.ownedPin=nil
        end
        -- An unavailable node may leave the previous target in place.
        -- Skip it for this session, with no recursive calls to the setter.
        if ok and #self.anchors>4 and self.skips<12 then
            table.remove(self.anchors,index)
            if index<=self.fixedCount then self.fixedCount=self.fixedCount-1 end
            self.skips=self.skips+1
            self.nextPin=math.min(index,#self.anchors)
            self.fix=nil
            if self.view then self.view.order,self.view.candidate,self.view.trail=nil,nil,nil;self.view.pool={} end
            return false
        end
    end
    self:Stop(T("The navigation target could not be measured."))
    return false
end

function Locator:CheckForeign()
    if self.settingPin then return end
    if self.checkingStart then self:Yield();return end
    if not self.active and not self.pendingCleanup then self:TryAutoResume();return end
    local state=self:ReadTracking()
    if not state then self:Stop(T("Navigation state is unavailable."));return end
    if (self.pauseUntil or self.nextPin or self.pendingCleanup) and (not self.ownedPin or self.pendingCleanup)
        and Available(self,state) then
        ConfirmRelease(self)
        return
    end
    if not self:Owns(state) then self:Yield() end
end

function Locator:ObserveSetters()
    if self.hooksInstalled then return true end
    if type(hooksecurefunc)~="function" or not C_SuperTrack then return false end
    self.hookedNames=self.hookedNames or {}
    for _, name in ipairs({"SetSuperTrackedMapPin","SetSuperTrackedQuestID","SetSuperTrackedUserWaypoint","SetSuperTrackedContent","SetSuperTrackedVignette","ClearAllSuperTracked","ClearSuperTrackedMapPin","ClearSuperTrackedContent"}) do
        if type(C_SuperTrack[name])=="function" and not self.hookedNames[name] then
            local method=name
            local hooked=Read(hooksecurefunc,C_SuperTrack,method,function(kind,id)
                -- An explicit external setter also wins when it selects the
                -- very same map pin as our current measuring point.
                if self.active or self.pendingCleanup or self.checkingStart then
                    local own=self.settingPin and self.mutatingMethod==method
                    if own and method=="SetSuperTrackedMapPin" then own=Public(kind) and Public(id) and kind==self.pinType and id==self.ownedPin end
                    if own and method=="SetSuperTrackedQuestID" then own=Public(kind) and kind==self.questID end
                    if not own then self:Yield() end
                end
            end)
            if not hooked then return false end
            self.hookedNames[method]=true
        end
    end
    self.hooksInstalled=true
    return true
end

-- All coordinates here come from public getters. The navigation frame belongs
-- to the client. Do not hide, reparent, style, or hook it for this method.
local function ReadProjection(anchor, now)
    local ok, frame=Read(C_Navigation.GetFrame)
    if not ok or not Public(frame) then return nil,true end
    if frame==nil then return end
    if not Unprotected(frame) then return nil,true end
    if type(C_Navigation.HasValidScreenPosition)=="function" then
        local valid=Bool(C_Navigation.HasValidScreenPosition)
        if valid==nil then return nil,true end
        if not valid then return end
    end
    local clamped=Bool(C_Navigation.WasClampedToScreen)
    if clamped==nil then return nil,true end
    if clamped and not Number(anchor.z) then return end
    local root=WorldFrame or UIParent
    if not root or (root.IsForbidden and Bool(function()return root:IsForbidden()end)~=false) then return nil,true end
    local got,x,y=Read(frame.GetCenter,frame)
    local centered,cx,cy=Read(root.GetCenter,root)
    local wide,width=Read(root.GetWidth,root)
    local high,height=Read(root.GetHeight,root)
    local scaled,scale=Read(frame.GetEffectiveScale,frame)
    local sized,unit=Read(root.GetEffectiveScale,root)
    local zoomed,zoom=Read(GetCameraZoom)
    if not got or not Public(x) or not Public(y) or not centered or not Number(cx) or not Number(cy)
        or not wide or not Number(width) or width<=0 or not high or not Number(height) or height<=0
        or not scaled or not Number(scale) or scale<=0 or not sized or not Number(unit) or unit<=0
        or not zoomed or not Number(zoom) or zoom<0 or zoom>100 then return nil,true end
    if not Number(x) or not Number(y) then return end
    x,y=2*(x*scale/unit-cx)/height,2*(y*scale/unit-cy)/height
    local aspect=width/height
    if not Number(x) or not Number(y) or not Number(aspect) or aspect<.4 or aspect>6
        or math.abs(x)>aspect+.001 or math.abs(y)>1.001 then return end
    local geometry
    if clamped then
        local api=C_CVar and C_CVar.GetCVar or GetCVar
        local got,value=Read(api,"cameraFov")
        local sized,size=Read(frame.GetWidth,frame)
        if not got or not sized then return end
        if not Public(value) or not Public(size) then return nil,true end
        local fov=type(value)=="string" and tonumber(value) or Number(value) and value
        if not Number(fov) or fov<40 or fov>140 or not Number(size) or size<=0 or size>height*.1 then return end
        local vertical=math.rad(fov)*.3
        geometry={focal=1/math.tan(vertical),margin=size/height,aspect=aspect,
            front=vertical*aspect-math.rad(10),back=math.rad(160)-vertical*aspect}
        if geometry.back<=math.rad(5) then return end
    elseif math.abs(x)>=aspect*.98 or math.abs(y)>=.98 then return end
    return {x=x,y=y,anchor=anchor,time=now,zoom=zoom,aspect=aspect,clamped=clamped,geometry=geometry}
end

-- Prefer a nearby marker and spread the other samples across the screen.
local function VisibleSet(pool,seed)
    local free,known={},{}
    local heights=0
    for _,point in ipairs(pool) do
        if not point.clamped then
            free[#free+1]=point
            if point.anchor.z then heights=heights+1 end
        end
        if point.anchor.z then known[#known+1]=point end
    end
    local limit
    if #free+heights>=(heights>0 and 8 or 7) then
        pool,limit=free,heights>=2 and 6 or 7
    elseif #known>=7 then
        pool,heights,limit=known,#known,7
    else return end
    local chosen,indices,previous={},{},{}
    for slot=1,math.min(limit,#pool) do
        local best,score
        for i,s in ipairs(pool) do
            if not chosen[s.index] and (slot>heights or s.anchor.z) then
                local spread
                for _,p in pairs(chosen) do
                    local d=(p.x-s.x)^2+(p.y-s.y)^2
                    if not spread or d<spread then spread=d end
                end
                spread=spread or -(s.anchor.north-seed.north)^2-(s.anchor.west-seed.west)^2
                if not score or spread>score then best,score=i,spread end
            end
        end
        local s=pool[best]
        indices[slot],previous[slot],chosen[s.index]=s.index,s,s
    end
    return indices, previous
end

-- Each pin is observed in a different frame. Interpolate two successive
-- sweeps to a common instant. Never extrapolate across a missing marker.
local function Synchronized(v)
    local first=v.latest[1]
    local samples={}
    for i,s in ipairs(v.latest) do
        local prev=v.previous[i]
        if not prev or s.time<=prev.time or s.time-prev.time>MAX_SWEEP+.00001
            or first.time<prev.time or first.time>s.time or s.aspect~=prev.aspect
            or s.aspect~=first.aspect or math.abs(prev.zoom-s.zoom)>.2 or s.clamped~=prev.clamped then return end
        local g,old=s.geometry,prev.geometry
        if g and (not old or g.focal~=old.focal or g.margin~=old.margin) then return end
        local t=(first.time-prev.time)/(s.time-prev.time)
        samples[i]={anchor=s.anchor,x=prev.x+t*(s.x-prev.x),y=prev.y+t*(s.y-prev.y),clamped=s.clamped,geometry=g}
    end
    return samples,first
end

local function InsideInstance(instanceID,fix)
    local position=PC.DungeonPosition
    for _,dungeon in ipairs(position.byInstance[instanceID] or {}) do
        for _,id in ipairs(dungeon.floorIDs) do
            local x,y=position:Project(id,fix.north,fix.west)
            if Number(x) and Number(y) and x>=0 and y>=0 and x<=1 and y<=1 then return true end
        end
    end
end

function Locator:FitMarkers(v)
    local samples,s=Synchronized(v)
    if not samples then return false end
    local prior=v.candidate
    local fix=PC.MarkerPosition:Solve(samples,v.seed,s.aspect,s.zoom,prior and prior.pose)
    if not fix or not InsideInstance(self.instanceID,fix) then return false end
    fix.instanceID,fix.time,fix.source=self.instanceID,s.time,"navigation-markers"
    v.candidate=fix
    if not prior then return true end
    local dt=fix.time-prior.time
    local n,w=fix.north-prior.north,fix.west-prior.west
    if dt<=0 or dt>MAX_SWEEP+.00001 or n*n+w*w>(3+24*dt)^2 then self.fix=nil;return false end
    -- When native facing is missing, only a measured direction of travel is
    -- meaningful. Never orient the player along the camera's view direction.
    local trail=v.trail or prior
    n,w=fix.north-trail.north,fix.west-trail.west
    if fix.time-trail.time<=.5 and n*n+w*w>math.max(.65,fix.error+trail.error)^2 then
        fix.travel=PC.MarkerPosition.Angle(w,n)
        v.trail=fix
    elseif fix.time-trail.time>.35 then v.trail=fix
    else v.trail=trail end
    self.fix=fix
    if v.savedOrder ~= v.order then
        local d = PC.Dungeons
        local preferred = {dungeon=d.selectedID, floor=d.floorIndex}
        for _, index in ipairs(v.order) do
            if index <= self.fixedCount then preferred[#preferred+1] = self.anchors[index] end
        end
        self.preferred, v.savedOrder = preferred, v.order
    end
    v.seed.north,v.seed.west=fix.north,fix.west
    self.status=T("Estimated position")
    v.deadline=s.time+8
    return true
end

local function PauseAfterFix(self, view, now)
    if not self.fix or self.fix ~= view.candidate then return false end
    local moving = Bool(IsPlayerMoving)
    if not self.active then return true end
    if moving == nil or (not moving and view.previous[1].time < (self.stoppedAt or 0)) then return false end
    self.stationary = not moving
    if self.stationary then self.fix.travel = nil end
    self.pauseUntil = now + (moving and 1.25 or 30)
    -- The client may confirm the clear on a later frame. Keep the verified
    -- point while waiting and never select another target until it is idle.
    self:Cleanup()
    return true
end

function Locator:MeasureMarkers(now)
    local v=self.view
    if not v then
        local dungeons=PC.Dungeons
        local d=dungeons and dungeons:Get(dungeons.selectedID)
        local floor=d and dungeons.data.floors[d.floorIDs[dungeons.floorIndex]]
        local bounds=floor and floor.world
        if not d or d.instanceID~=self.instanceID or not bounds or not PC.DungeonPosition then
            self:Stop(T("You are not in the displayed dungeon."));return
        end
        v={seed={north=(bounds[1]+bounds[3])/2,west=(bounds[2]+bounds[4])/2},deadline=now+8,pool={}}
        self.view=v
    end
    if now>v.deadline then
        self:Stop(T("Turn the camera and try My position again."));return
    end
    if not v.order then self:AddMapAnchors() end
    if not self.active or self.blocked or InCombat() then return end
    local point,unavailable=ReadProjection(self.anchors[self.current],now)
    if not self.active then return end
    local state=self:ReadTracking()
    if not self.active then return end
    if not state then self:Stop(T("Navigation state is unavailable."));return end
    if not self:Owns(state) then self:Yield();return end
    if unavailable then self:Stop(T("Marker coordinates are unavailable."));return end
    local nextIndex
    if not v.order then
        if point then
            point.index=self.current
            v.pool[#v.pool+1]=point
        end
        nextIndex=self.current%#self.anchors+1
        local early = not v.triedEarly and #v.pool == 7
        if early or self.current==self.fixedCount or nextIndex==1 or #v.pool>=12 then
            self.visibleCount=math.max(self.visibleCount or 0, #v.pool)
            -- The discovery pass already observed these pins. Reuse those
            -- timestamps for the first synchronized pair of sweeps.
            v.order,v.previous=VisibleSet(v.pool,v.seed)
            if v.order then
                if early then v.triedEarly=true end
                v.latest,v.slot,v.errors={},1,0
                v.resumeIndex=nextIndex
                nextIndex=v.order[1]
                self.status=T("Measuring position…")
                v.pool={}
            elseif nextIndex==1 then
                self.status=T("Not enough usable markers. Turn the camera.")
                v.pool={}
            end
        end
    else
        if point then
            v.latest[v.slot]=point
            v.slot=v.slot%#v.order+1
            if v.slot==1 then
                if #v.previous>0 then
                    if self:FitMarkers(v) then
                        v.errors=0
                        if PauseAfterFix(self, v, now) then return end
                    else
                        self.fix,v.candidate,v.trail=nil,nil,nil
                        self.status=T("Hold the camera steady.")
                        v.errors=v.errors+1
                    end
                end
                v.previous,v.latest=v.latest,{}
            end
        end
        if not point or v.errors>=2 then
            self.fix,v.order,v.candidate,v.trail=nil,nil,nil,nil
            self.status=T("Measuring position…")
            nextIndex=point and v.resumeIndex or 1
        else nextIndex=v.order[v.slot] end
    end
    self:Switch(nextIndex,now)
end

function Locator:Update(elapsed, instanceID)
    if not self.authorized then return end
    if not Enabled() then self:Stop();return end
    if self.blocked then self:Stop(T("WoW blocked an action. Position tracking stopped."));return end
    if InCombat() then self:Stop(T("Please try again after combat."));return end
    if Number(elapsed) and elapsed>=0 then self.clock=(self.clock or 0)+math.min(elapsed,1) end
    if not ID(instanceID) then self:Stop(T("No instance selected."));return end
    if self.instanceID and self.instanceID~=instanceID then
        self:Stop(T("The instance changed. Choose My position again."))
        return
    end
    local now=self:Now()
    if self.active and now<self.switchedAt then self:Stop(T("The measurement clock changed."));return end
    if self.pauseUntil then
        -- Release the measuring pin between fixes. Camera turns alone do not
        -- change a stationary player's location. Periodically recheck it for
        -- displacement by a transport or spell without a movement event.
        local moving = Bool(IsPlayerMoving)
        if now < self.pauseUntil and moving ~= nil and self.stationary == (not moving) then return end
        self.pauseUntil,self.stationary=nil,nil
        local state = self:ReadTracking()
        if not self.active then return end
        local idle = Available(self,state)
        if not self.active then return end
        if not idle then
            if self.pendingCleanup and (not state or self:Owns(state)) then self:Stop(self.status)
            else self:Yield() end
            return
        end
        ConfirmRelease(self)
        local v = self.view
        v.candidate,v.trail,v.latest,v.previous,v.slot,v.errors=nil,nil,{},{},1,0
        v.deadline=now+8
        self:Switch(v.order[1], now)
        return
    end
    if self.active then
        -- Native screen coordinates may still belong to the previous target
        -- until the client has drawn the newly selected marker.
        self.switchedFrames=self.switchedFrames+1
        if self.switchedFrames<2 or now-self.switchedAt<.05-.00001 then return end
    end
    local ok,_,instanceType,_,_,_,_,_,actualInstance=Read(GetInstanceInfo)
    if not ok or (Text(instanceType)~="party" and Text(instanceType)~="raid" and Text(instanceType)~="scenario")
        or not ID(actualInstance) or actualInstance~=instanceID then
        self:Stop(T("You are not in the selected instance."));return
    end
    if not self.active then
        local pinType=Enum and Enum.SuperTrackingMapPinType and Enum.SuperTrackingMapPinType.TaxiNode
        local mapType=Enum and Enum.SuperTrackingType and Enum.SuperTrackingType.MapPin
        if not PC.MarkerPosition or not C_Navigation or type(C_Navigation.GetFrame)~="function"
            or type(C_Navigation.WasClampedToScreen)~="function" or type(GetCameraZoom)~="function"
            or not Number(pinType) or not Number(mapType) or not C_SuperTrack
            or type(C_SuperTrack.SetSuperTrackedMapPin)~="function"
            or type(C_SuperTrack.ClearSuperTrackedMapPin)~="function" or not self:ObserveSetters() then
            self:Stop(T("Marker coordinates are unavailable."));return
        end
        self.checkingStart=true
        local state=self:ReadTracking()
        if not self.authorized then self.checkingStart=nil;return end
        if not state then self:Stop(T("Navigation state is unavailable."));return end
        if not Available(self,state) then self:Yield();return end
        self.anchors=self:SelectAnchors()
        if not self.authorized then self.checkingStart=nil;return end
        if not self.anchors then self:Stop(T("No suitable measurement anchors are available."));return end
        self.visibleCount=0
        local fresh=self:ReadTracking()
        local idle=Available(self,fresh)
        self.checkingStart=nil
        if not self.authorized then return end
        if not idle then self:Yield();return end
        self.active,self.instanceID,self.skips=true,instanceID,0
        self.status=T("Measuring position…")
        self:Switch(1,now)
        return
    end
    if self.nextPin then
        self:CheckForeign()
        if self.active then self:Switch(self.nextPin,now) end
    else
        self:MeasureMarkers(now)
    end
end

function Locator:Initialize()
    PC:RegisterEvent("PLAYER_STARTED_MOVING", function()
        if self.stationary then self.stationary=nil;self.pauseUntil=0 end
    end)
    PC:RegisterEvent("PLAYER_STOPPED_MOVING", function()
        if self.authorized then
            self.stoppedAt=self:Now()
            if self.pauseUntil then self.pauseUntil=0 end
        end
    end)
    PC:RegisterEvent("SUPER_TRACKING_CHANGED",function()self:CheckForeign()end)
    PC:RegisterEvent("USER_WAYPOINT_UPDATED",function()self:CheckForeign()end)
    PC:RegisterEvent("QUEST_REMOVED",function(_,id)
        if ID(id) and id == self.questID then self.questID = nil end
    end)
    -- Native clear events can arrive before Waypoints releases its own target.
    PC:RegisterCallback("WAYPOINTS_CHANGED",function()self:TryAutoResume()end)
    PC:RegisterEvent("PLAYER_ENTERING_WORLD",function()
        self:Stop(T("The instance changed. Choose My position again."))
    end)
    PC:RegisterEvent("PLAYER_REGEN_ENABLED",function()
        if self.pendingCleanup then self:Cleanup(true)end
        self:TryAutoResume()
    end)
    PC:RegisterEvent("PLAYER_REGEN_DISABLED",function()
        if self.authorized then self:Stop(T("Please try again after combat.")) end
    end)
    local function blocked(_,name)
        -- Never retry a blocked test in the same session or make native
        -- calls in the blocked-action handler.
        if Text(name)==addonName and (self:IsBusy() or self.checkingStart) then self.blocked=true end
    end
    PC:RegisterEvent("ADDON_ACTION_BLOCKED",blocked)
    PC:RegisterEvent("ADDON_ACTION_FORBIDDEN",blocked)
    PC:RegisterEvent("PLAYER_DEAD",function() self:Stop() end)
    PC:RegisterCallback("SETTINGS_CHANGED",function()
        if not Enabled() then self:Stop() end
    end)
end
