-- Validate the shipped real-data catalog without a game client or addon APIs.
local PC, checks = {}, 0
local function check(value, message)
    checks = checks + 1
    if not value then error(message or "quest data assertion failed", 2) end
end
local function equal(actual, expected, message)
    check(actual == expected, (message or "value mismatch") .. ": " .. tostring(actual) .. " ~= " .. tostring(expected))
end
local function near(actual, expected, message)
    check(math.abs(actual - expected) < 0.00000001, message)
end
-- Static data must not read live coordinates, request quest caches or mutate UI.
C_Map = setmetatable({}, { __index = function() error("static data touched the map API") end })
C_QuestLog = setmetatable({}, { __index = function() error("static data touched the quest API") end })
assert(loadfile("PahnsCodex/Quests/QuestPoints.lua"))("PahnsCodex", PC)
local function point(value)return PC:GetQuestPoint(value)end
assert(loadfile("tools/reference_quests.lua"))("PahnsCodex", PC)
local catalog, quests = PC.Data.QuestCatalog, PC.Data.Quests
equal(catalog.license, "MIT", "license retained")
equal(catalog.archiveSHA256, "f61039d23b5cee0e25c5fda9cc104528c313e91106cb1d36d2e364ad11681622", "pinned upstream release")
equal(catalog.clientBuild, "1.60.1.70938", "Forever coordinate geometry build")
equal(catalog.classicQuests, 4245, "reference content count")
equal(catalog.foreverQuests, 1840, "Forever content count")
equal(catalog.observedQuests, 43, "observed objective coverage retained honestly")
equal(PC.Data.Areas[87].uiMapID, 1429, "Goldshire uses Elwynn's map")
equal(PC.Data.Areas[87].parentAreaID, 12, "area parent retained")
equal(PC.Data.Areas[16591].uiMapID, 2548, "new Forever zone uses its native map")
equal(PC.Data.Areas[16597].instanceMapID, 2981, "Hyjal Summit parent resolves")
equal(PC.Data.Areas[16870].instanceMapID, 3049, "Archimonde's Fall instance")
equal(PC.Data.Areas[17189].parentAreaID, 16871, "The Shadow Expanse belongs to The Barrow Deeps")
equal(PC.Data.Areas[17189].uiMapID, nil, "no invented outdoor map for the instance")

