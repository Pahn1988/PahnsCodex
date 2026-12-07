local _, PC = ...
local Map, U = PC.Map, PC.Util
local zoneBounds = {}

-- A zone belongs to one continent. Retry missing geometry when the map opens again.
local function ZoneBounds(zoneID, continentID)
    if zoneBounds[zoneID] then return zoneBounds[zoneID] end
    if not C_Map or type(C_Map.GetMapRectOnMap) ~= "function" then return end
    local ok, left, right, top, bottom = pcall(C_Map.GetMapRectOnMap, zoneID, continentID)
    if ok and U.IsNumber(left) and U.IsNumber(right) and U.IsNumber(top) and U.IsNumber(bottom)
        and left < right and top < bottom then
        zoneBounds[zoneID] = {left=left, top=top, width=right-left, height=bottom-top}
        return zoneBounds[zoneID]
    end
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
            local bounds = ZoneBounds(zoneID, mapID)
            if bounds then AddZone(zoneID, bounds) end
        end
    else
        AddZone(mapID)
    end
    return entries
end
