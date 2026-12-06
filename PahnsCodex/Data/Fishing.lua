-- Classic fishing reference, adapted from ForeverFishingUtilities (MIT).
-- Copyright (c) 2026 Erick Ihrig; see ThirdParty/Notices/NOTICE-Fishing.txt for license and provenance.
-- These thresholds are not verified Forever requirements. Unknown zones stay unknown.
-- Separate Forever player observations below are bounded recommendations, never
-- exact minimum/full thresholds. Attribution and sample limits: ThirdParty/Notices/NOTICE-Fishing.txt.
local _, PC = ...
PC.Data = PC.Data or {}
PC.Data.Fishing = {
    source="ForeverFishingUtilities",
    sourceURL="https://github.com/erick-ihrig/ForeverFishingUtilities",
    sourceRevision="af4993d52181432be889262b0f84b73764101f02",
    sourceSHA256="81cfad22f418d5c03d7de354d23715a485943357578b3c94d773ba89d2557471",
    isReference=true, verifiedForever=false,
    zones={
        [1]={name="Dun Morogh",min=1,full=25},
        [8]={name="Swamp of Sorrows",min=130,full=225},
        [10]={name="Duskwood",min=55,full=150},
        [11]={name="Wetlands",min=55,full=150},
        [12]={name="Elwynn Forest",min=1,full=25},
        [14]={name="Durotar",min=1,full=25},
        [15]={name="Dustwallow Marsh",min=130,full=225},
        [16]={name="Azshara",min=205,full=300},
        [17]={name="The Barrens",min=1,full=75},
        [28]={name="Western Plaguelands",min=205,full=300},
        [33]={name="Stranglethorn Vale",min=130,full=225},
        [36]={name="Alterac Mountains",min=130,full=225},
        [38]={name="Loch Modan",min=1,full=75},
        [40]={name="Westfall",min=1,full=75},
        [41]={name="Deadwind Pass",min=330,full=425},
        [44]={name="Redridge Mountains",min=55,full=150},
        [45]={name="Arathi Highlands",min=130,full=225},
        [46]={name="Burning Steppes",min=330,full=425},
        [47]={name="The Hinterlands",min=205,full=300},
        [85]={name="Tirisfal Glades",min=1,full=25},
        [130]={name="Silverpine Forest",min=1,full=75},
        [139]={name="Eastern Plaguelands",min=330,full=425},
        [141]={name="Teldrassil",min=1,full=25},
        [148]={name="Darkshore",min=1,full=75},
        [215]={name="Mulgore",min=1,full=25},
        [267]={name="Hillsbrad Foothills",min=55,full=150},
        [331]={name="Ashenvale",min=55,full=150},
        [357]={name="Feralas",min=205,full=300},
        [361]={name="Felwood",min=205,full=300},
        [400]={name="Thousand Needles",min=130,full=225},
        [405]={name="Desolace",min=130,full=225},
        [406]={name="Stonetalon Mountains",min=55,full=150},
        [440]={name="Tanaris",min=205,full=300},
        [490]={name="Un'Goro Crater",min=205,full=300},
        [493]={name="Moonglade",min=205,full=300},
        [618]={name="Winterspring",min=330,full=425},
        [718]={name="Wailing Caverns",min=1,full=75},
        [719]={name="Blackfathom Deeps",min=1,full=75},
        [796]={name="Scarlet Monastery",min=130,full=225},
        [1377]={name="Silithus",min=330,full=425},
        [1417]={name="Sunken Temple",min=205,full=300},
        [1477]={name="The Temple of Atal'Hakkar",min=205,full=300},
        [1497]={name="Undercity",min=1,full=75},
        [1519]={name="Stormwind City",min=1,full=75},
        [1537]={name="Ironforge",min=1,full=75},
        [1581]={name="The Deadmines",min=1,full=75},
        [1637]={name="Orgrimmar",min=1,full=75},
        [1638]={name="Thunder Bluff",min=1,full=75},
        [1657]={name="Darnassus",min=1,full=75},
        [1977]={name="Zul'Gurub",min=330,full=425},
        [2017]={name="Stratholme",min=330,full=425},
        [2057]={name="Scholomance",min=330,full=425},
        [2100]={name="Maraudon",min=205,full=300},
    },
    subzones={
        [297]={name="Jaguero Isle",min=205,full=300,parentAreaID=33},
        [1112]={name="Jademir Lake",min=330,full=425,parentAreaID=357},
        [1222]={name="Hetaera's Clutch",min=330,full=425,parentAreaID=16},
        [1227]={name="Bay of Storms",min=330,full=425,parentAreaID=16},
        [3140]={name="Scalebeard's Cave",min=330,full=425,parentAreaID=16},
    },
    observations={
        source="OneCast", author="rynmon", version="1.2.6",
        sourceURL="https://github.com/rynmon/OneCast",
        sourceRevision="7b5c1342ad56ce3cda41e5473277556495185884",
        license="MIT", licenseURL="https://www.curseforge.com/wow/addons/onecast/license",
        retrieved="2026-11-27", atlasDate="2026-11-25",
        sourceHashes={
            ["AtlasData.lua"]="bf0b11e4304bdf7762d43c028fe1810eeb3287c7712bad4fed2183bdca85d037",
            ["ZoneLevels.lua"]="fe8afe0a003bd21e7e4fdce63f18a5f6724b9eb6b8f1d6b5b677238e5ea35ba9",
            ["ZoneNames.lua"]="bad78d6a192ffc7df65662ffd681f3ff9675e772b52e3f93971f9ab3103ee1b5",
        },
        -- The report snapshots do not identify each sampled client build.
        -- 25-point skill bins cannot prove an exact no-getaway threshold.
        skillBasis="source-reported skill including gear/lure/food bonuses",
        exactThresholdKnown=false, verifiedForever=false,
        guide={source="Wowhead",sourceURL="https://www.wowhead.com/forever/guide/professions/fishing/overview-leveling",
            retrieved="2026-11-27",isReference=true,verifiedForever=false,
            -- Independent guide figures; neither constitutes a client test.
            -- Barrens conflicts with the newer player recommendation below.
            zones={[17]={min=1,full=75},[16593]={min=1,full=25}}},
        zones={
            [17]={name="The Barrens",recommended=100,reports=1,date="2026-11-25",
                sourceFile="AtlasData.lua",skillStep=25,locationsUnspecified=true,
                samples={
                    {skillMin=75,skillMax=99,caught=39,escaped=9},
                    {skillMin=100,skillMax=124,caught=11,escaped=0},
                }},
            [16593]={name="Zephras Isle",recommended=25,reports=3,date="2026-11-25",
                sourceFile="AtlasData.lua",skillStep=25,locationsUnspecified=true,
                samples={
                    {skillMin=0,skillMax=24,caught=70,escaped=9},
                    {skillMin=25,skillMax=49,caught=51,escaped=0},
                    {skillMin=50,skillMax=74,caught=35,escaped=0},
                    {skillMin=75,skillMax=99,caught=109,escaped=0},
                    {skillMin=100,skillMax=124,caught=55,escaped=0},
                    {skillMin=125,skillMax=149,caught=74,escaped=0},
                }},
            -- Only the named coast is supported by this report. The later
            -- zone-wide atlas totals do not preserve that location's identity.
            [16591]={name="Riverglades",recommended=225,reports=1,date="2026-11-10",
                sourceFile="ZoneLevels.lua",scopeAreaID=16728,scopeName="Eastwind Shore",skillStep=25,
                samples={
                    {skillMin=150,skillMax=174,escaped=3},
                    {skillMin=225,skillMax=249,caught=17,escaped=0},
                }},
            -- Kept as area evidence; no native map ID is invented for the city.
            -- These are the dated narrative report's counts, not the newer
            -- atlas's different counts. The two sources are not pooled.
            [16544]={name="City of Dalaran",recommended=225,reports=1,date="2026-11-17",
                sourceFile="ZoneLevels.lua",locationsUnspecified=true,skillStep=25,
                samples={
                    {skillMin=200,skillMax=224,attempts=19,escaped=3},
                    {skillMin=225,caught=42,escaped=0},
                }},
        },
    },
}
