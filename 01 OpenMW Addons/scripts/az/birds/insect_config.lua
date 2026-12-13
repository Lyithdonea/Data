-- Close-range insects. Distances and heights are in world units; time is the game hour.
-- Edit this file in the installed engine folder. Both editions ship the same defaults.
return {
    enabled = true,
    debug = false,
    maxPerCell = 10,            -- spawn budget for one visit; killed insects do not refill it
    spawnRadius = 1750,         -- player-to-anchor horizontal distance
    minPlayerDistance = 600,   -- keep both the anchor and the actual birth out of arm\'s reach
    cameraSpawnMargin = 120,   -- extra depth behind the view before an insect can appear
    maxPlayerHeightDifference = 700,
    firstDelay = 0.3, spawnInterval = 0.75, anchorRefresh = 8,
    minLightRadius = 48,
    mixedVarietyChance = 0.08,  -- later insects at the same anchor usually match the first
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
        radius = {30,135}, height = {65,155}, clearance = 35,
        scale = {0.86,1.14}, targetSeconds = {0.45,1.3}, speed = {40,112}, turnRate = 8,
        yawOffset = 0,
    },
    moth = {
        key = "moth", enabled = true, maxPerCell = 5, maxPerAnchor = 3,
        hours = {{20,6}}, -- wraps over midnight
        records = {"az_amb_moth01","az_amb_moth02","az_amb_moth03",
            "az_amb_moth04","az_amb_moth05","az_amb_moth06"},
        radius = {42,115}, height = {18,90}, clearance = 35,
        scale = {0.85,1.12}, targetSeconds = {0.65,2.1}, speed = {55,145}, turnRate = 9,
        yawOffset = 0,
    },
}