local q = quests[7]
equal(q.name, "Kobold Camp Cleanup", "classic quest title")
equal(q.minLevel, 1, "known minimum level")
equal(point(q.starts[1]).npcID, 197, "quest giver")
equal(point(q.starts[1]).mapID, 1429, "quest giver map")
equal(q.objectives[1].type, "monster", "kill objective type")
equal(q.objectives[1].id, 6, "kill objective creature ID")
equal(q.objectives[1].index, nil, "group ordering never masquerades as native index")
near(point(q.objectives[1].points[1]).x, 0.4889, "source's real NPC x coordinate")
near(point(q.objectives[1].points[1]).y, 0.3644, "source's real NPC y coordinate")
check(quests[7].ends[1] == quests[15].ends[1], "repeated NPC spawns share one source point")
check(quests[7].ends == quests[15].ends, "equal readonly end lists are shared without duplicating their point references")
q = quests[6]
equal(q.objectives[1].type, "item", "collect objective type")
equal(q.objectives[1].id, 182, "Garrick's head item ID")
equal(point(q.objectives[1].points[1]).npcID, 103, "item location resolves actual drop creature")
near(point(q.objectives[1].points[1]).x, 0.5752, "actual item source x coordinate")
equal(quests[7671].hidden, "retired", "retired quests are explicitly excluded from available suggestions")
equal(quests[8788].hidden, "retired", "Forever-specific retired quest correction retained")
q = quests[620]
equal(q.coverage, "text-only", "known missing Forever location distinguished")
equal(q.minLevel, nil, "unknown minimum level remains unknown")
equal(#q.starts, 0, "missing giver never invented")
equal(#q.ends, 0, "missing turn-in never invented")
equal(#q.objectives, 0, "missing objective place never invented")
q=quests[490]
equal(q.coverage,"text-only","starter references do not relabel objective coverage")
equal(#q.starts,1,"known referenced giver fills a formerly empty start")
equal(#q.ends,0,"a giver never becomes an invented finisher")
equal(#q.objectives,0,"a giver never becomes an invented objective")
q=quests[95108]
equal(point(q.starts[1]).npcID,256650,"exact ATT giver identity")
equal(point(q.starts[1]).mapID,2482,"Forever map identity retained")
near(point(q.starts[1]).x,.216,"referenced giver x")
near(point(q.starts[1]).y,.792,"referenced giver y")
equal(q.minLevel,nil,"a referenced giver supplies no minimum level")
for _,fixture in ipairs({{96136,1412,.334,.224},{92842,1422,.43,.836},{95772,1433,.258,.465},{95194,1453,.784,.706}}) do
    local point=point(quests[fixture[1]].starts[1])
    equal(point.mapID,fixture[2],"upstream converted Forever map preserved")
    near(point.x,fixture[3],"converted map x is not reinterpreted as Era coordinates")
    near(point.y,fixture[4],"converted map y is not reinterpreted as Era coordinates")
end
q = quests[88756]
equal(q.coverage, "observed", "in-game observed position distinguished")
equal(q.objectives[1].index, 1, "real native objective index retained")
check(q.objectives[1].indexVerified, "native index proof flag")
equal(point(q.objectives[1].points[1]).mapID, 1437, "observed Wetlands map")
near(point(q.objectives[1].points[1]).x, 0.598, "observed objective x")
near(point(q.objectives[1].points[1]).y, 0.248, "observed objective y")
check(point(q.objectives[1].points[1]).approximate, "player position observation is not an exact NPC position")
equal(quests[94614].objectives[2].index, 2, "multiple simultaneous real objective indices")

local count, observed, reference = 0, 0, 0
local seenPoints, pointCount, attStarts = {}, 0, 0
local function validatePoints(points,allowSupplement)
    check(type(points) == "table", "objective points always a table")
    for _, rawPoint in ipairs(points) do
        local point=point(rawPoint)
        check(type(point)=="table","stored point resolves")
        if point.source=="AllTheThings" then check(allowSupplement,"supplement appears only in starts") end
        if not seenPoints[point] then
            seenPoints[point], pointCount = true, pointCount + 1
            check(type(point.mapID) == "number" and point.mapID > 0 and point.mapID % 1 == 0, "real map ID")
            check(type(point.x) == "number" and point.x == point.x and point.x >= 0 and point.x <= 1, "normalized public static x")
            check(type(point.y) == "number" and point.y == point.y and point.y >= 0 and point.y <= 1, "normalized public static y")
            if point.source=="AllTheThings" then
                attStarts=attStarts+1
                equal(point.locationReference,"ATTReference","supplement is a reference")
                equal(point.sourceDataset,"DonData","derived dataset attribution")
                equal(point.sourceRevision,"4e36d3af05afc2611e0ad7e533d94e4587670b63","pinned starter source")
                equal(point.reference,true,"source reference never claims live confirmation")
                check(type(point.npcID)=="number" and point.npcID>0,"single stated NPC giver")
                equal(point.approximate,nil,"no player observation invented")
            else equal(point.source, "LibQuestDB", "point provenance preserved") end
        end
    end
end
for questID, record in pairs(quests) do
    count = count + 1
    check(type(questID) == "number" and questID > 0, "numeric quest IDs")
    equal(record.source, "LibQuestDB", "quest provenance preserved")
    check(record.hidden == nil or record.hidden == "retired" or record.hidden == "seasonal" or record.hidden == "unobtainable", "recognized hidden reason")
    validatePoints(record.starts,true)
    validatePoints(record.ends)
    if record.coverage == "reference" then reference = reference + 1 end
    if record.coverage == "observed" then observed = observed + 1 end
    for _, objective in ipairs(record.objectives) do
        validatePoints(objective.points)
        if objective.index then
            check(objective.indexVerified and record.coverage == "observed", "only documented native indices are shipped")
        end
    end
end
equal(count, catalog.questCount, "shipped count matches metadata")
equal(reference, catalog.classicQuests, "reference and harvested records never overwrite one another")
equal(observed, catalog.observedQuests, "observed coverage metadata consistent")
equal(attStarts,1233,"bounded referenced giver supplement")
equal(catalog.supplements.questStarts.addedQuests,1233,"supplement quest count")
equal(catalog.supplements.questStarts.addedPoints,1233,"supplement point count")
equal(catalog.locationCoverage.questsWithStarts,4969,"starter coverage includes references")
equal(catalog.locationCoverage.questsWithEnds,3928,"finisher coverage unchanged")
equal(catalog.locationCoverage.questsWithObjectivePoints,1454,"objective coverage unchanged")
check(pointCount > 30000, "full static source placements shipped, not a small demonstration dataset")
check(catalog.instanceOrUnmappedPointsOmitted > 0, "instance-only -1,-1 and unmapped coordinates explicitly omitted")
print(string.format("quest data: %d quests, %d source points, %d assertions passed", count, pointCount, checks))
