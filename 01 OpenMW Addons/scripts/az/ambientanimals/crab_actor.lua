-- Native AI travel supplies the walking blend, collision and leg timing.
local self=require("openmw.self")
local types=require("openmw.types")
local I=require("openmw.interfaces")
local nearby=require("openmw.nearby")
local util=require("openmw.util")
local lift=util.vector3(0,0,13)
local collision=nearby.COLLISION_TYPE.World+nearby.COLLISION_TYPE.HeightMap
local function stop()
    if not types.Actor.isDead(self) then I.AI.removePackages("Travel") end
end
local function travel(dest)
    if types.Actor.isDead(self) or not types.Actor.canMove(self) then return end
    local p=self.position
    if nearby.castRay(p+lift,dest+lift,{collisionType=collision}).hit then stop();return end
    I.AI.startPackage{type="Travel",destPosition=dest,cancelOther=true}
end
return {eventHandlers={AZNipperWalk=travel,AZNipperStop=stop}}
