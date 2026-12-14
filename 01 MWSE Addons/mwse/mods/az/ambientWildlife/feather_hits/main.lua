local config = require("az.ambientWildlife.feather_hits.config")
local function onDamaged(e)
    if e.source ~= tes3.damageSource.attack or not e.damage or e.damage <= 0 then return end
    local ref = e.reference
    local id = ref and ref.object and ref.object.id
    local bird = id and config.birds[id:lower()]
    if not bird then return end
    local record = config.colors[bird.featherColor]
    local effect = record and tes3.getObject(record)
    if not effect then return end
    local p = ref.position
    local size = ref.scale or 1
    tes3.createVisualEffect({
        object = effect,
        position = tes3vector3.new(p.x, p.y, p.z+bird.height*size),
        scale = size,
        lifespan = 1.1,
    })
end
event.register(tes3.event.damaged, onDamaged)
