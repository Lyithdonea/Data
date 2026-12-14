local world = require("openmw.world")
local core = require("openmw.core")
local types = require("openmw.types")
local interfaces = require("openmw.interfaces")
local util = require("openmw.util")
local transform = util.transform
local config = require("scripts.az.ambientWildlife.config")
local motion = require("scripts.az.ambientWildlife.flight")
local insectMotion = require("scripts.az.ambientWildlife.insects")
local corpseMotion = require("scripts.az.ambientWildlife.corpses")
local insectConfig = require("scripts.az.ambientWildlife.insect_config")
local crabMotion=require("scripts.az.ambientWildlife.crabs")
local crabConfig=require("scripts.az.ambientWildlife.crab_config")
local crabSand=require("scripts.az.ambientWildlife.crab_sand")
local api, missing, reported = {}, {}, {}
local cameraView
local usedBirth=false
function api.birthReady() return config.openmwStagedSpawns==false or not usedBirth end
local function receiveView(view)
    if not view or view.actor~=world.players[1] or not view.position or not view.forward then return end
    cameraView={visit=view.visit, position=view.position, forward=view.forward, time=core.getRealTime()}
end
do
    local function viewReady(p)
        return cameraView and cameraView.visit==p.visit and core.getRealTime()-cameraView.time<0.55
    end
    function api.lookAway(p,x,y,z,margin)
        if not viewReady(p) then return nil end
        local cp,dir=cameraView.position,cameraView.forward
        local dx,dy,dz=x-cp.x,y-cp.y,z-cp.z
        -- A conservative rear wedge, independent of aspect ratio and FOV.
        return dx*dir.x+dy*dir.y+dz*dir.z < -margin-0.12*math.sqrt(dx*dx+dy*dy+dz*dz)
    end
    if config.openmwStagedSpawns~=false then
        api.viewReady=viewReady
        function api.offscreen(...) return api.lookAway(...)==true end
    end
end
local removals, activations, cells, sampleCell, previousSpace = {},{},{},nil,nil
local treeCache={}
local corpses=corpseMotion.new(api)
local function isBird(id)
    return type(id)=="string" and id:lower():match("^az_amb_")~=nil
        and insectMotion.wingId(id)==nil and not crabMotion.is(id)
end
local function log(s) print("[Lyithdonea Birds] "..s) end
api.log=log
local function warn(key,s)
    if not reported[key] then reported[key]=true; log(s) end
end
local scope=motion.spawnScope(config)
local function inScope(cell)
    return cell and cell.isExterior and scope(cell.region,cell.gridX,cell.gridY)
end
local function grid(n) return math.floor(n/8192) end
local function cellAt(x,y)
    local gx,gy=grid(x),grid(y)
    local key=gx..":"..gy
    local c=cells[key]
    if not c then c=world.getExteriorCell(gx,gy,sampleCell); cells[key]=c end
    return c
end
function api.player(includeSubmerged,watchOutsideScope)
    local ref=world.players[1]
    local cell=ref and ref.cell
    local scoped=inScope(cell)==true
    if not cell or not cell.isExterior or (not scoped and not watchOutsideScope) then
        -- Insects stay scoped; their query must not clear the flight snapshot.
        if cell and cell.isExterior and not scoped then return nil end
        sampleCell,previousSpace,cells,treeCache=nil,nil,{},{}
        return nil
    end
    local pos=ref.position
    if not includeSubmerged and pos.z<config.seaLevel-100 then return nil end
    local space=cell.worldSpaceId or "tes3"
    if previousSpace~=space or sampleCell~=cell then cells,treeCache={},{} end
    sampleCell,previousSpace=cell,space
    return {x=pos.x,y=pos.y,z=pos.z,gx=grid(pos.x),gy=grid(pos.y),
        hour=(world.getGameTime()/3600)%24,space=space,cell=cell,visit=cell.id,inScope=scoped}
end
function api.canMove(p,x,y)
    return math.abs(grid(x)-p.gx)<=1 and math.abs(grid(y)-p.gy)<=1
end
local function rainy(weather)
    if not weather then return false end
    local name=weather.name and weather.name:lower()
    local effect=weather.rainEffect
    return name=="rain" or name=="thunderstorm" or (effect~=nil and effect~="")
