-- Engine-independent spawning, steering, formation geometry and lifecycle.
local M = {}
local pi, tau = math.pi, 2 * math.pi
local sin, cos, sqrt, abs = math.sin, math.cos, math.sqrt, math.abs
local function clamp(x,a,b) return math.max(a, math.min(b,x)) end
local function validNumber(n) return type(n) == "number" and n == n and abs(n) < math.huge end
local function heading(x,y)
    if math.atan2 then return math.atan2(x,y) end
    if y > 0 then return math.atan(x/y) end
    if y < 0 then return math.atan(x/y) + (x >= 0 and pi or -pi) end
    return x >= 0 and pi/2 or -pi/2
end
local function wrap(a) return (a + pi) % tau - pi end
local function d2(x,y,xx,yy) return (x-xx)^2 + (y-yy)^2 end
local function value(r, rng) return r[1] + (r[2]-r[1])*rng() end
local function integer(a,b,rng) return a + math.floor((b-a+1)*rng()) end
local function entry(list,rng) return list[integer(1,#list,rng)] end
local function inRange(n,r) return n >= r[1] and n <= r[2] end
local GRID, CROWN_MAX = 8192, 2900
local around = {}
for i=0,7 do around[i+1] = {sin(i*tau/8), cos(i*tau/8)} end

function M.spawnScope(c)
    local regions={}
    for _,id in ipairs(c.regions) do regions[id:lower()]=true end
    local blocked=c.excludedSpawnCells or {}
    return function(region,gx,gy)
        return type(region)=="string" and regions[region:lower()]==true
            and not blocked[tostring(gx)..":"..tostring(gy)]
    end
end

function M.hourAllowed(hour, hours)
    if not hours or #hours == 0 then return true end
    for _, window in ipairs(hours) do
        local a,b = window[1],window[2]
        if a == b or (a < b and hour >= a and hour < b)
            or (a > b and (hour >= a or hour < b)) then return true end
    end
    return false
end

function M.classify(api,c,s,x,y,land)
    if not validNumber(land) then return nil end
    local sea, margin = c.seaLevel,c.dryMargin
    local dry, wet = land > sea+margin, land < sea-margin
    local eligibleLand = dry and inRange(land-sea,s.groundAltitude) or false
    if s.habitat == "any" then return eligibleLand end
    if s.habitat == "inland" and not eligibleLand then return false end
    if s.habitat == "shore" and dry and not eligibleLand then return false end
    -- Nearby sea is normal on small islands. The center still has to be dry,
    -- and water or unknown samples never count toward the land requirement.
    -- Profiles without a threshold retain strict inland checks.
    local minLand=s.habitat=="inland" and s.minCoastLandSamples
    local landSamples=0
    local unknown = false
    for _,r in ipairs({s.coastRadius*s.coastInnerFraction, s.coastRadius}) do
        for _,v in ipairs(around) do
            local z=api.height(x+v[1]*r,y+v[2]*r)
            if not validNumber(z) then
                unknown=true
            else
                if z < sea-margin then wet=true end
                if z > sea+margin and inRange(z-sea,s.groundAltitude) then
                    eligibleLand=true
                    landSamples=landSamples+1
                    if minLand and landSamples>=minLand then return true end
                end
            end
            if not minLand and wet and s.habitat=="inland" then return false end
            if wet and eligibleLand and s.habitat=="shore" then return true end
        end
    end
    return s.habitat=="inland" and not minLand and not unknown and not wet
end

-- Only the two forest birds query trees. The adapters provide cached placed statics.
local function scanTrees(api,p,x,y,r,withCrown)
    if not api.treesInCell then return nil end
    local high
    for gx=math.floor((x-r)/GRID),math.floor((x+r)/GRID) do
        for gy=math.floor((y-r)/GRID),math.floor((y+r)/GRID) do
            local trees=api.treesInCell(p,gx,gy)
            for _,t in ipairs(trees or {}) do
                local reach=withCrown and t.radius or r
                if d2(x,y,t.x,t.y)<=reach^2 then
                    if not withCrown then return true end
                    high=math.max(high or -math.huge,t.top)
                end
            end
        end
    end
    return high
end
function M.nearTree(api,p,x,y,r) return scanTrees(api,p,x,y,r,false)==true end
function M.treeFloor(api,p,s,x,y)
    if not s.treeRadius then return -math.huge end
    local crown=scanTrees(api,p,x,y,CROWN_MAX,true)
    return crown and crown+s.treeClearance or -math.huge
end
function M.treeAnchor(c,id,pos,scale)
    local dimensions=c.treeCanopies and type(id)=="string" and c.treeCanopies[id:lower()]
    if not dimensions or not pos then return nil end
    scale=validNumber(scale) and scale>0 and scale or 1
    return {x=pos.x,y=pos.y,top=pos.z+dimensions[2]*scale,
        radius=math.min(CROWN_MAX,dimensions[1]*scale+70)}
end

local forms = {
    vee=function(row,side,space) return side*row*space, -row*space*0.78 end,
    line=function(row,side,space) return side*row*space, -row*space*0.24 end,
    arc=function(row,side,space) return side*row*space, -row^1.35*space*0.38 end,
    loose=function(row,side,space) return side*space*(0.64+0.21*(row%3)), -row*space*0.96 end,
}
function M.formation(name, n, spacing, jitter, rng)
    if n==1 then return {{side=0, aft=0}} end
    local sumX,sumY = 0,0
    local o = {{side=0,aft=0}}
    for i=2,n do
        local row=math.floor(i/2)
        local side=i%2==0 and 1 or -1
        local x,y=forms[name](row,side,spacing)
        -- Bound jitter so a user's settings cannot collapse adjacent slots.
        local j=math.min(jitter,spacing*0.16)
        x,y=x+(rng()*2-1)*j,y+(rng()*2-1)*j
        sumX,sumY=sumX+x,sumY+y
        o[i]={side=x,aft=y}
    end
    for _,p in ipairs(o) do p.side=p.side-sumX/n; p.aft=p.aft-sumY/n end
    return o
end

function M.validate(c)
    local function check(ok,key) assert(ok,"Lyithdonea Birds: invalid config "..key) end
    local function bounded(v,a,b,k)
        check(validNumber(v) and v>=a and v<=b,k)
    end
    local function range(r,a,b,k,ints)
        check(type(r)=="table",k)
        bounded(r[1],a,b,k); bounded(r[2],r[1],b,k)
        check(not ints or (r[1]%1==0 and r[2]%1==0),k)
    end
    bounded(c.seaLevel,-10000,10000,"seaLevel")
    bounded(c.dryMargin,0,200,"dryMargin")
    range(c.spawnRadius,400,22000,"spawnRadius")
    bounded(c.despawnRadius,c.spawnRadius[2]+250,26000,"despawnRadius")
    bounded(c.retireDistance or 10500,2000,26000,"retireDistance")
    bounded(c.retireGrace or 4,0.5,30,"retireGrace")
    bounded(c.teleportReset,100,8000,"teleportReset")
    bounded(c.minFlockSpacing,0,5000,"minFlockSpacing")
    range(c.firstDelay,0,60,"firstDelay"); range(c.spawnDelay,0.2,600,"spawnDelay")
    bounded(c.attempts,1,50,"attempts"); bounded(c.routeInterval,0.1,2,"routeInterval")
    bounded(c.clearance,24,3000,"clearance")
    bounded(c.maxBirds,1,36,"maxBirds"); bounded(c.maxFlocks,1,c.maxBirds,"maxFlocks")
    check(c.maxBirds%1==0 and c.maxFlocks%1==0 and c.attempts%1==0,"integer caps")
    check(type(c.regions)=="table" and #c.regions>0,"regions")
    for _,r in ipairs(c.regions) do check(type(r)=="string" and #r>0,"region name") end
    check(type(c.species)=="table" and #c.species>0,"species")
    for id,dimensions in pairs(c.treeCanopies or {}) do
        check(type(id)=="string" and id:lower()==id,"tree record id")
        check(type(dimensions)=="table","tree canopy dimensions")
        bounded(dimensions[1],20,5000,id..".crown radius")
        bounded(dimensions[2],50,10000,id..".crown height")
    end
    local used={}
    for _,s in ipairs(c.species) do
        local k=s.key or "species"
        check(type(s.key)=="string" and not used[k],k..".key"); used[k]=true
        check(s.habitat=="shore" or s.habitat=="inland" or s.habitat=="any",k..".habitat")
        check(type(s.records)=="table" and #s.records>0,k..".records")
        for _,id in ipairs(s.records) do
            check(type(id)=="string" and id:match("^az_amb_[a-z0-9_]+$"),k..".records (use dedicated az_amb_ records)")
        end
        if s.clearance then bounded(s.clearance,24,3000,k..".clearance") end
        if s.treeRadius then
            bounded(s.treeRadius,120,2500,k..".treeRadius")
            bounded(s.treeClearance,40,600,k..".treeClearance")
            check(type(c.treeCanopies)=="table" and next(c.treeCanopies)~=nil,k..".treeCanopies")
        end
        bounded(s.weight,0,100,k..".weight"); bounded(s.maxFlocks,1,36,k..".maxFlocks")
        bounded(s.coastRadius,64,3600,k..".coastRadius"); bounded(s.coastInnerFraction,0.1,0.95,k..".coastInnerFraction")
        if s.minCoastLandSamples~=nil then
            bounded(s.minCoastLandSamples,1,16,k..".minCoastLandSamples")
            check(s.minCoastLandSamples%1==0,k..".minCoastLandSamples must be an integer")
        end
        range(s.groundAltitude,0,18000,k..".groundAltitude")
        check(s.hours==nil or type(s.hours)=="table",k..".hours")
        for _,h in ipairs(s.hours or {}) do
            check(type(h)=="table",k..".hours"); bounded(h[1],0,24,k..".hours"); bounded(h[2],0,24,k..".hours")
        end
        bounded(s.soloChance,0,1,k..".soloChance"); range(s.groupSize,1,36,k..".groupSize",true)
        check(type(s.formations)=="table" and #s.formations>0,k..".formations")
        for _,f in ipairs(s.formations) do check(forms[f],k..".formation "..tostring(f)) end
        bounded(s.spacing,30,260,k..".spacing"); bounded(s.jitter,0,100,k..".jitter")
        bounded(s.layer,0,300,k..".layer"); bounded(s.yawOffset,-tau,tau,k..".yawOffset")
        bounded(s.bank,0,0.5,k..".bank")
        range(s.spawnHeight,64,8000,k..".spawnHeight"); range(s.speed,30,900,k..".speed")
        range(s.lifetime,3,180,k..".lifetime"); range(s.scale,0.15,3,k..".scale")
        if s.circle and s.circle.enabled ~= false then
            bounded(s.circle.chance,0,1,k..".circle.chance")
            range(s.circle.radius,200,3200,k..".circle.radius")
            bounded(s.circle.lift,0,250,k..".circle.lift")
        end
        if s.murmur then
            bounded(s.murmur.minSize,2,36,k..".murmur.minSize")
            bounded(s.murmur.compression,0,0.32,k..".murmur.compression")
            range(s.murmur.interval,0.75,40,k..".murmur.interval")
            range(s.murmur.turnDegrees,0,125,k..".murmur.turnDegrees")
        end
    end
end

function M.new(api,c,rng)
    M.validate(c)
    rng=rng or math.random
    local flocks, previous, sleep, pending = {},nil,0,nil
    local self={}
    local function report(s) if api.log and c.debug then api.log(s) end end
    local function release(m)
        if api.dead and api.dead(m.handle) then
            if api.releaseCorpse then api.releaseCorpse(m.handle) end
        else
            api.remove(m.handle)
        end
    end
    local function dropGroup(i)
        local f=flocks[i]
        for _,m in ipairs(f.members) do release(m) end
        table.remove(flocks,i)
    end
    local function cancelPending(forget)
        if not pending then return end
        if not forget then
            for _,m in ipairs(pending.members) do if m.handle then release(m) end end
        end
        pending=nil
    end
    function self.reset(forget)
        cancelPending(forget)
        if not forget then for i=#flocks,1,-1 do dropGroup(i) end end
        flocks,previous,sleep={},nil,0
    end
    local function detachDead(f)
        if not api.dead then return end
        for i=#f.members,1,-1 do
            local m=f.members[i]
            if api.dead(m.handle) then
                if api.releaseCorpse then api.releaseCorpse(m.handle) end
                table.remove(f.members,i)
            end
        end
    end
    function self.handles()
        local all={}
        for _,f in ipairs(flocks) do
            for _,m in ipairs(f.members) do all[#all+1]=m.handle end
        end
        if pending then
            for _,m in ipairs(pending.members) do if m.handle then all[#all+1]=m.handle end end
        end
        return all
    end
    local function offset(f,m)
        local pulse = f.fold
        local a = m.side*pulse + sin(f.age*0.77+m.phase)*m.sway
        local b = m.aft*(0.8+0.2*pulse)
        local sh,ch=sin(f.yaw),cos(f.yaw)
        return f.x+ch*a+sh*b, f.y-sh*a+ch*b,
            f.z+m.layer+sin(f.age*1.76+m.phase)*m.bob
    end
    local function orbitPose(f,t)
        local o=f.orbit
        -- Slow speed changes through each lap, without reversing or stopping.
        local u=o.phase+o.dir*o.rate*t
        local a=u+0.11*sin(2*u+o.timing)
        local sw,cw=sin(o.axis),cos(o.axis)
        local dx,dy=o.rx*sin(a),o.ry*cos(a)
        local vx,vy=o.dir*o.rx*cos(a),-o.dir*o.ry*sin(a)
        return o.x+cw*dx+sw*dy,o.y-sw*dx+cw*dy,
            heading(cw*vx+sw*vy,-sw*vx+cw*vy),o.lift*sin(a+o.timing)
    end
    local function orbitPoint(f,m,t)
        local x,y,yaw,lift=orbitPose(f,t)
        local a=m.side+sin(t*0.77+m.phase)*m.sway
        local b=m.aft
        local sh,ch=sin(yaw),cos(yaw)
        return x+ch*a+sh*b,y-sh*a+ch*b,
            lift+m.layer+sin(t*1.76+m.phase)*m.bob
    end
    local function orbitYaw(f,m,t)
        local x,y=orbitPoint(f,m,t)
        local xx,yy=orbitPoint(f,m,t+0.05)
        return heading(xx-x,yy-y)
    end
    local function makeOrbit(f,slots,p)
        local oconf=f.s.circle
        local oval=0.83+rng()*0.13
        -- Raise the minimum turning radius for very wide formations.
        local radius=math.max(value(oconf.radius,rng),(1.65*f.extent+65)/oval^2)
        local edge=radius+f.extent+16
        for _,other in ipairs(flocks) do
            local o=other.orbit
            if o and d2(f.x,f.y,o.x,o.y)<(edge+o.edge+140)^2 then return false end
        end
        for _,dx in ipairs({-edge,edge}) do
            for _,dy in ipairs({-edge,edge}) do
                if not api.canMove(p,f.x+dx,f.y+dy) then return false end
            end
        end
        f.orbit={x=f.x,y=f.y,rx=radius,ry=radius*oval,edge=edge,axis=rng()*tau,
            phase=rng()*tau,dir=rng()<0.5 and -1 or 1,
            lift=oconf.lift*(0.65+0.35*rng()),timing=rng()*tau,
            rate=f.speed/(radius*(1+oval)*0.5),space=p.space,visit=p.visit}
        local o=f.orbit
        -- Sample a complete lap before spawning; clear higher ground on the far side
        -- and keep a steady flight level rather than following every hillside.
        local floor,crownFloor=c.seaLevel,-math.huge
        for i=0,31 do
            local t=i*tau/(o.rate*32)
            for _,slot in ipairs(slots) do
                local x,y=orbitPoint(f,{side=slot.side,aft=slot.aft,phase=0,sway=0,layer=0,bob=0},t)
                local h=api.height(x,y)
                if not validNumber(h) then return false end
                floor=math.max(floor,h)
                crownFloor=math.max(crownFloor,M.treeFloor(api,p,f.s,x,y))
            end
        end
        f.z=math.max(f.z,math.max(floor+f.clearance,crownFloor)+o.lift+0.5*f.s.layer+95)
        return true
    end
    local function point(f,m)
        if not f.orbit then return offset(f,m) end
        local x,y,z=orbitPoint(f,m,f.age)
        return x,y,f.z+z
    end
    local function spawnMember(f,m,p)
        m.handle=api.spawn(m.record,m.x,m.y,m.z,wrap(m.yaw+f.s.yawOffset),m.scale,p)
        return m.handle~=nil and m.handle~=false
    end
    local function launch(f)
        flocks[#flocks+1]=f
        report(string.format("spawn %s x%d (%s) at %.0f / %.0f / %.0f",f.s.key,#f.members,
            f.orbit and "circling "..f.formation or f.formation,f.x,f.y,f.z))
    end
    local function servicePending(p,dt)
        local f=pending
        if not f then return end
        f.wait=f.wait+dt
        if p.inScope==false or f.visit~=p.visit or f.space~=p.space or f.wait>0.9
            or not M.hourAllowed(p.hour,f.s.hours)
            or (api.spawnAllowed and not api.spawnAllowed(p)) then
            cancelPending()
            return
        end
        for _,m in ipairs(f.members) do
            if not api.canMove(p,m.x,m.y) or not api.inRegion(p,m.x,m.y)
                or not api.offscreen(p,m.x,m.y,m.z,m.margin)
                or d2(p.x,p.y,m.x,m.y)<620^2 or (m.handle and api.dead and api.dead(m.handle)) then
                cancelPending()
                return
            end
        end
        local m=f.members[f.nextMember]
        if not spawnMember(f,m,p) then cancelPending(); return end
        f.nextMember=f.nextMember+1
        if f.nextMember>#f.members then
            pending=nil
            launch(f)
        end
    end
    local function build(s,x,y,g,room,p,circling)
        if room<1 then return false end
        local n=1
        if s.soloChance < 1 and (s.soloChance==0 or rng()>=s.soloChance) then
            if room<s.groupSize[1] then return false end
            n=integer(s.groupSize[1],math.min(s.groupSize[2],room),rng)
        end
        local f={s=s,x=x,y=y,z=math.max(g,c.seaLevel)+value(s.spawnHeight,rng),
            age=0, speed=value(s.speed,rng), yaw=rng()*tau, life=value(s.lifetime,rng),
            fold=1,members={},turnTimer=0,turnRate=0,look=0,extent=0,clearance=s.clearance or c.clearance}
        local formation=entry(s.formations,rng)
        local slots=M.formation(formation,n,s.spacing,s.jitter,rng)
        local lowest,crownLift=math.huge,0
        for _,slot in ipairs(slots) do
            f.extent=math.max(f.extent,sqrt(slot.side^2+slot.aft^2))
        end
        if api.offscreen and not api.offscreen(p,f.x,f.y,f.z,f.extent+180) then return false end
        if circling and not makeOrbit(f,slots,p) then return false end
        if not circling then
            -- A distant spawn needs some runway inside the loaded grid before it flies out.
            -- Try randomized bearings, not a forced flight toward the player.
            local runway=math.min(8,f.life*0.25)*f.speed
            local found=false
            for _=1,7 do
                local sh,ch=sin(f.yaw),cos(f.yaw)
                found=true
                for _,slot in ipairs(slots) do
                    local x0=x+ch*slot.side+sh*slot.aft
                    local y0=y-sh*slot.side+ch*slot.aft
                    if not api.canMove(p,x0,y0) or not api.canMove(p,x0+sh*runway,y0+ch*runway) then
                        found=false
                        break
                    end
                end
                if found then break end
                f.yaw=rng()*tau
            end
            if not found then return false end
        end
        f.target=f.yaw
        for i,slot in ipairs(slots) do
            local m={side=slot.side,aft=slot.aft,phase=rng()*tau,
                layer=(rng()-0.5)*s.layer,bob=6+rng()*9,sway=math.min(11,s.spacing*0.12)}
            f.members[i]=m
            local xx,yy,zz=point(f,m)
            local h=api.height(xx,yy)
            -- A formation may straddle a cell boundary even when its center
            -- is eligible. Do not place any member outside spawn scope.
            if not validNumber(h) or not api.canMove(p,xx,yy) or not api.inRegion(p,xx,yy)
                or d2(p.x,p.y,xx,yy)<620^2 then return false end
            lowest=math.min(lowest,zz-m.bob-math.max(c.seaLevel,h))
            crownLift=math.max(crownLift,M.treeFloor(api,p,s,xx,yy)+m.bob+25-zz)
        end
        f.z=f.z+math.max(0,f.clearance+35-lowest,crownLift)
        -- Do not silently turn a low-flying preset into a very high spawn on steep ground.
        local margin=s.treeRadius and 175 or f.clearance*0.75
        if f.z>math.max(g,c.seaLevel)+s.spawnHeight[2]+margin then return false end
        f.floor=f.z
        f.cruise=f.z -- Absolute world altitude, not height above the terrain.
        f.formation=formation
        for _,m in ipairs(f.members) do
            m.x,m.y,m.z=point(f,m)
            m.record=entry(s.records,rng)
            m.yaw=f.orbit and orbitYaw(f,m,0) or f.yaw
            m.scale=value(s.scale,rng)
            m.margin=160*m.scale
            if api.offscreen and not api.offscreen(p,m.x,m.y,m.z,m.margin) then return false end
        end
        f.turnTimer=s.murmur and value(s.murmur.interval,rng) or math.huge
        if api.offscreen then
            f.space,f.visit,f.nextMember,f.wait=p.space,p.visit,1,0
            pending=f
            return true
        end
        for i,m in ipairs(f.members) do
            if not spawnMember(f,m,p) then
                for j=1,i-1 do release(f.members[j]) end
                return false
            end
        end
        launch(f)
        return true
    end
    local function trySpawn(p)
        -- Only one reservation at a time; it owns the room counted when planned.
        if p.inScope==false or pending or (api.spawnAllowed and not api.spawnAllowed(p))
            or (api.viewReady and not api.viewReady(p)) then return end
        local count,per=0,{}
        for _,f in ipairs(flocks) do
            count=count+#f.members
            per[f.s.key]=(per[f.s.key] or 0)+1
        end
        if #flocks>=c.maxFlocks or count>=c.maxBirds then return end
        local pool,weight={},0
        for _,s in ipairs(c.species) do
            if s.enabled~=false and s.weight>0 and (per[s.key] or 0)<s.maxFlocks
                and M.hourAllowed(p.hour,s.hours) and api.ready(s) then
                pool[#pool+1]=s; weight=weight+s.weight
            end
        end
        if weight==0 then return end
        local routes={}
        for _=1,c.attempts do
            local a=rng()*tau
            local rr=sqrt(value({c.spawnRadius[1]^2,c.spawnRadius[2]^2},rng))
            local x,y=p.x+rr*sin(a),p.y+rr*cos(a)
            if api.inRegion(p,x,y) and api.canMove(p,x,y) then
                local distinct=true
                for _,f in ipairs(flocks) do
                    local ox,oy=f.x,f.y
                    if f.orbit then ox,oy=f.orbit.x,f.orbit.y end
                    if d2(x,y,ox,oy)<c.minFlockSpacing^2 then distinct=false; break end
                end
                if distinct then
                    local h=api.height(x,y)
                    local roll=rng()*weight
                    for _,s in ipairs(pool) do
                        roll=roll-s.weight
                        if roll<0 then
                            if M.classify(api,c,s,x,y,h) and (not s.treeRadius or M.nearTree(api,p,x,y,s.treeRadius)) then
                                if routes[s.key]==nil then
                                    -- One roll per species per spawn check; a tight orbit site
                                    -- cannot reroll as a straight pass within this check.
                                    local o=s.circle
                                    routes[s.key]=o~=nil and o~=false and o.enabled~=false
                                        and o.chance>0 and (o.chance==1 or rng()<o.chance) or false
                                end
                                if build(s,x,y,h,c.maxBirds-count,p,routes[s.key]) then return end
                            end
                            break
                        end
                    end
                end
            end
        end
    end
    local function peelOff(f,p)
        local x,y,yaw,lift=orbitPose(f,f.age)
        f.x,f.y,f.z=x,y,f.z+lift
        f.yaw=yaw
        f.target=heading(p.x-x,p.y-y)
        f.orbit,f.recover,f.hardFloor,f.look,f.life=nil,true,nil,0,0
        f.floor=f.z
        f.cruise,f.clearHold,f.levelStart=f.z,0,f.age
        local sh,ch=sin(yaw),cos(yaw)
        for _,m in ipairs(f.members) do
            local dx,dy=m.x-x,m.y-y
            m.side=dx*ch-dy*sh-sin(f.age*0.77+m.phase)*m.sway
            m.aft=dx*sh+dy*ch
            m.layer=m.z-f.z-sin(f.age*1.76+m.phase)*m.bob
        end
    end
    local function moveMember(f,m,x,y,z,dt,p)
        local dx,dy=x-m.x,y-m.y
        local yaw=dx*dx+dy*dy>1e-6 and heading(dx,dy) or m.yaw
        local turn=wrap(yaw-m.yaw)/dt
        local wantedBank=-f.s.bank*clamp(turn/0.35,-1,1)
        local bank=(m.bank or 0)+(wantedBank-(m.bank or 0))*math.min(1,dt*4)
        local modelYaw=wrap(yaw+f.s.yawOffset)
        -- Reversed bind poses need reversed local roll; yaw is world-space motion.
        if api.move(m.handle,x,y,z,modelYaw,bank*cos(f.s.yawOffset),p) then
            m.x,m.y,m.z,m.yaw,m.bank=x,y,z,yaw,bank
            return true
        end
        return false
    end
    local function moveOrbit(f,dt,p)
        local o=f.orbit
        if o.space~=p.space then return false end
        local t=f.age+dt
        for _,m in ipairs(f.members) do
            local x,y=orbitPoint(f,m,t)
            -- Keep an established circle through adjacent-cell pursuit. If the
            -- old orbit no longer fits, smoothly leave on the current tangent.
            if not api.canMove(p,x,y) then
                if o.visit~=p.visit then peelOff(f,p) end
                return true
            end
        end
        f.look=f.look-dt
        if f.look<=0 then
            f.look=c.routeInterval
            local hard,anticipate=c.seaLevel,c.seaLevel
            for _,m in ipairs(f.members) do
                for _,lead in ipairs({0,0.8,2.4}) do
                    local x,y,z=orbitPoint(f,m,t+lead)
                    local h=api.height(x,y)
                    if validNumber(h) then
                        local floor=math.max(math.max(c.seaLevel,h)+f.clearance,
                            M.treeFloor(api,p,f.s,x,y))-z
                        if lead==0 then hard=math.max(hard,floor) end
                        anticipate=math.max(anticipate,floor)
                    end
                end
            end
            f.hardFloor=hard+16
            f.floor=math.max(f.cruise,anticipate+65)
        end
        local vertical=clamp((f.floor-f.z)*0.65,-65,175)
        f.z=math.max(f.hardFloor,f.z+vertical*dt)
        f.age=t
        for i=#f.members,1,-1 do
            local m=f.members[i]
            local x,y,z=point(f,m)
            if not moveMember(f,m,x,y,z,dt,p) and (not api.validBird or not api.validBird(m.handle)) then
                release(m)
                table.remove(f.members,i)
            end
        end
        return #f.members>0
    end
    local retireDistance = math.min(c.retireDistance or 10500,c.despawnRadius)
    local retireGrace = c.retireGrace or 4
    local near2,far2 = retireDistance^2,c.despawnRadius^2
    local function leaving(f,p,dt)
        -- Lifetime only makes a flock eligible. A nearby or watched member
        -- protects the whole formation, including stragglers.
        local dist=d2(p.x,p.y,f.x,f.y)
        if (f.orbit and f.orbit.visit==p.visit)
            or (not f.orbit and f.age < f.life and not f.recover and dist<=far2) then
            f.hiddenTime=0
            return false
        end
        for _,m in ipairs(f.members) do
            local d=d2(p.x,p.y,m.x,m.y)
            local away
            if api.lookAway then away=api.lookAway(p,m.x,m.y,m.z,m.margin) end
            if d<near2 or away==false or (away==nil and (d<far2 or api.canMove(p,m.x,m.y))) then
                f.hiddenTime=0
                return false
            end
        end
        f.hiddenTime=(f.hiddenTime or 0)+dt
        return f.hiddenTime>=retireGrace
    end
    local function steerFromEdge(f,p,dt)
        f.edgeCheck=(f.edgeCheck or 0)-dt
        if f.edgeCheck>0 then return end
        f.edgeCheck=0.24
        local sh,ch=sin(f.yaw),cos(f.yaw)
        -- Allow time for a banked turn before the active exterior grid ends.
        local lead=math.max(950,4.2*f.speed)
        local safe=true
        for _,m in ipairs(f.members) do
            if not api.canMove(p,m.x+sh*lead,m.y+ch*lead) then safe=false;break end
        end
        if not safe then
            f.recover=true
            f.target=heading(p.x-f.x,p.y-f.y)
        elseif f.recover and math.abs(wrap(f.target-f.yaw))<0.3 then
            f.recover=false
            f.turnTimer=0.9
        end
    end
    local function move(f,dt,p)
        detachDead(f)
        if #f.members==0 then return false end
        if f.orbit then
            if leaving(f,p,dt) then return false end
            return moveOrbit(f,dt,p)
        end
        f.age=f.age+dt
        steerFromEdge(f,p,dt)
        if leaving(f,p,dt) then return false end
        local s,mur=f.s,f.s.murmur
        if not f.recover and mur and #f.members>=mur.minSize then
            f.turnTimer=f.turnTimer-dt
            if f.turnTimer<=0 then
                local direction=rng()<0.5 and -1 or 1
                f.target=f.yaw+direction*math.rad(value(mur.turnDegrees,rng))
                f.turnTimer=value(mur.interval,rng)
            end
        end
        -- Positive center speed; cap yaw speed by the outermost slot so it cannot reverse.
        local limit=math.min(0.58,0.36*f.speed/math.max(1,f.extent))
        local rate=clamp(wrap(f.target-f.yaw)*1.15,-limit,limit)
        f.turnRate=f.turnRate+(rate-f.turnRate)*math.min(1,dt*4)
        f.yaw=wrap(f.yaw+f.turnRate*dt)
        local foldTarget=1
        if mur and #f.members>=mur.minSize then
            foldTarget=1-mur.compression*(0.15+0.85*math.abs(f.turnRate)/limit)
        end
        -- Slow compression; the outer slot also keeps forward velocity during a turn.
        f.fold=f.fold+clamp((foldTarget-f.fold)*dt,
            -0.14*f.speed/math.max(1,f.extent)*dt,0.14*f.speed/math.max(1,f.extent)*dt)
        local sh,ch=sin(f.yaw),cos(f.yaw)
        local oldX,oldY=f.x,f.y
        f.x,f.y=f.x+sh*f.speed*dt,f.y+ch*f.speed*dt
        for _,m in ipairs(f.members) do
            local x,y=offset(f,m)
            if not api.canMove(p,x,y) then
                f.x,f.y=oldX,oldY
                f.recover=true
                f.target=heading(p.x-oldX,p.y-oldY)
                -- Keep the last safe placement until the next route is loadable.
                return true
            end
        end
        f.look=f.look-dt
        if f.look<=0 then
            f.look=c.routeInterval
            local localGround=api.height(f.x,f.y)
            if not validNumber(localGround) then
                f.x,f.y=oldX,oldY
                f.recover=true
                f.look=0
                f.target=heading(p.x-oldX,p.y-oldY)
                return true
            end
            -- Terrain is a floor, not the cruise target. Check each member's
            -- lane so it is not pulled down by valleys or raised by terrain
            -- the rest of the formation does not actually cross.
            local minimum, ahead = c.seaLevel, c.seaLevel
            local canopyNow,canopyAhead=-math.huge,-math.huge
            local leads={0.7,2.4,4.0}
            for _,m in ipairs(f.members) do
                local x,y=offset(f,m)
                local z=api.height(x,y)
                if not validNumber(z) then
                    f.x,f.y=oldX,oldY
                    f.recover=true
                    f.look=0
                    f.target=heading(p.x-oldX,p.y-oldY)
                    return true
                end
                minimum=math.max(minimum,z-m.layer+m.bob)
                canopyNow=math.max(canopyNow,M.treeFloor(api,p,s,x,y)-m.layer+m.bob)
                for _,lead in ipairs(leads) do
                    local xx,yy=x+sh*f.speed*lead,y+ch*f.speed*lead
                    local h=api.height(xx,yy)
                    if validNumber(h) then ahead=math.max(ahead,h-m.layer+m.bob) end
                    canopyAhead=math.max(canopyAhead,M.treeFloor(api,p,s,xx,yy)-m.layer+m.bob)
                end
            end
            -- Account for the lowest member even over featureless ocean.
            for _,m in ipairs(f.members) do
                minimum=math.max(minimum,c.seaLevel-m.layer+m.bob)
            end
            f.hardFloor=math.max(minimum+f.clearance,canopyNow+28)
            f.floor=math.max(ahead+f.clearance+90,f.hardFloor,canopyAhead+65)
        end
        -- Gentle climb/dip independent of the ground, in addition to individual bob.
        local flightTime=f.age-(f.levelStart or 0)
        local preferred=f.cruise+40*sin(flightTime*0.26)
        if f.floor>preferred+20 then
            f.clearHold=3.5
        else
            f.clearHold=math.max(0,(f.clearHold or 0)-dt)
        end
        local goal=math.max(preferred,f.floor)
        if f.clearHold>0 then goal=math.max(goal,f.z) end
        local vertical=clamp((goal-f.z)*0.95,-28,240)
        f.z=math.max(f.hardFloor or -math.huge,f.z+vertical*dt)
        for i=#f.members,1,-1 do
            local m=f.members[i]
            local x,y,z=offset(f,m)
            if not moveMember(f,m,x,y,z,dt,p) then
                if not api.validBird or not api.validBird(m.handle) then
                    release(m)
                    table.remove(f.members,i)
                else
                    f.recover=true
                    f.target=heading(p.x-f.x,p.y-f.y)
                end
            end
        end
        return #f.members>0
    end
    function self.update(dt)
        if not c.enabled or not validNumber(dt) or dt<=0 then return end
        dt=math.min(dt,0.15)
        local p=api.player(true,true)
        if not p then if previous then self.reset() end; return end
        local submerged=p.z<c.seaLevel-100
        local changedWorld=previous and previous.space~=p.space
        local resetPasses=previous and (changedWorld
            or d2(p.x,p.y,previous.x,previous.y)>c.teleportReset^2
            or abs(p.z-previous.z)>c.teleportReset)
        if not previous or resetPasses then sleep=value(c.firstDelay,rng) end
        previous=p
        for i=#flocks,1,-1 do
            local f=flocks[i]
            local leftLoadedArea=resetPasses and (not f.orbit or f.orbit.visit~=p.visit)
                and d2(p.x,p.y,f.x,f.y)>far2
            if leftLoadedArea then
                for _,m in ipairs(f.members) do
                    if d2(p.x,p.y,m.x,m.y)<far2 or api.canMove(p,m.x,m.y) then leftLoadedArea=false;break end
                end
            end
            if changedWorld or leftLoadedArea or not move(f,dt,p) then dropGroup(i) end
        end
        if submerged or resetPasses then cancelPending() end
        if submerged then return end
        sleep=sleep-dt
        if pending then
            servicePending(p,dt)
        elseif sleep<=0 then
            sleep=value(c.spawnDelay,rng)
            trySpawn(p)
        end
    end
    return self
end
return M
