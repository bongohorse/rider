-- #667: the trick detector (main/game/tricks.lua) on made-up motion: airtime, flips both ways, wheelie, clean landing, and no
-- trick from bumps, hops, the drop at the start, a crash or a rest on the roof.
local T=require 'main.game.tricks'
local DT=1/60
-- A script of phases {seconds, ground, turn (degrees over the phase), vx, slope}; ground: 'both', 'rear', 'front', 'body', 'air'.
local function drive(phases,t,angle)
    t,angle=t or T.new(),angle or 0;local events,said={},{}
    local s
    for _,p in ipairs(phases) do
        local n=math.floor(p[1]/DT+.5)
        for _=1,n do
            angle=angle+math.rad(p[3] or 0)/n
            s={rear=p[2]=='both' or p[2]=='rear',front=p[2]=='both' or p[2]=='front',body=p[2]=='body',angle=math.atan2(math.sin(angle),math.cos(angle)),vx=p[4] or 8,slope=p[5]}
            for _,e in ipairs(T.step(t,s,DT)) do events[#events+1]=e;for _,c in ipairs(T.callouts(e)) do said[#said+1]=c.text end end
        end
    end
    return t,table.concat(said,'|'),events,s,angle
end
local function is(got,want) assert(got==want,'got "'..tostring(got)..'", expected "'..tostring(want)..'"') end
-- Airtime is the time from the first step in the air to the first on the ground, exactly.
do
    local t,said=drive({{1,'both'},{1.4,'air'},{1,'both'}});is(said,'Air 1.4 s|Clean landing +120');assert(math.abs(t.last_air-1.4)<1e-9 and t.bonus==120 and t.count==2 and math.abs(t.air-1.4)<1e-9)
    t,said=drive({{1,'both'},{2,'air'},{.1,'rear'},{1,'both'}});is(said,'Big air 2.0 s|Clean landing +150')
    t,said=drive({{1,'both'},{1,'air'},{.4,'rear'},{1,'both'}});is(said,'Air 1.0 s +50');assert(t.bonus==50)
end
-- Nothing from normal driving: hops, short jumps, bumps under one wheel, the drop at the start, reversing on the rear wheel.
do
    local bumps={{.5,'air'}};for i=1,40 do bumps[#bumps+1]={.3,'both'};bumps[#bumps+1]={i%4*.2,'air',i%3*4};bumps[#bumps+1]={.1,'front'};bumps[#bumps+1]={i%5*.2,'rear',5};bumps[#bumps+1]={.2,'both',-5-i%3*4} end
    local t,said=drive(bumps);is(said,'');assert(t.bonus==0 and t.count==0)
    t,said=drive({{1,'both'},{3,'rear',20,-4},{1,'both',-20}});is(said,'')
    -- Up a steep slope the car is as steep as the ground: no wheelie, also when the front wheel floats.
    t,said=drive({{1,'both',30,8,math.rad(30)},{3,'rear',0,8,math.rad(30)},{1,'both',0,8,math.rad(30)}});is(said,'')
end
-- Flips: called in the air, counted on the wheels; the direction follows the way the car drives.
do
    local t,said,events=drive({{1,'both'},{1.5,'air',360},{1,'both'}});is(said,'Backflip!|Air 1.5 s|Clean landing +330');assert(t.flips==1 and t.bonus==330 and events[1].kind=='flip')
    t,said=drive({{1,'both'},{1.5,'air',-345},{1,'both',-15}});is(said,'Frontflip!|Air 1.5 s|Clean landing +330')
    t,said=drive({{1,'both',0,-8},{1.5,'air',-360,-8},{1,'both'}});is(said,'Backflip!|Air 1.5 s|Clean landing +330')
    t,said=drive({{1,'both'},{2,'air',700},{1,'both',20}});is(said,'Backflip!|Double backflip!|Big air 2.0 s|Clean landing +550');assert(t.flips==2)
    t,said=drive({{1,'both'},{1.5,'air',250},{1,'both',110}});is(said,'Air 1.5 s|Clean landing +130');assert(t.flips==0)
    -- Rolling over on the ground is no flip.
    t,said=drive({{1,'both'},{.5,'body',180},{.5,'body',180},{1,'both'}});is(said,'');assert(t.flips==0)
end
-- Landed on the roof: lost after two seconds, kept if the car gets back on its wheels before that. A reset loses it at once.
do
    local t,said=drive({{1,'both'},{1.5,'air',360},{2.5,'body'},{1,'both'}});is(said,'Backflip!');assert(t.bonus==0 and t.flips==0)
    t,said=drive({{1,'both'},{1.5,'air',360},{1,'body'},{1,'both'}});is(said,'Backflip!|Air 1.5 s +280')
    t,said=drive({{1,'both'},{1.5,'air',360},{.1,'both'}});is(said,'Backflip!');assert(T.new().bonus==0 and t.bonus==0)
    -- Thrown up again after the touch: counted, but not clean.
    t,said=drive({{1,'both'},{1.5,'air'},{.1,'both'},{.3,'air'},{1,'both'}});is(said,'Air 1.5 s +80')
    -- It has to stand for a quarter of a second in one go: touches between hops do not add up, and a crash after them pays nothing.
    t,said=drive({{1,'both'},{1.2,'air',360},{.2,'both'},{.7,'air'},{.083,'both'},{3,'body'}});is(said,'Backflip!');assert(t.bonus==0)
    t,said=drive({{1,'both'},{1.2,'air',360},{.083,'both'},{.133,'air'},{.083,'both'},{.133,'air'},{.083,'both'},{.133,'air'},{.083,'both'},{3,'body'}});is(said,'Backflip!');assert(t.bonus==0)
end
-- Wheelie: rear wheel, nose up, forwards; a short hop of the rear wheel does not end it.
do
    local t,said=drive({{1,'both'},{.1,'rear',15},{1.4,'rear'},{.1,'air'},{.5,'rear'},{1,'both',-15}});is(said,'Wheelie 2.0 s +80');assert(t.bonus==80 and t.wheelie>1.9)
    t,said=drive({{1,'both'},{.1,'rear',15},{.9,'rear'},{1,'both',-15}});is(said,'')
    t,said=drive({{1,'both'},{.1,'rear',15},{1.4,'rear'},{.3,'body',90}});is(said,'')
end
-- The finish line ends it: what is in the air counts, nothing comes after.
do
    local t,_,_,s=drive({{1,'both'},{1.2,'air',340}});local e=T.finish(t,s);assert(#e==1 and t.flips==1 and t.bonus==260 and T.callouts(e[1])[1].text=='Air 1.2 s +260')
    assert(#T.finish(t,s)==0);local _,said=drive({{1,'both'},{2,'air'},{1,'both'}},t);is(said,'');assert(t.bonus==260)
end
print('PASS tricks: airtime, flips, wheelies, clean landings; bumps, crashes and rests on the roof count nothing')
