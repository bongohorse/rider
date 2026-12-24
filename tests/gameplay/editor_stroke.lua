-- #562-#564: a stroke becomes a curve piece, only the range it covers changes; the brush softens only what it passes.
local D=require 'main.editor.editor_doc';local E=require 'main.editor.editor_edit';local S=require 'main.editor.editor_stroke'
local P=require 'main.editor.editor_prefab'
local OPTS={snap=.5,sigma=.35,deviation=.25}
local function level(objects,connections)
    local d=D.blank('pen','Pen');local e=d.editor;e.start.position={-2,2};e.objects=objects;e.connections=connections or {};e.next_id=#objects+1
    assert(D.validate(d));return d,e
end
local function flat(name,x0,x1,y,id) return {id=id or 'o1',type='line',name=name,points={{x0,y or 0},{x1,y or 0}}} end
-- A hand: noise of a few centimetres, uneven distances.
local function hand(x0,x1,f,step)
    local pts,x,i={},x0,0
    while x<x1 do pts[#pts+1]={x+.02*math.sin(i*2.3),f(x)+.04*math.sin(i*1.7)+.03*math.sin(i*4.1)};i=i+1;x=x+(step or .18)*(1+.5*math.sin(i)) end
    pts[#pts+1]={x1,f(x1)};return pts
end
local function hill(a,b,h,y) return function(x) return (y or 0)+h*math.sin(math.pi*(x-a)/(b-a))^2 end end
local function to_line(p,pts)
    local best=math.huge
    for i=1,#pts-1 do
        local a,b=pts[i],pts[i+1];local dx,dy=b[1]-a[1],b[2]-a[2];local l=dx*dx+dy*dy
        local t=l>0 and math.max(0,math.min(1,((p[1]-a[1])*dx+(p[2]-a[2])*dy)/l)) or 0
        best=math.min(best,math.sqrt((a[1]+dx*t-p[1])^2+(a[2]+dy*t-p[2])^2))
    end
    return best
end
local function height(pts,x) for i=1,#pts-1 do local a,b=pts[i],pts[i+1];if a[1]<=x and x<=b[1] and b[1]>a[1] then return a[2]+(b[2]-a[2])*(x-a[1])/(b[1]-a[1]) end end end
local function text(v) if type(v)~='table' then return tostring(v) end;local k={};for n in pairs(v) do k[#k+1]=n end;table.sort(k,function(a,b) return tostring(a)<tostring(b) end);for i,n in ipairs(k) do k[i]=tostring(n)..'='..text(v[n]) end;return '{'..table.concat(k,',')..'}' end
local function piece(e,id) return assert(E.find(e,id),'piece '..id) end
local function run_points(e,id) local out={};for _,x in ipairs(E.run_of(e,id)) do for _,p in ipairs(D.path(piece(e,x))) do out[#out+1]=p end end;return out end

-- 1. A noisy hill on flat ground: same piece, within the pinned deviation, nothing else moves.
do
    local worst=0
    for _,case in ipairs({{10,25,4},{10,25,-3},{8,50,9},{20,24,1}}) do for _,deviation in ipairs({.25,.12,.05}) do
        local a,b,h=case[1],case[2],case[3];local d,e=level({{id='o1',type='line',points={{-5,0},{5,0},{60,0}}}})
        local stroke=hand(a,b,hill(a,b,h))
        assert(S.draw(e,stroke,{snap=.5,sigma=.35,deviation=deviation})=='o1');assert(D.validate(d));assert(#e.objects==1 and #e.connections==0)
        local pts=D.path(piece(e,'o1'));local smoothed=S.stroke(stroke,.35)
        assert(pts[1][1]==-5 and pts[1][2]==0 and pts[#pts][1]==60 and pts[#pts][2]==0)
        for _,p in ipairs(pts) do if p[1]<a-.05 or p[1]>b+.05 then assert(math.abs(p[2])<1e-9,'the ground beside the stroke moved') end end
        for i=2,#pts do assert(pts[i][1]>pts[i-1][1],'runs back') end
        for _,p in ipairs(smoothed) do if p[1]>a+2 and p[1]<b-2 then local v=to_line(p,pts);worst=math.max(worst,v);assert(v<=deviation,'stroke to curve '..v) end end
        for _,p in ipairs(pts) do if p[1]>a+2 and p[1]<b-2 then local v=to_line(p,smoothed);worst=math.max(worst,v);assert(v<=deviation,'curve to stroke '..v) end end
        assert(#piece(e,'o1').anchors<(b-a)*2+6,'too many anchors: '..#piece(e,'o1').anchors)
        assert(D.compile(d))
    end end
    print(string.format('stroke to compiled curve: at most %.3f m',worst))
end
-- 2. Direction and doubling back: the same ground from right to left; a hand that turns back never makes a fold.
do
    local stroke=hand(10,25,hill(10,25,4));local back={};for i=#stroke,1,-1 do back[#back+1]=stroke[i] end
    local _,e1=level({flat(nil,-5,60)});local _,e2=level({flat(nil,-5,60)})
    S.draw(e1,stroke,OPTS);S.draw(e2,back,OPTS)
    local p1,p2=D.path(e1.objects[1]),D.path(e2.objects[1]);for x=10,25,.5 do assert(math.abs(height(p1,x)-height(p2,x))<.3,'direction changes the hill') end
    local fold={};for i,p in ipairs(stroke) do fold[#fold+1]=p;if i==30 then for k=1,12 do fold[#fold+1]={p[1]-k*.2,p[2]+k*.05} end end end
    local d3,e3=level({flat(nil,-5,60)});assert(S.draw(e3,fold,OPTS));assert(D.validate(d3))
    local p3=D.path(e3.objects[1]);for i=2,#p3 do assert(p3[i][1]>p3[i-1][1]-1e-9,'fold') end
end
-- 3. Too short, or a click: refused with a hint, nothing changes.
do
    local _,e=level({flat(nil,-5,60)});local before=D.copy(e)
    for _,s in ipairs({{},{{5,0}},{{5,0},{5.4,.1}},{{5,0},{5,8}}}) do local id,why=S.draw(e,s,OPTS);assert(id==nil and why:find('drag',1,true)) end
    assert(#e.objects==#before.objects and e.next_id==before.next_id and e.objects[1].type=='line')
end
-- 4. Free ends: into the air, off any ground, with Ctrl; the ground below stays.
do
    local d,e=level({flat(nil,-5,60)});local id,note=S.draw(e,hand(10,20,function(x) return (x-10)*.4 end),OPTS)
    assert(id=='o2' and note:find('of its own') and e.objects[1].type=='line' and #e.objects==2 and #e.connections==0);assert(D.validate(d))
    assert(piece(e,'o2').anchors[1].p[2]==0,'a ramp stands on the ground')
    d,e=level({flat(nil,-5,60)});id=S.draw(e,hand(10,20,hill(10,20,3,.2)),{sigma=.35,deviation=.25});assert(id=='o2' and e.objects[1].type=='line')
    d,e=level({flat(nil,-5,60)});id=S.draw(e,hand(10,20,hill(10,20,3,5)),OPTS);assert(id=='o2' and D.validate(d))
end
-- 5. Extending a run at either end.
do
    local d,e=level({flat(nil,-5,20)});local id,note=S.draw(e,hand(20,40,function(x) return (x-20)*.2 end),OPTS)
    assert(id=='o1' and note:find('Joined') and #e.objects==1 and D.validate(d));local p=D.path(e.objects[1]);assert(p[1][1]==-5 and p[#p][1]>39.9 and math.abs(p[#p][2]-4)<.1)
    d,e=level({flat(nil,-5,20)});S.draw(e,hand(-20,-5,function(x) return (-5-x)*.2 end),OPTS)
    p=D.path(e.objects[1]);assert(#e.objects==1 and p[1][1]<-19.9 and p[#p][1]==20 and p[#p][2]==0 and D.validate(d))
end
-- 6. Across connected pieces: what lies between goes, both sides stay connected and in place.
do
    local function three(look) return level({flat('left',-5,10),flat('middle',10,20,0,'o2'),{id='o3',type='line',name='left',road_look=look,points={{20,0},{60,0}}},flat('after',60,70,0,'o4')},
        {{from='o1',to='o2'},{from='o2',to='o3'},{from='o3',to='o4'}}) end
    local d,e=three();S.draw(e,hand(5,30,hill(5,30,4)),OPTS);assert(D.validate(d))
    assert(#e.objects==2 and piece(e,'o1').name=='left' and piece(e,'o4') and #e.connections==1 and e.connections[1].from=='o1' and e.connections[1].to=='o4')
    local p=D.path(piece(e,'o1'));assert(p[#p][1]==60 and p[#p][2]==0 and math.abs(height(p,17.5)-4)<.3)
    d,e=three();piece(e,'o3').name='right';S.draw(e,hand(5,30,hill(5,30,4)),OPTS);assert(D.validate(d))
    assert(#e.objects==3 and piece(e,'o3').name=='right' and D.entry(piece(e,'o3'))[1]>29.9 and D.exit(piece(e,'o3'))[1]==60 and #e.connections==2)
    assert(#E.run_of(e,'o1')==3 and E.run_of(e,'o1')[2]=='o3')
    -- Exactly to a joint: the piece after it is not touched.
    d,e=three();piece(e,'o3').name='right';local kept=D.copy(piece(e,'o3'));S.draw(e,hand(5,20,hill(5,20,4)),OPTS);assert(D.validate(d))
    assert(piece(e,'o3').points and piece(e,'o3').points[1][1]==kept.points[1][1] or D.entry(piece(e,'o3'))[1]==20);assert(D.exit(piece(e,'o3'))[1]==60)
end
-- 7. Two separate runs become one where the stroke covers the ends between them; if not, it only touches them.
do
    local d,e=level({flat(nil,-5,20),flat(nil,30,60,2,'o2')});assert(S.draw(e,hand(18,32,function(x) return (x-18)/7 end),OPTS)=='o1')
    assert(D.validate(d) and #e.objects==1);local p=D.path(e.objects[1]);assert(p[1][1]==-5 and p[#p][1]==60 and p[#p][2]==2)
    d,e=level({flat(nil,-5,40),flat(nil,10,60,8,'o2')});assert(S.draw(e,hand(12,30,function(x) return (x-12)*8/18 end),OPTS)=='o3')
    assert(D.validate(d) and #e.objects==3 and piece(e,'o1').type=='line' and piece(e,'o2').type=='line')
end
-- 8. Prefabs under the stroke become plain ground; a jump that is drawn over is filled.
for _,kind in ipairs({'wave','gap','ramp','kicker','step','flat'}) do
    local o={id='o1',type='prefab',kind=kind,at={0,0},params=P.defaults(kind)};if D.terrain(o) then
        local d,e=level({o});local a,b=D.entry(o),D.exit(o);a,b={a[1],a[2]},{b[1],b[2]}
        local x0,x1=a[1]+.6,b[1]-.6
        if x1-x0>1.5 then
            local l0,l1=S.locate(e,{x0,(a[2])},30),S.locate(e,{x1,b[2]},30)
            local stroke=hand(l0.q[1],l1.q[1],function(x) local t=(x-l0.q[1])/(l1.q[1]-l0.q[1]);return l0.q[2]+(l1.q[2]-l0.q[2])*t+math.sin(math.pi*t) end)
            local id,why=S.draw(e,stroke,OPTS);assert(id,kind..': '..tostring(why));assert(D.validate(d),kind)
            local pts=run_points(e,id);local q=D.exit(piece(e,E.run_of(e,id)[#E.run_of(e,id)]))
            assert(math.abs(pts[1][1]-a[1])<1e-6 and math.abs(q[1]-b[1])<1e-6 and math.abs(q[2]-b[2])<1e-6,kind..' ends moved')
        end
    end
end
-- 9. A run drawn from right to left is turned round first; locked ground and full documents refuse.
do
    local d,e=level({{id='o1',type='line',points={{60,0},{20,0},{-5,0}}}});assert(S.draw(e,hand(10,25,hill(10,25,4)),OPTS)=='o1');assert(D.validate(d) and #e.objects==1 and D.entry(e.objects[1])[1]==-5)
    d,e=level({flat(nil,-5,60)});e.objects[1].locked=true;local before=D.copy(e);S.draw(e,hand(10,25,hill(10,25,4)),OPTS);assert(D.lock_conflict(before,e))
    local many={};for k=1,4 do local pts={};for i=0,2000 do pts[#pts+1]={i*.03,k*10} end;many[k]={id='o'..k,type='line',points=pts} end
    d,e=level(many);assert(S.draw(e,hand(10,25,hill(10,25,4,10)),OPTS));local ok,why=D.validate(d);assert(not ok and why:find('Source point limit',1,true),tostring(why))
end
-- 10. The brush: a spike gets lower with every pass, the rest is untouched.
do
    local pts={{-5,0},{5,1},{14,0},{15,3},{16,0},{30,-2},{60,0}}
    local d,e=level({{id='o1',type='line',points=D.copy(pts)}});local top={}
    for pass=1,4 do
        assert(S.smooth(e,{14,1},{16,1},2.5));assert(D.validate(d) and #e.objects==1)
        local p=D.path(e.objects[1]);local best=-1;for _,q in ipairs(p) do if q[1]>12 and q[1]<18 then best=math.max(best,q[2]) end end;top[pass]=best
        for x=-5,10.9,.7 do assert(math.abs(height(p,x)-height(pts,x))<1e-6,'left of the brush at '..x) end
        for x=19.5,60,.7 do assert(math.abs(height(p,x)-height(pts,x))<1e-6,'right of the brush at '..x) end
        for _,c in ipairs({1,2,6,7}) do local found;for _,a in ipairs(e.objects[1].anchors) do if a.p[1]==pts[c][1] and a.p[2]==pts[c][2] then found=true end end;assert(found,'point '..c..' is gone') end
    end
    assert(top[1]<2.4 and top[2]<top[1] and top[3]<top[2] and top[4]<top[3],table.concat(top,' '))
    print(string.format('spike of 3 m after 1-4 passes: %.2f %.2f %.2f %.2f m',top[1],top[2],top[3],top[4]))
    assert(D.compile(d))
end
-- 11. Across joints every piece keeps its place, name and connections; the joint may move, both sides together.
do
    local d,e=level({{id='o1',type='line',name='a',points={{-5,0},{10,0}}},{id='o2',type='line',name='b',points={{10,0},{11,2},{12,0}}},{id='o3',type='line',name='c',points={{12,0},{40,0}}}},{{from='o1',to='o2'},{from='o2',to='o3'}})
    assert(S.smooth(e,{9,0},{13,0},2));assert(D.validate(d))
    assert(#e.objects==3 and #e.connections==2 and piece(e,'o1').name=='a' and piece(e,'o2').name=='b' and piece(e,'o3').name=='c')
    local p=run_points(e,'o1');assert(p[1][1]==-5 and p[#p][1]==40);local best=0;for _,q in ipairs(p) do best=math.max(best,q[2]) end;assert(best<1.6 and best>.3,best)
    -- No kink where the pieces meet.
    local a,b=D.path(piece(e,'o1')),D.path(piece(e,'o2'));local u,v={a[#a][1]-a[#a-1][1],a[#a][2]-a[#a-1][2]},{b[2][1]-b[1][1],b[2][2]-b[1][2]}
    assert(math.abs(math.atan2(u[2],u[1])-math.atan2(v[2],v[1]))<.25,'kink at the joint')
end
-- 12. The ends of a run and of a jump stay where they are; nothing under the brush and smooth ground are refused.
do
    local d,e=level({{id='o1',type='line',points={{0,0},{1,1},{2,0},{3,1},{4,0}}}});assert(S.smooth(e,{.5,.5},{3.5,.5},1.5));assert(D.validate(d))
    local p=D.path(e.objects[1]);assert(p[1][1]==0 and p[1][2]==0 and p[#p][1]==4 and p[#p][2]==0)
    d,e=level({flat(nil,-5,60)});local id,why=S.smooth(e,{10,0},{20,0},2.5);assert(not id and why:find('smooth already'));assert(e.objects[1].type=='line','a refused pass changes nothing')
    id,why=S.smooth(e,{10,20},{20,20},2.5);assert(not id and why:find('along the ground'))
    for _,kind in ipairs({'gap','kicker','wave','step'}) do
        d,e=level({{id='o1',type='prefab',kind=kind,at={0,0},params=P.defaults(kind)}});local o=e.objects[1];local a,b=D.entry(o),D.exit(o);a,b={a[1],a[2]},{b[1],b[2]}
        local part=D.parts(o)[1];local m=part[math.max(1,math.floor(#part/2))]
        id,why=S.smooth(e,m,{m[1]+1,m[2]},2);assert(id or why:find('smooth') ,kind..tostring(why));assert(D.validate(d),kind)
        if id then assert(D.entry(piece(e,'o1'))[1]==a[1]);local last=e.objects[#e.objects];assert(math.abs(D.exit(last)[1]-b[1])<1e-6,kind) end
    end
    -- A click without dragging works on the spot.
    d,e=level({{id='o1',type='line',points={{0,0},{10,3},{20,0}}}});assert(S.smooth(e,{10,3},{10,3},2));assert(D.validate(d));assert(height(D.path(e.objects[1]),10)<2.9)
end
-- 13. Long straight ground stays one chord beside a stroke or a smoothed spot, so a long course can still be played.
do
    for _,x1 in ipairs({600,1500,3000}) do
        local d,e=level({flat(nil,-10,x1)});assert(S.draw(e,hand(10,25,hill(10,25,4)),OPTS));assert(D.validate(d))
        local n=#D.path(e.objects[1]);assert(S.draw(e,hand(40,52,hill(40,52,2)),OPTS));assert(S.smooth(e,{17,4},{18,4},2.5));assert(S.smooth(e,{x1/2,0},{x1/2,0},2)==nil);assert(D.validate(d))
        local pts=D.path(e.objects[1]);assert(#pts<2*n and n<120,n..' and '..#pts..' points')
        for _,p in ipairs(pts) do if p[1]<9.95 or p[1]>52.05 then assert(p[2]==0,'straight ground bent') end end
        assert(D.compile(d))
    end
end
-- 14. Decorations keep their place: across a merge, a removed piece, an extension to the left, a turned run, uphill of a new hill.
do
    local R=require 'main.decorations.source'
    local function item(id,source,distance,more) local o={id='d'..id,source=source,distance=distance,offset=0,placement='front',tilt=false,asset='cone'};for k,v in pairs(more or {}) do o[k]=v end;return o end
    local function dress(d,items) d.editor.decorations={version=1,next_id=#items+1,items=items};D.refresh_version(d.editor);assert(D.validate(d)) end
    local function spot(e,i,to) local o=e.decorations.items[i];local x,y=R.resolve(D.parts(piece(e,o.source)),to and o.to or o.distance,0,false);return x,y end
    local function near(e,i,x,y,to) local a,b=spot(e,i,to);assert(a and math.abs(a-x)<.02 and (not y or math.abs(b-y)<.02),'decoration '..i..' at '..tostring(a)..' '..tostring(b)..', wanted '..x) end
    local d,e=level({flat('g',-10,20),flat('g',20,60,0,'o2')},{{from='o1',to='o2'}});dress(d,{item(1,'o2',30),item(2,'o1',5),item(3,'o1',27.5),item(4,'o2',20,{to=35,asset='fence-wood'})})
    local before=D.copy(e);before.decorations.items[1].locked=true;e.decorations.items[1].locked=true
    assert(S.draw(e,hand(10,25,hill(10,25,4)),OPTS)=='o1');assert(D.validate(d) and #e.objects==1)
    near(e,1,50,0);near(e,2,-5,0);near(e,3,17.5);local _,y=spot(e,3);assert(math.abs(y-4)<.3,'on the new hill');near(e,4,40,0);near(e,4,55,0,true)
    assert(#D.compile(d).decorations.items==3 and #D.compile(d).decorations.fences==1);assert(not D.lock_conflict(before,e),'a locked decoration stops the stroke')
    e.decorations.items[1].offset=1;assert(D.lock_conflict(before,e))
    -- Only its own move is a conflict: same ground, other place.
    local moved=D.copy(before);moved.decorations.items[1].distance=31;assert(D.lock_conflict(before,moved))
    -- Two pieces that stay two: what stood on the second one keeps standing there, a fence keeps its longer part.
    d,e=level({flat('g',-10,20),flat('h',20,60,0,'o2')},{{from='o1',to='o2'}});dress(d,{item(1,'o2',30),item(2,'o2',2),item(3,'o2',1,{to=30,asset='fence-wood'})})
    S.draw(e,hand(10,25,hill(10,25,4)),OPTS);assert(D.validate(d) and #e.objects==2);near(e,1,50,0);near(e,2,22);assert(e.decorations.items[2].source=='o1' and e.decorations.items[1].source=='o2');near(e,3,50,0,true);assert(e.decorations.items[3].source=='o2')
    -- Extended to the left; a run drawn from right to left is turned round.
    d,e=level({flat(nil,0,60)});dress(d,{item(1,'o1',30)});S.draw(e,hand(-20,0,function(x) return -x*.1 end),OPTS);assert(#e.objects==1);near(e,1,30,0)
    d,e=level({{id='o1',type='line',points={{60,0},{0,0}}}});dress(d,{item(1,'o1',10),item(2,'o1',5,{to=20,asset='fence-wood'})});S.draw(e,hand(10,25,hill(10,25,4)),OPTS);assert(#e.objects==1 and D.validate(d));near(e,1,50,0);near(e,2,40,0);near(e,2,55,0,true)
    -- A free piece above leaves the ground and its direction alone.
    d,e=level({{id='o1',type='line',points={{60,0},{0,0}}}});dress(d,{item(1,'o1',10)});S.draw(e,hand(10,20,function(x) return (x-10)*.4 end),OPTS);assert(#e.objects==2 and e.objects[1].points[1][1]==60 and e.decorations.items[1].distance==10)
    -- The brush.
    d,e=level({{id='o1',type='line',points={{0,0},{10,5},{20,0},{60,0}}}});dress(d,{item(1,'o1',2*math.sqrt(125)+30)});near(e,1,50,0);assert(S.smooth(e,{9,4},{11,4},3));near(e,1,50,0)
end
-- 15. Hidden ground is never changed unseen.
do
    local function three() local d,e=level({flat('a',-5,10),flat('b',10,20,0,'o2'),flat('c',20,60,0,'o3')},{{from='o1',to='o2'},{from='o2',to='o3'}});e.objects[2].hidden=true;return d,e end
    local _,e=three();local id,why=S.draw(e,hand(5,30,hill(5,30,4)),OPTS);assert(not id and why:find('hidden piece',1,true),tostring(why))
    -- The brush stops at a hidden bump, the joint stays; seen, the same pass softens both sides.
    for _,hidden in ipairs({true,false}) do
        local d;d,e=level({{id='o1',type='line',points={{-5,0},{8,1},{10,0}}},{id='o2',type='line',points={{10,0},{11,2},{20,0}}}},{{from='o1',to='o2'}});e.objects[2].hidden=hidden or nil
        local kept=text(e.objects[2]);assert(S.smooth(e,{9,.5},{9.9,0},2));assert(D.validate(d));local z=D.exit(e.objects[1])
        assert((text(e.objects[2])==kept)==hidden and (z[1]==10 and z[2]==0)==hidden)
    end
end
-- 16. On a steep slope, zoomed out: the stroke starts beside the ground and still never runs back.
do
    local worst=0
    for _,slope in ipairs({.5,1,1.5,-1.5,2.2,-2.2}) do for _,px in ipairs({.02,.05,.1,.2}) do for _,side in ipairs({-.9,-.5,.5,.9}) do for _,rise in ipairs({0,1,-1}) do
        local snap=math.min(3,math.max(.3,16*px));local function ground(x) return slope*x end
        local d,e=level({{id='o1',type='line',points={{-40,ground(-40)},{40,ground(40)}}}})
        local off=side*snap*math.sqrt(1+slope*slope);local stroke=hand(-10,10,function(x) return ground(x)+off+rise*4*math.sin(math.pi*(x+10)/20)^2 end)
        local id=S.draw(e,stroke,{snap=snap,sigma=math.min(2,math.max(.35,6*px)),deviation=3*px});assert(id=='o1' and #e.objects==1);assert(D.validate(d))
        local pts=D.path(e.objects[1]);local back=0;for i=2,#pts do back=back+math.max(0,pts[i-1][1]-pts[i][1]) end;worst=math.max(worst,back)
        assert(back<1e-6,string.format('slope %.1f, %.2f m/px, side %.1f: runs back %.3f m',slope,px,side,back))
    end end end end
end
-- 17. A connected piece far above the stroke is not taken for ground under it.
do
    local d,e=level({flat(nil,-5,20),{id='o2',type='line',points={{20,0},{22,15},{30,15}}}},{{from='o1',to='o2'}})
    local id=S.draw(e,hand(15,40,function(x) return (x-15)*.05 end),OPTS);assert(id=='o3' and #e.objects==3 and #e.connections==1 and D.validate(d))
    -- Nearby ground beyond the start is replaced.
    d,e=level({flat(nil,-5,20),flat(nil,20,30,0,'o2')},{{from='o1',to='o2'}});id=S.draw(e,hand(15,40,function(x) return (x-15)*.1 end),OPTS);assert(id=='o1' and #e.objects==1 and D.validate(d))
end
-- 18. One end on a jump's ramp or landing: everything beyond that end goes, also behind the jump; a fence over it stays short.
do
    local function jump()
        local k={id='o2',type='prefab',kind='kicker',at={20,0},params=P.defaults('kicker')};local z=D.exit(k);local parts=D.parts(k)
        local d,e=level({flat(nil,-10,20),k,{id='o3',type='line',points={{z[1],z[2]},{z[1]+20,z[2]}}}},{{from='o1',to='o2'},{from='o2',to='o3'}});return d,e,parts,z
    end
    local function single(d,e,x0,x1) assert(D.validate(d) and #e.connections==#e.objects-1,#e.objects..' pieces, '..#e.connections..' joints');local ids=E.run_of(e,e.objects[1].id);assert(#ids==#e.objects,'loose ground is left');assert(math.abs(D.entry(piece(e,ids[1]))[1]-x0)<.05 and math.abs(D.exit(piece(e,ids[#ids]))[1]-x1)<.05) end
    local d,e,parts,z=jump();local ramp,landing=parts[1],parts[2];local a=ramp[math.ceil(#ramp/2)];local b=landing[math.ceil(#landing/2)]
    local fence={id='d1',source='o2',distance=.2,to=D.path(e.objects[2]) and require('main.decorations.source').length(parts)-.2,offset=0,placement='front',tilt=false,asset='fence-wood'}
    e.decorations={version=1,next_id=2,items={fence}};D.refresh_version(e);assert(D.validate(d))
    S.draw(e,hand(a[1],z[1]+25,function(x) return a[2]+(x-a[1])*.05 end),OPTS);single(d,e,-10,z[1]+25);local f=e.decorations.items[1];local R=require('main.decorations.source')
    local x0,x1=R.resolve(D.parts(piece(e,f.source)),f.distance,0,false),(R.resolve(D.parts(piece(e,f.source)),f.to,0,false));assert(x0>=20 and x1<=z[1]+.01,'the fence grew: '..x0..'..'..x1)
    d,e=jump();S.draw(e,hand(-15,b[1],function(x) return b[2]+(b[1]-x)*.05 end),OPTS);single(d,e,-15,z[1]+20)
    -- From the ramp to the landing and from ramp to beyond.
    d,e=jump();S.draw(e,hand(a[1],b[1],function(x) return a[2]+(b[2]-a[2])*(x-a[1])/(b[1]-a[1]) end),OPTS);single(d,e,-10,z[1]+20)
    d,e=jump();S.draw(e,hand(a[1],z[1]+8,function(x) return a[2]+(z[2]-a[2])*(x-a[1])/(z[1]+8-a[1]) end),OPTS);single(d,e,-10,z[1]+20)
    -- The brush splits a jump too: what stands on its landing stays there.
    d,e,parts,z=jump();b=parts[2][math.ceil(#parts[2]/2)];local s=0;for _,p in ipairs(parts) do for i=2,#p do s=s+math.sqrt((p[i][1]-p[i-1][1])^2+(p[i][2]-p[i-1][2])^2) end end
    e.decorations={version=1,next_id=2,items={{id='d1',source='o2',distance=s-.5,offset=0,placement='front',tilt=false,asset='cone'}}};D.refresh_version(e);local x,y=R.resolve(D.parts(piece(e,'o2')),s-.5,0,false)
    assert(S.smooth(e,a,{a[1]+.5,a[2]},1.5));local o=e.decorations.items[1];local u,v=R.resolve(D.parts(piece(e,o.source)),o.distance,0,false);assert(o.source~='o2' and math.abs(u-x)<.02 and math.abs(v-y)<.02)
end
-- 19. A run that is only touched keeps its direction and may be locked; the start at a step's edge takes the tread.
do
    local d,e=level({flat(nil,20,60),{id='o2',type='line',locked=true,points={{40,6},{0,6}}}});local before=D.copy(e);local kept=text(e.objects[2])
    local id=S.draw(e,hand(8,30,function(x) return 6-(x-8)*6/22 end),OPTS);assert(id=='o1' and D.validate(d));assert(text(e.objects[2])==kept and not D.lock_conflict(before,e))
    -- Touched at both ends (the second time already turned): both pieces, their connection and the decoration stay.
    d,e=level({{id='o1',type='line',points={{60,5},{30,5}}},{id='o2',type='line',points={{30,5},{30,0},{0,0}}}},{{from='o1',to='o2'}})
    e.decorations={version=1,next_id=2,items={{id='d1',source='o1',distance=5,offset=0,placement='front',tilt=false,asset='cone'}}};D.refresh_version(e)
    local were={text(e.objects[1]),text(e.objects[2]),text(e.connections),text(e.decorations)}
    id=S.draw(e,hand(20,29.9,function(x) return (x-20)*2.5/9.9 end),OPTS);assert(id=='o3' and D.validate(d),'a ramp of its own')
    assert(text(e.objects[1])==were[1] and text(e.objects[2])==were[2] and text(e.connections)==were[3] and text(e.decorations)==were[4],'a touched run was turned round')
    -- Two different runs drawn from right to left, one touched at each end: both stay as they were.
    d,e=level({{id='o1',type='line',points={{60,0},{0,0}}},{id='o2',type='line',points={{70,8},{-20,8}}}});were={text(e.objects[1]),text(e.objects[2])}
    id=S.draw(e,hand(6,45,function(x) return (x-6)*8/39 end),OPTS);assert(id=='o3' and D.validate(d));assert(text(e.objects[1])==were[1] and text(e.objects[2])==were[2],'one of two touched runs was turned round')
    -- The end turns the run on which the start already lies: the start is looked up again.
    d,e=level({{id='o1',type='line',points={{60,0},{20,0},{20,5},{40,5}}}});were=text(e.objects[1]);id=S.draw(e,hand(25,50,function(x) return 5-(x-25)*5/25 end),OPTS)
    assert(id=='o2' and D.validate(d) and text(e.objects[1])==were,'the ground runs back')
    d,e=level({{id='o1',type='line',points={{0,0},{10,0},{10,2},{40,2}}}});id=S.draw(e,hand(9.8,20,hill(9.8,20,2,2.1)),OPTS);assert(id=='o1' and #e.objects==1 and D.validate(d))
end
-- 20. The ends run in gently: far beside the ground, the way back to it is long enough to stay drivable; too short a stroke is refused.
do
    local steepest=0
    for _,side in ipairs({-1,1}) do
        local d,e=level({{id='o1',type='line',points={{-40,-40},{40,40}}}});assert(S.draw(e,hand(-12,12,function(x) return x+side*2.4*math.sqrt(2) end),{snap=3,sigma=1.2,deviation=.25})=='o1' and D.validate(d))
        local pts=D.path(e.objects[1]);for i=2,#pts do steepest=math.max(steepest,math.abs(math.deg(math.atan2(pts[i][2]-pts[i-1][2],pts[i][1]-pts[i-1][1]))-45)) end
    end
    assert(steepest<32,'the ground turns by '..steepest..' degrees');print(string.format('joining 2.4 m beside a 45 degree slope turns the ground by at most %.0f degrees',steepest))
    local _,e=level({{id='o1',type='line',points={{-40,-40},{40,40}}}});local id,why=S.draw(e,{{0,3},{.5,2},{1.2,-2.2}},{snap=3,sigma=.35,deviation=.25});assert(not id and why:find('further',1,true))
    -- Ends that would close to less than half of the drawn width are refused too, however long that still is.
    _,e=level({{id='o1',type='line',points={{-40,-40},{40,40}}}});id,why=S.draw(e,{{0,3},{2.5,2.5},{5,2}},{snap=3,sigma=.35,deviation=.25});assert(not id and why:find('further',1,true),'too much of the stroke is lost')
end
print('PASS terrain pen and brush: noise, direction, folds, range replacement, free ends, runs, prefabs, limits, untouched points identical')
