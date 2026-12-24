-- Driving effects (#742): dust behind the wheels, a burst on landing, the finish gate and its confetti. Visual only:
-- reads wheel contacts, velocities and the finish state in the render frame and never writes a body, a score or the
-- camera. Only on a level with a material, so the measuring stations keep their picture and their object counts.
local material=require 'main.terrain_perspective.material'
local M={
    DUST_MPS=2.5,      -- m/s of travel from which a rolling wheel raises dust
    SLIP_MPS=2.5,      -- m/s between tread and ground from which a spinning or locked wheel does
    LAND_AIR=.2,LAND_MPS=1.8, -- s without contact and m/s downwards for a landing burst
    WHEEL_Z=2,GATE_Z=-3.1,GATE_PPM=96,GATE_HEIGHT=4.6,GATE_SINK=.35,
    COLOURS={meadow={.66,.56,.40},quarry={.86,.68,.50},volcano={.50,.43,.47},city={.72,.71,.72},inca={.72,.62,.46},glacier={.92,.96,1},scrapyard={.60,.52,.46}}
}
-- Pure: whether a wheel on the ground raises dust. speed: chassis m/s along x; tread: m/s of the tread.
function M.dusty(grounded,speed,tread)
    return grounded and (math.abs(speed)>=M.DUST_MPS or math.abs(tread-speed)>=M.SLIP_MPS)
end
-- Pure: flight state of one wheel; true in the frame a real landing ends.
function M.landed(state,grounded,vy,dt)
    if not grounded then state.air=(state.air or 0)+dt;state.vy=math.min(state.vy or 0,vy);return false end
    local hit=(state.air or 0)>=M.LAND_AIR and (state.vy or 0)<=-M.LAND_MPS
    state.air,state.vy=0,0
    return hit
end
local function part(id,name) return msg.url(nil,id,name) end
local function wheels()
    local list={}
    for i=1,2 do list[i]={id=factory.create('#wheel_effects',vmath.vector3(0,0,M.WHEEL_Z)),on=false} end
    return list
end
-- The colour belongs to the playing instance: a constant set before play is lost.
local function play(e,w,name)
    local url=part(w.id,name)
    particlefx.play(url)
    for _,emitter in ipairs({'cloud','crumbs'}) do particlefx.set_constant(url,emitter,'tint',e.tint) end
end
-- The gate stands behind the road at the finish; returns its object, or nil where the plain line stays.
function M.gate(d)
    if not d.finish or not material.spec_for(d) then return nil end
    local scale=sys.get_config_number('physics.scale',.01)
    local p=d.finish.position
    return factory.create('#finish_gate',vmath.vector3(p[1]/scale,(p[2]+M.GATE_HEIGHT/2-M.GATE_SINK)/scale,M.GATE_Z),nil,nil,vmath.vector3(1/scale/M.GATE_PPM,1/scale/M.GATE_PPM,1))
end
function M.stop(self)
    for _,w in ipairs(self.effects and self.effects.wheels or {}) do
        for _,name in ipairs({'dust','land'}) do particlefx.stop(part(w.id,name),{clear=true}) end
        w.on,w.air,w.vy=false,0,0
    end
    if self.finish_gate then particlefx.stop(part(self.finish_gate,'confetti'),{clear=true}) end
end
function M.update(self,dt)
    local v=self.vehicle
    if not v or not v.ready or not self.station or not material.spec_for(self.station) then return end
    local e=self.effects
    if not e then
        local spec=material.spec_for(self.station)
        local c=M.COLOURS[spec.surface or spec.preset] or M.COLOURS.meadow
        e={wheels=wheels(),tint=vmath.vector4(c[1],c[2],c[3],1),resets=self.reset_count};self.effects=e
    end
    if e.resets~=self.reset_count then e.resets=self.reset_count;M.stop(self) end
    local feel=require 'main.game.feel'
    local radius=feel.values.wheel_radius_m/sys.get_config_number('physics.scale',.01)
    local velocity=b2d.body.get_linear_velocity(v.chassis)
    local speed,fall=feel.metres(velocity.x),feel.metres(velocity.y)
    for i,w in ipairs(e.wheels) do
        local p=go.get_position(v.ids[i])
        go.set_position(vmath.vector3(p.x,p.y-radius*.9,M.WHEEL_Z),w.id)
        local grounded=#b2d.body.get_contact_data(v.wheels[i])>0
        local on=M.dusty(grounded,speed,-feel.metres(b2d.body.get_angular_velocity(v.wheels[i])*radius))
        if on~=w.on then
            w.on=on
            if on then play(e,w,'dust') else particlefx.stop(part(w.id,'dust')) end
        end
        if M.landed(w,grounded,fall,dt) then play(e,w,'land') end
    end
    local finished=self.finish_count or 0
    if self.finish_gate and e.finished and finished>e.finished then particlefx.play(part(self.finish_gate,'confetti')) end
    e.finished=finished
end
return M
