-- Regular creatures only; the ambient flock controller owns the ambient IDs.
local Actor = require("openmw.types").Actor
local util = require("openmw.util")
local path = "scripts/az/ambientWildlife/landing/land.lua"
local function regularBird(actor)
    return actor.recordId == "az_crea_tukan" or actor.recordId == "az_crea_parrot"
end
local function onActorActive(actor)
    if regularBird(actor) and not actor:hasScript(path) then
        actor:addScript(path)
    end
end

local function drop(data)
    local ref = data.ref
    if not ref or not ref:isValid() or not ref.enabled or not ref.cell
        or not regularBird(ref) or Actor.isDead(ref) then return end
    local p = ref.position
    -- Ignore a queued request if the actor moved on, died, or was displaced.
    if math.abs(p.x-data.x) > 0.5 or math.abs(p.y-data.y) > 0.5
        or math.abs(p.z-data.from) > 2 or data.z >= p.z or p.z-data.z > 190 then return end
    ref:teleport(ref.cell, util.vector3(p.x,p.y,data.z), {onGround=false})
end
return {
    engineHandlers = {onActorActive = onActorActive},
    eventHandlers = {AZParrotKnockFall = drop, AZTukanKnockFall = drop},
}
