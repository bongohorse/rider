-- #656: effects of a course: their settings, how many particles there are, how far they reach and when they play.
local kinds=require 'main.game.gadget_kinds'
local effects=require 'main.game.course_effects'
local mech=require 'main.editor.editor_mechanisms'
local function near(a,b,why) assert(math.abs(a-b)<1e-6,(why or '')..': '..a..' is not '..b) end
local function effect(set) local o=kinds.defaults('effect',set);o.id,o.type,o.position='fx','effect',{10,2};return o end
local function compiled(o) local t={};for k,v in pairs(o) do if k~='type' then t[k]=v end end;t.kind='effect';return t end
-- 1. Every ready one of the library is valid, small enough to be shown whole and has a picture.
local ready=0
for _,t in ipairs(kinds.TILES) do if t.kind=='effect' then
    ready=ready+1;local o=effect(t.set)
    assert(kinds.validate({compiled(o)},{},nil));local n,rate=effects.crowd(o)
    assert(n>=1 and n<=effects.MAX);assert(o.plays=='pass' or rate==o.amount,t.id..' asks for more than can be shown')
    assert(effects.SHAPE[o.shape],t.id)
end end
assert(ready==11)
for _,s in ipairs(kinds.field('effect','shape').choices) do assert(effects.SHAPE[s],s) end
for _,s in ipairs(kinds.field('effect','layer').choices) do assert(effects.LAYER[s],s) end
-- 2. A wrong color is refused, in the course and in the editor; the editor takes it typed in any usual way.
for _,bad in ipairs({'red','#12345','#1234567','',7}) do local o=compiled(effect());o.color=bad;assert(not kinds.validate({o},{}),tostring(bad)) end
local o=effect();local e={objects={o}}
assert(mech.set(e,'fx','color','  FFCC00 '));assert(o.color=='#ffcc00')
local ok,why=mech.set(e,'fx','color','blue');assert(not ok and why:match('must be a color like') and o.color=='#ffcc00')
-- 3. How many: born per second times how long they live, never more than the mesh holds; a burst has them all at once.
local n,rate=effects.crowd(effect{amount=20,life=2});assert(n==40 and rate==20)
n,rate=effects.crowd(effect{amount=200,life=8});assert(n==effects.MAX);near(rate,effects.MAX/8)
n,rate=effects.crowd(effect{amount=70,plays='pass'});assert(n==70);near(rate,70/effects.BURST)
local c=effects.constants(effect{color='#ff8000',opacity=50,plays='pass',shape='flame'})
near(c.first[1],1);near(c.first[2],128/255);near(c.first[3],0);near(c.form[3],.5);assert(c.mode[1]==1 and c.form[4]==effects.SHAPE.flame[1])
-- 4. Nothing flies farther than its reach, else it would vanish at the edge of the picture. The way of effect.vp.
local seed=3;local function random() seed=(seed*1103+7919)%99991;return seed/99991 end
local list={effect()};for _,t in ipairs(kinds.TILES) do if t.kind=='effect' then list[#list+1]=effect(t.set) end end
for _,o in ipairs(list) do local reach=effects.reach(o);for _=1,400 do
    local age=random()*o.life;local a=o.angle+(random()-.5)*o.spread;local v=o.speed*(.6+.4*random())
    local slow=math.exp(-o.drag*age);local travel=o.drag>.01 and (1-slow)/o.drag or age;local fall=o.drag>.01 and (age-travel)/o.drag or .5*age*age
    local w=(random()-.5)*o.width
    local x=math.cos(o.angle)*w-math.sin(a)*v*travel+o.wobble*(2*random()-1);local y=math.sin(o.angle)*w+math.cos(a)*v*travel-o.fall*fall
    assert(math.sqrt(x*x+y*y)<=reach+1e-6,o.shape..' flies '..math.sqrt(x*x+y*y)..' of '..reach)
end end
-- 5. The panel: a slider for numbers, a color, a list for many choices; its preview leaves the course alone.
local rows={};for _,f in ipairs(mech.rows(o,e)) do rows[f.key]=mech.slide(o,f) or false end
assert(rows.size.min==.05 and rows.size.max==5 and rows.size.value==o.size and rows.size.step>0 and rows.size.step<=.05)
assert(rows.color.color=='#ffcc00' and #rows.shape.list==12 and rows.layer==false and rows.x.max==nil)
near(rows.angle.max,180);local shown=mech.preview(o,'angle',90);near(shown.angle,math.pi/2);assert(o.angle==0 and shown~=o)
-- Letting go where it was is no change, also for an angle, which is stored in radians.
for _,key in ipairs({'spread','angle','spin'}) do local low=rows[key].min;for v=low,rows[key].max do mech.set(e,'fx',key,v);assert(mech.same(o,key,v) and not mech.same(o,key,v+1) and kinds.validate({compiled(o)},{}),key..' '..v) end end
assert(mech.same(o,'color','#ffcc00') and not mech.same(o,'color','#ffcc01'));mech.set(e,'fx','angle',0)
assert(not mech.preview(o,'size',99));o.locked=true;assert(not mech.preview(o,'size',1));o.locked=nil
-- 6. Play, with a stand-in for the engine: which ones show, and when one that waits for the buggy starts.
local made,gone,values,car=0,0,{},{0,0}
vmath={vector3=function(x,y,z) return {x=x,y=y,z=z} end,vector4=function(x,y,z,w) return {x=x,y=y,z=z,w=w} end}
msg={url=function(_,id) return id end};sys={get_config_number=function(_,d) return d end,get_engine_info=function() return {is_debug=false} end}
factory={create=function() made=made+1;return made end}
go={get_position=function() return {x=car[1]*100,y=car[2]*100} end,set_position=function() end,delete=function() gone=gone+1 end,
    set=function(id,name,v) values[name]={x=v.x,y=v.y,z=v.z,w=v.w} end}
local fire,burst=compiled(effect()),compiled(effect{plays='pass',life=1});burst.id='burst';burst.position={100,0}
local self={station={mechanisms={gadgets={fire,burst}}},vehicle={ready=true,ids={chassis='car'}},wind_time=0,reset_count=0}
local function frame(x,dt,view) car[1]=x;self.wind_time=self.wind_time+(dt or .1);effects.update(self,view or {x-20,-10,x+20,10}) end
frame(0);assert(made==1,'the steady one shows');assert(values.beat.x>=fire.life,'and has been running')
frame(50);assert(gone==1,'out of the picture it is gone')
frame(90);assert(made==1);frame(97);assert(made==2 and values.beat.x==0,'starts when the buggy comes near')
frame(101);near(values.beat.x,.1);frame(101,2);assert(gone==2,'one burst, then nothing while it stands there')
frame(120);frame(99);assert(made==3 and values.beat.x==0,'again when it comes back')
self.reset_count=1;frame(120);frame(97);assert(made==4 and values.beat.x==0,'and after a retry')
self.reset_count=2;frame(97);assert(made==4 and gone==3 and values.beat.x==0,'a retry begins anew with the mesh that is there')
frame(97,0);near(values.beat.x,0,'no time, no change')
factory.create=function() error('no room') end;frame(0);frame(0);assert(self.course_effects.list[1].off,'no room, no effect, no error')
effects.final(self,true);assert(self.course_effects==nil)
-- 7. A course with nothing but effects runs no objects, so it drives as without them.
local idle=require('main.game.mechanisms').idle
local function spec(...) return {crates={},plates={},gates={},gadgets={...}} end
assert(idle(spec(fire,burst)) and idle(spec()) and not idle(spec(fire,{kind='ball'})))
local crate=spec(fire);crate.crates[1]={};assert(not idle(crate))
-- 8. It is a picture: wherever it is, the bounds of the course, whose floor ends a run, stay as they are.
local doc=require 'main.editor.editor_doc'
local level={objects={{id='o1',type='line',points={{0,0},{50,0}}}},start={position={2,1},speed=0},connections={},sampling=doc.SAMPLING}
local before=doc.bounds(level);local far=effect();far.position={400,-60};level.objects[2]=far
for i,v in ipairs(doc.bounds(level)) do near(v,before[i],'bound '..i) end
assert(kinds.validate({compiled(far)},{},{-10,60,-20,30}),'and it may lie outside of them')
assert(doc.extent(level)[2]>400 and doc.extent(level)[3]<-60,'Fit level shows it')
print('PASS course effects: settings, colors, how many, how far, when they play')
