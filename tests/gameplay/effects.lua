-- #742 driving effects: when a wheel raises dust, when a landing counts, and that measuring stations get nothing.
package.loaded['main.terrain_perspective.material']={spec_for=function(d) return d.material end}
local E=require 'main.game.effects'
assert(not E.dusty(true,0,0),'standing still');assert(not E.dusty(true,1,1.2),'slow roll')
assert(E.dusty(true,6,6) and E.dusty(true,-6,-6),'rolling fast');assert(E.dusty(true,0,8),'wheel spin');assert(E.dusty(true,8,0),'locked wheel')
assert(not E.dusty(false,9,9),'no dust in the air')
local function fly(time,vy) local s={};for _=1,time*60 do assert(not E.landed(s,false,vy,1/60)) end;return E.landed(s,true,0,1/60),s end
assert(fly(.5,-3),'a jump ends in a burst');assert(not fly(.1,-3),'a bump does not');assert(not fly(.5,-1),'a soft touch does not')
local _,s=fly(.5,-3);assert(not E.landed(s,true,-3,1/60),'one burst per landing')
sys={get_config_number=function(_,d) return d end};vmath={vector3=function(x,y,z) return {x=x,y=y,z=z} end}
local made={};factory={create=function(url,p) made[#made+1]={url,p};return #made end}
assert(E.gate({finish={position={10,1}}})==nil and #made==0,'a station without a material keeps its line')
assert(E.gate({material={preset='meadow'}})==nil,'no finish, no gate')
assert(E.gate({material={preset='meadow'},finish={position={10,1}}})==1 and made[1][1]=='#finish_gate')
assert(math.abs(made[1][2].x-1000)<1e-6 and math.abs(made[1][2].y-(1+E.GATE_HEIGHT/2-E.GATE_SINK)*100)<1e-6)
E.update({station={},vehicle={ready=true}},1/60);assert(#made==1,'no effects without a material')
print('PASS driving effects: dust, landing and finish gate rules')
