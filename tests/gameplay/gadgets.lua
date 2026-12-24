-- Course objects (#689-#693): table, validation and zone logic without the engine.
local kinds=require 'main.game.gadget_kinds'
local logic=require 'main.game.gadget_logic'
local function near(a,b,why,tolerance) assert(math.abs(a-b)<(tolerance or 1e-6),(why or '')..': '..tostring(a)..' ~= '..tostring(b)) end
local function object(kind,x,y,set) local o=kinds.defaults(kind,set);o.id,o.kind,o.position='o1',kind,{x,y};return o end
local function check(o,bounds) return kinds.validate({o},{vehicle=true},bounds) end

-- Every kind and every library tile is valid with its defaults and stands on the clicked point.
for _,t in ipairs(kinds.TILES) do
    local o=object(t.kind,0,0,t.set);assert(check(o,{-50,50,-50,50}),t.id)
    o.position[2]=kinds.lift(o)
    if kinds.solid(o) and t.kind~='seesaw' and t.kind~='bridge' and t.kind~='pendulum' then near(kinds.extents(o)[3],0,t.id..' stands on the ground',1e-3) end
end
-- The low end of a seesaw lies on the ground and thins out: a wheel rolls on without a step.
for _,limit in ipairs({5,20,45}) do
    local o=object('seesaw',0,0,{limit=math.rad(limit),angle=math.rad(limit)});o.position[2]=kinds.lift(o)
    local low=math.huge;for _,p in ipairs(kinds.outline(o)) do if p[1]<0 then low=math.min(low,p[2]) end end
    local tip=kinds.outline(o)[4];assert(tip[2]>=0 and tip[2]<.08 and low>-.08,'seesaw at '..limit..': '..tip[2]..' '..low)
end
-- Limits, unknown values and duplicates are refused with a reason; unknown means a newer version.
local ok,err,future=check(object('ball',0,0,{radius=5}));assert(not ok and err:match('Ball: radius must be 0.2 to 2 m') and not future,err)
ok,err=check(object('spring',0,0,{angle=math.rad(80)}));assert(not ok and err:match('%-60 to 60 deg'),err)
ok,err,future=check(object('box',0,0,{material='cheese'}));assert(not ok and future,err)
ok,err,future=check(object('ball',0,0,{glow=true}));assert(not ok and future and err:match('glow'),err)
ok,err,future=kinds.validate({{id='o1',kind='portal',position={0,0}}},{});assert(not ok and future,err)
ok,err=kinds.validate({object('ball',0,0),object('ball',3,0)},{});assert(not ok and err:match('duplicate'),err)
ok,err=kinds.validate({object('ball',0,0)},{o1='crates'});assert(not ok,'an id used by a crate')
ok,err=check(object('ball',0,0),{-.5,9,-9,9});assert(not ok and err:match('safety bounds'),err)
local many={};for i=1,kinds.MAX+1 do many[i]=object('ball',i,0);many[i].id='o'..i end
ok,err=kinds.validate(many,{});assert(not ok and err:match('at most 48'),err)
assert(not kinds.validate({[1]=object('ball',0,0),[3]=object('ball',1,0)},{}),'a hole')

-- Heavier material, heavier body; a missing setting counts as its default.
local rubber,metal=kinds.body(object('ball',0,0)),kinds.body(object('ball',0,0,{material='metal'}))
assert(metal.mass>10*rubber.mass and rubber.bounce>metal.bounce)
near(kinds.body({kind='box',position={0,0}}).mass,8.064,'a wooden box weighs like the crate')

-- Zones. The buggy: chassis without a radius, two wheels.
local DT=1/60
local function buggy(x,y,vx,vy) return {key='vehicle',vehicle=true,parts={{x=x,y=y+.4,vx=vx or 0,vy=vy or 0},{x=x-.6,y=y+.35,vx=vx or 0,vy=vy or 0,r=.35},{x=x+.6,y=y+.35,vx=vx or 0,vy=vy or 0,r=.35}}} end
local function run(s,g,ticks) for _=1,ticks do logic.tick(s,DT,{g});for _,p in ipairs(g.parts) do p.vx,p.vy=p.vx+g.dx,p.vy+g.dy end end end
-- Turbo raises the speed by its push and stops at its limit, never braking a faster buggy.
local s=logic.new({object('turbo',0,1)})
local g=buggy(0,0,5);run(s,g,30);near(g.parts[1].vx,5+25*.5,'half a second of turbo');assert(s.boost,'the drive knows')
run(s,g,60);near(g.parts[1].vx,22,'turbo ends at its limit')
g=buggy(0,0,30);run(s,g,10);near(g.parts[1].vx,30,'a faster buggy is not braked');assert(not s.boost)
g=buggy(9,0,5);run(s,g,10);near(g.parts[1].vx,5,'outside the zone')
s=logic.new({object('turbo',0,1,{angle=math.pi/2})});g=buggy(0,0);run(s,g,6);near(g.parts[1].vy,2.5,'a turned turbo lifts');near(g.parts[1].vx,0)
-- The motor: off inside only, or switched until the next zone or Retry.
s=logic.new({object('motor',0,1)});logic.tick(s,DT,{buggy(0,0)});assert(s.motor_off);logic.tick(s,DT,{buggy(9,0)});assert(not s.motor_off)
local off,on=object('motor',0,1,{mode='off'}),object('motor',20,1,{mode='on'})
s=logic.new({off,on});logic.tick(s,DT,{buggy(0,0)});logic.tick(s,DT,{buggy(9,0)});assert(s.motor_off,'stays off behind the zone')
logic.tick(s,DT,{buggy(20,0)});assert(not s.motor_off,'on again');logic.tick(s,DT,{buggy(0,0)});logic.reset(s);assert(not s.motor_off,'Retry')
logic.tick(s,DT,{{key='o9',parts={{x=0,y=1,vx=0,vy=0,r=.5}}}});assert(not s.motor_off,'a ball does not switch the motor')
-- A spring launches at the same speed whatever the landing speed; the whole buggy leaves together, once.
s=logic.new({object('spring',0,0)})
for _,fall in ipairs({0,-3,-12}) do logic.reset(s);g=buggy(0,0,4,fall);run(s,g,1);near(g.parts[1].vy,9,'launch after '..fall);near(g.parts[3].vy,9);near(g.parts[1].vx,4);assert(s.fired.o1) end
g.parts[1].vy,g.parts[2].vy,g.parts[3].vy=0,0,0;run(s,g,1);near(g.parts[1].vy,0,'rests between two launches');assert(not s.fired.o1)
run(s,g,30);near(g.parts[1].vy,9,'launches again')
logic.reset(s);g=buggy(0,1.5);run(s,g,3);near(g.parts[1].vy,0,'not from above')
s=logic.new({object('spring',0,0,{angle=math.rad(-30)})});g=buggy(0,.1);run(s,g,1);near(g.parts[1].vx,9*math.sin(math.rad(30)),'a tilted spring throws forward');assert(g.parts[1].vy>7)
-- A conveyor carries both ways, a ball as well, and never brakes what already moves faster its way.
s=logic.new({object('conveyor',0,0)});g=buggy(0,0);run(s,g,60);near(g.parts[1].vx,4,'carried forward')
g=buggy(0,0,9);run(s,g,10);near(g.parts[1].vx,9)
s=logic.new({object('conveyor',0,0,{speed=-3})});g={key='o2',parts={{x=0,y=.6,vx=1,vy=0,r=.6}}};run(s,g,60);near(g.parts[1].vx,-3,'carried back')
g={key='o2',parts={{x=0,y=1.6,vx=1,vy=0,r=.6}}};run(s,g,10);near(g.parts[1].vx,1,'in the air')
g=buggy(0,0,2);s=logic.new({object('conveyor',0,0,{speed=0})});run(s,g,10);near(g.parts[1].vx,2,'a stopped belt does nothing')
-- Uphill it pushes against gravity as well; what lies flat on it is left to the friction of the moving belt.
s=logic.new({object('conveyor',0,0,{angle=math.rad(30)})});g=buggy(0,.1);run(s,g,1)
near(math.sqrt(g.parts[1].vx^2+g.parts[1].vy^2),(logic.BELT+logic.GRAVITY*.5)*DT,'uphill')
local function box(w,h,a,y) return {key='o2',slides=true,parts={{x=0,y=y,vx=0,vy=0,w=w/2,h=h/2,a=a or 0}}} end
g=box(1,1,0,.5);run(s,g,10);near(g.parts[1].vx,0,'a box slides')
-- A box touches a pad with its lowest side, standing, lying or turned.
s=logic.new({object('spring',0,0)})
for _,b in ipairs({{box(.5,3,0,1.5),'tall'},{box(.5,3,math.pi/2,.25),'lying'},{box(1,1,math.pi/4,.707),'on its corner'}}) do logic.reset(s);run(s,b[1],1);near(b[1].parts[1].vy,9,b[2]) end
logic.reset(s);g=box(.5,3,math.pi/2,1.5);run(s,g,1);near(g.parts[1].vy,0,'above the pad')
-- A seesaw stops at its limit in Edit as in Play.
near(select(3,kinds.axes(object('seesaw',0,0,{limit=math.rad(10),angle=math.rad(40)}))),math.rad(10),'seesaw limit')
print('PASS gadgets: kinds, limits, zones')
