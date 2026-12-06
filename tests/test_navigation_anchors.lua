-- Imported public reference facts must be inert, licensed and usable in 3D.
local assertions = 0
local function check(value, message)
    assertions = assertions + 1
    if not value then error(message or "assertion failed", 2) end
end
local function equal(actual, expected, message)
    check(actual == expected, (message or "mismatch") .. ": " .. tostring(actual) .. " ~= " .. tostring(expected))
end
local function close(actual, expected, message)
    check(type(actual) == "number" and math.abs(actual - expected) < .000001,
        (message or "numeric mismatch") .. ": " .. tostring(actual) .. " ~= " .. tostring(expected))
end
local function finite(value)
    return type(value) == "number" and value == value and value ~= math.huge and value ~= -math.huge
end
local reads = 0
local function forbidden() reads = reads + 1; error("data files must not use native APIs") end
UnitPosition, UnitFactionGroup, GetInstanceInfo, GetPlayerFacing = forbidden, forbidden, forbidden, forbidden
CreateFrame = forbidden
C_Map = {SetUserWaypoint = forbidden, GetPlayerMapPosition = forbidden}
C_SuperTrack = {SetSuperTrackedMapPin = forbidden}
C_Navigation = {GetDistance = forbidden}
local sentinel = {}
local PC = {Data = {existingData = sentinel}}
assert(loadfile("PahnsCodex/Data/NavigationAnchors.lua"))("PahnsCodex", PC)
equal(reads, 0, "loading reference facts does not locate, track or change the client")
equal(PC.Data.existingData, sentinel, "other compiled data remains intact")
local source, anchors = PC.Data.NavigationAnchorSource, PC.Data.NavigationAnchors
equal(source.name, "MapUtils", "source author project retained")
equal(source.tag, "v1.8.2", "reviewed release pinned")
equal(source.revision, "de260e55a6a80ce1d78345a44355ee4317d13526", "exact source commit pinned")
equal(source.license, "GPL-3.0-only", "data does not inherit an incorrect MIT-only label")
equal(source.sha256, "1ed1f7634d8c4936cfc3efadc990fc614a2de2982d74c91c286f3fa947e6d53f", "source file checksum pinned")
check(source.url:find(source.revision, 1, true), "source URL is immutable to the reviewed commit")
equal(#anchors, 44, "complete reviewed node collection retained")
equal(source.count, #anchors, "manifest count matches actual data")
local byID, counts, previous = {}, {Alliance = 0, Horde = 0, Neutral = 0}, 0
local allowedKeys = {nodeID = true, north = true, west = true, z = true, faction = true}
for _, anchor in ipairs(anchors) do
    check(finite(anchor.nodeID) and anchor.nodeID % 1 == 0 and anchor.nodeID > previous, "node IDs are positive, unique and sorted")
    previous, byID[anchor.nodeID] = anchor.nodeID, anchor
    for _, key in ipairs({"north", "west", "z"}) do
        check(finite(anchor[key]) and math.abs(anchor[key]) <= 1000000, "finite ordinary world coordinate retained")
    end
    check(anchor.faction == nil or anchor.faction == "Alliance" or anchor.faction == "Horde", "normalized faction has no ambiguous numeric enum")
    counts[anchor.faction or "Neutral"] = counts[anchor.faction or "Neutral"] + 1
    for key in pairs(anchor) do check(allowedKeys[key], "only source facts are imported") end
end
equal(counts.Alliance, 20, "upstream flag 1 is Alliance")
equal(counts.Horde, 18, "upstream flag 2 is Horde")
equal(counts.Neutral, 6, "neutral nodes remain faction-independent")
equal(source.alliance, counts.Alliance, "Alliance metadata matches")
equal(source.horde, counts.Horde, "Horde metadata matches")
equal(source.neutral, counts.Neutral, "neutral metadata matches")
equal(byID[2].faction, "Alliance", "Stormwind reference is not reversed by a different API faction enum")
close(byID[2].north, -8832.77, "Stormwind north")
close(byID[2].west, 478.62, "Stormwind west")
close(byID[2].z, 109.62, "Stormwind height")
equal(byID[10].faction, "Horde", "source Horde flag normalized correctly")
equal(byID[79].faction, nil, "shared node does not get an invented faction")
close(byID[79].z, -187.63, "negative height is a valid reference coordinate")
close(byID[559].z, 1658.93, "high reference point retains useful vertical spread")

local function volume(a, b, c, d)
    local bx, by, bz = b.north - a.north, b.west - a.west, b.z - a.z
    local cx, cy, cz = c.north - a.north, c.west - a.west, c.z - a.z
    local dx, dy, dz = d.north - a.north, d.west - a.west, d.z - a.z
    return math.abs(bx * (cy * dz - cz * dy) - by * (cx * dz - cz * dx) + bz * (cx * dy - cy * dx))
end
for _, faction in ipairs({"Alliance", "Horde", "Neutral"}) do
    local available = {}
    for _, anchor in ipairs(anchors) do
        if not anchor.faction or anchor.faction == faction then available[#available + 1] = anchor end
    end
    check(#available >= 4, "each faction has at least four compatible reference facts")
    local noncoplanar = false
    for b = 2, #available - 2 do
        for c = b + 1, #available - 1 do
            for d = c + 1, #available do
                if volume(available[1], available[b], available[c], available[d]) > 1 then noncoplanar = true; break end
            end
            if noncoplanar then break end
        end
        if noncoplanar then break end
    end
    check(noncoplanar, "reference collection contains noncoplanar 3D geometry for " .. faction)
end

local file = assert(io.open("PahnsCodex/ThirdParty/Licenses/MapUtils-LICENSE.txt", "rb"))
local license = file:read("*a"); file:close()
check(license:find("Copyright (c) 2026 D4KiR", 1, true), "source copyright notice included")
check(license:find("GNU GENERAL PUBLIC LICENSE", 1, true), "full GPL text included")
check(license:find("Version 3, 29 June 2007", 1, true), "correct GPL edition included")
check(#license > 30000, "license is the full source text rather than only a short label")
equal(reads, 0, "validating imported facts performs no gameplay API call")
print(string.format("Navigation anchors: %d records, %d assertions passed", #anchors, assertions))
