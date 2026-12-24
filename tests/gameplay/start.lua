-- #668: the countdown of an official run and the perfect start, from presses alone; and how the run uses it.
local S=require 'main.game.start'
local DT=1/60
-- presses: {from, to} in seconds after the countdown began. Returns the events with their time and the push over time.
local function run(presses,seconds,waits)
    local s=S.new(waits);local seen,pushed={},0
    for i=0,math.floor((seconds or 4)/DT+.5)-1 do
        local t=i*DT;local gas=0
        for _,p in ipairs(presses) do if t>=p[1]-1e-9 and t<p[2]-1e-9 then gas=1 end end
        for _,e in ipairs(S.step(s,gas,gas>0,DT)) do seen[#seen+1]=(e.beat and tostring(e.beat) or e.go and 'go' or 'perfect')..'@'..string.format('%.2f',t+DT) end
        if S.boost(s) then pushed=pushed+DT end
    end
    return table.concat(seen,' '),pushed,s
end
local GO=S.BEATS*S.BEAT
local function has(presses) local seen,pushed=run(presses);assert((seen:find('perfect',1,true)~=nil)==(pushed>0),seen);return pushed>0 end
-- Three beats, then GO, whatever the player does.
local beats='3@0.02 2@0.50 1@1.00 go@1.50'
local seen,pushed=run({});assert(seen==beats,seen);assert(pushed==0)
seen,pushed=run({{0,9}});assert(seen==beats and pushed==0,'gas held from the start: no push')
-- The window: a little before GO, held through it, or shortly after.
seen,pushed=run({{GO,9}});assert(seen==beats..' perfect@1.52',seen);assert(math.abs(pushed-S.PUSH_TIME)<1e-6,'the push lasts '..pushed)
assert(has({{GO-S.EARLY,9}}) and has({{GO+S.LATE-DT,9}}))
assert(not has({{GO-S.EARLY-2*DT,9}}) and not has({{GO+S.LATE+2*DT,9}}))
-- Let go before GO, or hammering the pedal in the last beat: nothing. An early tap on 3 or 2 does no harm.
assert(not has({{GO-4*DT,GO-DT}}) and not has({{GO-.4,GO-.3},{GO,9}}))
assert(has({{.1,.3},{GO,9}}))
-- The brake wins over the gas: letting go of it with the gas held is no press. Braking ends the push.
do
    local s=S.new();local got=0
    for i=0,239 do local t=i*DT;local brake=t<GO;for _,e in ipairs(S.step(s,brake and 0 or 1,true,DT,brake)) do if e.perfect then got=got+1 end end end;assert(got==0,'brake released at GO')
    s=S.new();for i=0,math.floor(GO/DT+.5)+2 do S.step(s,i*DT>=GO and 1 or 0,true,DT) end;assert(S.boost(s)==S.PUSH)
    S.step(s,0,true,DT,true);assert(not S.boost(s));S.step(s,1,true,DT);assert(not S.boost(s),'the push does not come back')
end
-- The same presses give the same start, step for step.
local a,pa=run({{.2,.4},{GO+.05,9}});local b,pb=run({{.2,.4},{GO+.05,9}});assert(a==b and pa==pb and pa>0)
-- A course that has just been opened waits for the first touch; that touch is no early press.
local s=S.new(true);for _=1,600 do assert(#S.step(s,0,false,DT)==0) end;assert(s.waits and s.clock==-GO)
assert(S.step(s,1,true,DT)[1].beat==3 and not s.waits)
-- What is written on the screen.
local c=S.callouts({{beat=2},{go=true},{perfect=true}});assert(c[1].text=='2' and c[2].text=='GO!' and c[3].text=='Perfect start!')
-- In the run: held gas moves nothing and costs no time before GO; then the clock runs by itself. Practice starts at once, as before.
local posted={};msg={post=function(_,id,data) posted[#posted+1]={id=id,data=data} end}
package.loaded['main.game.run_best']={poll=function() end,new=function() return {} end}
package.loaded['main.game.course_catalog']={index=function() return 1 end}
sys=sys or {};sys.get_engine_info=function() return {is_debug=false} end
local M,R=require 'main.game.run_runtime',require 'main.game.run'
local preset=require('main.game.vehicle_preset').game
local function owner() return {station={id='first-run',name='x',start_speed=0,medal_times={},finish={}},preset=preset,crash_enabled=true,time_factor=1,replay={},testcase='',session_generation=1} end
local function gas(v) return {throttle=v,brake_reverse=0,lean=0,allow_reverse=true} end
local o=owner();M.ready(o);assert(o.race.official and o.start.waits,'opened: waits')
for _=1,60 do assert(M.command(o,gas(0),DT).throttle==0) end;assert(o.race.state=='ready' and o.start.waits)
M.ready(o);assert(o.start.waits,'a reset before the first touch still waits')
local n=0;while o.race.state=='ready' do local cmd=M.command(o,gas(1),DT);M.observe(o,DT);n=n+1;if o.race.state=='ready' then assert(cmd.throttle==0 and o.race.elapsed==0) else assert(cmd.throttle==1 and not cmd.push) end end
assert(math.abs(n*DT-GO)<=DT+1e-9,'GO after '..n*DT)
M.ready(o);assert(not o.start.waits,'Retry counts down at once')
n=0;while o.race.state=='ready' do M.command(o,gas(0),DT);n=n+1 end
local cmd=M.command(o,gas(1),DT);assert(cmd.push==S.PUSH and cmd.throttle==1,'perfect');M.observe(o,DT);assert(o.race.elapsed>0,'the clock runs from GO')
local calls=0;for _,p in ipairs(posted) do if p.id=='callouts' then calls=calls+1 end end;assert(calls==9,'3 2 1 GO twice and the perfect start: '..calls)
local practice=owner();practice.modified=true;M.ready(practice);assert(not practice.race.official and practice.start==nil);assert(M.command(practice,gas(1),DT).throttle==1 and practice.race.state=='running')
-- A change of the rules during the countdown makes it practice: it starts at once.
local changed=owner();M.ready(changed);M.command(changed,gas(1),DT);assert(changed.race.state=='ready');changed.modified=true;M.observe(changed,DT);assert(M.command(changed,gas(1),DT).throttle==1 and changed.race.state=='running')
print('PASS start: countdown, window, early and late presses, waits for the first touch, practice starts at once')
