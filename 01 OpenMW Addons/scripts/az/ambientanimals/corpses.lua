-- A dead bird is a normal engine actor. Only assist its vertical motion if
-- the engine leaves it suspended in mid-air; never replay or replace Death.
local M={}
function M.isKolibri(id)
    return id and id:lower():match("^az_amb_kolibri%d%d$")~=nil
end
function M.terrainState(id,z,ground)
    -- Kolibri fold down to the actor origin. Extra clearance lifts the
    -- whole bird, even if the last assisted step is only a few units.
    local clearance=M.isKolibri(id) and 0 or 3
    return {z=z,floor=ground and ground+clearance,tolerance=clearance}
end
function M.new(api)
    local pending={}
    local self={}
    function self.track(ref)
        if not ref then return end
        local key=api.corpseKey(ref)
        if key and not pending[key] then
            pending[key]={ref=ref,wait=0,speed=0}
        end
    end
    function self.pending()
        local out={}
        for _,b in pairs(pending) do
            if api.corpseKey(b.ref) then out[#out+1]=b.ref end
        end
        return out
    end
    function self.reset() pending={} end
    function self.update(dt)
        if not dt or dt<=0 then return end
        dt=math.min(dt,0.15)
        for key,b in pairs(pending) do
            local state=api.corpseState(b.ref)
            if not state then
                pending[key]=nil
            elseif state.floor~=nil then
                if state.grounded or state.z<=state.floor+(state.tolerance or 3) then
                    pending[key]=nil
                elseif not b.z then
                    b.z=state.z
                elseif not b.assist and state.z<b.z-1 then
                    -- Let native gravity and collision do the rest.
                    pending[key]=nil
                elseif not b.assist and b.wait<0.24 then
                    b.wait=b.wait+dt
                else
                    b.assist=true
                    b.speed=math.min(1350,b.speed+690*dt)
                    local nextZ=math.max(state.floor,math.min(b.z,state.z)-b.speed*dt)
                    if api.placeCorpse(b.ref,nextZ) then
                        b.z=nextZ
                        if nextZ==state.floor then pending[key]=nil end
                    else
                        pending[key]=nil
                    end
                end
            else
                b.unavailable=(b.unavailable or 0)+dt
                if b.unavailable>12 then pending[key]=nil end
            end
        end
    end
    return self
end
return M
