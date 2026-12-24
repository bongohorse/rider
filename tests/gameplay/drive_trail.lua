-- #179: the recorder of the last run (main/game/drive_trail.lua) on made-up motion, and when an editor document may show it.
package.path='./?.lua;'..package.path
local T=require 'main.game.drive_trail'
local DT=1/60
local LEVEL={name='driven'}
local function near(a,b,eps) assert(math.abs(a-b)<=(eps or 1e-6),a..' is not '..b) end
-- Drives phases of {seconds, vx, vy at the start, ground}; a flight falls with 10 m/s2.
local function drive(phases,x,y)
    x,y=x or 0,y or 1
    for _,p in ipairs(phases) do
        local vy=p[3]
        for _=1,math.floor(p[1]/DT+.5) do
            x,y=x+p[2]*DT,y+vy*DT;if not p[4] then vy=vy-10*DT end
            T.observe(x,y,math.sqrt(p[2]^2+vy^2),p[4],false,DT)
        end
    end
    return x,y
end
local same=function(a,b) return a.name~=b.name end
local function shown(instance,course) T.hand_over(instance or 1,course or LEVEL,same);return T.of(instance or 1,course or LEVEL,same) end
-- A jump: from the first step in the air to the first on the ground, with its length, height, time and speed.
do
    T.start(LEVEL);drive({{1,10,0,true},{1,10,5,false},{1,10,0,true}})
    local a,stale=shown();assert(a and not stale and #a.jumps==1)
    local j=a.jumps[1];near(j.length,10,.01);near(j.time,1,.02);near(j.height,1.25,.1);near(j.speed,math.sqrt(100+25),.2);near(j.from[1],10+10*DT,.01);near(j.to[1],20+10*DT,.01)
    local road,air=0,0
    for i=1,#a.x do
        if i>1 then assert(math.abs(a.x[i]-a.x[i-1])<=T.STEP+10*DT+1e-9,'a gap in the line') end
        if a.air[i] then air=air+1;assert(a.jump[i]==1 and a.x[i]>=j.from[1]-1e-9 and a.x[i]<=j.to[1]+1e-9) else road=road+1;assert(not a.jump[i]) end
    end
    assert(road>40 and air>30)
    assert(T.describe(a,T.near(a,15,2.2,.5))==string.format('Jump: %.1f m long, %.1f m high, %.1f s, lands at %.1f m/s',j.length,j.height,j.time,j.speed))
    assert(T.describe(a,T.near(a,5,1,.5))=='Last run: 10.0 m/s here');assert(T.near(a,5,9,.5)==nil)
end
-- The buggy touches down for one step and hops on: both flights stay what they were.
do
    for _,hop in ipairs({{.15,1},{.6,3}}) do
        T.start(LEVEL);local x,y=drive({{1,12,0,true},{1.5,12,7,false},{1/60,12,0,true},{hop[1],12,hop[2],false},{1,12,0,true}})
        assert(x and y);local a=shown();assert(#a.jumps==(hop[1]>=T.AIR and 2 or 1));local j=a.jumps[1];near(j.length,18,.3)
        assert(a.jump[T.near(a,j.top[1],j.top[2],.5)]==1,'the big jump is still the first one');local i=T.near(a,20,a.y[T.near(a,20,3,9)],1);assert(a.air[i] and a.jump[i]==1)
        if hop[1]>=T.AIR then assert(a.jump[T.near(a,a.jumps[2].top[1],a.jumps[2].top[2],.5)]==2 and a.jumps[2].length<8) end
    end
end
-- A bump is road; a start in the air has a landing and no take-off; a run left in the air has neither.
do
    T.start(LEVEL);drive({{1,8,0,true},{.2,8,1,false},{1,8,0,true}})
    local a=shown();assert(#a.jumps==0);for i=1,#a.x do assert(not a.air[i]) end
    T.start(LEVEL);drive({{.8,8,0,false},{1,8,0,true}});a=shown();assert(#a.jumps==1 and not a.jumps[1].from and a.jumps[1].to)
    T.start(LEVEL);drive({{.5,8,0,false},{1,8,0,true}});a=shown();assert(#a.jumps==0,'the buggy settles at the start')
    T.start(LEVEL);drive({{1,8,0,true},{1,8,3,false}});a=shown();assert(#a.jumps==0 and a.air[#a.x])
end
-- Retry and straight back keeps the run before, also when the next run starts fast by itself; a real new run replaces it. A
-- crash ends the run, and a flight like a landing does.
do
    T.start(LEVEL);local x=drive({{3,8,0,true}});T.observe(x,1,8,true,true,DT);drive({{1,8,0,true}},x);T.start(LEVEL);drive({{1,12,0,true}},50)
    local a=shown();near(a.crash[1],x);assert(a.length>23 and a.length<24.1,'nothing after the crash')
    T.start(LEVEL);drive({{3,8,0,true}});T.start(LEVEL);drive({{3,8,0,true}},100);a=shown();assert(a.x[1]>=100 and not a.crash)
    -- Play and straight back: the picture of the last real run stays. A short test run shows when nothing better was driven.
    T.start(LEVEL);drive({{.2,8,0,true}});assert(shown()==a);T.start(LEVEL);drive({{1,8,0,true}},200);assert(shown().x[1]>=200)
    T.start(LEVEL);local px,py=drive({{1,10,0,true},{1,10,5,false}});T.observe(px+.1,py,11,false,true,DT);a=shown();assert(a.crash and #a.jumps==1 and a.air[#a.x] and a.jump[#a.x]==1)
end
-- A short test start that crashes is still the last run when the next one has just begun; a run on another course hides nothing.
do
    T.shown=nil;T.start(LEVEL);drive({{3,8,0,true}});T.start(LEVEL);local x,y=drive({{1.7,13,0,true}},50);T.observe(x+.2,y,13,true,true,DT)
    T.start(LEVEL);drive({{.8,13,0,true}},50);local a=shown();assert(a and a.crash and a.x[1]>=50 and a.length>21,'the crashed test start')
    T.shown=nil;T.start({name='another'});drive({{3,8,0,true}});T.start(LEVEL);drive({{1.8,8,0,true}},70);a=shown();assert(a and a.x[1]>=70,'the run of this course')
end
-- The whole line answers, not only its points.
do
    T.start(LEVEL);drive({{3,13,0,true}});local a=shown()
    for x=1,38,.01 do local i=T.near(a,x,1.02,.05);assert(i and math.abs(a.x[i]-x)<.23,x) end
    assert(T.near(a,45,1,.5)==nil and T.near(a,20,1.6,.5)==nil)
end
-- Only the document of the driven course shows it; after a change it is old, after Undo it is current again.
do
    T.shown=nil;T.start(LEVEL);drive({{1,8,0,true}});T.hand_over(3,{name='another'},same);assert(T.of(3,{name='another'},same)==nil)
    T.start(LEVEL);drive({{1,8,0,true}});T.hand_over(3,{name='driven'},same)
    local a,stale=T.of(3,{name='driven'},same);assert(a and not stale);assert(T.of(4,{name='driven'},same)==nil)
    a,stale=T.of(3,{name='changed'},same);assert(a and stale);a,stale=T.of(3,nil,same);assert(a and stale,'a course with an error')
    a,stale=T.of(3,{name='driven'},same);assert(a and not stale)
end
-- A very long run stays within its limit, from its first to its last point, with its jumps.
do
    T.start(LEVEL);drive({{1,10,0,true},{1,10,5,false},{400,10,0,true}})
    local a=shown();assert(#a.x<=T.LIMIT and #a.x>T.LIMIT/4);near(a.x[1],10*DT);near(a.x[#a.x],4020,2);assert(#a.jumps==1)
    for _,k in ipairs({'y','speed','air','jump'}) do assert(#a[k]==#a.x,k) end
    assert(a.jump[T.near(a,15,2.2,2)]==1)
end
-- Which changes of a course change a run (editor_doc.course_changed): road and objects do; effects, coins and START do not.
-- A shipped course opened as a template is the course that was driven.
do
    local J=require 'tests.gameplay.lib.json';json={decode=J.decode}
    sys={get_save_file=function(app,name) return app..'/'..name end,get_engine_info=function() return {is_debug=true} end,load=function() return {} end,save=function() end}
    html5=nil
    local doc=require 'main.editor.editor_doc'
    local function read(id) local f=assert(io.open('main/game/stations/'..id..'.json','rb'));local d=J.decode(f:read('*a'));f:close();return d end
    for _,id in ipairs({'straight','ramps','steps','gaps-landing','first-run','rolling-hills','ridge-run','playground'}) do
        local d=read(id);local level=assert(doc.compile(doc.template(d)));assert(not doc.course_changed(d,level),id)
    end
    local source=doc.template(read('straight'));local e=source.editor;local plain=assert(doc.compile(source))
    local function with(o) o.id='o'..e.next_id;e.next_id=e.next_id+1;e.objects[#e.objects+1]=o;doc.refresh_version(e);return assert(doc.compile(source)) end
    local s=e.start.position
    local crate=with({type='crate',position={s[1]+9,s[2]+2}});assert(doc.course_changed(plain,crate))
    local kinds=require 'main.game.gadget_kinds';local fire={type='effect',position={s[1]+5,s[2]}}
    for k,v in pairs(kinds.defaults and kinds.defaults('effect') or {}) do fire[k]=v end
    local lit=with(fire);assert(lit.mechanisms.gadgets and #lit.mechanisms.gadgets==1);assert(not doc.course_changed(crate,lit),'an effect does not change the run')
    e.start.position={s[1]+1,s[2]};assert(not doc.course_changed(lit,assert(doc.compile(source))))
    for _,o in ipairs(e.objects) do if o.type=='line' then o.points[1][2]=o.points[1][2]+.05;break end end
    assert(doc.course_changed(lit,assert(doc.compile(source))))
end
-- Nothing is recorded in the editor.
T.live=nil;T.observe(1,1,1,true,false,DT);assert(T.live==nil)
print('PASS drive trail: jumps, bumps, Retry, crash, other and changed courses, very long runs')
