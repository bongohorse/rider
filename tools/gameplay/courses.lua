-- The shipped courses as authored source: road, pickups, signs, world. Metres and degrees.
-- `scenes` are decorations with a place of their own {x, asset, settings}, `dressing` what is scattered between them,
-- stretch by stretch; a course without them gets the scatter of its world.
-- Road: every run is one drivable stretch of anchors {x, y, slope[, slope after a kink]}; between two runs is an
-- open jump gap. `wall` closes the cut end of a run downwards. build_courses.lua turns this into editor levels, so
-- every course opens in the editor as curves that can be edited like an own level.
-- `effects` are tiles of the library {tile, x, y, settings}: pictures only, they change nothing about the drive.
local M={}
local function arc(x,y,v,deg,n,step)
    -- Coins along the flight of a jump that leaves (x, y) at v m/s and deg.
    local out,a={},math.rad(deg)
    for i=1,n do
        local t=i*step
        out[i]={x+v*math.cos(a)*t,y+.75+v*math.sin(a)*t-4.905*t*t}
    end
    return out
end
M.arc=arc
M.order={'first-run','rolling-hills','ridge-run','playground'}
M.courses={}
M.courses['first-run']={
    name='First run',preset='meadow',revision=3,start={2,1.7},finish={282,0},
    fuel={version=1,enabled=true,start=70,time=1,drive=1,warning=20,refill=35},
    medals={version=1,gold=29,silver=34,bronze=45},
    runs={
        {{-12,0,0},{12,0,0},{27,1.8,0},{40,0,0},{50,0,0},{59,2.2,24,0},{68,2.2,0,-20},{79,0,0},{92,-2,0},{106,.6,9},{113,1.9,16}},
        {{118.5,1.6,-8},{132,-1,0},{148,2,0},{162,-.4,0},{172,0,0},{184,2.8,32}},
        {{187.8,2,0},{198.5,2.3,0},{215,-1.6,0},{231,3,0},{246,0,0},{255,2.4,24,0},{263,2.4,0,-22},{274,0,0},{300,0,0}}
    },
    -- Leaves drift through the wood, fireworks at the finish.
    effects={{'leaves',97,7,{width=36,amount=18,life=7,size=.55,size_end=.55,speed=1.6,fall=.4,layer='road'}},{'firework',289,8},{'firework',296,10,{color='#ffffff',color_middle='#8fe3ff',color_end='#ff8ad0'}}},
    coins={{20,1.9},{24,2.5},{28,2.6}},
    fuel_cans={{100,.6},{209,.2}},
    gems={{147.5,2.9},{193,3.4}},
    signs={},
    -- A farm at the start, a wood before the first gap, pastures on the hills, a flower meadow, and the farm again.
    scenes={
        {-11,'fence-wood',{to=11}},{-7,'hay',{scale=1.1}},{-5.2,'hay'},{-3.2,'cow',{offset=.2}},{7,'sheep',{offset=.2}},{9.4,'sheep',{offset=.2,scale=.8}},{13.5,'tree-oak',{scale=1.35}},
        {16.4,'sign'},{22,'bush-berry'},{30,'fence-wood',{to=49}},{38.2,'cow',{offset=.2}},{41.6,'cow',{offset=.2,scale=.85}},{45,'hay'},{52,'arrow',{tilt=true}},
        {62.4,'hay'},{64.2,'hay',{scale=1.15}},{72,'tree-oak',{scale=1.1}},
        {82,'stump'},{98.2,'stump',{scale=.9}},{105,'arrow',{tilt=true}},
        {121.5,'rock-large'},{127,'fence-wood',{to=146}},{130.6,'sheep',{offset=.2}},{132.8,'sheep',{offset=.2,scale=.85}},{134.2,'sheep',{offset=.2,scale=.65}},{139,'tree-oak',{scale=1.3}},{149.4,'cow',{offset=.2}},
        {158,'fence-wood',{to=173}},{161,'pig',{offset=.2}},{163.4,'pig',{offset=.2,scale=.85}},{166.2,'hay'},{169.2,'pig',{offset=.2,scale=.95}},{175.5,'arrow',{tilt=true}},
        {190,'tree-oak',{scale=1.15}},{196,'rock-large',{scale=1.1}},{212,'stump'},{218,'bush-berry'},{226.6,'tree-oak',{scale=1.4}},{230.8,'cow',{offset=.2}},
        {249,'arrow',{tilt=true}},{258.6,'hay'},{266.5,'fence-wood',{to=298}},{272.4,'sheep',{offset=.2}},{275.4,'hay',{scale=1.1}},{277.4,'hay'},{286.4,'cow',{offset=.2}},{290,'pig',{offset=.2}},{292.5,'hay'},{296,'tree-oak',{scale=1.3}}
    },
    dressing={
        {assets={'bush-round','tree-oak'},stretch={-12,78},placement='behind',tilt=false,density=1,spacing=4,size_min=.8,size_max=1.15,slope=35,seed=7},
        {assets={'tree-pine','tree-pine','tree-pine','bush-round','tree-pine'},stretch={79,117},placement='behind',tilt=false,density=11,spacing=1.1,size_min=.75,size_max=1.45,slope=40,seed=9},
        {assets={'bush-round','tree-oak'},stretch={118,184},placement='behind',tilt=false,density=1,spacing=4,size_min=.8,size_max=1.2,slope=35,seed=4},
        {assets={'tree-pine','bush-round','tree-oak'},stretch={187,265},placement='behind',tilt=false,density=1.5,spacing=3.5,size_min=.8,size_max=1.35,slope=35,seed=12},
        {assets={'mushrooms','grass-tall','mushrooms'},stretch={79,117},placement='behind',tilt=true,density=3,spacing=1.2,size_min=.7,size_max=1,slope=40,seed=2},
        {assets={'flowers','flowers','grass-tuft'},stretch={196,246},placement='behind',tilt=true,density=6,spacing=.9,size_min=.7,size_max=1.15,slope=40,seed=3},
        {assets={'grass-tuft','grass-tall','flowers'},placement='behind',tilt=true,density=4,spacing=1.2,size_min=.7,size_max=1.1,slope=40,seed=21}
    }
}
-- Quarry: two roads. Speed and a long jump lead over the high shelf with the gem; the low road is safe and slower.
M.courses['rolling-hills']={
    name='Rolling hills',preset='quarry',revision=3,start={2,1.7},finish={320,1.4},
    fuel={version=1,enabled=true,start=70,time=1,drive=1,warning=20,refill=35},
    medals={version=1,gold=33,silver=39,bronze=52},
    runs={
        {{-12,0,0},{10,0,0},{24,2.4,0},{36,.4,0},{48,2.8,0},{60,.6,0},{74,3.4,0},{88,-1.5,0},{100,1.4,24}},
        {{104.5,-1.4,-6},{116,-2.4,0},{134,-2.4,0},{146,-2,0},{160,-1,8},{172,1.6,20}},
        {{179,1,-20},{190,-2,0},{204,.5,14},{214,4.2,20},{224,6,0,-36},{231.5,1,-25},{235.5,.3,8}},
        {{239.5,-1.3,-12},{252,-3,0},{264,-.4,22}},
        {{272,-.6,-14},{284,-3,0},{298,.2,14},{308,1.4,0},{345,1.4,0}}
    },
    platforms={{107,.7,20,.5,name='High shelf'}},
    -- Dust that the wind lifts off the edges of the quarry, and a firework at the finish.
    effects={{'smoke',101.5,-4,{color='#e8c79a',color_middle='#d9b184',color_end='#c99f74',opacity=45,layer='road',width=2}},{'smoke',237.5,-3,{color='#e8c79a',color_middle='#d9b184',color_end='#c99f74',opacity=45,layer='road',width=2}},{'firework',327,10}},
    coins={},fuel_cans={{88,-.4},{190,-.9}},gems={{122,2.1}},signs={},
    scenes={{92.5,'arrow',{tilt=true}},{164,'arrow',{tilt=true}},{256,'arrow',{tilt=true}}}
}
-- Volcano: steep climbs that lift the nose, short islands and one long jump at the end.
M.courses['ridge-run']={
    name='Ridge run',preset='volcano',revision=3,start={2,1.7},finish={370,-.6},
    fuel={version=1,enabled=true,start=70,time=1,drive=1,warning=20,refill=35},
    medals={version=1,gold=39,silver=46,bronze=60},
    runs={
        {{-12,0,0},{12,0,0},{26,3.4,24},{38,7.6,12},{46,8.4,0,-30},{60,.6,-20},{72,-1.4,0},{82,.8,26}},
        {{86,.6,0},{96.5,1,10}},
        {{99.5,.2,0},{110,.4,10}},
        {{113,-.6,-8},{126,-3.6,0},{138,.5,26},{150,6.5,28},{160,9.6,0},{170,9,-6},{184,5.6,-18},{198,3,0},{208,5,26}},
        {{217.5,3.6,-24},{232,-1.5,-8},{242,-2,0},{248,-1.4,10},{255,.3,16}},
        {{258,.1,0},{267,1,16}},
        {{270,.8,0},{279,1.7,16}},
        {{282,1.5,0},{291,4,12},{302,7,0,-38},{309,2,-26},{313,1.2,8}},
        {{317,.3,-14},{330,-2,0},{342,.8,26}},
        {{350.5,.6,-14},{362,-.6,0},{390,-.6,0}}
    },
    -- The gaps glow: embers and fire from below, smoke over the long jump.
    effects={
        {'sparks',84,-4,{layer='road',speed=14,amount=30}},{'fire',84,-3.4,{layer='road',width=2.5,size=1.6,speed=5}},
        {'smoke',213,3,{color='#6a5656',color_middle='#544648',color_end='#403638',layer='road',width=6,amount=8,size=1.2,size_end=3.4,opacity=35}},{'fire',213,.8,{layer='road',width=7,size=2.2,amount=70,speed=6}},{'sparks',213,1,{layer='road',width=6,speed=17,amount=40}},
        {'fire',256.5,-3.4,{layer='road',width=1.6,size=1.5,speed=5}},{'fire',346,-4,{layer='road',width=6,size=2.2,amount=70,speed=6}},{'sparks',346,-3,{layer='road',width=5,speed=17,amount=40}},{'firework',377,8}
    },
    coins={},fuel_cans={{72,-.4},{160,10.7},{242,-.9}},gems={{91.5,1.9},{274.5,2.4}},signs={},
    scenes={{76,'arrow',{tilt=true}},{201,'arrow',{tilt=true}},{335,'arrow',{tilt=true}}}
}
-- City: every course object once, to drive and to copy from in the editor. `things` are {library tile, x, ground y,
-- settings}; `links` name a plate and the gate it opens by their place in `things`.
M.courses['playground']={
    name='Playground',preset='city',revision=1,start={2,1.7},finish={340,-2},
    medals={version=1,gold=30,silver=35,bronze=50},
    runs={
        {{-14,0,0},{10,0,0},{36,0,0}},
        {{48,1,0},{62,1,0},{76,0,0},{90,0,0},{98,1,12},{104,3,21}},
        {{117,2.4,-5},{126,1.4,-10},{142,-2,0},{156,-2,0},{204,-2,0}},
        {{208,-2,0},{222,-2,0},{236,1,0},{250,-2,0},{372,-2,0}}
    },
    things={
        {'weak_crate',20,0},{'weak_crate',21.3,0},{'weak_crate',20.65,1.2},{'bridge',36,0,{length=12,rise=1}},
        {'pendulum',62,1.5,{length=5.2,radius=.8,material='rubber',angle=.9}},{'turbo',88,.2},
        {'seesaw',158,-2,{length=8}},{'conveyor',174,-2,{length=8,speed=8}},{'glass',188,-2,{width=.3,height=3}},
        {'weak_floor',206,-2.3,{width=4,delay=.5}},{'motor',229,-1.5,{length=12,height=6}},
        {'spring',262,-2},{'barrel',268,-2},{'barrel',270,-2},{'barrel',272,-2},
        {'chain',268,-1.5,{length=2,rise=0,slack=15}},{'chain',270,-1.5,{length=2,rise=0,slack=15}},
        {'plate',288,-2,{mode='toggle'}},{'gate',314,-2,{speed=2,travel=3.5}},{'ball',324,-2,{radius=1.1}}
    },
    links={{18,19}},
    effects={{'steam',30,0,{layer='road'}},{'confetti',117,3},{'sparks',235,-1,{width=.3}},{'water',246,9,{width=6}},{'bubbles',150,-2},{'firework',347,7}},
    coins={{38,1.4},{40,1.6},{42,1.7},{44,1.9},{46,2.1},{176,-.6},{178,-.6},{180,-.6},{182,-.6}},signs={},
    scenes={{97,'arrow',{tilt=true}}}
}
local function coins(id,list) for _,p in ipairs(list) do table.insert(M.courses[id].coins,p) end end
coins('first-run',arc(59,2.2,11,24,4,.17));coins('first-run',arc(113,1.9,11,16,3,.15))
coins('first-run',arc(184,2.8,8.6,32,4,.19));coins('first-run',arc(255,2.4,10.6,24,5,.17))
coins('rolling-hills',{{24,3.3},{48,3.7},{74,4.4}});coins('rolling-hills',arc(100,1.4,10,24,4,.17))
coins('rolling-hills',{{111,2},{114,2},{117,2}});coins('rolling-hills',arc(172,1.6,10,20,4,.17));coins('rolling-hills',{{228,4},{231,2.2},{234,1.4}});coins('rolling-hills',arc(264,-.4,10,22,4,.18))
coins('ridge-run',{{30,5.6},{34,7}});coins('ridge-run',arc(82,.8,8.5,26,4,.17));coins('ridge-run',arc(208,5,11,26,6,.19));coins('ridge-run',{{305,5.2},{308,3.2},{311,2.3}});coins('ridge-run',arc(342,.8,11,26,5,.19))
coins('playground',arc(104,3,16.3,21,7,.17));coins('playground',arc(262,-2.4,15.2,36.4,5,.21))
return M
