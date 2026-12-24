-- Course objects in a running session (#689-#697). Defold owns every body; mechanisms.lua calls this
-- module from the same places as crates, plates and gates: spawn in setup, attach once the terrain body
-- exists, reset and fixed inside the owner's tick. gadget_kinds.lua says which bodies (pieces) and joints
-- an object has. The seed shape of the two templates is replaced by the shape of the piece, so one
-- template serves every size.
-- The engine reads the seed shape of every body that is not static in the first step after it was made, so
-- attach waits for that step, and a running belt has a kinematic template of its own (engine pitfall 12).
local kinds=require 'main.game.gadget_kinds'
local logic=require 'main.game.gadget_logic'
local breaks=require 'main.game.gadget_break'
local looks=require 'main.game.gadget_look'
local spans=require 'main.game.gadget_spans'
local M={DAMPING={bridge={.25,1.5}}}
local function scale() return sys.get_config_number('physics.scale',.01) end
local function vector(u,v,z) local k=scale();return vmath.vector3(u/k,v/k,z or 0) end
local function fragile(o) return kinds.KINDS[o.kind].body~=nil and kinds.field(o.kind,'breaks')~=nil and kinds.get(o,'breaks')~='never' end
-- A conveyor with a speed: its body is a moving surface.
local function running(o) return o.kind=='conveyor' and kinds.get(o,'speed')~=0 end
function M.spawn(list)
    local s={list=list,items={},logic=logic.new(list),debris={}}
    local ok,err=pcall(function()
        for _,o in ipairs(list) do
            local item={spec=o,kind=o.kind,body_type=kinds.body_type(o),parts={},joints={}};s.items[#s.items+1]=item
            local parts=looks.parts(o);local dynamic=item.body_type=='dynamic'
            if item.body_type then for i,p in ipairs(kinds.pieces(o)) do
                local part={piece=p,z=dynamic and parts[i].z or .2};item.parts[i]=part
                part.id=factory.create(dynamic and '#gadget_body' or running(o) and '#gadget_belt' or '#gadget_static',vector(p.x,p.y,part.z),vmath.quat_rotation_z(p.angle))
                if dynamic then looks.wear(msg.url(nil,part.id,'sprite'),parts[i]) end
                if fragile(o) then part.strength=breaks.new() end
            end end
            item.look=looks.create(o,dynamic and #item.parts+1 or 1)
        end
    end)
    if not ok then M.remove(s);error(err) end
    return s
end
function M.waits(s,steps) return steps<1 end
local function shape(item,part)
    local p=part.piece
    -- Only the seed is on the body here; it goes first, because a shape index may change on creation.
    assert(#b2d.body.get_shapes(part.body)==1,'Course object template must hold one seed shape')
    b2d.body.destroy_shape(part.body,1)
    local friction,bounce=p.friction or .8,p.bounce or 0
    local d={density=1,friction=friction,restitution=bounce,filter={category_bits=1,mask_bits=1,group_index=0}}
    if p.radius then d.type=b2d.shape.SHAPE_TYPE_CIRCLE;d.radius=p.radius/scale()
    else
        d.type=b2d.shape.SHAPE_TYPE_POLYGON;d.vertices={}
        for i,q in ipairs(p.corners) do d.vertices[i]=vector(q[1],q[2]) end
    end
    local info=b2d.body.create_shape(part.body,d)
    b2d.shape.set_friction(info.shape_id,friction);b2d.shape.set_restitution(info.shape_id,bounce)
    b2d.shape.enable_sensor_events(info.shape_id,true)
    if item.body_type=='dynamic' then
        local md=b2d.body.get_mass_data(part.body);assert(md.mass>0,'Course object has no mass')
        md.inertia=md.inertia*p.mass/md.mass;md.mass=p.mass;b2d.body.set_mass_data(part.body,md)
        assert(math.abs(b2d.body.get_mass(part.body)-p.mass)<.01*p.mass,'Course object mass differs from its settings')
        local damping=M.DAMPING[item.kind]
        if damping then b2d.body.set_linear_damping(part.body,damping[1]);b2d.body.set_angular_damping(part.body,damping[2]) end
    end
end
-- A running belt is a kinematic body that starts every tick at its place with the belt's speed. It never gets
-- anywhere, but whatever lies on it feels a moving surface, so Box2D's own friction carries it.
local function belt(item,on)
    local part=item.parts[1];local p,a=part.piece,part.piece.angle;local v=on and kinds.get(item.spec,'speed') or 0
    b2d.body.set_transform(part.body,vector(p.x,p.y),a);b2d.body.set_linear_velocity(part.body,vector(v*math.cos(a),v*math.sin(a)))
end
-- A world point in the axes of a piece (or of the terrain body) at its start.
local function anchor(s,item,index,x,y)
    if index==0 then local origin=b2d.body.get_position(s.terrain);local p=vector(x,y);return s.terrain,vmath.vector3(p.x-origin.x,p.y-origin.y,0) end
    local p=item.parts[index].piece;local c,sn=math.cos(p.angle),math.sin(p.angle);local dx,dy=x-p.x,y-p.y
    return item.parts[index].body,vector(dx*c+dy*sn,-dx*sn+dy*c)
end
-- The ends of a chain at the start: each on the body it lies on, in that body's axes, or at a place in the world.
local function tie(s,item)
    item.ends={}
    for i,p in ipairs(kinds.ends(item.spec)) do
        local index,piece,pose=kinds.grab(s.things,p[1],p[2]);local e={x=p[1],y=p[2]};item.ends[i]=e
        if index then
            local owner=s.owners[index];e.part=owner.parts and owner.parts[piece];e.body=e.part and e.part.body or owner.body
            e.moves=owner.body_type~='static';e.id=owner.id;e.u,e.v=pose.u,pose.v
        end
    end
end
-- A chain pulls when it is taut and does nothing before: a distance joint with an upper limit only. Box2D lets the
-- length free between the limits when its spring is on; the spring has no strength.
local function chain(s,item,j)
    local a,b=item.ends[1],item.ends[2]
    a.gone,b.gone=nil,nil
    if a.body==b.body or not (a.moves or b.moves) then return end
    local origin=b2d.body.get_position(s.terrain)
    local function at(e) if e.body then return e.body,vector(e.u,e.v) end;local p=vector(e.x,e.y);return s.terrain,vmath.vector3(p.x-origin.x,p.y-origin.y,0) end
    local ba,la=at(a);local bb,lb=at(b);local l=j.rope/scale()
    local handle=b2d.joint.create_distance(ba,bb,{local_anchor_a=la,local_anchor_b=lb,length=l,min_length=0,max_length=l,enable_spring=true,hertz=0,damping_ratio=0,enable_limit=true,enable_motor=false,collide_connected=true})
    assert(b2d.joint.is_valid(handle),'Chain joint unavailable');item.joints[1]={handle=handle}
end
local function connect(s,item)
    for i,j in ipairs(kinds.joints(item.spec)) do if j.ends then chain(s,item,j) else
        local a,la=anchor(s,item,j.a,j.x,j.y);local handle
        if j.length then
            -- A rigid rod: the weight swings on a circle and the chain is only drawn.
            local b=item.parts[j.b].body;local l=j.length/scale()
            handle=b2d.joint.create_distance(a,b,{local_anchor_a=la,local_anchor_b=vmath.vector3(),length=l,min_length=l,max_length=l,enable_spring=false,enable_limit=false,enable_motor=false,collide_connected=true})
        else
            local b,lb=anchor(s,item,j.b,j.x,j.y)
            -- collide on the seesaw: the terrain body holds the ground the plank rests on (as in seesaw.lua).
            handle=b2d.joint.create_revolute(a,b,{local_anchor_a=la,local_anchor_b=lb,reference_angle=0,enable_limit=j.limit~=nil,lower_angle=-(j.limit or 0),upper_angle=j.limit or 0,enable_motor=false,enable_spring=false,collide_connected=j.collide==true})
        end
        assert(b2d.joint.is_valid(handle),'Course object joint unavailable')
        item.joints[i]={handle=handle,a=j.a,b=j.b}
    end end
end
local function release(item,index)
    for i,j in pairs(item.joints) do if not index or j.a==index or j.b==index then
        b2d.joint.destroy(j.handle);assert(not b2d.joint.is_valid(j.handle),'Stale course object joint survived');item.joints[i]=nil
    end end
end
-- What a chain held breaks: that end falls.
local function let_go(s,part)
    for _,item in ipairs(s.chains) do for _,e in ipairs(item.ends) do if e.part==part then e.gone=true;release(item) end end end
end
-- crates: the crate bodies of mechanisms.lua, which zones move as well.
-- lines: the driving lines of the course, on which a loose chain lies.
function M.attach(s,terrain,vehicle,crates,lines)
    s.terrain=terrain;s.vehicle=vehicle;s.bodies={};s.belts={};vehicle.soft={}
    for _,item in ipairs(s.items) do for _,part in ipairs(item.parts) do
        part.body=b2d.get_body(msg.url(nil,part.id,'body'));assert(b2d.body.is_valid(part.body),'Course object body unavailable')
        shape(item,part)
        if kinds.loose(item.kind) and item.body_type=='dynamic' then s.bodies[#s.bodies+1]={key=item.spec.id,body=part.body,radius=part.piece.reach,half=part.piece.half_size,part=part} end
        if kinds.field(item.kind,'material') and kinds.get(item.spec,'material')=='rubber' then vehicle.soft[#vehicle.soft+1]=part.body end
        if running(item.spec) then s.belts[#s.belts+1]=item end
        if part.strength and kinds.get(item.spec,'breaks')=='hit' then s.brittle=true end
    end end
    s.crates={};for _,c in ipairs(crates or {}) do s.bodies[#s.bodies+1]={key=c.spec.id,body=c.body,half={.6,.6}};s.crates[#s.crates+1]=c.body end
    s.things,s.owners,s.chains={},{},{}
    for _,item in ipairs(s.items) do
        if item.kind=='chain' then s.chains[#s.chains+1]=item
        elseif #item.parts>0 then s.things[#s.things+1]=item.spec;s.owners[#s.owners+1]={id=item.spec.id,parts=item.parts,body_type=item.body_type} end
    end
    for _,c in ipairs(crates or {}) do s.things[#s.things+1]={type='crate',position=c.spec.position,angle=c.spec.angle};s.owners[#s.owners+1]={id=c.spec.id,body=c.body} end
    for _,item in ipairs(s.chains) do tie(s,item) end
    if #s.chains>0 then s.ground=require('main.terrain_perspective.vehicle_shadow').index(lines or {}) end
    s.wheel=require('main.game.feel').values.wheel_radius_m
    s.ready=true
end
-- Before every other body moves: joints go, bodies return to their start, joints come back (D9).
-- A fresh sleep timer (engine pitfall 9).
local function rested(body) b2d.body.set_awake(body,false);b2d.body.set_awake(body,true) end
-- mechanisms.lua calls this before it moves its crates, which may hang on a chain.
function M.release(s) for _,item in ipairs(s.items) do release(item) end end
function M.reset(s)
    M.release(s)
    -- All out of the world before the first comes back: the order the engine keeps them in must not depend on the last run.
    for _,item in ipairs(s.items) do for _,part in ipairs(item.parts) do b2d.body.set_active(part.body,false) end end
    for _,item in ipairs(s.items) do
        local dynamic=item.body_type=='dynamic'
        for _,part in ipairs(item.parts) do
            local p=part.piece
            if part.strength then
                if part.strength.broken then looks.show(dynamic and {part.id} or item.look.ids,true) end
                part.strength=breaks.new();part.hit,part.force,part.gone=0,0,nil
                if dynamic then looks.strain(part.id,0) else looks.strain(item.look.ids[1],0) end
            end
            if dynamic then
                go.set_position(vector(p.x,p.y,part.z),part.id);go.set_rotation(vmath.quat_rotation_z(p.angle),part.id)
                b2d.body.set_transform(part.body,vector(p.x,p.y),p.angle);b2d.body.set_linear_velocity(part.body,vmath.vector3());b2d.body.set_angular_velocity(part.body,0)
            end
            b2d.body.set_active(part.body,true)
            if dynamic then
                rested(part.body)
                local at,goal=b2d.body.get_position(part.body),vector(p.x,p.y)
                assert(math.abs(at.x-goal.x)<.01 and math.abs(at.y-goal.y)<.01 and vmath.length(b2d.body.get_linear_velocity(part.body))<.001,'Noncanonical course object reset')
            end
        end
        if item.kind~='chain' then connect(s,item) end
    end
    -- A chain may hold any of them, so it comes last.
    for _,item in ipairs(s.chains) do connect(s,item) end
    for _,item in ipairs(s.belts) do belt(item,false) end
    for _,item in ipairs(s.items) do item.look.out=0;if item.kind~='chain' then looks.place(item.look,item.spec) end end
    for _,d in ipairs(s.debris) do looks.remove(d.look) end;s.debris={}
    logic.reset(s.logic);s.launches=0;s.broken=0;s.before=nil
end
local function sample(body,radius,half)
    local k=scale();local p,v=b2d.body.get_position(body),b2d.body.get_linear_velocity(body)
    return {x=p.x*k,y=p.y*k,vx=v.x*k,vy=v.y*k,r=radius,w=half and half[1],h=half and half[2],a=half and b2d.body.get_angle(body)}
end
local function push(body,dx,dy)
    local k=scale();local v=b2d.body.get_linear_velocity(body)
    b2d.body.set_awake(body,true);b2d.body.set_linear_velocity(body,vmath.vector3(v.x+dx/k,v.y+dy/k,0))
end
-- What the contacts of a body did in the last tick: the fastest approach (m/s) and all impulses (N s). The
-- engine turns velocities into its own length unit but passes impulses on in N s, and Box2D 3.1 counts each
-- sub-step's impulse twice, in its solve and in its relax pass (measured: a resting 28.8 kg box, 9.42 per tick).
local function contact(body)
    local hit,impulse=0,0
    for _,c in ipairs(b2d.body.get_contact_data(body)) do for _,p in ipairs(c.points) do
        hit=math.max(hit,-p.normal_velocity);impulse=impulse+p.total_normal_impulse/2
    end end
    return hit*scale(),impulse
end
-- What breaks under a hit gives way: whatever flew into it keeps most of the speed it had before that step.
local function speeds(bodies) local t={};for i,b in ipairs(bodies) do t[i]={v=b2d.body.get_linear_velocity(b),w=b2d.body.get_angular_velocity(b)} end;return t end
local function movers(s)
    local v=s.vehicle;local list={{bodies={v.chassis,v.wheels[1],v.wheels[2]}}}
    for _,item in ipairs(s.items) do if item.body_type=='dynamic' then for _,part in ipairs(item.parts) do
        if not (part.strength and part.strength.broken) then list[#list+1]={bodies={part.body}} end
    end end end
    for _,body in ipairs(s.crates) do list[#list+1]={bodies={body}} end
    for _,g in ipairs(list) do g.was=speeds(g.bodies) end
    return list
end
local function through(s,parts)
    local touched={}
    for _,part in ipairs(parts) do for _,c in ipairs(b2d.body.get_contact_data(part.body)) do for _,shape in ipairs({c.shape_a,c.shape_b}) do
        local body=b2d.shape.get_body(shape.shape_id);if body~=part.body then touched[#touched+1]=body end
    end end end
    for _,g in ipairs(s.before or {}) do
        local hit=false;for _,b in ipairs(g.bodies) do for _,other in ipairs(touched) do hit=hit or other==b end end
        if hit then for i,b in ipairs(g.bodies) do
            local v,w,was=b2d.body.get_linear_velocity(b),b2d.body.get_angular_velocity(b),g.was[i]
            b2d.body.set_linear_velocity(b,v+(was.v-v)*breaks.KEEP);b2d.body.set_angular_velocity(b,w+(was.w-w)*breaks.KEEP)
        end end
    end
end
-- First everything is decided from the contacts of the last step, then it breaks: a body that leaves the world takes
-- its contacts with it, and the order of the list must not matter.
local function crack(s,dt)
    local all,hits={},{}
    for _,item in ipairs(s.items) do for i,part in ipairs(item.parts) do local b=part.strength;if b and not b.broken then
        local hit,impulse=contact(part.body)
        part.hit,part.force=math.max(part.hit or 0,hit),impulse/dt
        if breaks.step(b,item.spec,dt,hit,impulse,item.kind=='box' and item.body_type=='dynamic' and part.piece.mass*9.81 or 0) then
            all[#all+1]={item,i,part};if kinds.get(item.spec,'breaks')=='hit' then hits[#hits+1]=part end
        end
    end end end
    if #hits>0 then through(s,hits) end
    for _,b in ipairs(all) do
        -- Between two steps: the pieces are pictures only, so nothing new collides.
        local item,i,part=b[1],b[2],b[3]
        local at=sample(part.body);at.angle=b2d.body.get_angle(part.body);part.gone=at
        release(item,i);let_go(s,part);b2d.body.set_active(part.body,false);s.broken=(s.broken or 0)+1
        -- Its rest is taken now, alone and between the same two steps: later it would stop the engine (pitfall 13).
        if item.body_type=='dynamic' then b2d.body.set_active(part.body,true);rested(part.body);b2d.body.set_active(part.body,false) end
    end
end
-- One decision per physics tick. The velocity change is the same for the chassis and both wheels, so a
-- zone never works against the suspension.
local function zones(s,dt,active)
    if #s.logic.list==0 then return end
    for _,item in ipairs(s.belts) do belt(item,active) end
    if not active then s.logic.motor_off,s.logic.boost=false,false;return end
    local v=s.vehicle
    local groups={{key='vehicle',vehicle=true,bodies={v.chassis,v.wheels[1],v.wheels[2]},parts={sample(v.chassis),sample(v.wheels[1],s.wheel),sample(v.wheels[2],s.wheel)}}}
    for _,b in ipairs(s.bodies) do if not (b.part and b.part.strength and b.part.strength.broken) then groups[#groups+1]={key=b.key,slides=b.half~=nil,bodies={b.body},parts={sample(b.body,b.radius,b.half)}} end end
    logic.tick(s.logic,dt,groups)
    for _,g in ipairs(groups) do if g.dx~=0 or g.dy~=0 then for _,body in ipairs(g.bodies) do push(body,g.dx,g.dy) end end end
    for _,item in ipairs(s.items) do if s.logic.fired[item.spec.id] then item.look.out=1;s.launches=s.launches+1 end end
end
function M.fixed(s,dt,active)
    if not s.ready then return end
    crack(s,dt);zones(s,dt,active)
    if s.brittle then s.before=movers(s) end
end
-- The ID of a loose body, for plates.
function M.actor(s,body) for _,b in ipairs(s.bodies or {}) do if b.body==body then return b.key end end end
-- What the zones ask of the drive in this tick.
function M.command(s,command) command.motor_off,command.boost=s.logic.motor_off,s.logic.boost end
-- Where an end of a chain is now, in the world.
local function where(e)
    if not e.body then return {e.x,e.y} end
    local k=scale();local p,a=b2d.body.get_position(e.body),b2d.body.get_angle(e.body);local c,sn=math.cos(a),math.sin(a)
    return {p.x*k+e.u*c-e.v*sn,p.y*k+e.u*sn+e.v*c}
end
-- The links between two ends, lying on the road where they would hang below it. An end that lost what it held hangs
-- straight down; without any end the chain is gone. Drawn again only after an end moved.
local function hang(s,item)
    local a,b=item.ends[1],item.ends[2];local gone=a.gone and b.gone or false;local l=kinds.rope(item.spec)
    if item.hidden~=gone then looks.show(item.look.ids,not gone);item.hidden=gone end
    if gone then return end
    local ground=require('main.terrain_perspective.vehicle_shadow');local n=#item.look.ids-2
    local p,q=not a.gone and where(a),not b.gone and where(b);local loose=not (p and q);p,q=p or q,q or p
    local was=item.laid
    if was and math.abs(p[1]-was[1])+math.abs(p[2]-was[2])+math.abs(q[1]-was[3])+math.abs(q[2]-was[4])<1e-3 then return end
    item.laid={p[1],p[2],q[1],q[2]}
    if loose then looks.lay(item.look,spans.fall(p[1],p[2],l,n,function(x,y) local g=ground.ground(s.ground,x,y-ground.ABOVE+.05);return g and g+.06 end));return end
    local pts=spans.hang(q[1]-p[1],q[2]-p[2],l,n)
    for i,v in ipairs(pts) do
        -- The highest road below the straight line between the ends.
        local straight=p[2]+(q[2]-p[2])*(i-1)/(#pts-1);v[1],v[2]=v[1]+p[1],v[2]+p[2]
        local low=v[2]<straight-.01 and ground.ground(s.ground,v[1],straight-ground.ABOVE);if low and v[2]<low+.06 then v[2]=low+.06 end
    end
    looks.lay(item.look,pts)
end
-- Pictures only: travelling arrows, a flying spring pad, the chain of a swinging weight, a chain between two things,
-- cracks and pieces.
function M.update(s,dt)
    for _,item in ipairs(s.items) do
        local o,dynamic=item.spec,item.body_type=='dynamic'
        if item.kind=='pendulum' and item.parts[1].body then
            local p=sample(item.parts[1].body)
            looks.place(item.look,{kind='pendulum',position=o.position,length=o.length,radius=o.radius,material=o.material,carries=o.carries,angle=math.atan2(p.x-o.position[1],o.position[2]-p.y)})
        elseif item.ends then hang(s,item)
        else looks.animate(item.look,o,dt) end
        for _,part in ipairs(item.parts) do local b=part.strength;if b then
            if part.gone then
                looks.show(dynamic and {part.id} or item.look.ids,false)
                s.debris[#s.debris+1]={look=looks.shatter(o,part.piece,part.gone)};part.gone=nil
            elseif not b.broken then looks.strain(dynamic and part.id or item.look.ids[1],breaks.strain(b,o)) end
        end end
    end
    for i=#s.debris,1,-1 do if not looks.fall(s.debris[i].look,dt) then looks.remove(s.debris[i].look);table.remove(s.debris,i) end end
end
function M.state(s)
    local list={}
    for i,item in ipairs(s.items) do
        local t={id=item.spec.id,kind=item.kind};local joints=0;for _ in pairs(item.joints) do joints=joints+1 end
        if item.body_type=='dynamic' then
            local part=item.parts[math.ceil(#item.parts/2)]
            local p=sample(part.body);t.x,t.y,t.vx,t.vy=p.x,p.y,p.vx,p.vy;t.angle=b2d.body.get_angle(part.body);t.mass=b2d.body.get_mass(part.body);t.joints=joints
        elseif running(item.spec) then local p=sample(item.parts[1].body);t.x,t.y=p.x,p.y end
        if #item.parts>1 then t.parts=#item.parts end
        if item.ends then
            local a,b=where(item.ends[1]),where(item.ends[2])
            t.joints=joints;t.rope=kinds.rope(item.spec);t.span=math.sqrt((a[1]-b[1])^2+(a[2]-b[2])^2);t.holds={item.ends[1].id or false,item.ends[2].id or false}
        end
        for _,part in ipairs(item.parts) do if part.strength then
            t.broken=(t.broken or 0)+(part.strength.broken and 1 or 0);t.hit=math.max(t.hit or 0,part.hit or 0);t.force=math.max(t.force or 0,part.force or 0)
        end end
        list[i]=t
    end
    return {objects=list,motor_off=s.logic.motor_off,launches=s.launches or 0,broken=s.broken or 0,wheel=s.wheel}
end
function M.remove(s)
    for _,d in ipairs(s.debris or {}) do looks.remove(d.look) end;s.debris={}
    for _,item in ipairs(s.items) do
        if item.look then looks.remove(item.look) end
        for _,part in ipairs(item.parts) do if part.id then go.delete(part.id) end end
    end
    s.items={};s.ready=false;s.vehicle=nil;s.terrain=nil
end
return M
