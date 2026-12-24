-- #667: recognises tricks in completed physics steps: airtime, flips, wheelies, clean landings. Pure and read-only, no
-- engine calls. A flight is what air_metrics calls one: from the first step without a wheel or the body on the ground to
-- the first step with one. A trick counts once both wheels stand again; a crash, a reset or a rest on the roof loses it.
local M={
    HOP=.25,          -- s: shorter flights are hops of the suspension and are not reported
    AIR=.8,           -- s: a flight this long is a trick
    BIG_AIR=1.8,      -- s: ... and this long a big one
    FLIP_SLACK=40,    -- degrees a turn may lack for a flip: the ground of take-off and landing slopes differently
    WHEELIE=1.2,      -- s on the rear wheel alone
    WHEELIE_RAISE=8,  -- degrees the nose stands above the ground under the rear wheel
    WHEELIE_SPEED=2,  -- m/s forwards
    WHEELIE_GAP=.15,  -- s the rear wheel may lose the ground on a bump
    CLEAN_GAP=.2,     -- s between the two wheels touching down for a clean landing
    BOUNCE=.15,       -- s: thrown up again this long, the landing was not clean
    SETTLE=.25,       -- s both wheels stand: landed
    ROOF=2,           -- s on the body alone: lost
    POINTS={air=50,wheelie=40,flip=200,clean=50}, -- air and wheelie per second
}
local function wrap(a)
    while a>math.pi do a=a-2*math.pi end
    while a<=-math.pi do a=a+2*math.pi end
    return a
end
local function tens(v) return math.floor(v/10+.5+1e-6)*10 end
function M.new() return {elapsed=0,bonus=0,count=0,flips=0,air=0,wheelie=0,last_air=0,last_turn=0,last_gap=0} end
-- What waits for the landing.
local function add(t,trick)
    t.pending=t.pending or {points=0,tricks={},settled=0,roof=0,clean=true}
    t.pending.points=t.pending.points+trick.points;t.pending.settled=0;t.pending.tricks[#t.pending.tricks+1]=trick
end
local function bank(t,events)
    local p=t.pending;t.pending=nil
    if p.landing and p.clean and p.gap and p.gap<=M.CLEAN_GAP+1e-6 then p.tricks[#p.tricks+1]={kind='clean',points=M.POINTS.clean};p.points=p.points+M.POINTS.clean end
    for _,trick in ipairs(p.tricks) do
        t.count=t.count+1
        if trick.kind=='flip' then t.flips=t.flips+trick.n elseif trick.s then t[trick.kind]=math.max(t[trick.kind],trick.s) end
    end
    t.bonus=t.bonus+p.points
    events[#events+1]={kind='bank',points=p.points,tricks=p.tricks}
end
local function flight_ends(t,f,s)
    local time=t.elapsed-f.start
    if time>=M.HOP then t.last_air,t.last_turn=time,math.deg(f.turn+wrap(s.angle-f.angle)) end
    if time<M.AIR and f.flips==0 then
        if t.pending and time>=M.BOUNCE then t.pending.clean=false end
        return
    end
    if time>=M.AIR then add(t,{kind='air',s=time,big=time>=M.BIG_AIR,points=tens(time*M.POINTS.air)}) end
    if f.flips>0 then add(t,{kind='flip',n=f.flips,back=f.back,points=f.flips*M.POINTS.flip}) end
    local p=t.pending;p.landing,p.at,p.clean,p.gap=true,t.elapsed,true,nil
end
local function wheelie_ends(t)
    local w=t.lift;t.lift=nil
    local time=w and w.last-w.start or 0
    if time>=M.WHEELIE then add(t,{kind='wheelie',s=time,points=tens(time*M.POINTS.wheelie)}) end
end
-- One completed step. s: rear, front, body (loaded contact with the ground), angle (rad), vx (m/s), slope (rad, of the ground
-- under the rear wheel, nil without). Returns the events of this step: {kind='flip', n, back} in the air, {kind='bank',
-- points, tricks} once landed.
function M.step(t,s,dt)
    local events={};t.elapsed=t.elapsed+dt
    if t.closed then return events end
    local up=not s.rear and not s.front and not s.body
    -- The drop onto the ground at the start is no jump.
    t.grounded=t.grounded or not up
    if not t.grounded then return events end
    local f=t.flight
    if up and not f then t.flight={start=t.elapsed,angle=s.angle,turn=0,flips=0,forward=s.vx>=0}
    elseif up then
        f.turn=f.turn+wrap(s.angle-f.angle);f.angle=s.angle
        local n=math.floor((math.abs(math.deg(f.turn))+M.FLIP_SLACK)/360)
        if n>f.flips then f.flips,f.back=n,(f.turn>0)==f.forward;events[1]={kind='flip',n=n,back=f.back} end
    elseif f then t.flight=nil;flight_ends(t,f,s) end
    local raise=s.rear and math.deg(wrap(s.angle-(s.slope or 0))) or 0
    if s.rear and not s.front and not s.body and s.vx>=M.WHEELIE_SPEED and raise>=M.WHEELIE_RAISE and raise<120 then
        t.lift=t.lift or {start=t.elapsed};t.lift.last=t.elapsed
    elseif t.lift and (s.front or s.body or t.elapsed-t.lift.last>M.WHEELIE_GAP) then wheelie_ends(t) end
    local p=t.pending
    if p and not up then
        if s.body then p.clean=false end
        if s.rear and s.front then
            if p.landing and p.gap==nil then p.gap=t.elapsed-p.at;t.last_gap=p.gap end
            p.settled=s.body and 0 or p.settled+dt
        else p.settled=0 end
        p.roof=s.body and not s.rear and not s.front and p.roof+dt or 0
        if p.settled>=M.SETTLE then bank(t,events) elseif p.roof>=M.ROOF then t.pending=nil end
    elseif p then p.settled=0 end
    return events
end
-- The finish line: what is going on counts as it stands, nothing is added afterwards.
function M.finish(t,s)
    local events={}
    if t.closed then return events end
    if t.flight then local f=t.flight;t.flight=nil;flight_ends(t,f,s) end
    if t.lift then wheelie_ends(t) end
    if t.pending then t.pending.clean=false;bank(t,events) end
    t.closed=true
    return events
end
-- What the player reads: at most two callouts for one event.
local COLOURS={air={.45,.85,1},flip={1,.5,.85},wheelie={1,.72,.25},clean={.55,1,.45}}
local TIMES={'','Double ','Triple '}
function M.callouts(event)
    local function line(kind,text,tilt) return {text=text,color=COLOURS[kind],size=2.2,tilt=tilt or 0,duration=1.4} end
    if event.kind=='flip' then
        local name=event.back and 'backflip!' or 'frontflip!'
        return {line('flip',event.n==1 and name:sub(1,1):upper()..name:sub(2) or (TIMES[event.n] or event.n..'x ')..name,5)}
    end
    local out,longest,clean={},nil,false
    for _,trick in ipairs(event.tricks) do
        if trick.kind=='clean' then clean=true elseif trick.s and (not longest or trick.s>longest.s) then longest=trick end
    end
    if longest then out[1]=line(longest.kind,string.format('%s %.1f s',longest.kind=='wheelie' and 'Wheelie' or longest.big and 'Big air' or 'Air',longest.s),-4) end
    if clean then out[#out+1]=line('clean','Clean landing') elseif not longest then out[1]=line('flip','Landed') end
    out[#out].text=out[#out].text..' +'..event.points
    return out
end
return M
