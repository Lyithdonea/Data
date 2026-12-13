-- Keep the ESP's ordinary wander choices airborne. Only a stationary
-- regular bird with solid, dry support may play one of the landings.
local active = {}
local function activated(e)
    local ref = e.reference
    local id = ref and ref.object and ref.object.id
    id = id and id:lower()
    if id == "az_crea_tukan" or id == "az_crea_parrot" then
        active[ref] = {handle=tes3.makeSafeObjectHandle(ref), still=0, delay=4+math.random()*5,
                       fallSpeed=0}
    end
end
local function deactivated(e)
    if e.reference then active[e.reference] = nil end
end

local samples = {{0,0}, {9,0}, {-9,0}, {0,9}, {0,-9}}
local function supported(ref)
    local p, scale, water = ref.position, ref.scale or 1, ref.cell.waterLevel
    for _,offset in ipairs(samples) do
        local hit = tes3.rayTest{
            position = {p.x+offset[1]*scale, p.y+offset[2]*scale, p.z+8},
            direction = {0,0,-1}, maxDistance = 12,
            ignore = {ref}, returnNormal = true,
        }
        if not hit or not hit.normal or hit.normal.z < 0.96 then return false end
        if hit.reference and hit.reference.mobile then return false end
        local z = hit.intersection.z
        if z > p.z+1 or z < p.z-3 or (water and z <= water) then return false end
    end
    return true
end

local groups = tes3.animationGroup
local function update(ref, state, dt)
    local actor = ref.mobile
    if not actor or not ref.cell or not ref.sceneNode or not ref.animationData then
        state.still, state.playing = 0, nil
        return
    end
    local p = ref.position
    local moved = not state.x or (p.x-state.x)^2+(p.y-state.y)^2+(p.z-state.z)^2 > 0.36
    if moved then state.x, state.y, state.z, state.still = p.x, p.y, p.z, 0 end
    state.delay = math.max(0, state.delay - dt)
    local group = ref.animationData.currentAnimGroups[tes3.animationBodySection.lower + 1]
    local busy = actor.inCombat or actor.isSwimming or actor.isAttackingOrCasting
        or actor.isHitStunned or actor.isParalyzed
    if actor.isDead or actor.isKnockedDown or actor.isKnockedOut then
        state.playing, state.still = nil, 0
        return
    end
    if state.playing then
        if group ~= state.playing then
            state.playing = nil
        elseif moved or busy or not supported(ref) then
            tes3.playAnimation{ reference=ref, group=groups.idle }
            state.playing = nil
        end
        return
    end
    if moved or busy or not actor.activeAI or group ~= groups.idle then
        state.still = 0
        return
    end
    state.still = state.still + dt
    if state.still < 1.2 or state.delay > 0 or not supported(ref) then return end
    state.playing = math.random(2) == 1 and groups.idle5 or groups.idle6
    tes3.playAnimation{ reference=ref, group=state.playing, loopCount=0 }
    state.still, state.delay = 0, 18 + math.random()*18
end

local function fallIfDown(ref,state,dt)
    local actor=ref.mobile
    if not actor or actor.isDead or not ref.cell or not ref.sceneNode
        or not (actor.isKnockedOut or actor.isKnockedDown) then
        state.fallSpeed=0
        return false
    end
    local p=ref.position
    local hit=tes3.rayTest{position={p.x,p.y,p.z+2}, direction={0,0,-1},
                          maxDistance=8194, ignore={ref}, returnNormal=true}
    if hit and hit.normal and hit.normal.z>0.35
        and not (hit.reference and hit.reference.mobile) then
        local floor=math.max(hit.intersection.z,ref.cell.waterLevel or -math.huge)+0.65
        if p.z>floor+0.20 then
            dt=math.min(dt,0.05)
            state.fallSpeed=math.min(3000,state.fallSpeed+2200*dt)
            ref.position=tes3vector3.new(p.x,p.y,math.max(floor,p.z-state.fallSpeed*dt))
            ref:updateSceneGraph()
        else state.fallSpeed=0 end
    else state.fallSpeed=0 end
    state.still,state.playing=0,nil
    return true
end

local elapsed = 0
local function simulate(e)
    elapsed = elapsed + e.delta
    local poll=elapsed>=0.3
    for ref,state in pairs(active) do
        if not state.handle:valid() then active[ref]=nil
        elseif not fallIfDown(ref,state,e.delta) and poll then update(ref,state,elapsed) end
    end
    if poll then elapsed=0 end
end

event.register(tes3.event.mobileActivated, activated)
event.register(tes3.event.mobileDeactivated, deactivated)
event.register(tes3.event.simulate, simulate)
