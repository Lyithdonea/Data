-- Close-range insects and Fairywings. Distances and heights are in world units; time is the game hour.
-- Edit this file in the installed engine folder. Both editions ship the same defaults.
return {
    enabled = true,
    debug = false,
    maxPerCell = 10,            -- insect budget per visit; Fairywings have their own cap
    spawnRadius = 1750,         -- player-to-anchor horizontal distance
    minPlayerDistance = 600,   -- keep both the anchor and the actual birth out of arm\'s reach
    cameraSpawnMargin = 120,   -- extra depth behind the view before an insect can appear
    maxPlayerHeightDifference = 700,
    firstDelay = 0.3, spawnInterval = 0.75, anchorRefresh = 8,
    minLightRadius = 48,
    mixedVarietyChance = 0.08,  -- later insects at the same anchor usually match the first
    groupRadius = 320,          -- nearby flowers/lights share a group budget
    groupSizeWeights = {65, 24, 8, 2.5, 0.5}, -- relative weights for groups of 1 through 5
    flowerChance = 0.86,       -- when flowers and bushes are both available nearby
    flowerPatterns = {
        "^az_flora_ti_flower_", "^az_flora_flower_", "^az_flora_tallflower",
        "^az_flora_vine_flowering_", "^az_f_gingerplant", "^az_f_hibiscus",
        "^az_f_rose", "^az_f_stargazerlily", "^az_f_lily0", "^flora_stoneflower_",
        "^az_flora_plant_parviflora_",
    },
    bushPatterns = {
        "^az_flora_bush", "^flora_bush_", "^flora_bm_shrub_",
        "^t_sky_flora_bushleaves", "^t_cyr_florastr_bush_",
    },
    -- Skip broad atmosphere fill lights. Enabled positive lights still work without a visible mesh.
    excludeLightPatterns = {"^az_light@_ti_swampfloor_", "^az_light@_floweringvine_"},
    butterfly = {
        key = "butterfly", enabled = true, maxPerCell = 6, maxPerAnchor = 2,
        hours = {{6,20}},
        records = {"az_amb_butterfly01","az_amb_butterfly02","az_amb_butterfly03",
            "az_amb_butterfly04","az_amb_butterfly05","az_amb_butterfly06"},
        radius = {60,270}, height = {65,155}, clearance = 35,
        scale = {0.86,1.14}, targetSeconds = {0.9,2.6}, speed = {40,112}, turnRate = 8,
        yawOffset = 0,
    },
    -- The CREA owns the 0.5 scale. Keep the reference scale at 1.
    fairywing = {
        key = "fairywing", enabled = true, maxPerCell = 4, maxPerAnchor = 2,
        hours = {{6,19.5}},
        records = {"az_amb_kolibri01","az_amb_kolibri02","az_amb_kolibri03"},
        radius = {65,260}, height = {95,210}, clearance = 65,
        scale = {1,1}, hoverSeconds = {2.4,4.6}, dartSeconds = {0.22,0.50},
        dartDistance = {55,235}, hoverBob = 1.5, turnRate = 18,
        yawOffset = 0, -- the animated mesh faces local +Y
    },
    moth = {
        key = "moth", enabled = true, maxPerCell = 5, maxPerAnchor = 3,
        hours = {{20,6}}, -- wraps over midnight
        records = {"az_amb_moth01","az_amb_moth02","az_amb_moth03",
            "az_amb_moth04","az_amb_moth05","az_amb_moth06"},
        radius = {84,230}, height = {18,90}, clearance = 35,
        scale = {0.85,1.12}, targetSeconds = {0.65,2.1}, speed = {55,145}, turnRate = 9,
        yawOffset = 0,
    },
}
