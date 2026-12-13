-- WoW Forever 1.60.1. NPC IDs mark inns, TaxiNodes IDs mark flight points.
-- See ThirdParty/Notices/NOTICE-TravelServices.md for coordinates and faction data.
local _, PC = ...
PC.Data = PC.Data or {}
local A, H, N = "Alliance", "Horde", "Neutral"

PC.Data.TravelServices = {
    [1411] = { -- Durotar
        {npcID=6928, faction=H, x=0.5151, y=0.4164, areaID=362, name="Razor Hill"},
    },
    [1412] = { -- Mulgore
        {npcID=6747, faction=H, x=0.4593, y=0.6416, areaID=222, name="Bloodhoof Village"},
    },
    [1413] = { -- The Barrens
        {npcID=3934, faction=H, x=0.5199, y=0.2989, areaID=380, name="The Crossroads"},
        {npcID=6791, faction=N, x=0.6205, y=0.3941, areaID=392, name="Ratchet"},
        {npcID=7714, faction=H, x=0.4558, y=0.5904, areaID=378, name="Camp Taurajo"},
        {nodeID=25, faction=H, x=0.51503, y=0.30406, areaID=380, name="The Crossroads"},
        {nodeID=77, faction=H, x=0.44463, y=0.59103, areaID=378, name="Camp Taurajo"},
        {nodeID=80, faction=N, x=0.63118, y=0.37108, areaID=392, name="Ratchet"},
    },
    [1416] = { -- Alterac Mountains
        {npcID=28687, faction=A, x=0.182, y=0.666, name="Amisi Azuregaze"},
        {npcID=32413, faction=A, x=0.121, y=0.664, name="Isirami Fairwind"},
    },
    [1417] = { -- Arathi Highlands
        {npcID=9501, faction=H, x=0.7384, y=0.3246, areaID=321, name="Hammerfall"},
        {nodeID=16, faction=A, x=0.4579, y=0.46133, areaID=320, name="Refuge Pointe"},
        {nodeID=17, faction=H, x=0.73062, y=0.32623, areaID=321, name="Hammerfall"},
    },
    [1418] = { -- Badlands
        {npcID=9356, faction=H, x=0.0282, y=0.4586, areaID=340, name="Kargath"},
        {nodeID=21, faction=H, x=0.04056, y=0.44889, areaID=340, name="Kargath"},
    },
    [1419] = { -- Blasted Lands
        {nodeID=45, faction=A, x=0.65495, y=0.24429, areaID=1438, name="Nethergarde Keep"},
    },
    [1420] = { -- Tirisfal Glades
        {npcID=5688, faction=H, x=0.6171, y=0.5205, areaID=159, name="Brill"},
    },
    [1421] = { -- Silverpine Forest
        {npcID=6739, faction=H, x=0.4318, y=0.4128, areaID=228, name="The Sepulcher"},
        {nodeID=10, faction=H, x=0.45557, y=0.42422, areaID=228, name="The Sepulcher"},
    },
    [1422] = { -- Western Plaguelands
        {nodeID=66, faction=A, x=0.42948, y=0.84954, areaID=3197, name="Chillwind Camp"},
    },
    [1423] = { -- Eastern Plaguelands
        {npcID=16256, faction=N, x=0.718, y=0.4852, areaID=2268, name="Light's Hope Chapel"},
        {nodeID=67, faction=A, x=0.71699, y=0.49555, areaID=2268, name="Light's Hope Chapel"},
        {nodeID=68, faction=H, x=0.70446, y=0.4759, areaID=2268, name="Light's Hope Chapel"},
    },
    [1424] = { -- Hillsbrad Foothills
        {npcID=2352, faction=A, x=0.5117, y=0.5893, areaID=271, name="Southshore"},
        {npcID=2388, faction=H, x=0.6278, y=0.1903, areaID=272, name="Tarren Mill"},
        {nodeID=13, faction=H, x=0.60206, y=0.18753, areaID=272, name="Tarren Mill"},
        {nodeID=14, faction=A, x=0.49442, y=0.52101, areaID=271, name="Southshore"},
    },
    [1425] = { -- The Hinterlands
        {npcID=7744, faction=A, x=0.1415, y=0.4157, areaID=348, name="Aerie Peak"},
        {npcID=14731, faction=H, x=0.7814, y=0.8138, areaID=3317, name="Revantusk Village"},
        {nodeID=43, faction=A, x=0.11111, y=0.46088, areaID=348, name="Aerie Peak"},
        {nodeID=76, faction=H, x=0.81701, y=0.81893, areaID=3317, name="Revantusk Village"},
    },
    [1426] = { -- Dun Morogh
        {npcID=1247, faction=A, x=0.4738, y=0.5252, areaID=131, name="Kharanos"},
    },
    [1427] = { -- Searing Gorge
        {nodeID=74, faction=A, x=0.37887, y=0.30426, areaID=1446, name="Thorium Point"},
        {nodeID=75, faction=H, x=0.3483, y=0.30584, areaID=1446, name="Thorium Point"},
    },
    [1428] = { -- Burning Steppes
        {nodeID=70, faction=H, x=0.65577, y=0.24219, areaID=251, name="Flame Crest"},
        {nodeID=71, faction=A, x=0.84382, y=0.68304, areaID=2418, name="Morgan's Vigil"},
    },
    [1429] = { -- Elwynn Forest
        {npcID=295, faction=A, x=0.4377, y=0.658, areaID=87, name="Goldshire"},
    },
    [1431] = { -- Duskwood
        {npcID=6790, faction=A, x=0.7387, y=0.4441, areaID=42, name="Darkshire"},
        {nodeID=12, faction=A, x=0.77592, y=0.44377, areaID=42, name="Darkshire"},
    },
    [1432] = { -- Loch Modan
        {npcID=6734, faction=A, x=0.3553, y=0.484, areaID=144, name="Thelsamar"},
        {nodeID=8, faction=A, x=0.33943, y=0.50795, areaID=144, name="Thelsamar"},
    },
    [1433] = { -- Redridge Mountains
        {npcID=6727, faction=A, x=0.2192, y=0.4482, areaID=69, name="Lakeshire"},
        {nodeID=5, faction=A, x=0.25343, y=0.58988, areaID=69, name="Lakeshire"},
    },
    [1434] = { -- Stranglethorn Vale
        {npcID=5814, faction=H, x=0.3149, y=0.2975, areaID=117, name="Grom'gol Base Camp"},
        {npcID=6807, faction=N, x=0.2704, y=0.7731, areaID=35, name="Booty Bay"},
        {nodeID=18, faction=H, x=0.26816, y=0.76996, areaID=35, name="Booty Bay"},
        {nodeID=19, faction=A, x=0.27529, y=0.77672, areaID=35, name="Booty Bay"},
        {nodeID=20, faction=H, x=0.3251, y=0.29276, areaID=117, name="Grom'gol Base Camp"},
    },
    [1435] = { -- Swamp of Sorrows
        {npcID=6930, faction=H, x=0.4516, y=0.5666, areaID=75, name="Stonard"},
        {nodeID=56, faction=H, x=0.46053, y=0.54679, areaID=75, name="Stonard"},
    },
    [1436] = { -- Westfall
        {npcID=8931, faction=A, x=0.5286, y=0.5371, areaID=108, name="Sentinel Hill"},
        {nodeID=4, faction=A, x=0.56571, y=0.52667, areaID=108, name="Sentinel Hill"},
    },
    [1437] = { -- Wetlands
        {npcID=1464, faction=A, x=0.107, y=0.6095, areaID=150, name="Menethil Harbor"},
        {npcID=265348, faction=A, x=0.53, y=0.802, areaID=17738, name="The Drunken Dwarf"},
        {nodeID=7, faction=A, x=0.0952, y=0.59659, areaID=150, name="Menethil Harbor"},
    },
    [1438] = { -- Teldrassil
        {npcID=6736, faction=A, x=0.5562, y=0.5979, areaID=186, name="Dolanaar"},
        {nodeID=27, faction=A, x=0.584, y=0.93927, areaID=702, name="Rut'theran Village"},
    },
    [1439] = { -- Darkshore
        {npcID=6737, faction=A, x=0.3704, y=0.4413, areaID=442, name="Auberdine"},
        {nodeID=26, faction=A, x=0.36397, y=0.45617, areaID=442, name="Auberdine"},
    },
    [1440] = { -- Ashenvale
        {npcID=6738, faction=A, x=0.3699, y=0.4922, areaID=415, name="Astranaar"},
        {npcID=12196, faction=H, x=0.7399, y=0.6065, areaID=431, name="Splintertree Post"},
        {nodeID=28, faction=A, x=0.34495, y=0.48015, areaID=415, name="Astranaar"},
        {nodeID=58, faction=H, x=0.12191, y=0.33774, areaID=2897, name="Zoram'gar Outpost"},
        {nodeID=61, faction=H, x=0.73258, y=0.61672, areaID=431, name="Splintertree Post"},
    },
    [1441] = { -- Thousand Needles
        {npcID=11116, faction=H, x=0.4607, y=0.5152, areaID=484, name="Freewind Post"},
        {nodeID=30, faction=H, x=0.45022, y=0.49126, areaID=484, name="Freewind Post"},
    },
    [1442] = { -- Stonetalon Mountains
        {npcID=7731, faction=H, x=0.4747, y=0.6213, areaID=460, name="Sun Rock Retreat"},
        {npcID=16458, faction=A, x=0.3579, y=0.0574, areaID=467, name="Stonetalon Peak"},
        {nodeID=29, faction=H, x=0.45164, y=0.59888, areaID=460, name="Sun Rock Retreat"},
        {nodeID=33, faction=A, x=0.36536, y=0.07233, areaID=467, name="Stonetalon Peak"},
    },
    [1443] = { -- Desolace
        {npcID=11103, faction=A, x=0.6627, y=0.0655, areaID=608, name="Nijel's Point"},
        {npcID=11106, faction=H, x=0.2409, y=0.6821, areaID=2408, name="Shadowprey Village"},
        {nodeID=37, faction=A, x=0.64671, y=0.10435, areaID=608, name="Nijel's Point"},
        {nodeID=38, faction=H, x=0.21563, y=0.74042, areaID=2408, name="Shadowprey Village"},
    },
    [1444] = { -- Feralas
        {npcID=7736, faction=A, x=0.3097, y=0.4349, areaID=1116, name="Feathermoon Stronghold"},
        {npcID=7737, faction=H, x=0.748, y=0.4518, areaID=1099, name="Camp Mojache"},
        {nodeID=31, faction=A, x=0.89461, y=0.45868, areaID=489, name="Thalanaar"},
        {nodeID=41, faction=A, x=0.30259, y=0.43319, areaID=1116, name="Feathermoon Stronghold"},
        {nodeID=42, faction=H, x=0.7543, y=0.44314, areaID=1099, name="Camp Mojache"},
    },
    [1445] = { -- Dustwallow Marsh
        {npcID=6272, faction=A, x=0.6659, y=0.4522, areaID=513, name="Theramore Isle"},
        {nodeID=32, faction=A, x=0.67459, y=0.51201, areaID=513, name="Theramore Isle"},
        {nodeID=55, faction=H, x=0.35565, y=0.3183, areaID=496, name="Brackenwall Village"},
    },
    [1446] = { -- Tanaris
        {npcID=7733, faction=N, x=0.5251, y=0.2791, areaID=976, name="Gadgetzan"},
        {nodeID=39, faction=A, x=0.50954, y=0.29325, areaID=976, name="Gadgetzan"},
        {nodeID=40, faction=H, x=0.51618, y=0.25519, areaID=976, name="Gadgetzan"},
    },
    [1447] = { -- Azshara
        {npcID=3621, faction=H, x=0.219, y=0.521, areaID=1237, name="Valormok"},
        {npcID=240482, faction=A, x=0.126, y=0.774, areaID=3137, name="Talrendis Point"},
        {nodeID=44, faction=H, x=0.21955, y=0.4969, areaID=1237, name="Valormok"},
        {nodeID=64, faction=A, x=0.11903, y=0.77477, areaID=3137, name="Talrendis Point"},
    },
    [1448] = { -- Felwood
        {nodeID=48, faction=H, x=0.34415, y=0.53868, areaID=1997, name="Bloodvenom Post"},
        {nodeID=65, faction=A, x=0.62457, y=0.24194, areaID=1998, name="Talonbranch Glade"},
    },
    [1449] = { -- Un'Goro Crater
        {nodeID=79, faction=N, x=0.45298, y=0.05966, areaID=541, name="Marshal's Refuge"},
    },
    [1450] = { -- Moonglade
        {nodeID=49, faction=A, x=0.47912, y=0.6711, areaID=493, name="Moonglade"},
        {nodeID=62, faction=A, x=0.44284, y=0.45341, areaID=2361, name="Nighthaven", class="DRUID"},
        {nodeID=63, faction=H, x=0.44311, y=0.45723, areaID=2361, name="Nighthaven", class="DRUID"},
        {nodeID=69, faction=H, x=0.3215, y=0.66335, areaID=493, name="Moonglade"},
    },
    [1451] = { -- Silithus
        {npcID=15174, faction=N, x=0.5189, y=0.3916, areaID=3425, name="Cenarion Hold"},
        {nodeID=72, faction=H, x=0.48826, y=0.36724, areaID=3425, name="Cenarion Hold"},
        {nodeID=73, faction=A, x=0.50683, y=0.3459, areaID=3425, name="Cenarion Hold"},
    },
    [1452] = { -- Winterspring
        {npcID=11118, faction=N, x=0.6136, y=0.3883, areaID=2255, name="Everlook"},
        {nodeID=52, faction=A, x=0.62335, y=0.36636, areaID=2255, name="Everlook"},
        {nodeID=53, faction=H, x=0.60485, y=0.36344, areaID=2255, name="Everlook"},
    },
    [1453] = { -- Stormwind City
        {npcID=6740, faction=A, x=0.6039, y=0.7528, areaID=1519, name="Stormwind City"},
        {nodeID=2, faction=A, x=0.71614, y=0.72253, areaID=1519, name="Stormwind City"},
    },
    [1454] = { -- Orgrimmar
        {npcID=6929, faction=H, x=0.541, y=0.6841, areaID=1637, name="Orgrimmar"},
        {nodeID=23, faction=H, x=0.45281, y=0.63746, areaID=1637, name="Orgrimmar"},
    },
    [1455] = { -- Ironforge
        {npcID=5111, faction=A, x=0.1815, y=0.5145, areaID=1537, name="Ironforge"},
        {nodeID=6, faction=A, x=0.55886, y=0.47865, areaID=1537, name="Ironforge"},
    },
    [1456] = { -- Thunder Bluff
        {npcID=6746, faction=H, x=0.4581, y=0.6471, areaID=1638, name="Thunder Bluff"},
        {nodeID=22, faction=H, x=0.46655, y=0.49898, areaID=1638, name="Thunder Bluff"},
    },
    [1457] = { -- Darnassus
        {npcID=6735, faction=A, x=0.6742, y=0.1565, areaID=1657, name="Darnassus"},
    },
    [1458] = { -- Undercity
        {npcID=6741, faction=H, x=0.6774, y=0.3789, areaID=1497, name="Undercity"},
        {nodeID=11, faction=H, x=0.63085, y=0.48324, areaID=1497, name="Undercity"},
    },
    [2482] = { -- Mount Hyjal
        {npcID=243815, faction=N, x=0.709, y=0.515, name="Sebelia"},
        {npcID=244512, faction=H, x=0.129, y=0.529, name="Ortak Lomgok"},
        {npcID=258380, faction=A, x=0.157, y=0.505, name="Caitir Flinthew"},
        {nodeID=559, faction=N, x=0.68639, y=0.44111, areaID=16849, name="Summit of Eternity"},
        {nodeID=3242, faction=N, x=0.55096, y=0.82548, areaID=16853, name="Tainted Foothills"},
    },
    [2521] = { -- Zephras Isle
        {npcID=254089, faction=N, x=0.43, y=0.432, areaID=16624, name="Shen'dar Village"},
        {npcID=255940, faction=N, x=0.622, y=0.726, areaID=16638, name="Valanaar"},
    },
    [2548] = { -- Riverglades
        {npcID=255894, faction=N, x=0.788, y=0.54, areaID=16727, name="Powderfuse Port"},
        {npcID=256675, faction=H, x=0.58, y=0.451, areaID=16743, name="Rog'mar"},
        {npcID=257595, faction=A, x=0.646, y=0.842, areaID=16724, name="Farholde Keep"},
        {nodeID=3203, faction=H, x=0.59614, y=0.45064, areaID=16743, name="Rog'mar"},
        {nodeID=3276, faction=A, x=0.60594, y=0.8157, areaID=16724, name="Farholde Keep"},
    },
    [2652] = { -- Shen'dralas
        {npcID=252691, faction=N, x=0.424, y=0.697, name="Adarien"},
    },
}

PC.Data.TravelZonesByContinent = {
    [1414] = {1411, 1412, 1413, 1438, 1439, 1440, 1441, 1442, 1443, 1444, 1445, 1446, 1447, 1448, 1449, 1450, 1451, 1452, 1454, 1456, 1457, 2482, 2652},
    [1415] = {1416, 1417, 1418, 1419, 1420, 1421, 1422, 1423, 1424, 1425, 1426, 1427, 1428, 1429, 1430, 1431, 1432, 1433, 1434, 1435, 1436, 1437, 1453, 1455, 1458, 2548},
}
