-- Counts are per visit to the player's exterior cell, not per render radius or time window.
local M={}
local species={"butterfly","moth","fairywing"}
local pi,tau=math.pi,2*math.pi
local sin,cos,sqrt,abs,exp=math.sin,math.cos,math.sqrt,math.abs,math.exp
local max,min=math.max,math.min
local function clamp(n,a,b) return max(a,min(b,n)) end
local function valid(n) return type(n)=="number" and n==n and abs(n)<math.huge end
local function value(range,rng) return range[1]+rng()*(range[2]-range[1]) end
local function matches(id,list)
    for _,p in ipairs(list) do if id:find(p) then return true end end
    return false
end
function M.anchorKind(config,id,light)
    if type(id)~="string" then return nil end
    id=id:lower()
    if light then
        if light.radius and light.radius>=config.minLightRadius and not light.isNegative
            and not light.isOffByDefault and not matches(id,config.excludeLightPatterns) then return "light" end
        return nil
    end
    if matches(id,config.flowerPatterns) then return "flower" end
    if matches(id,config.bushPatterns) then return "bush" end
end
function M.isFairywing(id)
    return type(id)=="string" and id:lower():match("^az_amb_kolibri0[1-3]$")~=nil
end
function M.harvestBlocked(id,dead)
    return M.isFairywing(id) and not dead
end
function M.wingId(recordId)
    if type(recordId)~="string" then return nil end
    local variety=recordId:lower():match("^az_amb_butterfly(0[1-6])$")
    if variety then return "t_ingcrea_butterflywingcyr_"..variety end
    variety=recordId:lower():match("^az_amb_moth(0[1-6])$")
    if variety=="01" then return "t_ingcrea_moonmothwing_01" end
    if variety then return "t_ingcrea_mothwingcyr_"..variety end
end
function M.variety(dominant,count,chance,rng)
    if not dominant then return 1+math.floor(rng()*count) end
    if count<=1 or chance<=0 or rng()>=chance then return dominant end
    local other=1+math.floor(rng()*(count-1))
    return other>=dominant and other+1 or other
end
local function heading(x,y)
    if math.atan2 then return math.atan2(x,y) end
    if y>0 then return math.atan(x/y) end
    if y<0 then return math.atan(x/y)+(x>=0 and pi or -pi) end
    return x>=0 and pi/2 or -pi/2
