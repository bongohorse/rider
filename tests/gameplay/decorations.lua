-- #557: decorations anchored to the track resolve on samples, stay out of collision and are versioned.
local J=require 'tests.gameplay.lib.json'
local function enc(v)
    if type(v)=='string' then return string.format('%q',v) end
    if type(v)~='table' then return tostring(v) end
    if #v>0 or next(v)==nil then local o={};for i,x in ipairs(v) do o[i]=enc(x) end;return '['..table.concat(o,',')..']' end
    local keys={};for k in pairs(v) do keys[#keys+1]=k end;table.sort(keys,function(a,b) return tostring(a)<tostring(b) end)
    local o={};for i,k in ipairs(keys) do o[i]=string.format('%q',tostring(k))..':'..enc(v[k]) end
    return '{'..table.concat(o,',')..'}'
end
json={decode=J.decode,encode=enc}
sys=sys or {get_config_number=function(_,d) return d end,get_engine_info=function() return {is_debug=false} end,get_config_int=function(_,d) return d end,get_config_string=function(_,d) return d end}
html5=nil
local D=require 'main.editor.editor_doc'
local S=require 'main.decorations.source'
local data=require 'main.game.station_data'
local function near(a,b,what) assert(math.abs(a-b)<1e-9,(what or 'value')..': '..tostring(a)..' ~= '..tostring(b)) end
-- Flat, offset and tilt off.
local flat={{{0,0},{10,0}}}
local x,y,angle=S.resolve(flat,4,0.5,true);near(x,4);near(y,.5);near(angle,0)
-- Slope: the angle follows, the offset stands on the line's normal.
local slope={{{0,0},{3,4}}}
x,y,angle=S.resolve(slope,2.5,1,true);near(x,1.5-.8);near(y,2+.6);near(angle,math.atan2(4,3))
x,y,angle=S.resolve(slope,2.5,1,false);near(x,.7);near(y,2.6);near(angle,0,'tilt off')
-- A run drawn right to left: same world pose, upper side stays up.
x,y,angle=S.resolve({{{3,4},{0,0}}},2.5,1,true);near(x,.7);near(y,2.6);near(angle,math.atan2(4,3))
-- Polyline: distance crosses corners; exact end resolves; beyond the end does not.
local bent={{{0,0},{4,0},{4+3,4}}}
x,y,angle=S.resolve(bent,6.5,0,true);near(x,4+1.5);near(y,2);near(angle,math.atan2(4,3))
x,y=S.resolve(bent,9,0,true);near(x,7);near(y,4)
assert(S.resolve(bent,9.01,0,true)==nil,'beyond the source is unresolved')
assert(S.resolve(nil,0,0,true)==nil and S.resolve({},0,0,true)==nil,'missing source is unresolved')
-- Prefab parts with a jump gap: the gap adds no distance.
x,y=S.resolve({{{0,0},{2,0}},{{5,0},{7,0}}},3,0,true);near(x,6);near(y,0)
near(S.length({{{0,0},{2,0}},{{5,0},{7,0}}}),4)
-- A real curve: resolved on its compiled samples.
local function base()
    local d=D.blank('deco','Deco');local e=d.editor
    e.objects[1]={id='o1',type='line',points={{-5,0},{20,0}}}
    e.objects[2]={id='o2',type='curve',anchors={
        {p={20,0},['in']={0,0},out={4,0},mode='smooth'},{p={30,5},['in']={-4,0},out={0,0},mode='smooth'}}}
    e.connections={{from='o1',to='o2'}};e.next_id=3
    return d
end
local parts=D.parts(base().editor.objects[2])
x,y,angle=S.resolve({parts[1]},S.length({parts[1]})/2,0,true)
assert(x>20 and x<30 and y>0 and y<5 and angle>0 and angle<math.pi/2,'curve sample')
near(x,25,'curve midpoint x');near(y,2.5,'curve midpoint y')
-- Invalid data is refused; only an unknown version or field counts as unsupported.
local function item(t)
    local o={id='d1',source='o1',distance=2,offset=0,placement='front',tilt=true,asset='cone'}
    for k,v in pairs(t or {}) do o[k]=v end
    return o
end
local function block(o,n) return {version=1,next_id=n or 2,items={o}} end
assert(S.validate(nil) and S.validate(block(item())))
for why,bad in pairs({
    id=item{id='x'},future_id=item{id='d9'},source=item{source='crate-a'},distance=item{distance=-1},nan=item{distance=0/0},
    offset=item{offset=9},placement=item{placement='above'},tilt=item{tilt=1},asset=item{asset='../x.png'},field=item{extra=1},
}) do assert(not S.validate(block(bad)),why) end
assert(not S.validate({version=1,next_id=3,items={item(),item()}}),'duplicate id')
local _,_,unknown_asset=S.validate(block(item{asset='no-such-asset'}));assert(unknown_asset,'an unknown asset keeps the file')
for _,id in ipairs(require('main.decorations.assets').ORDER) do assert(S.validate(block(item{asset=id})),id) end
assert(not S.validate({version=1,next_id=2,items={[2]=item()}}),'sparse list')
local _,_,future=S.validate({version=2,next_id=1,items={}});assert(future,'unknown version keeps the file')
local over={version=1,next_id=S.MAX_ITEMS+2,items={}}
for i=1,S.MAX_ITEMS+1 do over.items[i]=item{id='d'..i} end
assert(not S.validate(over),'item limit')
-- Legacy documents stay byte-identical; decorations need version 16 and schema 8.
local legacy=base();local unchanged=enc(legacy)
assert(D.validate(legacy));local plain=assert(D.compile(legacy))
assert(plain.schema==1 and plain.decorations==nil and enc(legacy)==unchanged,'legacy source unchanged')
local d=base()
assert(D.set_decorations(d.editor,{version=1,next_id=3,items={item(),item{id='d2',source='o2',distance=1,placement='body',tilt=false}}}))
assert(d.editor.editor_version==16 and d.editor.compiler_version==16 and D.validate(d))
local out=assert(D.compile(d))
assert(out.schema==8 and #out.decorations.items==2 and out.decorations.items[1].placement=='front')
near(out.decorations.items[1].position[1],-3);near(out.decorations.items[1].position[2],0)
-- JSON round trip through the station validator and the conflict compare.
local imported=J.decode(enc(out));assert(data.validate(imported))
local opened,note,conflict=D.open_level(imported);assert(opened and not note and not conflict)
assert(enc(opened.editor.decorations)==enc(d.editor.decorations) and not D.compare(opened,out))
-- Older blocks and schemas refuse the data instead of dropping it.
local old=base();old.editor.decorations=block(item());local ok,_,unsupported=D.validate(old);assert(not ok and unsupported,'needs version 16')
local schema7=J.decode(enc(out));schema7.schema=7;ok,_,unsupported=data.validate(schema7);assert(not ok and unsupported,'needs schema 8')
local tampered=J.decode(enc(out));tampered.decorations.items[1].position[1]=0/0;assert(not data.validate(tampered),'compiled position')
-- Other blocks keep working beside them, and removing the last decoration lowers the document again.
local both=base();assert(D.set_decorations(both.editor,block(item())))
assert(D.set_backgrounds(both.editor,require('main.backgrounds.source').defaults('meadow')));assert(both.editor.editor_version==16)
assert(D.set_material(both.editor,{version=1,preset='meadow'}));assert(both.editor.editor_version==16 and D.validate(both))
local schema=assert(D.compile(both));assert(schema.schema==8 and schema.backgrounds and schema.material and data.validate(J.decode(enc(schema))))
assert(D.set_decorations(both.editor,nil));assert(both.editor.decorations==nil and both.editor.editor_version==15)
-- A missing or shortened source stays in the source and leaves Play.
local stale=base();assert(D.set_decorations(stale.editor,block(item{source='o77'})));assert(D.validate(stale))
local c=assert(D.compile(stale));assert(#c.decorations.items==0 and #c.editor.decorations.items==1)
-- Decorations cannot change anything the simulation reads.
local SIM={'spawn','start_speed','run_in','run_out','bounds','chains','two_sided','hulls','labels','finish','checkpoints','coins','fuel','mechanisms'}
for _,field in ipairs(SIM) do assert(enc(plain[field])==enc(out[field]),field..' changed by decorations') end
local undo=D.history();D.record(undo,legacy,1);assert(D.step(undo,d,true,1).editor.decorations==nil,'Undo restores the block')
-- Draw transforms: order against terrain (-2..-2.8) and vehicle (0..1), upright lift and tilt.
local L=require 'main.decorations.layout'
assert(L.Z.behind<-2.8 and L.Z.body>-2 and L.Z.body<0 and L.Z.front>2,'draw order')
local t=L.transform({asset='cone',position={1,2},angle=0,placement='front'},.01)
near(t.x,100);near(t.y,(2+.875/2-.02)*100);near(t.z,3);near(t.scale,100/96)
t=L.transform({asset='cone',position={1,2},angle=math.pi/2,placement='body'},.01)
near(t.x,(1-(.875/2-.02))*100);near(t.y,200);near(t.angle,math.pi/2);near(t.z,-1.5)
assert(L.visible(t,0,100,100,300) and not L.visible(t,t.x+t.radius+1,t.x+t.radius+100,100,300),'culling x')
assert(not L.visible(t,0,100,t.y+t.radius+1,t.y+t.radius+100),'culling y')
-- Admission counts decorations with what the course already uses, with the actual limit and a correction.
local budget=require 'main.game.terrain_budget'
local full=assert(D.compile(d));local before=budget.measure(plain).sprites
assert(budget.measure(full).sprites==before+2 and budget.measure(full).instances==budget.measure(plain).instances+2,'counted')
local crowded=J.decode(enc(full));crowded.coins={version=1,items={}}
for i=1,960 do crowded.coins.items[i]={id='c'..i,position={i%20,2}} end
local refused,why=budget.check(crowded)
assert(not refused and why:find('limit 1024',1,true) and why:find('Remove decorations (2 placed)',1,true),tostring(why))
-- #560: edits, picking, snapping, locks.
local Ed=require 'main.decorations.edit'
local assets=require('main.decorations.assets').ASSETS
local run=base()
local snapped=Ed.nearest(run.editor.objects,D.parts,D.terrain,{10,3})
assert(snapped.source=='o1');near(snapped.distance,15)
snapped=Ed.nearest(run.editor.objects,D.parts,D.terrain,{30,5.2});assert(snapped.source=='o2','nearest run wins')
assert(Ed.nearest(run.editor.objects,D.parts,D.terrain,{10,30})==nil,'too far from any track')
run.editor.objects[1].hidden=true;assert(Ed.nearest(run.editor.objects,D.parts,D.terrain,{19,1}).source~='o1','hidden terrain is skipped');run.editor.objects[1].hidden=nil
local bk=Ed.block(run.editor);local one=Ed.add(bk,{source='o1',distance=5,asset='cone',placement='body'})
local two=Ed.add(bk,{source='o1',distance=5,asset='rock-large'})
assert(one.id=='d1' and two.id=='d2' and bk.next_id==3 and one.tilt==true and one.offset==0 and S.validate(bk))
local poses={d1={x=0,y=0,angle=0},d2={x=0,y=0,angle=0}}
assert(Ed.pick(bk,poses,{0,.4},assets)==one,'the object centred nearest wins, so a small one stays reachable');assert(Ed.pick(bk,poses,{0,1.2},assets)==two,'only the tall one');assert(Ed.pick(bk,poses,{5,.4},assets)==nil,'miss')
two.hidden=true;assert(Ed.pick(bk,poses,{0,1.2},assets)==two,'hidden stays reachable, to show it again');assert(S.validate(bk));two.hidden=nil
two.hidden='no';assert(not S.validate(bk),'hidden is boolean');two.hidden=nil
two.rotation=45;assert(S.validate(bk),'rotation');two.rotation=181;assert(not S.validate(bk),'rotation limit');two.rotation=nil
assert(math.abs(S.angle(math.pi*.9,90)-(math.pi*.9+math.pi/2-2*math.pi))<1e-9,'angle wraps');assert(S.angle(.2)==.2)
local locked=base();assert(D.set_decorations(locked.editor,{version=1,next_id=2,items={item{locked=true}}}))
local moved=D.copy(locked.editor);moved.decorations.items[1].distance=9;assert(D.lock_conflict(locked.editor,moved):find('Locked',1,true),'moving a locked one')
local gone=D.copy(locked.editor);gone.decorations=nil;assert(D.lock_conflict(locked.editor,gone),'deleting a locked one')
local free=D.copy(locked.editor);free.decorations.items[1].locked=nil;free.decorations.items[1].hidden=true;assert(not D.lock_conflict(locked.editor,free),'unlock and hide stay available')
-- Edit preview counts each decoration once beside doubled line sprites.
assert(budget.preview(1,10,100,0,{decorations={items={1,2,3}}})==true)
local many={items={}};for i=1,512 do many.items[i]=i end;assert(budget.preview(1,10,300,0,{decorations=many})==false,'pool shared with decorations')
-- #617: Populate.
local Pop=require 'main.decorations.populate'
local hill={{id='o1',parts={{{0,0},{40,0},{50,10},{90,10}}}}}
local function settings(t) local s={assets={'bush-round','rock-small'},placement='behind',density=5,spacing=1,size_min=.8,size_max=1.2,slope=30,seed=7};for k,v in pairs(t or {}) do s[k]=v end;return s end
local empty={version=1,next_id=1,items={}}
local first=assert(Pop.run(empty,hill,settings()));local again=assert(Pop.run(empty,hill,settings()))
assert(#first.items>20 and enc(first)==enc(again),'same seed, same result')
assert(enc(assert(Pop.run(empty,hill,settings{seed=8})))~=enc(first),'another seed differs')
assert(S.validate(first),'writes ordinary valid decorations')
local poses_of=function(b) local t={};for i,o in ipairs(b.items) do local x,y,a=S.resolve(hill[1].parts,o.distance,o.offset,true);t[i]={x,y,a,o} end;return t end
local poses2=poses_of(first)
for i,p in ipairs(poses2) do
    assert(math.abs(p[3])<=math.rad(30)+1e-9,'slope limit');assert(p[4].generated==true and p[4].scale>=.8 and p[4].scale<=1.2,'size range')
    assert(p[4].asset=='bush-round' or p[4].asset=='rock-small','asset set')
    for j=i+1,#poses2 do assert((p[1]-poses2[j][1])^2+(p[2]-poses2[j][2])^2>=1-1e-9,'spacing') end
end
local ruled=assert(Pop.run(empty,hill,settings(),nil,{{10,0}}))
for _,p in ipairs(poses_of(ruled)) do assert(math.abs(p[1]-10)>=Pop.EXCLUSION,'exclusion zone') end
local part=assert(Pop.run(empty,hill,settings(),{10,20}));assert(#part.items>0)
for _,p in ipairs(poses_of(part)) do assert(p[1]>=10 and p[1]<=20,'stretch') end
-- A re-run replaces only unlocked generated objects; hand-placed and locked ones survive.
local mixed=D.copy(first)
mixed.items[1].locked=true;local lock_id=mixed.items[1].id
mixed.items[#mixed.items+1]={id='d'..mixed.next_id,source='o1',distance=30,offset=0,placement='front',tilt=true,asset='cone'};local hand_id=mixed.items[#mixed.items].id;mixed.next_id=mixed.next_id+1
local rerun=assert(Pop.run(mixed,hill,settings{seed=9}))
local has={};local ids={};for _,o in ipairs(rerun.items) do assert(not ids[o.id],'unique ids');ids[o.id]=true;has[o.id]=o end
assert(has[lock_id] and has[lock_id].locked and has[hand_id] and has[hand_id].asset=='cone','kept');assert(S.validate(rerun))
local old=0;for _,o in ipairs(first.items) do if o.id~=lock_id and has[o.id] then old=old+1 end end;assert(old==0,'old generated objects are replaced')
local random_before=math.random();math.randomseed(42);local a1=math.random();math.randomseed(42);assert(Pop.run(empty,hill,settings()));assert(math.random()==a1,'gameplay random stream untouched');assert(random_before==random_before)
local long={{id='o1',parts={{{0,0},{3000,0}}}}}
local nope,why=Pop.run(empty,long,settings{density=40,spacing=.25});assert(not nope and why:find('limit is 512',1,true),'over the limit places nothing')
assert(not Pop.run(empty,hill,settings{assets={}}),'no assets')
-- Hidden terrain keeps its generated objects and gets no new ones; offset counts in the rules.
local two_runs={{id='o1',parts={{{0,0},{40,0}}}},{id='o2',hidden=true,parts={{{100,0},{140,0}}}}}
local hidden_block={version=1,next_id=2,items={{id='d1',source='o2',distance=5,offset=0,placement='front',tilt=true,asset='cone',generated=true}}}
local result=assert(Pop.run(hidden_block,two_runs,settings()))
assert(result.items[1].id=='d1','a generated object on hidden terrain stays')
for i=2,#result.items do assert(result.items[i].source=='o1','hidden terrain gets none') end
local kept_at={version=1,next_id=2,items={{id='d1',source='o1',distance=20,offset=2,placement='front',tilt=true,asset='cone'}}}
local near_check=assert(Pop.run(kept_at,{two_runs[1]},settings{offset=2,density=40,spacing=2}))
for i=2,#near_check.items do assert(math.abs(near_check.items[i].distance-20)>=2-1e-9,'spacing measured at the real offset') end
-- #618: fences.
local F=require 'main.decorations.fence'
local fp=F.points({{{0,0},{4,0},{7,4}}},2,6.5,0);near(fp[1][1],2);near(fp[2][1],4);near(fp[3][1],5.5);near(fp[3][2],2);assert(#fp==3)
assert(F.points({{{0,0},{4,0}}},9,10,0)==nil,'beyond the source');assert(#F.points({{{0,0},{2,0}},{{5,0},{9,0}}},1,3,0)==2,'stops at a gap')
local curve_parts=D.parts(base().editor.objects[2])
local strip=F.strip(F.points(curve_parts,1,8,.5),nil,nil,false)
local posted=F.strip({{0,0},{4,0}});assert(#posted==6+12,'two end posts');near(posted[7][1],-F.POST_WIDTH/2);near(posted[13][1],4-F.POST_WIDTH/2);near(posted[7][3],F.POST_U[1])
assert(#strip%6==0 and #strip>=6);for i=1,#strip-6,6 do near(strip[i+1][3],strip[i+6][3],'U continues, no gap at repeats');near(strip[i+1][1],strip[i+6][1]);near(strip[i+1][2],strip[i+6][2]) end
assert(F.points({{{0,0},{4,0}}},4,5,0)==nil,'nothing at the very end');
local fine={};for i=0,999 do fine[#fine+1]={i*.1,0} end;local thin=F.points({fine},0,99.9,0);assert(#thin==F.MAX_POINTS);near(thin[1][1],0);near(thin[#thin][1],99.9)
assert(budget.preview(60,10,1,0,{decorations={items={{to=1},{to=2},{to=3},{to=4},{to=5},{to=6},{to=7},{to=8},{to=9}}}})==false,'fences share the mesh pool')
local lockf=base();assert(D.set_decorations(lockf.editor,{version=1,next_id=2,items={item{asset='fence-wood',to=9,locked=true}}}))
local fm=D.copy(lockf.editor);fm.decorations.items[1].to=8;assert(D.lock_conflict(lockf.editor,fm),'a locked fence keeps its end')
assert(F.hit({{0,0},{4,0}},{2,.5}) and not F.hit({{0,0},{4,0}},{2,1.5}) and not F.hit({{0,0},{4,0}},{6,.5}),'pick')
local turned=base();assert(D.set_decorations(turned.editor,{version=1,next_id=2,items={item{rotation=90,tilt=false}}}));local tc=assert(D.compile(turned));near(tc.decorations.items[1].angle,math.pi/2)
local fenced=base();assert(D.set_decorations(fenced.editor,{version=1,next_id=2,items={item{asset='fence-wood',to=9}}}))
local fc=assert(D.compile(fenced));assert(#fc.decorations.fences==1 and #fc.decorations.items==0 and data.validate(J.decode(enc(fc))))
assert(budget.measure(fc).mesh_peak==budget.measure(plain).mesh_peak+1,'a fence counts as a mesh')
assert(not S.validate(block(item{asset='fence-wood',to=1})),'ends before start');assert(not S.validate(block(item{asset='cone',to=9})),'cone is no fence');assert(not S.validate(block(item{asset='fence-wood'})),'fence asset needs an end')
local crowd={version=1,next_id=40,items={}};for i=1,33 do crowd.items[i]=item{id='d'..i,asset='fence-wood',to=9} end;assert(not S.validate(crowd),'fence limit')
for _,field in ipairs(SIM) do assert(enc(plain[field])==enc(fc[field]),field..' changed by a fence') end
-- #561: refit at commit, stale state, one-step Undo.
local rf=base();assert(D.set_decorations(rf.editor,{version=1,next_id=4,items={item{distance=10},item{id='d2',asset='fence-wood',distance=5,to=15},item{id='d3',source='o1',distance=20,generated=true}}}))
D.refit_decorations(rf.editor);near(rf.editor.decorations.items[1].at[1],5);near(rf.editor.decorations.items[1].at[2],0)
local hist=D.history();D.record(hist,rf,1);local rf_before=enc(rf.editor.decorations)
local line=rf.editor.objects[1];line.points={{-5,0},{20,5}};rf.editor.objects[2].anchors[1].p={20,5}
assert(#D.refit_decorations(rf.editor)==0);local placed1=rf.editor.decorations.items[1];local ax,ay,aa=S.resolve(D.parts(line),10,0,true)
near(placed1.at[1],math.floor(ax*1000+.5)/1000);near(placed1.at[2],math.floor(ay*1000+.5)/1000);near(placed1.at[3],math.floor(aa*1000+.5)/1000);assert(aa>0,'tilts with the new line')
assert(rf.editor.decorations.items[3].generated==true and #rf.editor.decorations.items==3,'a refit does not re-run Populate')
assert(enc(D.step(hist,rf,true,1).editor.decorations)==rf_before,'one Undo restores terrain and decorations together')
local lost=base();assert(D.set_decorations(lost.editor,{version=1,next_id=3,items={item{distance=10},item{id='d2',asset='fence-wood',distance=5,to=15}}}));D.refit_decorations(lost.editor)
local at1=lost.editor.decorations.items[1].at[1]
table.remove(lost.editor.objects,1);lost.editor.connections={}
local stale_now=D.refit_decorations(lost.editor);assert(#stale_now==2,'both stale');near(lost.editor.decorations.items[1].at[1],at1,'keeps the last pose')
assert(D.validate(lost));local _,warns=D.problems(lost.editor);local says=false;for _,w in ipairs(warns) do says=says or w:find('d1 lost its track',1,true)~=nil end;assert(says,'visible warning')
local cl=assert(D.compile(lost));assert(#cl.decorations.items==0 and #cl.editor.decorations.items==2,'stale stays in the source, out of Play')
local short=base();assert(D.set_decorations(short.editor,{version=1,next_id=2,items={item{distance=20}}}));short.editor.objects[1].points={{-5,0},{5,0}};short.editor.objects[2].anchors[1].p={5,0}
assert(#D.refit_decorations(short.editor)==1,'shortened source is stale')
-- Size reaches layout and compile.
local sized=L.transform({asset='cone',position={0,0},angle=0,placement='front',scale=2},.01);near(sized.scale,2*100/96);near(sized.y,2*(.875/2-.02)*100)
-- #662: what moves in the wind. Every entry is an asset, plants only; the foot data the shader needs comes from the picture.
local motion=require 'main.decorations.motion';local known=require('main.decorations.assets').ASSETS
for id,a in pairs(motion.ASSETS) do
    assert(known[id],'motion of an unknown asset '..id);assert(a.period>=2 and a.period<=6 and (a.sway or 0)<=.1 and (a.bob or 0)<=.1,id..' moves calmly')
end
local still={motion.attribute('rock-large',12,96)};for i=1,4 do assert(still[i]==0,'a rock stands still') end
local sway,bob,speed,phase=motion.attribute('grass-tall',12,96);near(sway,.09*96);near(bob,0);near(speed,2*math.pi/2.4);assert(phase>=0 and phase<2*math.pi)
local _,_,_,left=motion.attribute('grass-tall',-7.5,96);assert(left>=0 and left<2*math.pi,'phase stays small left of zero')
-- #663: animals start their loop at different places and speeds.
do local a,b=motion.loop(10),motion.loop(12);assert(a.offset~=b.offset and a.offset>=0 and a.offset<1 and a.playback_rate>=.9 and b.playback_rate<=1.1 and motion.loop(-7.3).offset>=0) end
-- With reduced motion animals stand in their first picture and plants stand still.
do
    local name='main.decorations.motion';package.loaded[name]=nil
    html5={run=function(code) assert(code:find('prefers-reduced-motion',1,true));return 'true' end}
    local calm=require(name);local l=calm.loop(10)
    assert(l.offset==0 and l.playback_rate==0,'animals stand')
    for _,v in ipairs({calm.attribute('grass-tall',12,96)}) do assert(v==0,'plants stand') end
    html5=nil;package.loaded[name]=motion
end
near(motion.push(0),0);near(motion.push(6),motion.PUSH/2);near(motion.push(60),motion.PUSH);near(motion.push(-60),-motion.PUSH)
-- #661: what shades the road: large things behind it that are on screen, the nearest eight, a little to the right of the foot.
do
    hash=hash or function(n) return n end
    vmath=vmath or {};vmath.vector4=function(x,y,z,w) return {x=x,y=y,z=z,w=w} end
    local render=require 'main.decorations.renderer'
    local function thing(asset,x,o) o=o or {};local item={asset=asset,position={x,2},angle=0,placement=o.placement or 'behind',scale=o.scale};return {asset=asset,placement=item.placement,on=o.on~=false,t=L.transform(item,.01)} end
    local list=render.shade({items={thing('tree-oak',30),thing('tree-oak',10,{scale=2}),thing('grass-tuft',11),thing('tree-oak',12,{placement='front'}),thing('tree-oak',13,{on=false}),thing('hay',14)}},1000)
    assert(#list==3);near(list[1].x,10+.2*3*2);near(list[1].y,2);near(list[1].z,3);near(list[2].x,14.3);near(list[3].x,30.6);assert(list[1].w>list[2].w,'a tree is darker than hay')
    local many={};for i=1,20 do many[i]=thing('tree-pine',i*3) end
    list=render.shade({items=many},3000);assert(#list==render.SHADOWS and render.SHADOWS==8);for _,s in ipairs(list) do assert(math.abs(s.x-30.4)<=12.01,s.x) end
    -- A shadow comes in and goes out softly: driving on, no strength jumps while the eight change.
    local before={}
    for x=2000,4000,10 do
        local now={};for _,s in ipairs(render.shade({items=many},x)) do now[string.format('%.1f',s.x)]=s.w end
        if x>2000 then for k in pairs(before) do assert(math.abs((now[k] or 0)-before[k])<.05,'no pop') end;for k in pairs(now) do assert(math.abs((before[k] or 0)-now[k])<.05,'no pop') end end
        before=now
    end
    -- Small, hidden and thin things cast none, large grass does; the foot of a leaning tree is where it stands.
    assert(#render.shade({items={thing('tree-oak',10,{scale=.25}),thing('lamp',11)}},1000)==0 and #render.shade({items={thing('grass-tall',10,{scale=3})}},1000)==1)
    local gone=thing('tree-oak',10);gone.hidden=true;assert(#render.shade({items={gone}},1000)==0)
    local item={asset='tree-oak',position={10,2},angle=.5,placement='behind'};local lean=render.shade({items={{asset='tree-oak',placement='behind',on=true,t=L.transform(item,.01)}}},1000)[1]
    near(lean.x,10+.2*3);near(lean.y,2)
end
print('PASS decorations')
