local prefix = "az.ambientWildlife."
local config = require(prefix.."config")
local motion = require(prefix.."flight")
local insectMotion = require(prefix.."insects")
local corpseMotion = require(prefix.."corpses")
local insectConfig = require(prefix.."insect_config")
local crabMotion=require("az.ambientWildlife.crabs")
local crabConfig=require("az.ambientWildlife.crab_config")
local crabSand=require("az.ambientWildlife.crab_sand")
local api = {}
local missing, reported = {}, {}
local active, playerCellX, playerCellY, frames = {},nil,nil,0
local simulationDelta
local treeCache={}
local corpses=corpseMotion.new(api)
local function isBird(id)
    return type(id)=="string" and id:lower():match("^az_amb_")~=nil
        and insectMotion.wingId(id)==nil and not crabMotion.is(id)
end
local function log(s) mwse.log("[Lyithdonea Birds] %s",s) end
api.log = log
local function warn(key,s)
    if not reported[key] then reported[key]=true; log(s) end
end
local scope=motion.spawnScope(config)
local function inScope(cell)
    local r=cell and not cell.isInterior and cell.region
    return r and scope(r.id,cell.gridX,cell.gridY)
end
local function key(x,y) return x..":"..y end
local function grid(x) return math.floor(x/8192) end
local function at(x,y) return active[key(grid(x),grid(y))] end
local function refresh()
    active={}
    for _,cell in pairs(tes3.getActiveCells()) do
        if not cell.isInterior then active[key(cell.gridX,cell.gridY)]=cell end
    end
end
function api.player(includeSubmerged,watchOutsideScope)
    local ref=tes3.player
    local cell=ref and ref.cell
    local scoped=inScope(cell)==true
    if not cell or cell.isInterior or (not scoped and not watchOutsideScope) then
        if cell and not cell.isInterior and not scoped then return nil end
        playerCellX,playerCellY=nil,nil
        treeCache={}
        return nil
    end
    local pos=ref.position
    if not includeSubmerged and pos.z<config.seaLevel-100 then return nil end
    frames=frames+1
    if cell.gridX~=playerCellX or cell.gridY~=playerCellY or frames>=30 then
        if cell.gridX~=playerCellX or cell.gridY~=playerCellY then treeCache={} end
        refresh()
        playerCellX,playerCellY,frames=cell.gridX,cell.gridY,0
    end
    return {x=pos.x,y=pos.y,z=pos.z,hour=tes3.getGlobal("gamehour")%24,space="tes3",
        visit=key(cell.gridX,cell.gridY),cell=cell,gx=cell.gridX,gy=cell.gridY,inScope=scoped}
end
local function rainy(weather)
    if not weather then return false end
    local name=weather.name and weather.name:lower()
    return name=="rain" or name=="thunderstorm" or weather.index==4 or weather.index==5
end
function api.spawnAllowed()
    local current=tes3.getCurrentWeather()
    local wc=tes3.worldController.weatherController
    -- Either side of a wet transition can still be visibly raining.
    return current~=nil and not rainy(current) and not rainy(wc and wc.nextWeather)
end
function api.inRegion(_,x,y) return inScope(at(x,y)) end
function api.lookAway(_,x,y,z,margin)
    local wc=tes3.worldController
    local view=wc and wc.worldCamera
    local data=view and view.cameraData
    local camera=data and data.camera
    local tx=camera and camera.worldTransform
    local cp=tx and tx.translation
    local f=camera and camera.worldDirection
    if not cp or not f then return nil end
    local dx,dy,dz=x-cp.x,y-cp.y,z-cp.z
    return dx*f.x+dy*f.y+dz*f.z < -margin-0.12*math.sqrt(dx*dx+dy*dy+dz*dz)
end
function api.validBird(h)
    return h and h:valid() and not h:getObject().disabled and not api.dead(h)
end
function api.canMove(_,x,y)
    return at(x,y)~=nil
