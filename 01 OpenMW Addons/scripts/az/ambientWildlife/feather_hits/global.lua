local world = require("openmw.world")
local config = require("scripts.az.ambientWildlife.feather_hits.config")
local statics = require("openmw.types").Static.records
local scriptPath = "scripts/az/ambientWildlife/feather_hits/actor.lua"

local function onActorActive(actor)
    local bird = config.birds[actor.recordId:lower()]
    if bird and config.colors[bird.featherColor] and not actor:hasScript(scriptPath) then
        actor:addScript(scriptPath)
    end
end

local function puff(hit)
    if not hit.actor or not hit.actor:isValid() or not hit.position then return end
    local bird = config.birds[hit.actor.recordId:lower()]
    if not bird then return end
    local id = config.colors[bird.featherColor]
    local effect = id and statics[id]
    if not effect then return end
    world.vfx.spawn(effect.model, hit.position, {
        scale=hit.actor.scale, loop=false, useAmbientLight=false,
    })
end

return {
    engineHandlers={ onActorActive=onActorActive },
    eventHandlers={ AZ_BirdFeatherHit=puff },
}
