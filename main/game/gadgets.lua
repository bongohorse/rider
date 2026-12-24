-- Course objects in a running session (#689-#693). Defold owns every body; mechanisms.lua calls this
-- module from the same places as crates, plates and gates: spawn in setup, attach once the terrain body
-- exists, reset and fixed inside the owner's tick. The seed shape of the two templates is replaced by
-- the shape the course declares, so one template serves every size.
-- The engine reads the seed shape of every body that is not static in the first step after it was made, so
-- attach waits for that step, and a running belt has a kinematic template of its own (engine pitfall 12).
local kinds=require 'main.game.gadget_kinds'
local logic=require 'main.game.gadget_logic'
local looks=require 'main.game.gadget_look'
local M={}
local function scale() return sys.get_config_number('physics.scale',.01) end
local function vector(u,v) local k=scale();return vmath.vector3(u/k,v/k,0) end
local function pose(o) local _,_,a=kinds.axes(o);return vector(o.position[1],o.position[2]),a end
-- A conveyor with a speed: its body is a moving surface.
local function running(o) return o.kind=='conveyor' and kinds.get(o,'speed')~=0 end
function M.spawn(list)
    local s={list=list,items={},logic=logic.new(list)}
    local ok,err=pcall(function()
        for _,o in ipairs(list) do
            local def=kinds.KINDS[o.kind];local item={spec=o,kind=o.kind,body_type=def.body};s.items[#s.items+1]=item
            if def.body then
                local p,a=pose(o);p.z=.2
                item.id=factory.create(def.body=='dynamic' and '#gadget_body' or running(o) and '#gadget_belt' or '#gadget_static',p,vmath.quat_rotation_z(a))
            end
            if def.body=='dynamic' then looks.wear(msg.url(nil,item.id,'sprite'),looks.parts(o)[1]) end
            item.look=looks.create(o,def.body=='dynamic' and 2 or 1)
        end
    end)
    if not ok then M.remove(s);error(err) end
    return s
end
function M.waits(s,steps) return steps<1 end
local function shape(item)
    local o,values=item.spec,item.body_type=='dynamic' and kinds.body(item.spec) or {friction=.8,bounce=0}
    -- Only the seed is on the body here; it goes first, because a shape index may change on creation.
    assert(#b2d.body.get_shapes(item.body)==1,'Course object template must hold one seed shape')
    b2d.body.destroy_shape(item.body,1)
    local d={density=1,friction=values.friction,restitution=values.bounce,filter={category_bits=1,mask_bits=1,group_index=0}}
    if item.kind=='ball' or item.kind=='barrel' then d.type=b2d.shape.SHAPE_TYPE_CIRCLE;d.radius=kinds.get(o,'radius')/scale()
    else
        d.type=b2d.shape.SHAPE_TYPE_POLYGON;d.vertices={}
        for i,p in ipairs(kinds.corners(o)) do d.vertices[i]=vector(p[1],p[2]) end
    end
    local info=b2d.body.create_shape(item.body,d)
    b2d.shape.set_friction(info.shape_id,values.friction);b2d.shape.set_restitution(info.shape_id,values.bounce)
    b2d.shape.enable_sensor_events(info.shape_id,true)
    if values.mass then
        local md=b2d.body.get_mass_data(item.body);assert(md.mass>0,'Course object has no mass')
        md.inertia=md.inertia*values.mass/md.mass;md.mass=values.mass;b2d.body.set_mass_data(item.body,md)
        assert(math.abs(b2d.body.get_mass(item.body)-values.mass)<.01*values.mass,'Course object mass differs from its settings')
        if item.kind=='box' then item.half={kinds.get(o,'width')/2,kinds.get(o,'height')/2} elseif item.kind~='seesaw' then item.radius=kinds.get(o,'radius') end
    end
end
-- A running belt is a kinematic body that starts every tick at its place with the belt's speed. It never gets
-- anywhere, but whatever lies on it feels a moving surface, so Box2D's own friction carries it.
local function belt(item,on)
    local p,a=pose(item.spec);local v=on and kinds.get(item.spec,'speed') or 0
    b2d.body.set_transform(item.body,p,a);b2d.body.set_linear_velocity(item.body,vector(v*math.cos(a),v*math.sin(a)))
end
local function hinge(s,item)
    local o=item.spec;local origin=b2d.body.get_position(s.terrain);local p=vector(o.position[1],o.position[2])
    local limit=kinds.get(o,'limit')
    -- collide_connected: the terrain body holds the ground the plank rests on (as in seesaw.lua).
    item.joint=b2d.joint.create_revolute(s.terrain,item.body,{local_anchor_a=vmath.vector3(p.x-origin.x,p.y-origin.y,0),local_anchor_b=vmath.vector3(),
        reference_angle=0,enable_limit=true,lower_angle=-limit,upper_angle=limit,enable_motor=false,enable_spring=false,collide_connected=true})
    assert(b2d.joint.is_valid(item.joint),'Seesaw joint unavailable')
end
-- crates: the crate bodies of mechanisms.lua, which zones move as well.
function M.attach(s,terrain,vehicle,crates)
    s.terrain=terrain;s.vehicle=vehicle;s.bodies={};s.belts={}
    for _,item in ipairs(s.items) do if item.id then
        item.body=b2d.get_body(msg.url(nil,item.id,'body'));assert(b2d.body.is_valid(item.body),'Course object body unavailable')
        shape(item)
        if item.kind~='seesaw' and item.body_type=='dynamic' then s.bodies[#s.bodies+1]={key=item.spec.id,body=item.body,radius=item.radius,half=item.half} end
        if running(item.spec) then s.belts[#s.belts+1]=item end
    end end
    for _,c in ipairs(crates or {}) do s.bodies[#s.bodies+1]={key=c.spec.id,body=c.body,half={.6,.6}} end
    s.wheel=require('main.game.feel').values.wheel_radius_m
    s.ready=true
end
-- Before every other body moves: joints go, bodies return to their start, joints come back (D9).
function M.reset(s)
    for _,item in ipairs(s.items) do if item.joint then local old=item.joint;b2d.joint.destroy(old);assert(not b2d.joint.is_valid(old),'Stale seesaw joint survived');item.joint=nil end end
    for _,item in ipairs(s.items) do if item.body_type=='dynamic' then
        local p,a=pose(item.spec)
        b2d.body.set_active(item.body,false)
        go.set_position(vmath.vector3(p.x,p.y,.2),item.id);go.set_rotation(vmath.quat_rotation_z(a),item.id)
        b2d.body.set_transform(item.body,p,a);b2d.body.set_linear_velocity(item.body,vmath.vector3());b2d.body.set_angular_velocity(item.body,0)
        b2d.body.set_active(item.body,true)
        -- A fresh sleep timer (engine pitfall 9).
        b2d.body.set_awake(item.body,false);b2d.body.set_awake(item.body,true)
        local at=b2d.body.get_position(item.body)
        assert(math.abs(at.x-p.x)<.01 and math.abs(at.y-p.y)<.01 and vmath.length(b2d.body.get_linear_velocity(item.body))<.001,'Noncanonical course object reset')
        if item.kind=='seesaw' then hinge(s,item) end
    end end
    for _,item in ipairs(s.belts) do belt(item,false) end
    for _,item in ipairs(s.items) do item.look.out=0;looks.place(item.look,item.spec) end
    logic.reset(s.logic);s.launches=0
end
local function sample(body,radius,half)
    local k=scale();local p,v=b2d.body.get_position(body),b2d.body.get_linear_velocity(body)
    return {x=p.x*k,y=p.y*k,vx=v.x*k,vy=v.y*k,r=radius,w=half and half[1],h=half and half[2],a=half and b2d.body.get_angle(body)}
end
local function push(body,dx,dy)
    local k=scale();local v=b2d.body.get_linear_velocity(body)
    b2d.body.set_awake(body,true);b2d.body.set_linear_velocity(body,vmath.vector3(v.x+dx/k,v.y+dy/k,0))
end
-- One decision per physics tick. The velocity change is the same for the chassis and both wheels, so a
-- zone never works against the suspension.
function M.fixed(s,dt,active)
    if not s.ready or #s.logic.list==0 then return end
    for _,item in ipairs(s.belts) do belt(item,active) end
    if not active then s.logic.motor_off=false;return end
    local v=s.vehicle
    local groups={{key='vehicle',vehicle=true,bodies={v.chassis,v.wheels[1],v.wheels[2]},parts={sample(v.chassis),sample(v.wheels[1],s.wheel),sample(v.wheels[2],s.wheel)}}}
    for _,b in ipairs(s.bodies) do groups[#groups+1]={key=b.key,slides=b.half~=nil,bodies={b.body},parts={sample(b.body,b.radius,b.half)}} end
    logic.tick(s.logic,dt,groups)
    for _,g in ipairs(groups) do if g.dx~=0 or g.dy~=0 then for _,body in ipairs(g.bodies) do push(body,g.dx,g.dy) end end end
    for _,item in ipairs(s.items) do if s.logic.fired[item.spec.id] then item.look.out=1;s.launches=s.launches+1 end end
end
-- The ID of a loose body, for plates.
function M.actor(s,body) for _,b in ipairs(s.bodies or {}) do if b.body==body then return b.key end end end
function M.motor_off(s) return s.logic.motor_off end
function M.update(s,dt) for _,item in ipairs(s.items) do looks.animate(item.look,item.spec,dt) end end
function M.state(s)
    local list={}
    for i,item in ipairs(s.items) do
        local t={id=item.spec.id,kind=item.kind}
        if item.body_type=='dynamic' then
            local p=sample(item.body);t.x,t.y,t.vx,t.vy=p.x,p.y,p.vx,p.vy;t.angle=b2d.body.get_angle(item.body);t.mass=b2d.body.get_mass(item.body);t.joints=#b2d.body.get_joints(item.body)
        elseif running(item.spec) then local p=sample(item.body);t.x,t.y=p.x,p.y end
        list[i]=t
    end
    return {objects=list,motor_off=s.logic.motor_off,launches=s.launches or 0,wheel=s.wheel}
end
function M.remove(s)
    for _,item in ipairs(s.items) do
        if item.look then looks.remove(item.look) end
        if item.id then go.delete(item.id) end
    end
    s.items={};s.ready=false;s.vehicle=nil;s.terrain=nil
end
return M
