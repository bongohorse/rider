-- Actual vehicle.apply against a recording engine boundary; verifies braking is retained at empty.
package.loaded['main.game.rider']={}
local config={spring_hz=2,damping=.5,reverse_threshold=.2,reverse_delay=.2,motor_speed=30,reverse_speed=-10,brake_torque=20,drive_torque=10,coast_torque=1,rolling_resistance=0,air_pitch_damping=0,wheelie_brake=0,lean_torque=5,ground_lean_torque=5,lean_rate_max=10,ground_rate_max=10}
package.loaded['main.game.feel']={values=config,motor_torque=function(n)return n end,body_torque=function(n)return n end}
local motors={};local speed=0;local torques=0
b2d={body={get_linear_velocity=function()return {x=speed}end,get_contact_data=function()return {true}end,get_angular_velocity=function()return 0 end,is_awake=function()return true end,apply_torque=function()torques=torques+1 end},joint={set_spring_hertz=function()end,set_spring_damping_ratio=function()end,wake_bodies=function()end,enable_motor=function(j,v)motors[j].enabled=v end,set_motor_speed=function(j,v)motors[j].speed=v end,set_max_motor_torque=function(j,v)motors[j].torque=v end}}
local V=require 'main.game.vehicle';local v={chassis=0,wheels={1,2},joints={1,2}};motors[1]={};motors[2]={}
local c={throttle=1,brake_reverse=0,allow_reverse=false,lean=0};V.apply(v,c,.1);assert(motors[1].speed==30 and motors[1].torque==10 and v.powered_input==1)
c.fuel_empty=true;V.apply(v,c,.1);assert(motors[1].speed==0 and motors[1].torque==1 and v.powered_input==0)
c={throttle=0,brake_reverse=1,allow_reverse=true,lean=0,fuel_empty=true};V.apply(v,c,1);assert(motors[1].speed==0 and motors[1].torque==20 and not v.reversing and v.powered_input==0)
c.fuel_empty=false;V.apply(v,c,.1);assert(motors[1].torque==20 and v.powered_input==0);V.apply(v,c,.1);assert(motors[1].speed==-10 and motors[1].torque==10 and v.powered_input==1)
c.fuel_empty=true;c.lean=1;V.apply(v,c,.1);assert(motors[1].speed==0 and motors[1].torque==20 and torques>0)
-- #740 wheelie brake: nose-down torque only under power, on the rear wheel alone, without lean and with the key set.
local contacts,omega,applied={},0,{}
b2d.body.get_contact_data=function(b)return contacts[b] and {true} or {}end
b2d.body.get_angular_velocity=function()return omega end
b2d.body.apply_torque=function(b,n)applied[#applied+1]={b,n}end
local function brake(k,throttle,lean,rear,front,spin,empty)
    config.wheelie_brake=k;contacts={[1]=rear,[2]=front};omega=spin or 0;applied={}
    V.apply(v,{throttle=throttle,brake_reverse=0,allow_reverse=false,lean=lean,fuel_empty=empty},.1)
    local sum=0;for _,t in ipairs(applied) do if t[1]==0 then sum=sum+t[2] end end
    return sum
end
assert(brake(300,1,0,true,false)==-300 and v.wheelie,'Wheelie brake missing')
assert(brake(300,1,0,true,false,2)==-300,'Rising nose not braked')
for name,sum in pairs({off=brake(0,1,0,true,false),coasting=brake(300,0,0,true,false),both=brake(300,1,0,true,true),front=brake(300,1,0,false,true),
    air=brake(300,1,0,false,false),falling=brake(300,1,0,true,false,-1),empty=brake(300,1,0,true,false,0,true)}) do assert(sum==0,'Wheelie brake active: '..name) end
assert(brake(300,1,1,true,false)>0 and not v.wheelie,'Held lean must still wheelie')
print('PASS actual forward/reverse motor cutoff, reverse delay after recovery, braking/coast torque and lean retention; powered input excludes braking')
