local self = require("openmw.self")
local anim = require("openmw.animation")
local nearby = require("openmw.nearby")
local util = require("openmw.util")
local Actor = require("openmw.types").Actor
local I = require("openmw.interfaces")
local core = require("openmw.core")
local fallEvent = ({az_crea_parrot="AZParrotKnockFall", az_crea_tukan="AZTukanKnockFall"})[self.recordId]
local speed = 0

local ray = { collisionType = nearby.COLLISION_TYPE.HeightMap + nearby.COLLISION_TYPE.World }
local samples = {{0,0}, {9,0}, {-9,0}, {0,9}, {0,-9}}
local function supported()
    local cell, p, scale = self.cell, self.position, self.scale
    if not cell then return false end
    local water = cell.waterLevel
    for _,offset in ipairs(samples) do
        local at = p + util.vector3(offset[1]*scale, offset[2]*scale, 0)
        local hit = nearby.castRay(at + util.vector3(0,0,8), at - util.vector3(0,0,4), ray)
        if not hit.hit or not hit.hitNormal or hit.hitNormal.z < 0.96 then return false end
        local z = hit.hitPos.z
        if z > p.z + 1 or z < p.z - 3 or (water and z <= water) then return false end
    end
    return true
end

local interruptions = {"hit1","hit2","attack1","attack2","attack3","knockdown","knockout",
                       "walkforward","walkback","walkleft","walkright","runforward","runback",
                       "runleft","runright","turnleft","turnright","idle2","idle3","idle4"}
local function resting()
    if not Actor.canMove(self) or Actor.isSwimming(self) or I.AI.isFleeing() then return false end
    local package = I.AI.getActivePackage()
    if package and package.type ~= "Wander" then return false end
    for _,group in ipairs(interruptions) do
        if anim.isPlaying(self, group) then return false end
    end
    return true
end

local elapsed, still, delay = 0, 0, 4 + math.random()*5
local anchor, playing
local function update(dt)
    -- OpenMW's flying flag remains true during living knockout/knockdown.
    -- Keep the native animation running and supply only the missing gravity.
    if fallEvent and anim.hasAnimation(self) and not Actor.isDead(self) and self.cell
        and (anim.isPlaying(self,"knockout") or anim.isPlaying(self,"knockdown")) then
        local p = self.position
        local hit = nearby.castRay(p+util.vector3(0,0,2), p-util.vector3(0,0,8192), ray)
        if hit.hit and hit.hitNormal and hit.hitNormal.z > 0.35 then
            local floor = math.max(hit.hitPos.z,self.cell.waterLevel or -math.huge)+0.65
            if p.z > floor + 0.20 then
                dt = math.min(dt,0.05)
                speed = math.min(3000,speed+2200*dt)
                local nextZ = math.max(floor,p.z-speed*dt)
                core.sendGlobalEvent(fallEvent,{ref=self,from=p.z,x=p.x,y=p.y,z=nextZ})
            else speed = 0 end
        else speed = 0 end
        anchor, playing, still = nil, nil, 0
        return
    end
    speed=0
    elapsed = elapsed + dt
    if elapsed < 0.3 then return end
    dt, elapsed = elapsed, 0
    delay = math.max(0, delay - dt)
    if not anim.hasAnimation(self) then
        anchor, playing, still = nil, nil, 0
        return
    end
    local p = self.position
    local moved = not anchor or (p-anchor):length() > 0.6
    if moved then anchor, still = p, 0 end
    if playing then
        if not anim.isPlaying(self, playing) then
            playing = nil
        elseif moved or not resting() or not supported() then
            anim.cancel(self, playing)
            playing = nil
        end
        return
    end
    if moved or not anim.isPlaying(self, "idle") or not resting() then
        still = 0
        return
    end
    still = still + dt
    if still < 1.2 or delay > 0 or not supported() then return end
    -- Above the default hover, below movement, hit, knockdown and death.
    -- Do not lock the AI or clear another script's animation queue.
    playing = math.random(2) == 1 and "idle5" or "idle6"
    if not anim.hasGroup(self, playing) then playing = nil return end
    I.AnimationController.playBlendedAnimation(playing, {
        priority=anim.PRIORITY.WeaponLowerBody, loops=0, autoDisable=true,
    })
    still, delay = 0, 18 + math.random()*18
end

return { engineHandlers = { onUpdate = update } }
