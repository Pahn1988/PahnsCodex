local _, PC = ...
local Map, U = PC.Map, PC.Util
local zoneBounds, overviewZones = {}, {}

-- A zone belongs to one continent. Retry missing geometry when the map opens again.
local function ZoneBounds(zoneID, continentID)
    local key=zoneID..":"..continentID
    if zoneBounds[key] then return zoneBounds[key] end
    if not C_Map or type(C_Map.GetMapRectOnMap) ~= "function" then return end
    local ok, left, right, top, bottom = pcall(C_Map.GetMapRectOnMap, zoneID, continentID)
    if ok and U.IsNumber(left) and U.IsNumber(right) and U.IsNumber(top) and U.IsNumber(bottom)
        and left < right and top < bottom then
        zoneBounds[key] = {left=left, top=top, width=right-left, height=bottom-top}
        return zoneBounds[key]
    end
end

function Map:GetOverviewZones(mapID)
    local continentZones=PC.Data.TravelZonesByContinent and PC.Data.TravelZonesByContinent[mapID]
    local ok,info=false,nil
    if C_Map and type(C_Map.GetMapInfo)=="function"then ok,info=pcall(C_Map.GetMapInfo,mapID)end
    local mapType=ok and U.IsPublic(info) and type(info)=="table" and info.mapType
    if not continentZones and (not U.IsNumber(mapType) or mapType~=1 and mapType~=2) then return end
    local childAPI=C_Map and C_Map.GetMapChildrenInfo
    local cached=overviewZones[mapID]
    if cached and cached.api==childAPI then return cached.zones end
    local zones,seen={},{}
    local function add(id)
        if U.IsNumber(id) and id>0 and id%1==0 and not seen[id] then seen[id]=true;zones[#zones+1]=id end
    end
    if type(childAPI)=="function" then
        local got,children=pcall(childAPI,mapID,3,true)
        if got and U.IsPublic(children) and type(children)=="table" then
            for index=1,math.min(#children,1000) do
                local child=children[index]
                if U.IsPublic(child) and type(child)=="table" then add(child.mapID) end
            end
        end
    end
    for _,id in ipairs(continentZones or {}) do add(id) end
    if mapType==1 then
        -- Zephras Isle is a direct child of Azeroth, outside both continents.
        if mapID==947 then add(2521) end
        for _,list in pairs(PC.Data.TravelZonesByContinent or {}) do for _,id in ipairs(list)do add(id)end end
    end
    table.sort(zones)
    if #zones>0 then overviewZones[mapID]={api=childAPI,zones=zones,world=mapType==1} end
    return zones
end

function Map:ProjectZonePoint(point,mapID)
    local bounds=ZoneBounds(point.mapID,mapID)
    -- Some world maps expose only the two parent rectangles. Compose them
    -- without changing the source zone or its navigation coordinates.
    if not bounds and overviewZones[mapID] and overviewZones[mapID].world then
        for continent,zones in pairs(PC.Data.TravelZonesByContinent or {}) do
            for _,zone in ipairs(zones) do
                if zone==point.mapID then
                    local inner,outer=ZoneBounds(zone,continent),ZoneBounds(continent,mapID)
                    if inner and outer then
                        bounds={left=outer.left+inner.left*outer.width,top=outer.top+inner.top*outer.height,
                            width=inner.width*outer.width,height=inner.height*outer.height}
                        zoneBounds[zone..":"..mapID]=bounds
                    end
                    break
                end
            end
            if bounds then break end
        end
    end
    if not bounds or not U.IsNumber(point.x) or not U.IsNumber(point.y) then return end
    local x,y=bounds.left+point.x*bounds.width,bounds.top+point.y*bounds.height
    if x<0 or x>1 or y<0 or y>1 then return end
    local result={}
    for key,value in pairs(point)do result[key]=value end
    result.mapID,result.x,result.y=mapID,x,y
    result.zoneDestination,result.isOverview=point,true
    return result
end

local function PlaceName(service)
    if service.areaID and C_Map and type(C_Map.GetAreaInfo) == "function" then
        local ok, name = pcall(C_Map.GetAreaInfo, service.areaID)
        if ok and U.IsPublic(name) and type(name) == "string" and name ~= "" then return name end
    end
    return service.name
end

function Map:GetTravelEntries(mapID)
    local data = PC.Data.TravelServices
    local zones = PC.Data.TravelZonesByContinent[mapID]
    if not data[mapID] and not zones then return end
    local faction, class
    if type(UnitFactionGroup) == "function" then
        local ok, value = pcall(UnitFactionGroup, "player")
        if ok and U.IsPublic(value) then faction = value end
    end
    if type(UnitClass) == "function" then
        local ok, _, value = pcall(UnitClass, "player")
        if ok and U.IsPublic(value) then class = value end
    end
    local entries = {}
    local function AddZone(zoneID, bounds)
        for _, service in ipairs(data[zoneID]) do
            local kind = service.nodeID and "flight" or "inn"
            if PC.db[Map.travelFilters[kind]] and (service.faction == "Neutral" or service.faction == faction)
                and (not service.class or service.class == class) then
                local point = {kind=kind, mapID=zoneID, x=service.x, y=service.y, label=PlaceName(service),
                    serviceLabel=Map.travelLabels[kind], nodeID=service.nodeID}
                if bounds then
                    -- Keep the actual zone destination for clicks on the continent map.
                    entries[#entries+1] = {kind=kind, mapID=mapID, x=bounds.left+point.x*bounds.width,
                        y=bounds.top+point.y*bounds.height, label=point.label, serviceLabel=point.serviceLabel,
                        nodeID=point.nodeID, zoneDestination=point}
                else
                    entries[#entries+1] = point
                end
            end
        end
    end
    if zones then
        for _, zoneID in ipairs(zones) do
            -- Deadwind Pass has quest locations but no recorded travel services.
            local bounds = data[zoneID] and ZoneBounds(zoneID, mapID)
            if bounds then AddZone(zoneID, bounds) end
        end
    else
        AddZone(mapID)
    end
    return entries
end
