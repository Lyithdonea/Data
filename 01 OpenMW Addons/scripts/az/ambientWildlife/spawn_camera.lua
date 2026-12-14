-- Send the actual view, including third person and camera offsets. Skip sending unchanged views.
local camera=require("openmw.camera")
local core=require("openmw.core")
local self=require("openmw.self")
local util=require("openmw.util")
local config=require("scripts.az.ambientWildlife.config")
local insectConfig=require("scripts.az.ambientWildlife.insect_config")
local scope=require("scripts.az.ambientWildlife.flight").spawnScope(config)
local center=util.vector2(0.5,0.5)
local lastTime,lastPos,lastDir,lastVisit
local function onFrame()
    local cell=self.cell
    if not (config.enabled or insectConfig.enabled) or not cell or not cell.isExterior
        or not scope(cell.region,cell.gridX,cell.gridY) then
        lastVisit=nil
        return
    end
    local now=core.getRealTime()
    local pos=camera.getPosition()
    local dir=camera.viewportToWorldVector(center)
    local n=math.sqrt(dir.x*dir.x+dir.y*dir.y+dir.z*dir.z)
    if n<0.001 then return end
    dir=util.vector3(dir.x/n,dir.y/n,dir.z/n)
    local visit=cell.id
    if lastVisit==visit and now-lastTime<0.18 then
        local dot=dir.x*lastDir.x+dir.y*lastDir.y+dir.z*lastDir.z
        local d=pos-lastPos
        if dot>0.998 and d.x*d.x+d.y*d.y+d.z*d.z<1600 then return end
    end
    lastTime,lastPos,lastDir,lastVisit=now,pos,dir,visit
    core.sendGlobalEvent("AZ_AmbientBirdCamera",{actor=self.object,visit=visit,position=pos,forward=dir})
end
return {engineHandlers={onFrame=onFrame}}
