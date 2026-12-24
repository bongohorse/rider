-- The real gadgets.lua against a small recorded engine: what breaks together, who keeps speed, and Retry.
sys={get_config_number=function(_,d) return d end}
local V={};V.__index=V
V.__add=function(a,b) return setmetatable({x=a.x+b.x,y=a.y+b.y,z=0},V) end
V.__sub=function(a,b) return setmetatable({x=a.x-b.x,y=a.y-b.y,z=0},V) end
V.__mul=function(a,k) return setmetatable({x=a.x*k,y=a.y*k,z=0},V) end
vmath={vector3=function(x,y,z) return setmetatable({x=x or 0,y=y or 0,z=z or 0},V) end,length=function(v) return math.sqrt(v.x^2+v.y^2) end,quat_rotation_z=function(a) return a end}
hash=function(s) return s end;msg={url=function(_,id) return id end}
-- Bodies are tables; `contacts` lists {body, body, approach in m/s, impulse in N s} of the last step.
local bodies,contacts,stepped={}, {},0
local joints={}
local function hold(a,b) assert(a.active and b.active,'a joint needs both bodies in the world');local j={a,b};joints[#joints+1]=j;return j end
go={set_position=function() end,set_rotation=function() end}
factory={create=function(kind,p,a)
    local b={kind=kind,p=vmath.vector3(p.x,p.y),a=a or 0,v=vmath.vector3(),w=0,active=true,shapes={'seed'},mass=1};bodies[#bodies+1]=b;return b
end}
local function step() stepped=stepped+1;for _,b in ipairs(bodies) do if b.active then b.moved=stepped end end end
local function off(b) for i=#contacts,1,-1 do if contacts[i][1]==b or contacts[i][2]==b then table.remove(contacts,i) end end end
b2d={get_body=function(b) return b end,shape={SHAPE_TYPE_CIRCLE=1,SHAPE_TYPE_POLYGON=2,set_friction=function() end,set_restitution=function() end,enable_sensor_events=function() end,get_body=function(id) return id end},
    body={is_valid=function() return true end,get_shapes=function(b) return b.shapes end,destroy_shape=function(b) b.shapes={} end,create_shape=function(b) b.shapes={'shape'};return {shape_id=b} end,
        get_mass_data=function(b) return {mass=b.mass,inertia=1} end,set_mass_data=function(b,d) b.mass=d.mass end,get_mass=function(b) return b.mass end,
        set_linear_damping=function() end,set_angular_damping=function() end,get_position=function(b) return b.p end,get_angle=function(b) return b.a end,
        set_transform=function(b,p,a) b.p,b.a=p,a end,get_linear_velocity=function(b) return b.v end,set_linear_velocity=function(b,v) b.v=v end,
        get_angular_velocity=function(b) return b.w end,set_angular_velocity=function(b,w) b.w=w end,
        set_active=function(b,on) if not on then off(b);for _,j in ipairs(joints) do assert(j[1]~=b and j[2]~=b,'body leaves the world with a joint') end end;b.active=on end,
        -- Engine pitfall 13: a body remembers the last step that moved it; put to sleep later, it stops the engine.
        set_awake=function(b,on) if not on then assert(b.active and (b.moved==nil or b.moved==stepped),'move event of an older step');b.moved=nil end end,
        get_contact_data=function(b)
            local list={};for _,c in ipairs(contacts) do if c[1]==b or c[2]==b then list[#list+1]={shape_a={shape_id=c[1]},shape_b={shape_id=c[2]},points={{normal_velocity=-c[3]*100,total_normal_impulse=c[4]*2}}} end end
            return list
        end},
    -- Strict about joints: none is destroyed twice, and no body leaves the world while one holds it.
    joint={create_revolute=function(a,b) return hold(a,b) end,create_distance=function(a,b) return hold(a,b) end,is_valid=function(j) return not j.gone end,
        destroy=function(j) assert(not j.gone,'joint destroyed twice');j.gone=true;for i=#joints,1,-1 do if joints[i]==j then table.remove(joints,i) end end end}}
local shown,shattered={},0
package.loaded['main.game.gadget_look']={parts=function(o) local n=#require('main.game.gadget_kinds').pieces(o);local t={};for i=1,math.max(1,n) do t[i]={z=0} end;return t end,wear=function() end,
    create=function(o) return {ids=o.kind=='chain' and {o.id,o.id,o.id,o.id} or {o.id},spec=o} end,lay=function() end,show=function(ids,on) for _,id in ipairs(ids) do shown[id]=on end end,strain=function() end,place=function() end,animate=function() end,
    shatter=function() shattered=shattered+1;return {} end,fall=function() return true end,remove=function() end}
package.loaded['main.game.feel']={values={wheel_radius_m=.28}}
local gadgets=require 'main.game.gadgets'
local DT=1/60
local function near(a,b,why) assert(math.abs(a-b)<1e-6,why..': '..tostring(a)..' ~= '..tostring(b)) end
local function session(list,crates)
    bodies,contacts={}, {};joints={};local s=gadgets.spawn(list)
    local car={chassis=factory.create('car',{x=0,y=0}),wheels={factory.create('car',{x=0,y=0}),factory.create('car',{x=0,y=0})}}
    gadgets.attach(s,factory.create('road',{x=0,y=0}),car,crates);gadgets.reset(s);return s,car
end
local function rope(id,x,y,length,rise) return {id=id,kind='chain',position={x,y},length=length,rise=rise or 0} end
local function part(s,id) for _,i in ipairs(s.items) do if i.spec.id==id then return i.parts[1],i end end end
-- One tick before the hit remembers the speeds, then the step stops the body and leaves these contacts.
local function crash(s,body,speed,hits)
    body.v=vmath.vector3(speed*100,0);gadgets.fixed(s,DT,true);body.v=vmath.vector3();step();contacts=hits;gadgets.fixed(s,DT,true)
end
local function box(id,set) local o={id=id,kind='box',position={0,2}};for k,v in pairs(set) do o[k]=v end;return o end
local PANE={hold='fixed',material='glass',breaks='hit'}

-- The buggy, a loose ball, a crate and a hanging weight all keep 80 % of their speed through a pane.
local HOOK={id='weight',kind='pendulum',position={0,8}}
for _,who in ipairs({'car','ball','crate','weight'}) do
    local crate=factory.create('crate',{x=0,y=0});local s,car=session({box('pane',PANE),{id='ball',kind='ball',position={5,2}},HOOK},{{spec={id='crate'},body=crate}})
    local body=who=='car' and car.chassis or who=='crate' and crate or part(s,who).body;local pane=part(s,'pane')
    crash(s,body,8,{{pane.body,body,8,60}})
    assert(pane.strength.broken and not pane.body.active,who..' breaks the pane');near(body.v.x,640,who..' keeps its speed')
end
-- A weak crate that falls on glass: both break, whichever comes first in the list.
for _,order in ipairs({{'pane','weak'},{'weak','pane'}}) do
    local list={pane=box('pane',PANE),weak=box('weak',{breaks='hit'})};local s=session({list[order[1]],list[order[2]]})
    local a,b=part(s,'pane'),part(s,'weak');crash(s,b.body,6,{{a.body,b.body,6,50}})
    assert(a.strength.broken and b.strength.broken and s.broken==2,'both break: '..order[1]..' first')
end
-- Two crates burst by one buggy give the lost speed back once.
do
    local s,car=session({box('a',{breaks='hit'}),box('b',{breaks='hit'})});local a,b=part(s,'a'),part(s,'b')
    crash(s,car.chassis,10,{{a.body,car.chassis,10,60},{b.body,car.chassis,10,60}});near(car.chassis.v.x,800,'one correction')
end
-- Retry in the very next tick, before a frame was drawn: whole, visible, no pieces.
do
    local s,car=session({box('weak',{breaks='hit'})});local p=part(s,'weak');crash(s,car.chassis,8,{{p.body,car.chassis,8,60}})
    gadgets.reset(s);gadgets.update(s,DT)
    assert(p.body.active and not p.strength.broken and shattered==0 and shown[p.id]~=false,'mended and visible')
    -- And a Retry much later, after the pieces were shown.
    crash(s,car.chassis,8,{{p.body,car.chassis,8,60}});gadgets.update(s,DT);assert(shown[p.id]==false and shattered==1);for _=1,50 do step() end
    gadgets.reset(s);gadgets.update(s,DT);assert(p.body.active and shown[p.id]==true and shattered==1,'mended after a while');assert(s.before==nil,'no speeds of the last run')
end
-- Retry takes everything out before the first body returns, and they return in one order, whatever broke before.
do
    local s,car=session({box('a',{breaks='hit'}),box('b',{breaks='hit'}),HOOK})
    local real,log=b2d.body.set_active,nil
    b2d.body.set_active=function(b,on)
        if on then if #log==0 then for _,i in ipairs(s.items) do for _,p in ipairs(i.parts) do assert(not p.body.active,'all out before the first returns') end end end;log[#log+1]=b end
        real(b,on)
    end
    local function order() log={};gadgets.reset(s);local list=log;log={'crash'};return list end
    local fresh=order();local a=part(s,'a');crash(s,car.chassis,8,{{a.body,car.chassis,8,60}});assert(a.strength.broken)
    local after=order();b2d.body.set_active=real
    assert(#fresh==3 and #after==3,#fresh..' '..#after);for i,b in ipairs(fresh) do assert(b==after[i],'the same order') end
end
-- Chains: a joint where there is a thing at an end, none twice, none left, and Retry ties them again.
do
    local FREE={breaks='hit',width=1,height=1}
    local list={box('a',FREE),box('b',{breaks='hit',width=1,height=1,position={6,2}}),{id='span',kind='bridge',position={20,2},length=6,rise=0},
        rope('two',0,2,6),rope('self',-.2,2,.4),rope('air',40,9,3),rope('one',0,2,-3,4),rope('plank',6,2,20),rope('crate',6,2,24)}
    list[8].length=(function() local p=require('main.game.gadget_kinds').pieces(list[3])[3];list[8].rise=p.y-2;return p.x-6 end)()
    local body=factory.create('crate',{x=30,y=2});local s,car=session(list,{{spec={id='box',position={30,2}},body=body}})
    local function item(id) for _,i in ipairs(s.items) do if i.spec.id==id then local n=0;for _ in pairs(i.joints) do n=n+1 end;return n end end end
    local fresh=#joints
    assert(item('two')==1 and item('one')==1 and item('plank')==1 and item('crate')==1,'tied');assert(item('air')==0,'between two bolts nothing moves')
    -- Both ends break in one tick.
    local a,b=part(s,'a'),part(s,'b');crash(s,car.chassis,9,{{a.body,car.chassis,9,60},{b.body,car.chassis,9,60}})
    assert(a.strength.broken and b.strength.broken and item('two')==0 and item('one')==0 and item('self')==0,'let go')
    gadgets.update(s,DT)
    for _=1,3 do gadgets.release(s);assert(#joints==0,'all untied before the crates move');gadgets.reset(s);assert(#joints==fresh,'tied again: '..#joints..' of '..fresh);gadgets.update(s,DT) end
    gadgets.release(s);assert(#joints==0)
end
print('PASS object runtime: breaking together, speed through what breaks, Retry and its order')