end
function api.treesInCell(_,gx,gy)
    local id=key(gx,gy)
    local cell=active[id]
    if not inScope(cell) then return nil end
    if not treeCache[id] then
        local out={}
        for ref in cell:iterateReferences({tes3.objectType.static},false) do
            local base=ref.baseObject
            if base and not ref.disabled then
                local tree=motion.treeAnchor(config,base.id,ref.position,ref.scale)
                if tree then out[#out+1]=tree end
            end
        end
        treeCache[id]=out
    end
    return treeCache[id]
end
function api.height(x,y)
    local cell=at(x,y)
    if not cell then return nil end
    local data=tes3.dataHandler
    local z=data:getLandHeightAtPosition(tes3vector3.new(x,y,0))
    if z~=nil then return z end
    if not cell.landscape then return config.seaLevel-2048 end
    -- If the engine has not exposed the heightfield yet, don't invent sea or land.
    return nil
end
function api.ready(s)
    if missing[s.key]~=nil then return not missing[s.key] end
    for _,id in ipairs(s.records) do
        if not tes3.getObject(id) then
            missing[s.key]=true
            warn(id,"Missing "..id.."; enable AZ - Ambient Birds.esp after its masters.")
            return false
        end
    end
    missing[s.key]=false
    return true
end
function api.spawn(id,x,y,z,yaw,scale)
    local cell=at(x,y)
    if not cell then return nil end
    local ref
    local bird=isBird(id)
    local ok,err=pcall(function()
        ref=tes3.createReference{
            object=id, cell=cell, position=tes3vector3.new(x,y,z),
            orientation=tes3vector3.new(0,0,yaw), scale=scale, updateCollisionGroups=bird,
        }
        if ref then
            tes3.setSourceless(ref)
            local mobile=ref.mobile
            if mobile and not bird then mobile.movementCollision=false end
        end
    end)
    if not ok then
        if ref then ref:delete() end
        warn("spawn","Could not create bird: "..tostring(err))
        return nil
    end
    return ref and tes3.makeSafeObjectHandle(ref)
end
function api.dead(h)
    if not h or not h:valid() then return false end
    local ref=h:getObject()
    return ref.mobile and ref.mobile.isDead==true
end
function api.corpseKey(h)
    if h and h:valid() then return h:getObject() end
end
function api.releaseCorpse(h)
    if not h or not h:valid() then return end
    local ref=h:getObject()
    if ref.mobile then ref.mobile.movementCollision=true end
    -- Drop the scripted flight bank so the folded wing rests level.
    if corpseMotion.isKolibri(ref.baseObject.id) and ref.orientation.y~=0 then
        ref.orientation=tes3vector3.new(0,0,ref.orientation.z)
        ref:updateSceneGraph()
    end
    tes3.setSourceless(ref,false)
    corpses.track(h)
end
function api.corpseState(h)
    if not api.dead(h) then return nil end
    local ref=h:getObject()
    if ref.disabled or not ref.cell or ref.cell.isInterior then return nil end
    local p=ref.position
    local ground=tes3.dataHandler:getLandHeightAtPosition(tes3vector3.new(p.x,p.y,0))
    return corpseMotion.terrainState(ref.baseObject.id,p.z,ground)
end
function api.placeCorpse(h,z)
    if not api.dead(h) then return false end
    local ref=h:getObject()
    local p=ref.position
    ref.position=tes3vector3.new(p.x,p.y,z)
    ref:updateSceneGraph()
    return true
end
function api.remove(h)
    if not h or not h:valid() then return end
    local ref=h:getObject()
    if crabMotion.is(ref.baseObject and ref.baseObject.id) and api.dead(h) then
        tes3.setSourceless(ref,false)
    elseif isBird(ref.baseObject and ref.baseObject.id) and api.dead(h) then
        api.releaseCorpse(h)
    else
        ref:delete()
    end
end
function api.move(h,x,y,z,yaw,bank)
    if not h:valid() then return false end
    local ref=h:getObject()
    local bird=isBird(ref.baseObject and ref.baseObject.id)
    if ref.disabled or api.dead(h) or (not bird and ref.mobile and ref.mobile.inCombat) then return false end
    local dest=at(x,y)
    if not dest then return false end
    local pos=tes3vector3.new(x,y,z)
    local rot=tes3vector3.new(0,bank,yaw)
    local cell=ref.cell
    if not cell then return false end
    if cell.gridX~=dest.gridX or cell.gridY~=dest.gridY then
        if not tes3.positionCell{reference=ref,cell=dest,position=pos,orientation=rot} then
            warn("move","Bird cell transition failed; removed the reference.")
            return false
        end
        if ref.mobile and not bird then ref.mobile.movementCollision=false end
    else
        -- updateSceneGraph synchronizes manually assigned coordinates without re-placing the actor.
        ref.position=pos
        ref.orientation=rot
        ref:updateSceneGraph()
    end
    return true
end


local function addAnchor(out,seen,kind,id,v)
    if not kind then return end
    local key=string.format("%s:%s:%.1f:%.1f:%.1f",kind,id,v.x,v.y,v.z)
    if seen[key] then return end
    seen[key]=true
    out[#out+1]={kind=kind,key=key,x=v.x,y=v.y,z=v.z}
end
function api.insectAnchors(p,c,kind)
    local out,seen={},{}
    local ot=tes3.objectType
    for ref in p.cell:iterateReferences({ot.static,ot.activator,ot.container,ot.light},false) do
        local obj=ref.baseObject
        if obj and not ref.disabled then
            local info=obj.objectType==ot.light and obj or nil
            addAnchor(out,seen,kind(c,obj.id,info),obj.id,ref.position)
        end
    end
    return out
end

function api.matchesInsect(h,ref) return h:valid() and h:getObject()==ref end
function api.birthReady() return true end
function api.crabSpawn(p,x,y,z,yaw)
    local start=tes3vector3.new(x,y,z+52)
    local hit=tes3.rayTest{position=start,direction=tes3vector3.new(0,0,-1),maxDistance=64}
    if hit and hit.reference then return nil end
    local ref
    local ok,err=pcall(function()
        ref=tes3.createReference{object=crabMotion.id,cell=p.cell,
            position=tes3vector3.new(x,y,z+2),orientation=tes3vector3.new(0,0,yaw),
            scale=1,updateCollisionGroups=true}
        if ref then tes3.setSourceless(ref) end
    end)
    if not ok then
        if ref then ref:delete() end
        warn("crabSpawn","Could not create Nipper: "..tostring(err))
        return nil
    end
    return ref and tes3.makeSafeObjectHandle(ref)
end
function api.crabPosition(h)
    if h and h:valid() and not api.dead(h) then
        local ref=h:getObject()
        if not ref.disabled then return ref.position end
    end
end
function api.crabTravel(h,x,y,z)
    local at=api.crabPosition(h)
    if not at then return false end
    local ref=h:getObject()
    local dest=tes3vector3.new(x,y,z)
    local delta=dest-at
    if tes3.rayTest{position=at+tes3vector3.new(0,0,13), direction=delta:normalized(),
        maxDistance=delta:length(),ignore={ref,tes3.player}} then return false end
    tes3.setAITravel{reference=ref,destination=dest,reset=true}
    return true
end
function api.crabStop(h)
    if api.crabPosition(h) then tes3.setAIWander{reference=h:getObject(),range=0,duration=0,reset=true} end
end
function api.crabRestore(p,h,at)
    if api.crabPosition(h) then
        local ref=h:getObject()
        local dest=tes3vector3.new(at.x,at.y,at.z)
        if ref.cell~=p.cell then
            tes3.positionCell{reference=ref,cell=p.cell,position=dest,orientation=ref.orientation}
        else
            ref.position=dest
            ref:updateSceneGraph()
        end
    end
end
function api.crabKeepCorpse(h)
    if h and h:valid() then tes3.setSourceless(h:getObject(),false) end
end

local controller = motion.new(api,config)
local insects = insectMotion.new(api,insectConfig,config.seaLevel,motion.hourAllowed)
local nippers=crabMotion.new(api,crabConfig,crabSand,config.seaLevel)
event.register("activate",function(e)
    if e.activator~=tes3.player then return end
    local ref=e.target
    local base=ref and ref.baseObject
    if base and crabMotion.is(base.id) then
        local h=tes3.makeSafeObjectHandle(ref)
        if api.dead(h) then return end -- dead Nippers use normal corpse looting
        if ref.disabled or not nippers.contains(ref) then return false end
        local ok,result=pcall(function()
            ref:clone()
            if tes3.getItemCount{reference=ref,item=crabMotion.meat}<1 then return false end
            local before=tes3.getItemCount{reference=e.activator,item=crabMotion.meat}
            tes3.transferItem{from=ref,to=e.activator,item=crabMotion.meat,count=1,playSound=false}
            return tes3.getItemCount{reference=e.activator,item=crabMotion.meat}>before
        end)
        if ok and result then
            nippers.take(ref)
            ref:delete()
            pcall(tes3.playSound,{sound=crabMotion.pickup,reference=e.activator})
            local item=tes3.getObject(crabMotion.meat)
            tes3.messageBox(string.format("You harvested 1 %s.",item and item.name or "Crab Meat"))
        elseif not ok then warn("crabHarvest","Could not harvest Nipper: "..tostring(result))
        else tes3.messageBox("You failed to harvest anything of value.") end
        return false
    end
    if base and insectMotion.isFairywing(base.id) then
        if insectMotion.harvestBlocked(base.id,api.dead(tes3.makeSafeObjectHandle(ref))) then return false end
        return -- dead Fairywings use native corpse loot
    end
    local wing=base and insectMotion.wingId(base.id)
    if not wing then return end
    if ref.disabled or not insects.take(ref) then return false end
    local ok,received=pcall(function()
        ref:clone() -- ensure the native actor inventory, including leveled contents, is resolved
        local count=tes3.getItemCount{reference=ref,item=wing}
        if count<=0 then return 0 end
        return tes3.transferItem{from=ref,to=e.activator,item=wing,count=count,playSound=true}
    end)
    ref:delete()
    if not ok then
        warn("harvest","Could not harvest insect: "..tostring(received))
    elseif received and received>0 then
        local item=tes3.getObject(wing)
        tes3.messageBox(string.format("You harvested %s %s.",received,item and item.name or "wing"))
        return false
    end
    tes3.messageBox("You failed to harvest anything of value.")
    return false
end)
event.register("death",function(e)
    local ref=e.reference
    if ref and crabMotion.is(ref.baseObject and ref.baseObject.id) then
        api.crabKeepCorpse(tes3.makeSafeObjectHandle(ref))
        nippers.take(ref) -- leave this corpse to normal game persistence
    elseif ref and isBird(ref.baseObject and ref.baseObject.id) then
        -- The corpse must be saved as a normal game-created creature.
        api.releaseCorpse(tes3.makeSafeObjectHandle(ref))
    end
end)
event.register("loaded",function()
    -- Live ambient references are sourceless; dead birds remain in the save.
    corpses.reset()
    controller.reset(true)
    insects.reset(true)
    nippers.reset(true)
    active,playerCellX,playerCellY,frames={},nil,nil,0
    simulationDelta=nil
    treeCache={}
end)
event.register("simulate",function(e) simulationDelta=e.delta end)
event.register("simulated",function()
    local dt=simulationDelta
    simulationDelta=nil
    if dt then
        controller.update(dt)
        insects.update(dt)
        nippers.update(dt)
        corpses.update(dt)
    end
end)