end
function api.spawnAllowed(p)
    local current=core.weather.getCurrent(p.cell)
    return current~=nil and not rainy(current) and not rainy(core.weather.getNext(p.cell))
end
function api.inRegion(_,x,y) return inScope(cellAt(x,y)) end
function api.treesInCell(p,gx,gy)
    if math.abs(gx-p.gx)>1 or math.abs(gy-p.gy)>1 then return nil end
    local id=gx..":"..gy
    local cell=cellAt(gx*8192+1,gy*8192+1)
    if not inScope(cell) then return nil end
    if not treeCache[id] then
        local out={}
        for _,ref in ipairs(cell:getAll(types.Static)) do
            if ref:isValid() and ref.enabled then
                local tree=motion.treeAnchor(config,ref.recordId,ref.position,ref.scale)
                if tree then out[#out+1]=tree end
            end
        end
        treeCache[id]=out
    end
    return treeCache[id]
end
function api.height(x,y)
    return core.land.getHeightAt(util.vector3(x,y,0),sampleCell)
end
function api.ready(s)
    if missing[s.key]~=nil then return not missing[s.key] end
    for _,id in ipairs(s.records) do
        if not types.Creature.records[id] then
            missing[s.key]=true
            warn(id,"Missing "..id.."; enable AZ - Ambient Birds.esp after its masters.")
            return false
        end
    end
    missing[s.key]=false
    return true
end
function api.spawn(id,x,y,z,yaw,scale)
    usedBirth=true
    local ref
    local ok,err=pcall(function()
        ref=world.createObject(id)
        ref:setScale(scale)
        ref:teleport(sampleCell,util.vector3(x,y,z),{rotation=transform.rotateZ(yaw),onGround=false})
    end)
    if not ok then
        if ref then removals[#removals+1]={ref=ref,tries=0} end
        warn("spawn","Could not create bird: "..tostring(err))
        return nil
    end
    return ref
end
function api.dead(ref)
    return ref and ref:isValid() and types.Actor.isDead(ref)
end
function api.corpseKey(ref)
    return ref and ref:isValid() and ref.id
end
function api.releaseCorpse(ref) corpses.track(ref) end
function api.corpseState(ref)
    if not api.dead(ref) or not ref.enabled or not ref.cell or not ref.cell.isExterior then return nil end
    local p=ref.position
    local ground=core.land.getHeightAt(util.vector3(p.x,p.y,0),ref.cell)
    return corpseMotion.terrainState(ref.recordId,p.z,ground)
end
function api.placeCorpse(ref,z)
    if not api.dead(ref) or not ref.enabled or not ref.cell then return false end
    local p=ref.position
    local ok,err=pcall(ref.teleport,ref,ref.cell,util.vector3(p.x,p.y,z),{onGround=false})
    if not ok then warn("corpse","Could not settle bird corpse: "..tostring(err)) end
    return ok
end
function api.remove(ref)
    if not ref or not ref:isValid() then return end
    if crabMotion.is(ref.recordId) and api.dead(ref) then return end
    if isBird(ref.recordId) and api.dead(ref) then api.releaseCorpse(ref); return end
    removals[#removals+1]={ref=ref,tries=0}
end
function api.validBird(ref) return ref and ref:isValid() and ref.enabled and not types.Actor.isDead(ref) end
function api.move(ref,x,y,z,yaw)
    if not api.validBird(ref) then return false end
    -- OpenMW 0.51 strips actor roll. Keep flight yaw exact rather than converting bank to pitch.
    local ok,err=pcall(ref.teleport,ref,sampleCell,util.vector3(x,y,z),
        {rotation=transform.rotateZ(yaw),onGround=false})
    if not ok then warn("move","Could not move bird: "..tostring(err)) end
    return ok
end

function api.insectAnchors(p,c,kind)
    local out,seen={},{}
    for _,objectType in ipairs({types.Static,types.Activator,types.Container,types.Light}) do
        for _,ref in ipairs(p.cell:getAll(objectType)) do
            if ref:isValid() and ref.enabled then
                local id=ref.recordId
                local info=objectType==types.Light and types.Light.record(ref) or nil
                local k=kind(c,id,info)
                if k then
                    local v=ref.position
                    local key=string.format("%s:%s:%.1f:%.1f:%.1f",k,id,v.x,v.y,v.z)
                    if not seen[key] then
                        seen[key]=true
                        out[#out+1]={kind=k,key=key,x=v.x,y=v.y,z=v.z}
                    end
                end
            end
        end
    end
    return out
end
local function managed(id)
    return type(id)=="string" and id:lower():match("^az_amb_")~=nil
end

function api.matchesInsect(handle,ref) return handle.id==ref.id end
local sandTextures={
    ["tx_sand_01"]=true,["tx_sand_02"]=true,["az/az_land_sand_01"]=true,
}
function api.crabSand(p,x,y)
    if not core.land.getTextureAt then return false end
    local t=core.land.getTextureAt(util.vector3(x,y,0),p.cell)
    return type(t)=="string" and sandTextures[t:lower():gsub("\\","/"):gsub("^textures/",""):gsub("%.%w+$","")]==true
end
function api.crabSpawn(p,x,y,z,yaw)
    usedBirth=true
    local ref
    local ok,err=pcall(function()
        ref=world.createObject(crabMotion.id)
        -- The CREA owns the scale multiplier; don't scale it twice.
        ref:teleport(p.cell,util.vector3(x,y,z+2),{rotation=transform.rotateZ(yaw),onGround=false})
        ref:addScript("scripts/az/ambientWildlife/crab_actor.lua")
    end)
    if not ok then
        if ref then api.remove(ref) end
        warn("crabSpawn","Could not create Nipper: "..tostring(err))
        return nil
    end
    return ref
end
function api.crabPosition(ref)
    if ref and ref:isValid() and ref.enabled and not api.dead(ref) then return ref.position end
end
function api.crabTravel(ref,x,y,z)
    if not api.crabPosition(ref) then return false end
    ref:sendEvent("AZNipperWalk",util.vector3(x,y,z))
    return true
end
function api.crabStop(ref)
    if api.crabPosition(ref) then ref:sendEvent("AZNipperStop") end
end
function api.crabRestore(p,ref,at)
    if api.crabPosition(ref) then
        ref:teleport(p.cell,util.vector3(at.x,at.y,at.z),{onGround=false})
    end
end
function api.crabKeepCorpse(_) end -- native death and corpse inventory; no bird fall processing

local controller=motion.new(api,config)
local insects=insectMotion.new(api,insectConfig,config.seaLevel,motion.hourAllowed)
local nippers=crabMotion.new(api,crabConfig,crabSand,config.seaLevel)
local function harvestMessage(name,count)
    -- Same game settings as native Graphic Herbalism (including translations).
    local singular=count==1
    local args=singular and {name} or {count,name}
    local setting=core.getGMST(singular and "sNotifyMessage60" or "sNotifyMessage61")
    if type(setting)=="string" and setting~="" then
        local ok,message=pcall(string.format,setting,unpack(args))
        if ok then return message end
    end
    local fallback=singular and "%s has been added to your inventory."
        or "%d %s has been added to your inventory."
    return string.format(fallback,unpack(args))
end
interfaces.Activation.addHandlerForType(types.Creature,function(ref,actor)
    if crabMotion.is(ref.recordId) then
        if api.dead(ref) then return end -- dead Nippers use normal corpse looting
        if actor~=world.players[1] or not ref.enabled or not nippers.contains(ref) then return false end
        local ok,err=pcall(function()
            local inv=types.Actor.inventory(ref)
            inv:resolve()
            local stack=inv:find(crabMotion.meat)
            if not stack then error("Nipper inventory has no crab meat") end
            stack:moveInto(types.Actor.inventory(actor))
        end)
        if ok then
            nippers.take(ref)
            ref.enabled=false
            api.remove(ref)
            pcall(core.sound.playSound3d,crabMotion.pickup,actor)
            local item=types.Ingredient.records[crabMotion.meat]
            actor:sendEvent("ShowMessage",{message=harvestMessage(item and item.name or "Crab Meat",1)})
        else warn("crabHarvest","Could not harvest Nipper: "..tostring(err)) end
        return false
    end
    if insectMotion.isFairywing(ref.recordId) then
        if insectMotion.harvestBlocked(ref.recordId,api.dead(ref)) then return false end
        return -- dead Fairywings use native corpse loot
    end
    local wing=insectMotion.wingId(ref.recordId)
    if not wing then return end
    if actor~=world.players[1] or not ref.enabled or not insects.take(ref) then return false end
    local ok,result=pcall(function()
        local from=types.Actor.inventory(ref)
        from:resolve() -- native leveled-list roll; never reroll in Lua
        local stack=from:find(wing)
        if not stack then return 0 end
        local count=stack.count
        stack:moveInto(types.Actor.inventory(actor))
        return count
    end)
    ref.enabled=false
    api.remove(ref)
    if not ok then
        warn("harvest","Could not harvest insect: "..tostring(result))
    elseif result>0 then
        local item=types.Ingredient.records[wing]
        actor:sendEvent("ShowMessage",{message=harvestMessage(item and item.name or "wing",result)})
        return false
    end
    -- Native OpenMW herbalism is silent when no ingredients were added.
    return false
end)
local function drainRemovals()
    local old=removals
    removals={}
    for i,p in ipairs(old) do
        local ref=p.ref
        if i>4 and config.openmwStagedSpawns~=false then
            removals[#removals+1]=p
        elseif ref and ref:isValid() and crabMotion.is(ref.recordId) and api.dead(ref) then
            -- Keep the normal grounded corpse.
        elseif ref and ref:isValid() and isBird(ref.recordId) and api.dead(ref) then
            api.releaseCorpse(ref)
        elseif ref and ref:isValid() then
            local ok,err=pcall(ref.remove,ref)
            if not ok then
                p.tries=p.tries+1
                if p.tries<4 then removals[#removals+1]=p
                else warn("remove","Could not remove bird: "..tostring(err)) end
            end
        end
    end
end
local function onSave()
    -- Refs may be present in an OpenMW save. Record exactly ours; cull on reload, never infer by area.
    local refs=controller.handles()
    for _,ref in ipairs(insects.handles()) do refs[#refs+1]=ref end
    for _,ref in ipairs(nippers.handles()) do refs[#refs+1]=ref end
    for _,p in ipairs(removals) do refs[#refs+1]=p.ref end
    local valid={}
    for _,ref in ipairs(refs) do if ref:isValid() then valid[#valid+1]=ref end end
    return {birds=valid, falling=corpses.pending()}
end
local function onLoad(data)
    cameraView=nil
    controller.reset(true)
    insects.reset(true)
    nippers.reset(true)
    corpses.reset()
    for _,ref in ipairs(data and data.falling or {}) do
        if ref:isValid() and isBird(ref.recordId) and api.dead(ref) then corpses.track(ref) end
    end
    removals,activations,cells,sampleCell,previousSpace,treeCache={},{},{},nil,nil,{}
    for _,ref in ipairs(data and data.birds or {}) do
        if ref:isValid() and managed(ref.recordId) then api.remove(ref) end
    end
end
local function onActorActive(ref)
    if managed(ref.recordId) then activations[#activations+1]=ref end
end
local function cullOrphans()
    if #activations==0 then return end
    local living,queued={},{}
    for _,ref in ipairs(controller.handles()) do living[ref.id]=true end
    for _,ref in ipairs(insects.handles()) do living[ref.id]=true end
    for _,ref in ipairs(nippers.handles()) do living[ref.id]=true end
    for _,p in ipairs(removals) do queued[p.ref.id]=true end
    for _,ref in ipairs(activations) do
        if ref:isValid() and not ((isBird(ref.recordId) or crabMotion.is(ref.recordId)) and api.dead(ref)) and not living[ref.id] and not queued[ref.id] then
            api.remove(ref)
            queued[ref.id]=true
        end
    end
    activations={}
end
return {eventHandlers={AZ_AmbientBirdCamera=receiveView},engineHandlers={
    onActorActive=onActorActive,
    onUpdate=function(dt)
        if dt<=0 then return end
        usedBirth=false
        cullOrphans()
        if config.openmwStagedSpawns==false then drainRemovals() end
        controller.update(dt)
        insects.update(dt)
        nippers.update(dt)
        if config.openmwStagedSpawns~=false then drainRemovals() end
        corpses.update(dt)
    end,
    onSave=onSave,
    onLoad=onLoad,
}}
