-- Actual vehicle.apply against a recording engine boundary; verifies braking is retained at empty.
package.loaded['main.game.rider']={}
local config={spring_hz=2,damping=.5,reverse_threshold=.2,reverse_delay=.2,motor_speed=30,reverse_speed=-10,brake_torque=20,drive_torque=10,coast_torque=1,rolling_resistance=0,air_pitch_damping=0,tip_assist=0,lean_torque=5,ground_lean_torque=5,lean_rate_max=10,ground_rate_max=10}
package.loaded['main.game.feel']={values=config,motor_torque=function(n)return n end,body_torque=function(n)return n end}
local motors={};local speed=0;local torques=0
b2d={body={get_linear_velocity=function()return {x=speed,y=0}end,get_angle=function()return 0 end,get_contact_data=function()return {true}end,get_angular_velocity=function()return 0 end,is_awake=function()return true end,apply_torque=function()torques=torques+1 end},joint={set_spring_hertz=function()end,set_spring_damping_ratio=function()end,wake_bodies=function()end,enable_motor=function(j,v)motors[j].enabled=v end,set_motor_speed=function(j,v)motors[j].speed=v end,set_max_motor_torque=function(j,v)motors[j].torque=v end}}
local V=require 'main.game.vehicle';local v={chassis=0,wheels={1,2},joints={1,2}};motors[1]={};motors[2]={}
local c={throttle=1,brake_reverse=0,allow_reverse=false,lean=0};V.apply(v,c,.1);assert(motors[1].speed==30 and motors[1].torque==10 and v.powered_input==1)
c.fuel_empty=true;V.apply(v,c,.1);assert(motors[1].speed==0 and motors[1].torque==1 and v.powered_input==0)
c={throttle=0,brake_reverse=1,allow_reverse=true,lean=0,fuel_empty=true};V.apply(v,c,1);assert(motors[1].speed==0 and motors[1].torque==20 and not v.reversing and v.powered_input==0)
c.fuel_empty=false;V.apply(v,c,.1);assert(motors[1].torque==20 and v.powered_input==0);V.apply(v,c,.1);assert(motors[1].speed==-10 and motors[1].torque==10 and v.powered_input==1)
c.fuel_empty=true;c.lean=1;V.apply(v,c,.1);assert(motors[1].speed==0 and motors[1].torque==20 and torques>0)
-- #740 tip assist: against the tip only, on one wheel, under power or brake, without lean and with the key set.
local contacts,omega,applied={},0,{}
b2d.body.get_contact_data=function(b)return contacts[b] and {true} or {}end
b2d.body.get_angular_velocity=function()return omega end
b2d.body.apply_torque=function(b,n)applied[#applied+1]={b,n}end
local function assist(k,o)
    config.tip_assist=k;contacts={[1]=o.rear,[2]=o.front};omega=o.spin or 0;applied={};speed=o.speed or 5
    V.apply(v,{throttle=o.throttle or 0,brake_reverse=o.brake or 0,allow_reverse=o.reverse or false,lean=o.lean or 0,fuel_empty=o.empty},.1)
    local sum=0;for _,t in ipairs(applied) do if t[1]==0 then sum=sum+t[2] end end
    return sum
end
assert(assist(300,{throttle=1,rear=true})==-300 and v.tipping,'Wheelie not caught')
assert(assist(300,{throttle=1,rear=true,spin=2})==-300,'Rising nose not caught')
assert(assist(300,{brake=1,front=true})==300 and assist(300,{brake=1,front=true,spin=-2})==300,'Nose dive under the brake not caught')
for name,o in pairs({coasting={rear=true},both={throttle=1,rear=true,front=true},front={throttle=1,front=true},air={throttle=1},falling={throttle=1,rear=true,spin=-1},
    empty={throttle=1,rear=true,empty=true},brake_both={brake=1,rear=true,front=true},brake_rear={brake=1,rear=true},brake_air={brake=1},brake_back={brake=1,front=true,spin=1}}) do
    assert(assist(300,o)==0,'Tip assist active: '..name)
end
-- Driving backwards on the front wheel alone is power, not braking.
v.reversing=true;assert(assist(300,{brake=1,front=true,reverse=true,speed=-3})==0 and v.reversing,'Tip assist active: reversing');v.reversing=false
assert(assist(0,{throttle=1,rear=true})==0 and assist(0,{brake=1,front=true})==0,'Tip assist without the key')
assert(assist(300,{throttle=1,rear=true,lean=1})>0 and not v.tipping,'Held lean must still wheelie')
-- The wheels glide only while a turbo's speed is above the motor's own: a weak turbo must not take the grip away.
vmath={length=function(v)return math.sqrt(v.x^2+v.y^2)end}
local up,pitch=0,0;b2d.body.get_linear_velocity=function()return {x=speed,y=up}end;b2d.body.get_angle=function()return pitch end
config.tip_assist,config.motor_speed,config.wheel_radius=0,-44,28;omega=0;contacts={[1]=true,[2]=true}
local friction={};b2d.body.get_shapes=function(b)return {{shape_id=b}}end;b2d.shape={set_friction=function(id,f)friction[id]=f end}
local g={chassis=0,wheels={1,2},joints={1,2},grip=.9,friction=.9}
local function glide(mps,o) speed=mps*100;V.apply(g,{throttle=o.brake and 0 or 1,brake_reverse=o.brake and 1 or 0,allow_reverse=false,lean=0,boost=o.boost},.1);assert(friction[1]==friction[2]);return friction[1]==V.GLIDE end
assert(not glide(0,{boost=true}) and not glide(12,{boost=true}),'grip in a turbo below the motor speed')
assert(glide(14,{boost=true}) and glide(16,{}) and glide(12.5,{}),'glides on behind the turbo')
assert(not glide(15,{brake=true}) and glide(14.5,{}),'the brake grips at once, and only while it is held')
contacts={};assert(glide(9,{}),'a jump keeps the state');contacts={[1]=true,[2]=true}
assert(not glide(12,{}) and not glide(14,{}),'back at the motor speed it is over, also downhill')
-- #740 free_roll: the same above the motor speed on every slope, without a turbo; off the throttle the wheels keep rolling along.
config.free_roll=1;config.motor_speed=-44
assert(not glide(12,{}) and glide(14,{}) and glide(12.5,{}) and not glide(12.2,{}) and not glide(14,{brake=true}),'free roll above the motor speed only')
speed=1400;V.apply(g,{throttle=0,brake_reverse=0,allow_reverse=false,lean=0},.1);assert(motors[1].speed==-44 and motors[1].torque==1 and friction[1]==V.GLIDE,'coasting wheels keep the road speed up to the limit')
speed=600;V.apply(g,{throttle=0,brake_reverse=0,allow_reverse=false,lean=0},.1);assert(motors[1].speed==0 and friction[1]==.9,'below it coasting slows down as before')
assert(not glide(-14,{}),'rolling back under power keeps the grip')
speed=-1400;V.apply(g,{throttle=0,brake_reverse=0,allow_reverse=false,lean=0},.1);assert(friction[1]==V.GLIDE and motors[1].speed==44,'rolling back off the throttle: freely, wheels backwards')
pitch=math.rad(50);assert(glide(15,{}),'a wheelie does not brake')
up=-1400;assert(glide(14,{}),'nor a steep landing with the nose up');up,pitch=0,0
up=1000;pitch=math.pi/4;assert(glide(10,{}) and not glide(5,{}),'the speed along a slope counts');up,pitch=0,0
pitch=math.pi;assert(glide(-14,{}),'on its wheels in a loop forward is to the left');pitch=0
config.free_roll=0;glide(5,{});assert(not glide(14,{}),'without the key nothing changes')
-- #668: the push of a perfect start: the same velocity change along the buggy for chassis and wheels, in metres per second squared.
do
    package.loaded['main.game.feel'].metres=function(n) return n*.01 end
    vmath.vector3=function(x,y,z) return {x=x,y=y,z=z} end
    local now={};b2d.body.get_linear_velocity=function(b) return now[b] end;b2d.body.set_linear_velocity=function(b,to) now[b]=to end
    for _,b in ipairs({0,1,2}) do now[b]={x=100,y=0} end
    pitch=math.rad(30);local c={throttle=1,brake_reverse=0,allow_reverse=false,lean=0,push=4};V.apply(v,c,1/60)
    for _,b in ipairs({0,1,2}) do assert(math.abs(now[b].x-(100+400/60*math.cos(pitch)))<1e-9 and math.abs(now[b].y-400/60*.5)<1e-9,'push on body '..b) end
    c.push=nil;local x=now[0].x;V.apply(v,c,1/60);assert(now[0].x==x and now[1].x==x,'no push, no change');pitch=0
end
print('PASS actual forward/reverse motor cutoff, reverse delay after recovery, braking/coast torque and lean retention; powered input excludes braking; wheels glide only above the motor speed, after a turbo or with free_roll')
