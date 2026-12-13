-- Ambient shore Nippers. Engine-neutral spawning, shore bounds, and short travel goals.
local M={id="az_amb_nipper", meat="ingred_crab_meat_01", pickup="Item Ingredient Up"}
function M.is(id) return type(id)=="string" and id:lower()==M.id end
function M.onSand(mask,x,y)
    -- TES3's dominant texture center is offset relative to the height grid.
    local tx,ty=math.floor((x-128)/512),math.floor((y+128)/512)
    local row=mask[math.floor(tx/16)..":"..math.floor(ty/16)]
    return row~=nil and row:sub((ty%16)*16+tx%16+1,(ty%16)*16+tx%16+1)=="1"
end
local function lrand(a,b) return a+math.random()*(b-a) end
local function d2(x,y,a,b) return (x-a)^2+(y-b)^2 end
local function inCell(p,x,y) return math.floor(x/8192)==p.gx and math.floor(y/8192)==p.gy end
function M.new(api,c,mask,sea)
    local self={}
    local population={}
    local visit,delay,move= nil,0,0
    local attempts=0
    local function ground(p,x,y,padded)
        if not inCell(p,x,y) or not M.onSand(mask,x,y) then return nil end
        if api.crabSand and not api.crabSand(p,x,y) then return nil end
        local z=api.height(x,y)
        if not z or z<sea+c.minHeight or z>sea+c.maxHeight then return nil end
        if padded then
            for _,offset in ipairs({{34,0},{-34,0},{0,34},{0,-34}}) do
                local a,b=x+offset[1],y+offset[2]
                if not inCell(p,a,b) or not M.onSand(mask,a,b)
                    or (api.crabSand and not api.crabSand(p,a,b)) then return nil end
                local near=api.height(a,b)
                if not near or near<sea+c.minHeight or math.abs(near-z)>c.maxStep then return nil end
            end
        end
        return z
    end
    local function walk(p,a,b,h)
        local angle=lrand(0,2*math.pi)
        local dist=lrand(c.travelDistance[1],c.travelDistance[2])
        local x,y=a.x+math.cos(angle)*dist,a.y+math.sin(angle)*dist
        if d2(x,y,b.x,b.y)>c.wanderRadius^2 then return false end
        local z
        for i=1,4 do
            z=ground(p,a.x+(x-a.x)*i/4,a.y+(y-a.y)*i/4,true)
            if not z or math.abs(a.z-z)>35 then return false end
        end
        return api.crabTravel(h,x,y,z)
    end
    local function spawn(p)
        -- One crab per eligible birth, always behind the current camera.
        for _=1,c.attempts do
            local angle,r=lrand(0,2*math.pi),lrand(c.spawnDistance[1],c.spawnDistance[2])
            local x,y=p.x+math.cos(angle)*r,p.y+math.sin(angle)*r
            if inCell(p,x,y) and M.onSand(mask,x,y) then
                local z=ground(p,x,y,true)
                if z and math.abs(z-p.z)<c.maxPlayerHeightDifference and api.lookAway(p,x,y,z,c.cameraMargin)==true then
                    local crowded=false
                    for _,v in ipairs(population) do
                        local at=api.crabPosition(v.handle)
                        if at and d2(x,y,at.x,at.y)<c.spacing^2 then crowded=true; break end
                    end
                    if not crowded then
                        local h=api.crabSpawn(p,x,y,z,angle)
                        if h then
                            population[#population+1]={handle=h,home={x=x,y=y,z=z},safe={x=x,y=y,z=z},wait=lrand(.4,1.4)}
                            attempts=attempts+1
                            return
                        end
                    end
                end
            end
        end
    end
    function self.handles()
        local out={}
        for _,v in ipairs(population) do out[#out+1]=v.handle end
        return out
    end
    function self.contains(ref)
        for _,v in ipairs(population) do if api.matchesInsect(v.handle,ref) then return true end end
        return false
    end
    function self.take(ref)
        for i,v in ipairs(population) do
            if api.matchesInsect(v.handle,ref) then table.remove(population,i);return true end
        end
        return false
    end
    function self.reset(skip)
        if not skip then for _,v in ipairs(population) do api.remove(v.handle) end end
        population,visit,delay,move,attempts={},nil,0,0,0
    end
    function self.update(dt)
        if not c.enabled or dt<=0 then return end
        local p=api.player(true,false)
        local here=p and p.visit
        if here~=visit then
            for _,v in ipairs(population) do api.remove(v.handle) end
            population,visit,delay,attempts={},here,c.firstDelay,0
        end
        if not p then return end
        move=move+dt
        if move>=c.checkInterval then
            local tick=move; move=0
            for i=#population,1,-1 do
                local v=population[i]
                if api.dead(v.handle) then
                    api.crabKeepCorpse(v.handle)
                    table.remove(population,i)
                else
                    local a=api.crabPosition(v.handle)
                    if not a then
                        api.remove(v.handle)
                        table.remove(population,i)
                    elseif ground(p,a.x,a.y,false) then
                        v.safe={x=a.x,y=a.y,z=a.z}
                        v.wait=v.wait-tick
                        if v.wait<=0 then
                            local moved=false
                            for _=1,4 do if walk(p,a,v.home,v.handle) then moved=true;break end end
                            v.wait=moved and lrand(c.travelPause[1],c.travelPause[2]) or .8
                            if not moved then api.crabStop(v.handle) end
                        end
                    else
                        -- A native AI route can detour around collision. Don't follow it off the beach.
                        api.crabStop(v.handle)
                        api.crabRestore(p,v.handle,v.safe)
                        v.wait=1.2
                    end
                end
            end
        end
        delay=delay-dt
        if delay<=0 then
            delay=c.spawnInterval
            if attempts<c.maxPerVisit and #population<c.maxAlive and api.birthReady()
                and api.spawnAllowed(p) and api.ready({key="nipper",records={M.id}}) then spawn(p) end
        end
    end
    return self
end
return M
