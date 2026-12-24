-- Bridges, hanging weights, platforms and what breaks (#694-#697): shapes, joints, rules and the editor's part.
sys=sys or {get_config_number=function(_,d) return d end,get_engine_info=function() return {is_debug=false} end,get_config_int=function(_,d) return d end,get_config_string=function(_,d) return d end}
local kinds=require 'main.game.gadget_kinds'
local spans=require 'main.game.gadget_spans'
local breaks=require 'main.game.gadget_break'
local D=require 'main.editor.editor_doc'
local E=require 'main.editor.editor_edit'
local M=require 'main.editor.editor_mechanisms'
local H=require 'main.editor.editor_object_handles'
local gaps=require 'main.editor.editor_gaps'
local function near(a,b,why,tolerance) assert(math.abs(a-b)<(tolerance or 1e-6),(why or '')..': '..tostring(a)..' ~= '..tostring(b)) end
local function object(kind,x,y,set) local o=kinds.defaults(kind,set);o.id,o.kind,o.position='o1',kind,{x,y};return o end

-- A bridge hangs between its ends in planks of equal length; more slack hangs lower, no slack is straight.
for _,c in ipairs({{8,0,2},{30,8,25},{3,-8,0},{12,0,5},{30,0,25}}) do
    local pts=spans.points(c[1],c[2],c[3]);local direct=math.sqrt(c[1]^2+c[2]^2);local total,first=0
    near(pts[1][1],0);near(pts[#pts][1],c[1],'right end');near(pts[#pts][2],c[2],'right end height')
    for i=2,#pts do local l=math.sqrt((pts[i][1]-pts[i-1][1])^2+(pts[i][2]-pts[i-1][2])^2);first=first or l;near(l,first,'equal planks',.06);total=total+l end
    near(total,direct*(1+c[3]/100),'length',direct*.012);assert(#pts-1<=spans.MAX and #pts-1>=3)
    for i=2,#pts-1 do assert(pts[i][2]<=pts[i][1]/c[1]*c[2]+1e-6,'never above its ends') end
end
-- Every plank is a body; joints tie them to each other and to the road at both ends, on the road's height.
local b=object('bridge',20,3,{length=12,rise=1});local pieces,joints=kinds.pieces(b),kinds.joints(b)
assert(#pieces==kinds.count(b) and #joints==#pieces+1 and joints[1].a==0 and joints[1].b==1 and joints[#joints].a==#pieces and joints[#joints].b==0)
near(joints[1].x,20);near(joints[1].y,3-kinds.PLANK/2);near(joints[#joints].x,32);near(joints[#joints].y,4-kinds.PLANK/2)
for i,p in ipairs(pieces) do
    local c,s=math.cos(p.angle),math.sin(p.angle)
    near(p.x-p.half*c,joints[i].x,'plank starts at its joint',1e-6);near(p.y-p.half*s,joints[i].y,'plank starts at its joint',1e-6)
end
-- A hanging weight starts at its angle on the end of its chain and clears the ground when placed.
local w=object('pendulum',0,10,{length=4,angle=math.rad(90)});local p=kinds.pieces(w)[1];near(p.x,4,'to the right');near(p.y,10,nil,1e-6);near(kinds.joints(w)[1].length,4)
w=M.new_gadget(M.tile('pendulum'),'o1',{0,0});w.angle=0;assert(kinds.boxes(w)[1][3]>0,'clears the ground')
-- A platform stands fixed, a crate falls; both are boxes.
assert(kinds.body_type(object('box',0,0,{hold='fixed'}))=='static' and kinds.body_type(object('box',0,0))=='dynamic')
-- Planks count against the course's cap on moving parts.
local many={};for i=1,8 do many[i]=object('bridge',i*40-200,0,{length=30});many[i].id='o'..i end
local ok,err=kinds.validate(many,{});assert(not ok and err:match('counts its planks'),err)

-- What breaks: a hard hit of something heavy enough, or weight for the set time; a pause lets it recover.
local DT=1/60
local function crate(set) return object('box',0,0,set) end
local glass=crate({material='glass',breaks='hit'})
assert(breaks.step(breaks.new(),glass,DT,7,300,0) and not breaks.step(breaks.new(),glass,DT,2,300,0) and not breaks.step(breaks.new(),glass,DT,9,3,0),'hard and heavy')
assert(not breaks.step(breaks.new(),crate(),DT,30,900,0),'never')
local function hold(s,o,weight,seconds,own) local broke=false;for _=1,math.floor(seconds/DT+.5) do broke=breaks.step(s,o,DT,0,weight*DT,own or 0) or broke end;return broke end
local plank=crate({breaks='load',delay=.8})
assert(not hold(breaks.new(),plank,79,5),'a wooden crate is too light');assert(not hold(breaks.new(),plank,470,.7) and hold(breaks.new(),plank,470,.9),'the buggy after .8 s')
local s=breaks.new();hold(s,plank,470,.4);near(breaks.strain(s,plank),.5,'half way',.05);hold(s,plank,0,2);near(breaks.strain(s,plank),0,'recovers')
assert(hold(s,plank,470,.9) and not breaks.step(s,plank,DT,0,99,0),'breaks once')
assert(not hold(breaks.new(),plank,80,5,80),'its own weight does not break a standing crate')

-- Ends that differ by less than a rounded number are different bridges: each ends exactly where it should.
for _,dx in ipairs({12,12+1e-7,12+1e-12}) do local pts=spans.points(dx,1,2);assert(pts[#pts][1]==dx,'exact end') end
-- In the editor: a bridge placed at a gap spans it, also over an open jump gap and a step.
local d=D.blank('gaps','Gaps');local e=d.editor
e.objects={{id='o1',type='line',points={{-20,0},{20,0}}},{id='o2',type='line',points={{30,1},{60,1}}},{id='o3',type='line',points={{100,1},{140,1}}}};e.next_id=4;assert(D.validate(d))
local g=gaps.at(e,{25,-3});near(g.from[1],20);near(g.from[2],0);near(g.length,10);near(g.rise,1)
assert(gaps.at(e,{19,0}).length==10 and gaps.at(e,{31,1}).length==10,'at its edges as well')
assert(not gaps.at(e,{0,0}) and not gaps.at(e,{80,1}),'not on the road, not over 40 m')
-- Rows that mean nothing yet are hidden.
local box=M.new_gadget(M.tile('box'),'o4',{0,0});e.objects[4]=box;e.next_id=5
local function has(key) return M.row(box,e,key)~=nil end
assert(has('breaks') and not has('delay'));assert(M.set(e,'o4','breaks','load') and has('delay') and M.set(e,'o4','delay','2') and box.delay==2)
-- A longer chain keeps its hook; a longer bridge its left end.
local swing=M.new_gadget(M.tile('pendulum'),'o5',{50,1});e.objects[5]=swing;e.next_id=6
local hook=swing.position[2];assert(M.set(e,'o5','length','6') and swing.position[2]==hook)
-- Mirror: the bridge ends where it began and climbs the other way; the weight starts on the other side.
local span=M.new_gadget({kind='bridge',set={length=10,rise=1}},'o6',{20,0});e.objects[6]=span;e.next_id=7;D.refresh_version(e);assert(D.validate(d))
E.mirror(e,{'o6','o5'},1);assert(D.validate(d))
local seen={};for i=7,#e.objects do seen[e.objects[i].type]=e.objects[i] end
near(seen.bridge.rise,-1);near(seen.bridge.position[2],1,'its left end is the old right one');near(seen.pendulum.angle,-swing.angle)
-- START may stand under a hanging chain and on the road beside a bridge, not inside a plank or the weight.
local free=D.blank('start','Start');free.editor.objects={{id='o1',type='line',points={{-20,0},{20,0}}},M.new_gadget(M.tile('pendulum'),'o2',{0,0})};free.editor.next_id=3;D.refresh_version(free.editor)
assert(not D.blocked(free.editor,{0,.8}));free.editor.objects[2].angle=0;assert(D.blocked(free.editor,{0,.8}).id=='o2')

-- Handles: the ends go where they are dragged and the other one stays, the middle sets the slack.
local function drag(o,name,to,steps)
    local v=H.values(o);local at;for _,h in ipairs(H.list(o)) do if h.name==name then at=h.p end end;assert(at,name)
    return H.assign(o,H.drag(o.type,name,v,{to[1]-at[1],to[2]-at[2]},steps or {}))
end
span=M.new_gadget({kind='bridge'},'o1',{20,0});drag(span,'right',{32,2});near(span.length,12);near(span.rise,2);near(span.position[1],20)
drag(span,'left',{22,1});near(span.length,10);near(span.rise,1);near(span.position[1],22);near(span.position[2],1)
drag(span,'right',{99,99});near(span.length,30);near(span.rise,8)
span=M.new_gadget({kind='bridge',set={length=10}},'o1',{0,0});drag(span,'sag',{5,-1.5});near(span.slack,6,nil,1e-3)
local low=0;for _,q in ipairs(spans.points(10,0,span.slack)) do low=math.min(low,q[2]) end;near(low,-1.5,'hangs where it was dragged',.1)
drag(span,'sag',{5,3});near(span.slack,0)
w=M.new_gadget(M.tile('pendulum'),'o1',{0,0});local x,y=w.position[1],w.position[2]
drag(w,'weight',{x+3,y-3});near(w.length,3*math.sqrt(2));near(w.angle,math.pi/4);near(w.position[2],y);drag(w,'girth',{x+(w.length+1)*math.sin(w.angle),y-(w.length+1)*math.cos(w.angle)});near(w.radius,1)
print('PASS bridges, hanging weights, platforms, breaking')
