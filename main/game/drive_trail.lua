-- #179: the way of the last run, for the editor. The game world adds what the vehicle did after each step (read-only: no body,
-- command or recording sees it); the edit world draws it (main/editor/editor_trail.lua). It lives in the shared Lua context,
-- so the world change between Play and Edit cannot lose it, and it is never saved.
-- Lengths in metres, speeds in m/s, times in s.
local M={STEP=.25,LIMIT=3000,ENOUGH=5,LEAST=2,AIR=.3,DROP=2}
-- STEP: metres between two points; LIMIT: points kept, then every second one goes and STEP doubles for this run;
-- ENOUGH: a run shorter than this (metres) does not replace the one before; LEAST: nor does one that has only just begun (seconds)
-- when the player goes back to the editor: after a crash the next run starts by itself;
-- AIR: a shorter flight is a bump of the road, not a jump; DROP: the buggy always settles at the start, only a deeper fall
-- there (a test start in the air) is a landing.
-- air: the number of the flight a point belongs to, or false.
local function attempt(level) return {level=level,step=M.STEP,length=0,time=0,flights=0,x={},y={},speed={},air={},jump={},jumps={}} end
local function moved(a) return a and a.length>=M.ENOUGH end
local function enough(a) return moved(a) and a.time>=M.LEAST end
-- A new world or a Retry: a new run begins.
function M.start(level)
    if moved(M.live) then M.last=M.live end
    M.live=attempt(level)
end
local function thin(a)
    local n=#a.x
    for _,key in ipairs({'x','y','speed','air','jump'}) do
        local list,kept=a[key],{}
        for i=1,n,2 do kept[#kept+1]=list[i] end
        a[key]=kept
    end
    a.step=a.step*2
end
local function add(a,x,y,speed,air)
    local n=#a.x+1
    a.x[n],a.y[n],a.speed[n],a.air[n],a.jump[n]=x,y,speed,air,false
end
local function land(a,f)
    a.flight=nil
    -- The points of this flight are the last ones (the one before may have ended a step earlier); a bump turns back into road.
    local jump=f.time>=M.AIR and (not f.first or f.y-a.py>=M.DROP) and #a.jumps+1 or false
    if jump then a.jumps[jump]={from=not f.first and {f.x,f.y} or nil,to={a.px,a.py},top={f.tx,f.top},length=math.abs(a.px-f.x),height=f.top-f.y,time=f.time,speed=f.speed} end
    for i=#a.x,1,-1 do
        if a.air[i]~=f.number then break end
        a.air[i],a.jump[i]=jump and f.number,jump
    end
end
-- One completed step: chassis centre, its speed, whether the vehicle touches anything, whether it crashed.
function M.observe(x,y,speed,ground,crashed,dt)
    local a=M.live
    if not a or a.crash then return end
    local first=a.px==nil
    if not first then a.length=a.length+math.sqrt((x-a.px)^2+(y-a.py)^2) end
    a.px,a.py,a.time=x,y,a.time+dt
    local f=a.flight
    if ground and f then
        add(a,x,y,f.speed,f.number);land(a,f)
    elseif not ground then
        if not f then
            a.flights=a.flights+1;f={number=a.flights,x=x,y=y,tx=x,top=y,time=0,first=first};a.flight=f
            add(a,x,y,speed,f.number)
        end
        if y>f.top then f.tx,f.top=x,y end
        f.time,f.speed=f.time+dt,speed
    end
    local n=#a.x
    if n==0 or (x-a.x[n])^2+(y-a.y[n])^2>=a.step^2 then add(a,x,y,speed,a.flight and a.flight.number or false) end
    if crashed then
        -- A crash ends a flight like a landing does.
        if a.flight then add(a,x,y,speed,a.flight.number);land(a,a.flight) else add(a,x,y,speed,false) end
        a.crash={x,y}
    end
    if #a.x>M.LIMIT then thin(a) end
end
-- Back to the editor: the run belongs to the open document when that is the course it was driven on. changed: tells whether
-- two courses drive differently (editor_doc.course_changed); course: the open document, compiled.
function M.hand_over(instance,course,changed)
    local function here(a) return a and course and not changed(a.level,course) and a end
    local a=here(enough(M.live) and M.live) or here(M.last) or here(moved(M.live) and M.live)
    if a then
        a.instance,a.level=instance,course
        M.shown=a
    end
    M.live,M.last=nil,nil
end
-- The run to show for a document instance, and whether its course was changed since.
function M.of(instance,course,changed)
    local a=M.shown
    if not a or a.instance~=instance then return nil end
    -- The compiled course is a new table after every edit.
    if a.compared~=course or a.stale==nil then a.compared,a.stale=course,not course or changed(a.level,course) end
    return a,a.stale
end
-- The point whose piece of the line is nearest within reach, or nil.
function M.near(a,x,y,reach)
    local best,at=reach*reach,nil
    for i=1,#a.x do
        local px,py=a.x[i],a.y[i];local d=(px-x)^2+(py-y)^2
        if d<=best then best,at=d,i end
        if i>1 then
            local qx,qy=a.x[i-1],a.y[i-1];local dx,dy=px-qx,py-qy;local l=dx*dx+dy*dy
            local t=l>0 and ((x-qx)*dx+(y-qy)*dy)/l or 0
            if t>0 and t<1 then
                d=(qx+t*dx-x)^2+(qy+t*dy-y)^2
                if d<best then best,at=d,t<.5 and i-1 or i end
            end
        end
    end
    return at
end
-- brief: only what a jump was like, nothing about the road.
function M.describe(a,i,brief)
    local j=a.jump[i] and a.jumps[a.jump[i]]
    if j then return string.format('Jump: %.1f m long, %s%.1f s, lands at %.1f m/s',j.length,j.height>=.1 and string.format('%.1f m high, ',j.height) or '',j.time,j.speed) end
    return not brief and string.format('Last run: %.1f m/s here',a.speed[i]) or nil
end
return M
