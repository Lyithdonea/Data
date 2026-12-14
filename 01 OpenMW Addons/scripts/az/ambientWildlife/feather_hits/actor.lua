local self = require("openmw.self")
local core = require("openmw.core")
local util = require("openmw.util")
local combat = require("openmw.interfaces").Combat
local config = require("scripts.az.ambientWildlife.feather_hits.config")
local bird = config.birds[self.recordId:lower()]

if combat and bird and config.colors[bird.featherColor] then
    combat.addOnHitHandler(function(hit)
        if not hit.successful or not hit.damage or (hit.damage.health or 0) <= 0 then return end
        local s = combat.ATTACK_SOURCE_TYPES
        if hit.sourceType ~= s.Melee and hit.sourceType ~= s.Ranged then return end
        core.sendGlobalEvent("AZ_BirdFeatherHit", {
            actor = self.object,
            position = hit.hitPos or self.position + util.vector3(0,0,bird.height*self.scale),
        })
        -- No return value: the game's normal damage and blood handlers still run.
    end)
end