end
local function wrap(a) return (a+pi)%tau-pi end
local function dist2(x,y,xx,yy) return (x-xx)^2+(y-yy)^2 end
local function validate(c)
    local function bound(v,a,b,name)
        assert(valid(v) and v>=a and v<=b, "Lyithdonea Insects: invalid "..name)
    end
    local function range(v,a,b,name)
        assert(type(v)=="table","Lyithdonea Insects: invalid "..name)
        bound(v[1],a,b,name);bound(v[2],v[1],b,name)
    end
    local function cap(v,a,b,name)
        bound(v,a,b,name)
        assert(v%1==0,"Lyithdonea Insects: non-integer "..name)
    end
    cap(c.maxPerCell,0,30,"maxPerCell")
    bound(c.spawnRadius,150,4500,"spawnRadius")
    bound(c.minPlayerDistance,0,c.spawnRadius-50,"minPlayerDistance")
    bound(c.cameraSpawnMargin or 120,0,600,"cameraSpawnMargin")
    bound(c.maxPlayerHeightDifference,50,2500,"maxPlayerHeightDifference")
    bound(c.firstDelay,0,60,"firstDelay")
    bound(c.spawnInterval,0.15,120,"spawnInterval")
    bound(c.anchorRefresh,1,120,"anchorRefresh")
    bound(c.minLightRadius,1,4096,"minLightRadius")
    bound(c.flowerChance,0,1,"flowerChance")
    bound(c.groupRadius,10,1500,"groupRadius")
    assert(type(c.groupSizeWeights)=="table","Lyithdonea Insects: invalid groupSizeWeights")
    cap(#c.groupSizeWeights,1,10,"groupSizeWeights length")
    local totalWeight=0
    for i,w in ipairs(c.groupSizeWeights) do
        bound(w,0,10000,"groupSizeWeights["..i.."]")
        totalWeight=totalWeight+w
    end
    assert(totalWeight>0,"Lyithdonea Insects: groupSizeWeights must have a positive weight")
    bound(c.mixedVarietyChance,0,1,"mixedVarietyChance")
    for _,list in ipairs({c.flowerPatterns,c.bushPatterns,c.excludeLightPatterns}) do
        for _,p in ipairs(list) do assert(pcall(string.find,"",p),"Lyithdonea Insects: invalid anchor pattern") end
    end
    for _,name in ipairs(species) do
        local s=c[name]
        cap(s.maxPerCell,0,30,name..".maxPerCell")
        cap(s.maxPerAnchor,1,10,name..".maxPerAnchor")
        range(s.radius,10,350,name..".radius")
        range(s.height,0,550,name..".height")
        range(s.scale,0.15,3,name..".scale")
        if name=="fairywing" then
            range(s.hoverSeconds,0.25,30,name..".hoverSeconds")
            range(s.dartSeconds,0.15,2,name..".dartSeconds")
            range(s.dartDistance,15,700,name..".dartDistance")
            bound(s.hoverBob,0,12,name..".hoverBob")
        else
            range(s.targetSeconds,0.15,8,name..".targetSeconds")
            range(s.speed,10,450,name..".speed")
        end
        bound(s.clearance,10,200,name..".clearance")
        bound(s.turnRate,1,35,name..".turnRate")
        bound(s.yawOffset,-tau,tau,name..".yawOffset")
        assert(type(s.records)=="table" and #s.records>0,"Lyithdonea Insects: no "..name.." records")
        for _,id in ipairs(s.records) do
            assert(type(id)=="string" and id:match("^az_amb_[a-z0-9_]+$"),"Lyithdonea Insects: use reserved az_amb_ records")
        end
        for _,h in ipairs(s.hours or {}) do
            bound(h[1],0,24,name..".hours");bound(h[2],0,24,name..".hours")
        end
    end
end
function M.new(api,c,seaLevel,hourAllowed,rng)
    validate(c)
    rng=rng or math.random
    local self={}
    local cell, insects, anchors, used, dominant, totals, groups, sleep, refresh, nextSpecies
    local function resetState()
        cell,insects,anchors,used,dominant,totals=nil,{},{},{insect={},fairywing={}},{},{all=0,butterfly=0,moth=0,fairywing=0}
        groups={}
        sleep,refresh,nextSpecies=0,0,1
    end
    resetState()
    function self.reset(forget)
        if not forget then
            for _,b in ipairs(insects) do api.remove(b.handle) end
        end
        resetState()
    end
    function self.handles()
        local out={}
        for i,b in ipairs(insects) do out[i]=b.handle end
        return out
    end
    function self.take(ref)
        if not api.matchesInsect then return false end
        for i,b in ipairs(insects) do
            if b.name~="fairywing" and api.matchesInsect(b.handle,ref) then
                -- Reserve the harvest before touching inventory; repeated activations pay nothing.
                table.remove(insects,i)
                return true
            end
        end
        return false
    end
    local function bounds(p,x,y)
        return clamp(x,p.gx*8192+14,(p.gx+1)*8192-14),
               clamp(y,p.gy*8192+14,(p.gy+1)*8192-14)
    end
    local function pick(pool,p)
        local total=0
        for _,a in ipairs(pool) do
            total=total+a.weight
        end
        local roll=rng()*total
        for _,a in ipairs(pool) do
            roll=roll-a.weight
            if roll<0 then return a.anchor end
        end
    end
    local function hidden(p,x,y,z)
        -- Unknown or stale view is not permission to spawn. Reuse the actual camera,
        -- not character heading (which can differ in third person).
        return api.lookAway and api.lookAway(p,x,y,z,c.cameraSpawnMargin or 120)==true
    end
    local function groupAt(a)
        local nearest,best=nil,c.groupRadius^2
        for _,g in ipairs(groups) do
            local d=dist2(a.x,a.y,g.x,g.y)+(a.z-g.z)^2
            if d<=best then nearest,best=g,d end
        end
        return nearest
    end
    local function groupLimit()
        local total=0
        for _,weight in ipairs(c.groupSizeWeights) do total=total+weight end
        local roll=rng()*total
        for size,weight in ipairs(c.groupSizeWeights) do
            roll=roll-weight
            if roll<0 then return size end
        end
        return #c.groupSizeWeights
    end
    local function choose(name,s,p)
        local quota=used[name=="fairywing" and "fairywing" or "insect"]
        local flower,bush,light={},{},{}
        for _,a in ipairs(anchors) do
            local d=dist2(p.x,p.y,a.x,a.y)
            local pool=(name=="moth" and a.kind=="light" and light)
                or (name~="moth" and (a.kind=="flower" and flower or a.kind=="bush" and bush))
            if pool and (quota[a.key] or 0)<s.maxPerAnchor and
                d>=c.minPlayerDistance^2 and d<=c.spawnRadius^2
                and abs(a.z-p.z)<=c.maxPlayerHeightDifference and a.z>=seaLevel-24
                and hidden(p,a.x,a.y,a.z+(s.height[1]+s.height[2])*0.5) then
                local group=groupAt(a)
                if not group or group.count<group.limit then
                    pool[#pool+1]={anchor=a,weight=1/(1+sqrt(d)/350)}
                end
            end
        end
        if name=="moth" then return pick(light,p) end
        if #flower>0 and (#bush==0 or rng()<c.flowerChance) then return pick(flower,p) end
        return pick(bush,p)
    end
    local function spawn(name,p)
        local s=c[name]
        if not api.ready(s) then return false end
        local a=choose(name,s,p)
        if not a then return false end
        local phase=rng()*tau
        local radius=value(s.radius,rng)
        local x,y=bounds(p,a.x+sin(phase)*radius,a.y+cos(phase)*radius)
        if dist2(x,y,p.x,p.y)<c.minPlayerDistance^2 then return false end
        local land=api.height(x,y)
        if not valid(land) then return false end
        local h=value(s.height,rng)
        local z=max(a.z+h,land+s.clearance,seaLevel+s.clearance)
        -- Offset/clamping can put a candidate back in the view even if its anchor
        -- was hidden. Check again at the point where the actor will actually appear.
        if z>a.z+s.height[2]+100 or not hidden(p,x,y,z) then return false end
        local direction=rng()<0.5 and -1 or 1
        local yaw=phase+direction*pi/2
        local localBird=name=="fairywing"
        local variantKey=(localBird and "fairywing:" or "insect:")..a.key
        local variety=M.variety(dominant[variantKey],#s.records,c.mixedVarietyChance,rng)
        local handle=api.spawn(s.records[variety],x,y,z,
            yaw+s.yawOffset,value(s.scale,rng),p)
        if not handle then return false end
        local group=groupAt(a)
        if not group then
            -- Roll once after the first successful birth; retries, harvests, and
            -- day/night changes must not refill the group's budget during this visit.
            group={x=a.x,y=a.y,z=a.z,count=0,limit=groupLimit()}
            groups[#groups+1]=group
        end
        group.count=group.count+1
        dominant[variantKey]=dominant[variantKey] or variety
        insects[#insects+1]={handle=handle,s=s,name=name,x=x,y=y,z=z,yaw=yaw,
            ax=a.x,ay=a.y,az=a.z,age=0,angle=phase,phase=rng()*tau,dir=direction,
            targetDir=direction,radius=radius,wantRadius=radius,h=h,wantH=h,
            floor=max(land,seaLevel)+s.clearance,look=0,retarget=0,dx=x,dy=y,
            speed=not localBird and value(s.speed,rng) or nil,tx=x,ty=y,vx=0,vy=0,
            hover=localBird and value(s.hoverSeconds,rng) or nil,hoverZ=z}
        totals[name]=totals[name]+1
        if not localBird then totals.all=totals.all+1 end
        local quota=used[localBird and "fairywing" or "insect"]
        quota[a.key]=(quota[a.key] or 0)+1
        if c.debug and api.log then
            api.log(string.format("spawn %s at %s (cell visit %d/%d)",name,a.kind,totals.all,c.maxPerCell))
        end
        return true
    end
    local function startDart(b,p)
        local s=b.s
        for _=1,8 do
            local a,r=rng()*tau,value(s.radius,rng)
            local x,y=bounds(p,b.ax+sin(a)*r,b.ay+cos(a)*r)
            local d=sqrt(dist2(x,y,b.x,b.y))
            if d>=s.dartDistance[1] and d<=s.dartDistance[2] then
                local land=api.height(x,y)
                if valid(land) then
                    local z=max(b.az+value(s.height,rng),max(land,seaLevel)+s.clearance)
                    if z<=b.az+s.height[2]+100 then
                        local distance=sqrt(d*d+(z-b.z)^2)
                        local t=clamp(distance/s.dartDistance[2],0,1)
                        b.dart={x0=b.x,y0=b.y,z0=b.z,x=x,y=y,z=z,elapsed=0,
                            yaw=heading(x-b.x,y-b.y),
                            seconds=s.dartSeconds[1]+t*(s.dartSeconds[2]-s.dartSeconds[1])}
                        return true
                    end
                end
            end
        end
        return false
    end
    local function animateFairywing(b,dt,p)
        local s=b.s
        b.age=b.age+dt
        if not b.dart then
            b.hover=b.hover-dt
            if b.hover<=0 and not startDart(b,p) then
                b.hover=value(s.hoverSeconds,rng)
            end
        end
        local x,y,z=b.x,b.y,b.z
        local dart=b.dart
        if dart then
            dart.elapsed=dart.elapsed+dt
            local t=min(1,dart.elapsed/dart.seconds)
            local u=t*t*(3-2*t) -- accelerate and brake without carrying drift into the hover
            x,y=dart.x0+(dart.x-dart.x0)*u,dart.y0+(dart.y-dart.y0)*u
            local land=api.height(x,y)
            if valid(land) then b.floor=max(land,seaLevel)+s.clearance end
            z=max(b.floor,dart.z0+(dart.z-dart.z0)*u)
            b.yaw=wrap(b.yaw+clamp(wrap(dart.yaw-b.yaw),-s.turnRate*dt,s.turnRate*dt))
            if t==1 then
                b.dart=nil
                b.hover=value(s.hoverSeconds,rng)
                b.hoverZ=z
            end
        else
            -- Stay in place and don't steer into the tiny vertical hover bob.
            local target=max(b.floor,b.hoverZ+s.hoverBob*sin(b.age*3.1+b.phase))
            z=max(b.floor,b.z+(target-b.z)*(1-exp(-6*dt)))
        end
        if not api.move(b.handle,x,y,z,b.yaw+s.yawOffset,0,p) then return false end
        b.x,b.y,b.z=x,y,z
        return true
    end
    local function animate(b,dt,p)
        if b.name=="fairywing" then return animateFairywing(b,dt,p) end
        local s=b.s
        b.age,b.retarget=b.age+dt,b.retarget-dt
        if b.retarget<=0 then
            b.retarget=value(s.targetSeconds,rng)
            b.wantH=value(s.height,rng)
            b.wantRadius=value(s.radius,rng)
            b.speed=value(s.speed,rng)
            if b.name~="moth" then
                local a=rng()*tau
                b.tx,b.ty=bounds(p,b.ax+sin(a)*b.wantRadius,b.ay+cos(a)*b.wantRadius)
            elseif rng()<0.24 then
                b.targetDir=-b.targetDir
            end
        end
        b.h=b.h+(b.wantH-b.h)*(1-exp(-2.8*dt))
        local targetX,targetY
        if b.name=="moth" then
            b.dir=b.dir+(b.targetDir-b.dir)*(1-exp(-4*dt))
            b.radius=b.radius+(b.wantRadius-b.radius)*(1-exp(-3*dt))
            b.angle=wrap(b.angle+dt*b.dir*b.speed/max(30,b.radius))
            local r=b.radius+8*sin(b.age*4.4+b.phase)
            targetX,targetY=b.ax+sin(b.angle)*r,b.ay+cos(b.angle)*r
        else
            targetX,targetY=b.tx+9*sin(b.age*6+b.phase),b.ty+1.3*9*cos(b.age*5+b.phase)
        end
        targetX,targetY=bounds(p,targetX,targetY)
        local dx,dy=targetX-b.x,targetY-b.y
        local distance=sqrt(dx^2+dy^2)
        local speed=min(b.speed,max(0,4.5*distance))
        local k=1-exp(-7*dt)
        if distance>0.01 then
            b.vx=b.vx+(dx/distance*speed-b.vx)*k
            b.vy=b.vy+(dy/distance*speed-b.vy)*k
        end
        local x,y=bounds(p,b.x+b.vx*dt,b.y+b.vy*dt)
        b.look=b.look-dt
        if b.look<=0 then
            b.look=0.16
            local land=api.height(x,y)
            if valid(land) then b.floor=max(land,seaLevel)+s.clearance end
        end
        local flutter=sin(b.age*(b.name=="butterfly" and 8 or 10)+b.phase)*7
        local zz=max(b.floor,b.az+b.h+flutter)
        local z=max(b.floor,b.z+(zz-b.z)*(1-exp(-5*dt)))
        if dist2(x,y,b.x,b.y)>0.0025 then
            local target=heading(x-b.x,y-b.y)
            b.yaw=wrap(b.yaw+clamp(wrap(target-b.yaw),-s.turnRate*dt,s.turnRate*dt))
        end
        if not api.move(b.handle,x,y,z,b.yaw+s.yawOffset,0,p) then return false end
        b.x,b.y,b.z=x,y,z
        return true
    end
    function self.update(dt)
        if not c.enabled or not valid(dt) or dt<=0 then return end
        dt=min(dt,0.15)
        local p=api.player(true)
        if not p then if cell then self.reset() end; return end
        if p.visit~=cell then self.reset(); cell=p.visit; sleep=c.firstDelay end
        for i=#insects,1,-1 do
            local b=insects[i]
            if not animate(b,dt,p) then api.remove(b.handle);table.remove(insects,i) end
        end
        if p.z<seaLevel-45 then return end
        refresh,sleep=refresh-dt,sleep-dt
        if sleep>0 or (api.birthReady and not api.birthReady()) then return end
        sleep=c.spawnInterval
        if api.spawnAllowed and not api.spawnAllowed(p) then return end
        local eligible={}
        for i,name in ipairs(species) do
            local s=c[name]
            eligible[i]=s.enabled~=false and totals[name]<s.maxPerCell
                and (name=="fairywing" or totals.all<c.maxPerCell) and hourAllowed(p.hour,s.hours)
        end
        if not (eligible[1] or eligible[2] or eligible[3]) then return end
        if refresh<=0 then anchors=api.insectAnchors(p,c,M.anchorKind);refresh=c.anchorRefresh end
        for attempt=0,#species-1 do
            local i=(nextSpecies+attempt-1)%#species+1
            if eligible[i] and spawn(species[i],p) then
                nextSpecies=i%#species+1
                return
            end
        end
        nextSpecies=nextSpecies%#species+1
    end
    return self
end
return M
