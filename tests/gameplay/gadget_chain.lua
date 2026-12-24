-- Chains between two things and a chain that carries nothing (#695): their line, what the ends hold, the editor's part.
sys=sys or {get_config_number=function(_,d) return d end,get_engine_info=function() return {is_debug=false} end,get_config_int=function(_,d) return d end,get_config_string=function(_,d) return d end}
local kinds=require 'main.game.gadget_kinds'
local spans=require 'main.game.gadget_spans'
local looks=require 'main.game.gadget_look'
local D=require 'main.editor.editor_doc'
local E=require 'main.editor.editor_edit'
local M=require 'main.editor.editor_mechanisms'
local H=require 'main.editor.editor_object_handles'
local function near(a,b,why,tolerance) assert(math.abs(a-b)<(tolerance or 1e-6),(why or '')..': '..tostring(a)..' ~= '..tostring(b)) end

-- The line: links of equal length from end to end, as long as the chain, deepest in the middle; also hanging straight
-- down in a loop, to the left, and drawn straight when the way is longer than the chain.
for _,c in ipairs({{4,0,4.2},{-7,3,9},{0,-5,6},{0,0,3},{12,12,27}}) do
    local n=spans.links(c[3]);local pts=spans.hang(c[1],c[2],c[3],n);assert(#pts==n+1 and n<=spans.LINKS)
    near(pts[1][1],0);near(pts[n+1][1],c[1]);near(pts[n+1][2],c[2])
    local fine,total=spans.hang(c[1],c[2],c[3],400),0;for i=2,401 do total=total+math.sqrt((fine[i][1]-fine[i-1][1])^2+(fine[i][2]-fine[i-1][2])^2) end
    near(total,c[3],'as long as the chain',c[3]*.01)
    for i=2,n do assert(pts[i][2]<=c[2]*(i-1)/n+1e-6 or c[1]==0 or pts[i][2]<=pts[i][1]/c[1]*c[2]+1e-6,'hangs below its ends') end
end
local taut=spans.hang(3,4,4.9,5);near(taut[3][1],1.2);near(taut[3][2],1.6,'straight when pulled')

-- With a loose end it falls straight down; what does not fit lies on the ground.
local function floor(height) return function() return height end end
local free=spans.fall(3,5,2,4,floor(0));near(free[5][1],3);near(free[5][2],3)
free=spans.fall(3,1,4,8,floor(0));near(free[3][1],3);near(free[3][2],0);near(free[9][1],0);near(free[9][2],0)
free=spans.fall(3,1,4,8,function() end);near(free[9][2],-3,'no ground')

-- What an end holds: the thing under it, turned ones too, the nearest middle of two; pads and air hold nothing.
local things={{type='crate',position={0,.6}},{type='box',position={5,2},angle=math.rad(45),width=2,height=2},{type='ball',position={5.9,2},radius=.6},{type='spring',position={10,0}},{type='bridge',position={20,0},length=8}}
local i,piece,pose=kinds.grab(things,.5,1);assert(i==1 and piece==1);near(pose.u,.5);near(pose.v,.4)
assert(not kinds.grab(things,.7,1),'beside it');assert(kinds.grab(things,5,3.3)==2,'the tip of a turned box');assert(not kinds.grab(things,5.95,2.95),'not its old corner')
assert(kinds.grab(things,5.8,2)==3 and kinds.grab(things,5.1,2)==2);assert(not kinds.grab(things,10,0));i,piece=kinds.grab(things,24.5,-.76);assert(i==5 and piece==5,'a plank of a bridge')

-- Its data: no body of its own, one joint, a rope as long as the way and the slack.
local o=kinds.defaults('chain',{length=3,rise=4,slack=20});o.id,o.kind,o.position='o1','chain',{1,2}
near(kinds.rope(o),6);assert(kinds.count(o)==0 and #kinds.pieces(o)==0 and #kinds.boxes(o)==0 and not kinds.solid(o) and not kinds.loose('chain'))
local j=kinds.joints(o);assert(#j==1);near(j[1].rope,6);near(j[1].ends[2][1],4);near(j[1].ends[2][2],6);assert(kinds.validate({o},{}))
o.length=13;local ok,err=kinds.validate({o},{['x']='x'});assert(not ok and err:match('%-12 to 12'),err)
assert(#looks.parts({kind='chain',position={0,0},length=4,rise=0,slack=0})==spans.links(4)+2,'links and two bolts')
-- A hanging chain without a ball is light and asks for no ball's settings.
local w=kinds.defaults('pendulum',{carries='nothing'});w.kind,w.position='pendulum',{0,9};assert(kinds.pieces(w)[1].radius<.2 and kinds.pieces(w)[1].mass<2)
for _,p in ipairs(looks.parts(w)) do assert(not p.image:match('^ball')) end

-- In the editor: placed on a crate it reaches to the next loose thing; its ends move along, also with a typed position.
local d=D.blank('chain','Chain');local e=d.editor
e.objects={{id='o1',type='line',points={{-20,0},{40,0}}},M.new_gadget(M.tile('box'),'o2',{10,0}),M.defaults('crate','o3',{14,0}),M.new_gadget(M.tile('platform'),'o4',{11.5,3})};e.next_id=5
local at=assert(M.chain_at(e,{10.4,.9}));near(at.from[1],10);near(at.length,4);assert(at.to.id=='o3','loose things first');assert(not M.chain_at(e,{-5,1}))
local chain=M.new_gadget({kind='chain',set={length=at.length,rise=at.rise}},'o5',at.from);e.objects[5]=chain;e.next_id=6;D.refresh_version(e);assert(D.validate(d))
local function holds() local a,b=M.holds(e,e.objects[5]);return (a and a.id or '-')..(b and b.id or '-') end
assert(holds()=='o2o3',holds())
E.translate(e,{'o3'},{2,1});near(e.objects[5].length,6);near(e.objects[5].rise,at.rise+1);assert(holds()=='o2o3')
E.translate(e,{'o2'},{-1,0});near(e.objects[5].position[1],9);near(e.objects[5].length,7);assert(holds()=='o2o3')
E.translate(e,{'o2','o3'},{1,1});near(e.objects[5].position[1],10);near(e.objects[5].length,7);assert(holds()=='o2o3')
assert(M.set(e,'o3','x','15'));near(e.objects[5].length,5);assert(holds()=='o2o3')
E.translate(e,{'o3'},{20,0});assert(holds()=='o2-','too far: it lets go');near(e.objects[5].length,5);E.translate(e,{'o3'},{-20,0});assert(D.validate(d))
e.objects[5].locked=true;E.translate(e,{'o3'},{0,2});near(e.objects[5].length,5);assert(holds()=='o2-','a locked chain stays');e.objects[5].locked=nil
local out=assert(D.compile(d));local built;for _,g in ipairs(out.mechanisms.gadgets) do if g.kind=='chain' then built=g end end;near(built.length,5);assert(out.mechanisms.version==2)
-- Handles: an end goes where it is dragged, the middle sets the slack.
local function drag(o,name,to) local v=H.values(o);local h;for _,q in ipairs(H.list(o)) do if q.name==name then h=q.p end end;return H.assign(o,H.drag(o.type,name,v,{to[1]-h[1],to[2]-h[2]},{})) end
local c=M.new_gadget({kind='chain'},'o1',{0,0});drag(c,'right',{-5,3});near(c.length,-5);near(c.rise,3);drag(c,'left',{1,1});near(c.position[1],1);near(c.length,-6);near(c.rise,2)
c=M.new_gadget({kind='chain',set={length=6}},'o1',{0,0});drag(c,'sag',{3,-2});near(spans.depth(6,0,kinds.rope(c)),2,'hangs where it was dragged',1e-3);drag(c,'sag',{3,1});near(c.slack,0)
-- Mirror: it starts at the other end.
e.objects[5]=M.new_gadget({kind='chain',set={length=6,rise=2}},'o5',{20,3});E.mirror(e,{'o5'},1);local m=e.objects[#e.objects];near(m.length,6);near(m.rise,-2);near(m.position[2],5)

-- The ends stay on their things whatever happens to these: typed size, handle, angle, a ball that shrinks.
local function pair(a,b) local e={objects={a,b}};local at=M.chain_at(e,{a.position[1],a.position[2]});e.objects[3]=M.new_gadget({kind='chain',set={length=at.length,rise=at.rise}},'c',{0,0});e.objects[3].position=at.from;return e end
local function both(e,why) local x,y=M.holds(e,e.objects[3]);assert(x==e.objects[1] and y==e.objects[2],why) end
local function crate(id,x,set) local o={id=id,type='box',position={x,1},width=2,height=2};for k,v in pairs(set or {}) do o[k]=v end;return o end
local e=pair(crate('a',10),crate('b',16));both(e,'tied');assert(M.set(e,'a','height',.4));both(e,'a lower box');near(e.objects[1].position[2],.2);near(e.objects[3].position[2],.2)
assert(M.set(e,'b','width',.5));assert(M.set(e,'b','angle',45));both(e,'a turned box');assert(M.set(e,'b','x',18));both(e,'a typed place');near(e.objects[3].length,8)
e=pair(crate('a',10),{id='b',type='ball',position={16,.6},radius=.6});e.objects[3].rise=e.objects[3].rise+.5;both(e,'high on the ball');assert(M.set(e,'b','radius',.25));both(e,'a small ball')
-- An end near a corner stays near that corner when the box turns; a locked chain never moves.
e=pair(crate('a',10),crate('b',16));e.objects[3].position={10.95,1.95};e.objects[3].length=5.05;e.objects[3].rise=-.95;both(e,'at a corner');assert(M.set(e,'a','angle',90));both(e,'the corner went round');near(e.objects[3].position[1],9.05);near(e.objects[3].position[2],1.95)
e.objects[3].locked=true;local was=e.objects[3].position[1];assert(M.set(e,'a','x',12));near(e.objects[3].position[1],was)
-- Too far: the chain lets go, and the caller knows.
e=pair(crate('a',10),crate('b',16));local _,_,lost=M.set(e,'b','x',30);assert(lost==1);local x,y=M.holds(e,e.objects[3]);assert(x and not y)
-- On an edge, however the last digit was rounded; and one answer in every order.
for i=0,400 do local o={type='crate',position={i*.1,.6}};for _,at in ipairs({i*.1,tonumber(string.format('%.14g',i*.1))}) do assert(kinds.grab({o},at,1.2)==1 and kinds.grab({o},at+.6,.6)==1,'edge at '..i) end;assert(not kinds.grab({o},i*.1,1.23)) end
local left,right={type='crate',position={10,1}},{type='box',position={11.2,1}};for _,list in ipairs({{left,right},{right,left}}) do assert(list[kinds.grab(list,10.6,1)]==left) end
-- A new chain finds a bridge at its nearest plank and a hanging weight at its ball.
for _,o in ipairs({{id='b',type='bridge',position={14,1},length=8,rise=0},{id='b',type='pendulum',position={14,5},length=4,angle=0}}) do both(pair(crate('a',10),o),'reaches a '..o.type) end
-- The line of a very steep chain is a number too.
for _,d in ipairs({0,1e-10,1e-9,3e-9,1e-8,1e-6}) do for _,h in ipairs({3,-3,11.9}) do local s=spans.depth(d,h,math.abs(h)*1.2);assert(s==s and s>0 and s<math.abs(h)*1.2,d..' '..h) end end
print('PASS chains')
