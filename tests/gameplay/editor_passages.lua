-- #175: a passage opens the course where it is placed and moves the rest on; nothing is replaced, joints meet, slopes run on.
local D=require 'main.editor.editor_doc';local E=require 'main.editor.editor_edit';local P=require 'main.editor.editor_passages';local R=require 'main.editor.editor_passages_ready'
local S=require 'main.editor.editor_stroke';local deco=require 'main.decorations.source'
sys=sys or {get_config_number=function(_,d) return d end,get_engine_info=function() return {is_debug=false} end,get_config_int=function(_,d) return d end,get_config_string=function(_,d) return d end}
local function level(objects,connections)
    local d=D.blank('p','P');local e=d.editor;e.start.position={-2,1};e.objects=objects;e.connections=connections or {};e.next_id=#objects+1;D.refresh_version(e);assert(D.validate(d));return d,e
end
local function text(v) if type(v)~='table' then return tostring(v) end;local k={};for n in pairs(v) do k[#k+1]=n end;table.sort(k,function(a,b) return tostring(a)<tostring(b) end);for i,n in ipairs(k) do k[i]=tostring(n)..'='..text(v[n]) end;return '{'..table.concat(k,',')..'}' end
local function valid(d) D.refresh_version(d.editor);local ok,err=D.validate(d);assert(ok,err);local errors=D.problems(d.editor);return errors end
local function chain(e,id) local out={};local all=D.run_chains(e,E.run_of(e,id));for _,c in ipairs(all) do for _,p in ipairs(c.points) do out[#out+1]=p end end;return out,#all end
-- The largest turn between two neighbouring samples within x0..x1, in degrees.
local function kink(pts,x0,x1)
    local worst=0
    for i=2,#pts-1 do if pts[i][1]>=x0 and pts[i][1]<=x1 then
        local a,b,c=pts[i-1],pts[i],pts[i+1];local u,v=math.atan2(b[2]-a[2],b[1]-a[1]),math.atan2(c[2]-b[2],c[1]-b[1]);worst=math.max(worst,math.abs(math.deg(v-u)))
    end end
    return worst
end
local ready={};for _,s in ipairs(R.items) do ready[s.id]=P.build(s) end
-- 1. Every ready passage is valid on its own, starts at 0,0 and stands on flat ground without a problem that blocks Play.
for _,spec in ipairs(R.items) do
    local c=ready[spec.id];assert(P.usable(c));local s=P.shape(c)
    assert(s.entry.p[1]==0 and s.entry.p[2]==0 and s.entry.slope==0 and s.exit.slope==0,spec.id)
    local d,e=level({{id='o1',type='line',points={{-10,0},{60,0}}}});e.finish={position={55,0},direction=1}
    local before=#D.problems(e);local ids,note=P.insert(e,c,{20,1},4);assert(ids,note);local problems=valid(d)
    for i=before+1,#problems do assert(not problems[i].error,spec.id..': '..tostring(problems[i].text)) end
    local w=s.exit.p[1];assert(math.abs(e.finish.position[1]-55-w)<1e-9 and math.abs(e.finish.position[2]-s.exit.p[2])<1e-9,spec.id..' moves FINISH on')
    assert(e.start.position[1]==-2 and e.start.position[2]==1)
end
-- 2. In a slope: led over without a corner, the ground in front untouched, everything behind moved by the same amount.
do
    local curve={id='o1',type='curve',anchors=P.anchors({{-20,0,0},{20,6,20},{60,0,-5},{90,0,0}})}
    local d,e=level({curve,{id='o2',type='coin',position={0,4},pickup_id='coin-o2'},{id='o3',type='coin',position={50,6},pickup_id='coin-o3'},{id='o4',type='label',position={70,5},text='hi'}})
    e.finish={position={80,0},direction=1};e.decorations={version=1,next_id=4,items={{id='d1',source='o1',distance=10,offset=0,placement='front',tilt=false,asset='cone'},{id='d2',source='o1',distance=80,offset=0,placement='front',tilt=false,asset='cone'},
        {id='d3',source='o1',distance=20,to=60,offset=0,placement='front',tilt=false,asset='fence-wood'}}}
    valid(d);local was=chain(e,'o1');local parts=D.parts(e.objects[1]);local function where(b) return {deco.resolve(D.parts(assert(E.find(e,b.source))),b.distance,0,false)} end
    local w1,w2=where(e.decorations.items[1]),where(e.decorations.items[2])
    local ids,note=P.insert(e,ready.table,{25,8},4);assert(ids and note:find('moved on'),note);valid(d);assert(#parts==1)
    local now,chains=chain(e,'o1');assert(chains==1)
    for _,p in ipairs(was) do if p[1]<24 then local ok=false;for i=2,#now do local a,b=now[i-1],now[i];if a[1]<=p[1] and p[1]<=b[1] and math.abs(a[2]+(b[2]-a[2])*(p[1]-a[1])/(b[1]-a[1])-p[2])<.03 then ok=true end end;assert(ok,'the ground in front moved at '..p[1]) end end
    local dx,dy=e.finish.position[1]-80,e.finish.position[2];assert(dx>29 and dx<50)
    assert(math.abs(now[#now][1]-90-dx)<1e-6 and math.abs(now[#now][2]-dy)<1e-6)
    local coins={};for _,o in ipairs(e.objects) do coins[o.id]=o.position end
    assert(coins.o2[1]==0 and math.abs(coins.o3[1]-50-dx)<1e-9 and math.abs(coins.o3[2]-6-dy)<1e-9 and math.abs(coins.o4[1]-70-dx)<1e-9)
    local n1,n2=where(e.decorations.items[1]),where(e.decorations.items[2]);assert(math.abs(n1[1]-w1[1])<.02 and math.abs(n2[1]-w2[1]-dx)<.02 and math.abs(n2[2]-w2[2]-dy)<.02,'decorations go with their ground')
    -- Around both joints the road turns no more sharply than a smooth curve does.
    assert(kink(now,23,33)<6 and kink(now,25+dx-8,25+dx+2)<6,string.format('a corner at a joint: %.1f %.1f',kink(now,23,33),kink(now,25+dx-8,25+dx+2)))
end
-- 3. Passages one after the other at the end of a new course: FINISH stays at its end.
do
    local d,e=level({{id='o1',type='line',points={{-10,0},{60,0}}}});e.finish={position={55,0},direction=1}
    for _,id in ipairs({'hill','gap','bridge','climb','islands'}) do
        local pts=D.run_chains(e,E.run_of(e,'o1'));local x=-math.huge
        for _,o in ipairs(e.objects) do if D.terrain(o) then for _,p in ipairs(D.path(o)) do x=math.max(x,p[1]) end end end
        local end_y;for _,o in ipairs(e.objects) do if D.terrain(o) then for _,p in ipairs(D.path(o)) do if p[1]==x then end_y=p[2] end end end end
        local ids,note=P.insert(e,ready[id],{x+1,end_y+1},4);assert(ids and note:find('FINISH'),note);valid(d);assert(pts)
        local last=-math.huge;for _,o in ipairs(e.objects) do if D.terrain(o) then for _,p in ipairs(D.path(o)) do last=math.max(last,p[1]) end end end
        assert(math.abs(last-e.finish.position[1]-5)<1e-6)
    end
    for _,p in ipairs(D.problems(e)) do assert(not p.error,p.text) end
end
-- 4. At a gap's edge, in front of a run, on a line drawn right to left, on a prefab and in the air.
do
    local d,e=level({{id='o1',type='line',points={{0,0},{20,0}}},{id='o2',type='line',points={{20,0},{20,-4}}},{id='o3',type='line',points={{26,-4},{26,0}}},{id='o4',type='line',points={{26,0},{60,0}}}},{{from='o1',to='o2'},{from='o3',to='o4'}})
    assert(P.insert(e,ready.hill,{19.8,.2},4));valid(d);local x=E.find(e,'o2').points;assert(x[1][1]==48 and x[1][2]==0 and x[2][2]==-4 and E.find(e,'o3').points[1][1]==54,'the gap is kept')
    assert(E.find(e,'o1').type=='line','a whole piece stays what it is')
    d,e=level({{id='o1',type='line',points={{0,0},{20,0}}}});assert(P.insert(e,ready.hill,{-1,.5},4));valid(d);assert(E.find(e,'o1').points[1][1]==28 and e.start.position[1]==-2)
    d,e=level({{id='o1',type='line',points={{60,0},{0,0}}}});assert(P.insert(e,ready.hill,{30,0},4));valid(d);local pts=chain(e,'o1');assert(pts[1][1]==0 and math.abs(pts[#pts][1]-88)<1e-6)
    d,e=level({{id='o1',type='line',points={{0,0},{20,0}}}});local id=assert(E.add_prefab(e,'wave',require('main.editor.editor_prefab').defaults and require('main.editor.editor_prefab').defaults('wave') or nil,{20,0},{id='o1',index=2}));local a=D.exit(E.find(e,id));assert(P.insert(e,ready.hill,{(20+a[1])/2,1},4));valid(d)
    d,e=level({{id='o1',type='line',points={{0,0},{20,0}}}});local kept=text(e.objects[1]);local ids,note=P.insert(e,ready.hill,{5,20},4);assert(ids and note:find('own') and text(e.objects[1])==kept and #e.connections==0);valid(d)
    ids=P.insert(e,ready.hill,{5,.5});assert(ids and text(e.objects[1])==kept and #e.connections==0,'Ctrl never joins')
end
-- 5. A road above stays with what stands on it, a coin path stays whole, a locked piece behind the place refuses.
do
    local d,e=level({{id='o1',type='line',points={{0,0},{80,0}}},{id='o2',type='line',points={{10,8},{70,8}}},{id='o3',type='coin',position={50,9},pickup_id='coin-o3'},{id='o4',type='coin',position={50,1},pickup_id='coin-o4'}})
    assert(P.insert(e,ready.hill,{30,0},4));valid(d);assert(E.find(e,'o2').points[1][1]==10 and E.find(e,'o3').position[1]==50 and E.find(e,'o4').position[1]==78)
    d,e=level({{id='o1',type='line',points={{0,0},{80,0}}},{id='o2',type='line',locked=true,points={{90,0},{99,0}}}});local before=D.copy(e);assert(P.insert(e,ready.hill,{30,0},4));assert(D.lock_conflict(before,e))
end
-- 6. A stretch cut out of a course: the level does not change, everything on it comes along, and it can be placed elsewhere.
do
    local d,e=level({{id='o1',type='curve',anchors=P.anchors({{-20,0,0},{20,6,0},{60,0,0},{90,0,0}})},{id='o2',type='coin',position={20,7},pickup_id='coin-o2'},{id='o3',type='coin',position={70,1},pickup_id='coin-o3'}})
    e.decorations={version=1,next_id=2,items={{id='d1',source='o1',distance=41,offset=0,placement='front',tilt=false,asset='cone'}}};valid(d);local before=text(e)
    local tree={deco.resolve(D.parts(e.objects[1]),41,0,false)}
    local c=assert(P.cut(e,{40,2},{5,3},4));assert(text(e)==before,'the level changed');assert(P.usable(c));local s=P.shape(c)
    assert(s.entry.p[1]==0 and s.entry.p[2]==0 and math.abs(s.exit.p[1]-35)<.01 and #c.objects==2 and #c.decorations==1)
    local coin;for _,o in ipairs(c.objects) do if o.type=='coin' then coin=o end end;assert(math.abs(coin.position[1]-15)<.01)
    local d2,e2=level({{id='o1',type='line',points={{-10,0},{60,0}}}});assert(P.insert(e2,c,{20,0},4));valid(d2);local b=e2.decorations.items[1];local u,v=deco.resolve(D.parts(E.find(e2,b.source)),b.distance,0,false)
    local coin2;for _,o in ipairs(e2.objects) do if o.type=='coin' then coin2=o.position end end
    assert(math.abs((u-coin2[1])-(tree[1]-20))<.03 and math.abs((v-coin2[2])-(tree[2]-7))<.03,'the tree stands where it stood')
    -- Placed twice: two independent copies.
    assert(P.insert(e2,c,{80,-5},14));valid(d2);local n=0;for _,o in ipairs(e2.objects) do if o.type=='coin' then n=n+1 end end;assert(n==2 and #e2.decorations.items==2)
    -- Over a gap: both roads, their walls and the gap.
    d,e=level({{id='o1',type='line',points={{0,0},{20,0}}},{id='o2',type='line',points={{20,0},{20,-4}}},{id='o3',type='line',points={{26,-4},{26,0}}},{id='o4',type='line',points={{26,0},{60,0}}}},{{from='o1',to='o2'},{from='o3',to='o4'}})
    c=assert(P.cut(e,{10,0},{40,0},4));s=P.shape(c);assert(#c.objects==4 and #c.connections==2 and math.abs(s.exit.p[1]-30)<1e-6);assert(valid(d))
    local no,why=P.cut(e,{10,0},{11,0},4);assert(not no and why:find('further'));no=P.cut(e,{10,30},{40,0},4);assert(not no)
    -- A selection: walls at both ends go, hidden and locked marks too.
    e.objects[4].locked,e.objects[3].hidden=true,true;c=assert(P.from(e,{'o3','o4'}));assert(#c.objects==1 and not c.objects[1].locked and c.objects[1].points[1][1]==0 and P.usable(c))
    -- Things without a road stand on the ground they are placed on.
    d,e=level({{id='o1',type='line',points={{0,2},{40,2}}},{id='o2',type='coin',position={10,3.5},pickup_id='coin-o2'},{id='o3',type='coin',position={12,4},pickup_id='coin-o3'}});c=assert(P.from(e,{'o2','o3'}))
    d,e=level({{id='o1',type='line',points={{0,5},{40,5}}}});assert(P.insert(e,c,{20,6},4));valid(d);local ys={};for _,o in ipairs(e.objects) do if o.type=='coin' then ys[#ys+1]=o.position end end;assert(#ys==2 and math.abs(ys[1][1]-20)<1 and ys[1][2]>6 and ys[1][2]<7)
end
-- 7. A damaged or foreign entry is refused, not loaded.
do
    assert(not P.usable(nil) and not P.usable({version=1}) and not P.usable({version=99,objects={},connections={}}))
    local c=D.copy(ready.hill);c.objects[1].anchors[2].p=nil;assert(not P.usable(c))
end
-- 8. What stands on which road: a Platform, a coin path, FINISH, a bridge over a gap, decorations on a wall or a reversed line.
do
    local function line(id,x0,y0,x1,y1) return {id=id,type='line',points={{x0,y0},{x1,y1}}} end
    local function platform(id,x,y) return {id=id,type='prefab',kind='platform',at={x,y},params=require('main.editor.editor_prefab').defaults('platform')} end
    local function coin(id,x,y,path) return {id=id,type='coin',position={x,y},pickup_id='coin-'..id,path=path} end
    local function item(id,source,distance) return {id=id,source=source,distance=distance,offset=0,placement='front',tilt=false,asset='cone'} end
    local function decor(e,list) e.decorations={version=1,next_id=#list+1,items=list} end
    local function types(c) local n={};for _,o in ipairs(c.objects) do local t=o.kind or o.type;n[t]=(n[t] or 0)+1 end;return n end
    -- A Platform moves on and belongs to a stretch.
    local d,e=level({line('o1',0,0,80,0),platform('o2',50,3)});assert(types(assert(P.cut(e,{40,0},{70,0},4))).platform==1 and not types(assert(P.cut(e,{10,0},{30,0},4))).platform)
    assert(P.insert(e,ready.hill,{20,0},4));valid(d);assert(E.find(e,'o2').at[1]==78)
    -- FINISH below or beside a road that is made longer stays where it is.
    d,e=level({line('o1',0,0,100,0),line('o2',60,8,100,8)});e.finish={position={95,0},direction=1};assert(P.insert(e,ready.hill,{100,8},4));valid(d);assert(e.finish.position[1]==95 and e.finish.position[2]==0)
    assert(P.insert(e,ready.hill,{100,0},4));valid(d);assert(e.finish.position[1]==123)
    -- After a gap FINISH stands on ground, however far from the end it was.
    for _,id in ipairs({'gap','islands','drop'}) do
        d,e=level({line('o1',0,0,60,0)});e.finish={position={46,0},direction=1};assert(P.insert(e,ready[id],{60,0},4));valid(d);local f=e.finish.position;local g=P.ground(e,f,.05)
        assert(g and math.abs(g.q[1]-f[1])<1e-6,id..': FINISH hangs in the air')
    end
    -- Two roads one above the other: the passage goes on along the one it was cut from, and takes only what stands there.
    d,e=level({line('o1',20,8,60,8),line('o2',0,0,100,0),coin('o3',30,1),coin('o4',30,9)});local c=assert(P.cut(e,{10,0},{60,0},4));local s=P.shape(c);assert(s.exit.p[1]==50 and s.exit.p[2]==0 and #c.objects==4 and types(c).coin==2)
    d,e=level({line('o1',20,8,80,8),line('o2',0,0,100,0),coin('o3',30,1),coin('o4',30,9)});c=assert(P.cut(e,{10,0},{60,0},4));assert(#c.objects==2 and types(c).coin==1)
    local no,why=P.cut(e,{40,0},{60,8},2);assert(not no and why:find('one road'),why)
    c=assert(P.from(e,{'o1','o2'}));assert(P.shape(c).exit.p[2]==0)
    -- A coin path on the road above stays with it, one on the opened road moves on.
    for y,moved in pairs({[9]=0,[1]=28}) do
        d,e=level({line('o1',0,0,100,0),line('o2',10,8,90,8),coin('o3',50,y),coin('o4',54,y)});e.coin_paths={version=1,items={{id='p1',points={{50,y},{54,y}},spacing=4}}};e.objects[3].path,e.objects[4].path='p1','p1'
        assert(P.insert(e,ready.hill,{20,0},4));valid(d);assert(E.find(e,'o3').position[1]==50+moved and e.coin_paths.items[1].points[2][1]==54+moved,'coin path at '..y)
    end
    -- A road far below a gap does not keep its bridge.
    d,e=level({line('o1',0,0,20,0),line('o2',32,0,80,0),line('o3',-5,-12,90,-12),coin('o4',26,1),coin('o5',26,-11)});local bridge=assert(require('main.editor.editor_mechanisms').new_gadget({kind='bridge',set={length=12}},'o6',{20,0}));e.objects[6],e.next_id=bridge,7;valid(d)
    c=assert(P.cut(e,{10,0},{50,0},4));assert(#c.objects==4 and types(c).bridge==1 and types(c).coin==1)
    assert(P.insert(e,ready.hill,{20,0},4));valid(d);assert(E.find(e,'o6').position[1]==48 and E.find(e,'o4').position[1]==54 and E.find(e,'o5').position[1]==26 and E.find(e,'o3').points[1][1]==-5)
    -- A road that dives below the place and comes up behind the opened road stays, with its coin and FINISH.
    for _,at in ipairs({20,60}) do
        d,e=level({line('o1',0,0,60,0),{id='o2',type='line',points={{10,-6},{60,-6},{75,0},{140,0}}},coin('o3',120,1)});e.finish={position={135,0},direction=1};assert(P.insert(e,ready.hill,{at,0},4));valid(d)
        assert(E.find(e,'o2').points[1][1]==10 and E.find(e,'o3').position[1]==120 and e.finish.position[1]==135,'placed at '..at)
    end
    -- Shapes sunk into the ground, lying on a slope or flush across a gap belong to it, however low a road runs below.
    local function hull(id,...) return {id=id,type='hull',vertices={...}} end
    for i,case in ipairs({{{line('o1',0,0,80,0)},hull('o2',{50,-.5},{54,-.5},{54,1},{50,1})},{{{id='o1',type='line',points={{0,0},{40,0},{80,10}}}},hull('o2',{50,2.5},{54,3.5},{54,4.5},{50,3.5})}}) do
        d,e=level({case[1][1],line('o3',-5,-12,90,-12),case[2]});c=assert(P.cut(e,{45,1},{70,i==1 and 0 or 7.5},4));assert(types(c).hull==1,'cut '..i)
        assert(P.insert(e,ready.hill,{20,0},4));valid(d);assert(E.find(e,'o2').vertices[1][1]==78,'shape '..i)
    end
    d,e=level({line('o1',0,0,20,0),line('o2',26,0,80,0),line('o3',-5,-12,90,-12),platform('o4',20,-1)});e.objects[4].params.width=6;e.objects[4].params.height=1
    assert(P.insert(e,ready.hill,{10,0},4));valid(d);assert(E.find(e,'o4').at[1]==48 and E.find(e,'o2').points[1][1]==54)
    -- What hangs over a jump of the road above belongs to that road.
    d,e=level({line('o1',0,0,100,0),line('o2',5,8,30,8),line('o3',36,8,90,8),coin('o4',33,9.5),coin('o5',33,1)});c=assert(P.cut(e,{10,0},{60,0},4));assert(types(c).coin==1 and #c.objects==2)
    d,e=level({line('o1',0,0,100,0),{id='o2',type='prefab',kind='kicker',at={10,8},params=require('main.editor.editor_prefab').defaults('kicker')}});local far=D.exit(e.objects[2]);local x0,x1=D.parts(e.objects[2])[1],D.parts(e.objects[2])[2];local mid=(x0[#x0][1]+x1[1][1])/2
    e.objects[3],e.next_id=coin('o3',mid,11),4;valid(d);assert(far[1]>mid and P.insert(e,ready.hill,{mid-1,0},4));valid(d);assert(E.find(e,'o3').position[1]==mid,'the coin left its jump')
    -- Two roads that only touch: a stretch up to that point is the left one, also if the right one was drawn first.
    d,e=level({line('o1',30,0,60,0),line('o2',0,0,30,0)});s=P.shape(assert(P.cut(e,{10,0},{30,0},4)));assert(s.exit.p[1]==20);s=P.shape(assert(P.cut(e,{30,0},{50,0},4)));assert(s.exit.p[1]==20)
    -- A stretch cut out of a hollow keeps what lies in it: a cut is no gap of the road around it.
    d,e=level({{id='o1',type='line',points={{0,0},{10,0},{20,-3},{30,0},{60,0}}},coin('o2',12,.4),coin('o3',16,-.8),coin('o4',20,-2),coin('o5',24,-.8),coin('o6',28,.4)});assert(types(assert(P.cut(e,{8,0},{32,0},4))).coin==5)
    d,e=level({{id='o1',type='line',points={{0,0},{20,0},{60,-12},{120,-12}}},line('o2',36,6,120,6),coin('o3',30,-2),coin('o4',50,-8),coin('o5',70,-11)});assert(types(assert(P.cut(e,{20,0},{80,-12},4))).coin==3)
    d,e=level({line('o1',0,0,60,0)});assert(P.insert(e,ready.valley,{20,0},4));local n=0;for _,o in ipairs(e.objects) do if o.type=='coin' then n=n+1 end end;local all=P.shape(ready.valley).exit.p[1];assert(n>0 and types(assert(P.cut(e,{19,0},{21+all,0},4))).coin==n)
    -- Coins on a lower road that stays, before and over its gap; and one on the opened road below the jump of a Kicker.
    d,e=level({line('o1',0,0,120,0),line('o2',0,-10,30,-10),line('o3',36,-10,120,-10),coin('o4',22,-9),coin('o5',29,-9)});assert(P.insert(e,ready.hill,{20,0},4));valid(d);assert(E.find(e,'o4').position[1]==22 and E.find(e,'o5').position[1]==29)
    d,e=level({{id='o1',type='line',points={{0,0},{20,0},{60,-12},{90,-12}}},{id='o2',type='prefab',kind='kicker',at={17.5,8},params=require('main.editor.editor_prefab').defaults('kicker')},coin('o3',22,.4),coin('o4',23,.1)});assert(P.insert(e,ready.hill,{20,0},4));valid(d);local moved=-math.huge;for _,o in ipairs(e.objects) do if D.terrain(o) then moved=math.max(moved,D.exit(o)[1]-90) end end;assert(math.abs(E.find(e,'o3').position[1]-22-moved)<1e-9 and math.abs(E.find(e,'o4').position[1]-23-moved)<1e-9)
    -- A pillar belongs to the road it stands on, not to the one it carries.
    d,e=level({line('o1',0,0,100,0),line('o2',10,8,90,8),hull('o3',{50,0},{52,0},{52,8},{50,8})});assert(types(assert(P.cut(e,{40,0},{60,0},4))).hull==1 and not types(assert(P.cut(e,{40,8},{60,8},4))).hull)
    d,e=level({line('o1',0,0,30,0),line('o2',30,0,60,0)});for _,x in ipairs({29.8,30,30.2}) do assert(math.abs(P.shape(assert(P.cut(e,{x,0},{50,0},4))).exit.p[1]-20)<.5) end
    -- A road that ends or begins below a jump does not take the jump away.
    d,e=level({line('o1',0,0,30,0),line('o2',40,0,100,0),line('o3',0,-5,38,-5),coin('o4',33,1.5),coin('o5',35,2),coin('o6',37,1.5)});assert(P.insert(e,ready.hill,{20,0},4));valid(d)
    for i,x in ipairs({33,35,37}) do assert(E.find(e,'o'..i+3).position[1]==x+28,'coin over a jump '..x) end
    d,e=level({line('o1',0,0,30,0),line('o2',40,0,100,0),line('o3',31,-5,120,-5),coin('o4',33,1.5),coin('o5',35,2),coin('o6',38,1.5)});assert(types(assert(P.cut(e,{10,0},{60,0},4))).coin==3)
    -- What sags or is sunk below the ground it belongs to: a slack rope bridge, a block in a gap or flush under the road.
    d,e=level({line('o1',0,0,20,0),line('o2',40,0,120,0),line('o3',-5,-6,130,-6)});local rope=assert(require('main.editor.editor_mechanisms').new_gadget({kind='bridge',set={length=20,slack=.1}},'o4',{20,0}));e.objects[4],e.next_id=rope,5;valid(d)
    assert(types(assert(P.cut(e,{10,0},{60,0},4))).bridge==1);assert(P.insert(e,ready.hill,{10,0},4));valid(d);assert(E.find(e,'o4').position[1]==48)
    for i,x in ipairs({22,50}) do
        d,e=level({line('o1',0,0,20,0),line('o2',26,0,120,0),line('o3',-5,-7,130,-7),hull('o4',{x,-4},{x+2,-4},{x+2,0},{x,0})});assert(types(assert(P.cut(e,{10,0},{60,0},4))).hull==1,'cut: block '..i)
        assert(P.insert(e,ready.hill,{10,0},4));valid(d);assert(E.find(e,'o4').vertices[1][1]==x+28,'block '..i)
    end
    -- From the lip of a jump on, or up to its landing: the stretch holds the whole jump, also with a cliff or behind a Kicker.
    for _,x in ipairs({29.8,30}) do d,e=level({line('o1',0,0,30,0),line('o2',36,0,80,0),coin('o3',33,1.5)});c=assert(P.cut(e,{x,0},{60,0},4));s=P.shape(c);assert(#c.objects==3 and math.abs(s.exit.p[1]-30-P.LIP)<.05 and P.usable(c),'lip '..x) end
    c=assert(P.cut(e,{10,0},{36.2,0},4));assert(types(c).coin==1 and math.abs(P.shape(c).exit.p[1]-26-P.LIP)<.05)
    d,e=level({line('o1',0,0,30,0),line('o2',30,0,30,-4),line('o3',36,-4,36,0),line('o4',36,0,80,0),coin('o5',33,1.5)},{{from='o1',to='o2'},{from='o3',to='o4'}})
    for _,at in ipairs({{30,60},{10,36}}) do c=assert(P.cut(e,{at[1],0},{at[2],0},4));assert(types(c).coin==1 and #c.objects==5 and P.usable(c),'cliff '..at[1]);for _,o in ipairs(c.objects) do assert(not o.position or o.position[1]>0) end end
    d,e=level({line('o1',0,0,20,0),{id='o2',type='prefab',kind='kicker',at={20,0},params=require('main.editor.editor_prefab').defaults('kicker')}},{{from='o1',to='o2'}});local lip;for _,part in ipairs(D.parts(e.objects[2])) do lip=lip or part[#part] end
    local top=lip;for _,p in ipairs(D.parts(e.objects[2])[1]) do if p[2]>top[2] or p[2]==top[2] and p[1]<top[1] then top=p end end;c=assert(P.cut(e,{top[1],top[2]},{D.exit(e.objects[2])[1],D.exit(e.objects[2])[2]},4));assert(P.usable(c) and #P.shape(c).lines>=2,'the jump of a Kicker')
    -- A higher road that begins behind a jump, or a lone end above the course, adds no gap of its own.
    d,e=level({line('o1',0,0,30,0),line('o2',37,-2,120,-2),line('o3',45,8,100,8),coin('o4',32,1.5),coin('o5',33.5,1.5),coin('o6',35,1.5)});assert(types(assert(P.cut(e,{10,0},{60,-2},4))).coin==3)
    d,e=level({line('o1',0,0,60,0),line('o2',66,0,120,0),line('o3',10,6,45,6),coin('o4',52,1)});e.finish={position={57,0},direction=1};assert(P.insert(e,ready.hill,{30,6},4));valid(d);assert(E.find(e,'o4').position[1]==52 and e.finish.position[1]==57)
    -- What hangs over a road or carries another one belongs to the road below it.
    for _,y in ipairs({3,4,5.4}) do
        d,e=level({line('o1',0,0,100,0),line('o2',10,y,90,y)});e.objects[3],e.next_id=assert(require('main.editor.editor_mechanisms').new_gadget({kind='pendulum',set={}},'o3',{50,0})),4;valid(d)
        assert(types(assert(P.cut(e,{30,0},{70,0},2))).pendulum==1 and not types(assert(P.cut(e,{30,y},{70,y},1))).pendulum,'weight below a road at '..y)
        assert(P.insert(e,ready.hill,{20,0},1));valid(d);assert(E.find(e,'o3').position[1]==78)
    end
    d,e=level({{id='o1',type='line',points={{0,0},{48,0},{51,-.6},{54,0},{100,0}}},line('o2',10,6,90,6),hull('o3',{49.5,0},{52.5,0},{52.5,6},{49.5,6})});assert(types(assert(P.cut(e,{30,0},{70,0},2))).hull==1 and not types(assert(P.cut(e,{30,6},{70,6},2))).hull)
    d,e=level({line('o1',0,0,100,0),line('o2',10,8,90,8),hull('o3',{50,-1.5},{52,-1.5},{52,8},{50,8})});assert(P.insert(e,ready.climb,{20,8},1));valid(d);assert(E.find(e,'o3').vertices[1][1]==50 and E.find(e,'o3').vertices[1][2]==-1.5,'a pillar sunk into its road stays on it')
    -- One lip, two landings: the coins of the jump go with the way that was dragged.
    d,e=level({line('o1',0,0,30,0),line('o2',34,3,120,3),line('o3',40,0,120,0),coin('o4',32,3.4),coin('o5',33,3.8)});assert(types(assert(P.cut(e,{10,0},{60,3},1))).coin==2)
    d,e=level({line('o1',0,0,30,0),line('o2',34,3,120,3),line('o3',40,0,120,0),coin('o4',32,1.4),coin('o5',36,1.8)});assert(types(assert(P.cut(e,{10,0},{60,0},1))).coin==2)
    -- A click on the upper edge of a small step means the upper edge.
    d,e=level({line('o1',0,0,20,0),line('o2',20,0,20,-.3),line('o3',20,-.3,60,-.3)},{{from='o1',to='o2'},{from='o2',to='o3'}});assert(P.ground(e,{19.65,0},4).q[2]==0 and P.ground(e,{20.02,-.35},4).q[2]==-.3)
    -- Decorations: the same places on a line drawn right to left, none on a wall that is left out, no marks, no hidden ones.
    d,e=level({line('o1',60,0,0,0)});decor(e,{item('d1','o1',10)});e.decorations.items[1].locked=true;c=assert(P.from(e,{'o1'}));local x=deco.resolve(D.parts(c.objects[1]),c.decorations[1].distance,0,false);assert(math.abs(x-50)<1e-6 and not c.decorations[1].locked and P.usable(c))
    e.decorations.items[1].hidden=true;assert(not assert(P.cut(e,{10,0},{55,0},4)).decorations)
    d,e=level({line('o1',0,0,20,0),line('o2',26,-4,26,0),line('o3',26,0,60,0)},{{from='o2',to='o3'}});decor(e,{item('d1','o2',1)});c=assert(P.cut(e,{26,0},{50,0},4));assert(P.usable(c) and not c.decorations and #c.objects==1)
    -- A hidden piece in the middle of a stretch stays out.
    d,e=level({line('o1',0,0,20,0),line('o2',20,0,30,0),line('o3',30,0,60,0)},{{from='o1',to='o2'},{from='o2',to='o3'}});e.objects[2].hidden=true;c=assert(P.cut(e,{10,0},{50,0},4));assert(#c.objects==2 and #c.connections==0 and P.shape(c).exit.p[1]==40)
    -- The preview at the edge of a gap says what the click does.
    d,e=level({line('o1',0,0,20,10),line('o2',20,10,20,4),line('o3',30,10,60,10)},{{from='o1',to='o2'}});local plan=P.plan(e,ready.hill,{20,10},4);local w=plan.rest[1]-plan.q[1];local _,note=assert(P.insert(e,ready.hill,{20,10},4));valid(d);assert(note:find(string.format('%.0f m',w),1,true),note..' preview '..w)
    -- The same at a joint in the middle of the course, where the slope changes.
    d,e=level({line('o1',0,0,20,10),line('o2',20,10,60,10)},{{from='o1',to='o2'}});local g=P.ground(e,{20.1,10},4);assert(g.q[1]==20 and g.a==.5 and g.b==0)
end
-- Chains (#695) stay on their things: moved on with both of them, or let go, said out loud, when the passage comes in between.
do
    local M=require 'main.editor.editor_mechanisms';local kinds=require 'main.game.gadget_kinds'
    local function chained(x1,x2,from)
        local d,e=level({{id='o1',type='line',points={{0,0},{60,0}}},M.new_gadget(M.tile('box'),'o2',{x1,0}),M.new_gadget(M.tile('box'),'o3',{x2,0}),M.new_gadget({kind='chain',set={length=x2-from}},'o4',{from,0})})
        e.objects[4].position={from,e.objects[2].position[2]};valid(d);return d,e
    end
    local function holds(e) local a,b=M.holds(e,E.find(e,'o4'));return (a and a.id or '-')..(b and b.id or '-') end
    local d,e=chained(14,20,13.2);assert(kinds.get(E.find(e,'o2'),'width')/2>.8 and holds(e)=='o2o3');local ids,note=P.insert(e,ready.hill,{13.6,0},4);assert(ids and not note:find('chain'),note);valid(d)
    assert(holds(e)=='o2o3','both boxes and the chain went on');assert(math.abs(E.find(e,'o4').position[1]-E.find(e,'o2').position[1]+.8)<1e-9 and E.find(e,'o2').position[1]>14)
    d,e=chained(10,16,10);assert(holds(e)=='o2o3');ids,note=P.insert(e,ready.hill,{13,0},4);assert(ids and note:find('A chain cannot reach that far'),note);valid(d);assert(holds(e)=='o2-','it hangs on the first box')
end
assert(S.part)
print('PASS passages: '..#R.items..' ready ones, joints, slopes, gaps, order at the end, cut out, stand on the ground, damaged ones refused')
