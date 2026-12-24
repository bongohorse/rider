-- #698: which tops and sides of a course object show behind its picture, and in what order.
local depth=require 'main.game.gadget_depth'
local kinds=require 'main.game.gadget_kinds'
local projection=require 'main.terrain_perspective.projection'
local LOOK=projection.DEFAULT_V2
local function near(a,b,why) assert(math.abs(a-b)<1e-9,(why or '')..': '..a..' is not '..b) end
local function thing(o) return depth.shapes(o)[1] end
local function box(x,y,set) local o={type='box',position={x,y},width=2,height=1};for k,v in pairs(set or {}) do o[k]=v end;return thing(o) end
local function turned(e,angle) e.angle=angle;return e end
local function faces(e,camera) return depth.faces({},e,camera,LOOK) end
-- The faces by the side they look to: top, right, bottom, left.
local function sides(e,camera)
    local found,list={},faces(e,camera)
    for i=1,list.n do
        local f=list[i];local mx,my=(f[1]+f[3])/2-e.x,(f[2]+f[4])/2-e.y
        found[math.abs(mx)/2>math.abs(my) and (mx>0 and 'right' or 'left') or my>0 and 'top' or 'bottom']=f
    end
    return found
end
-- 1. The camera decides which side shows: from the left the left one, from the right the right one, never both.
local CAMERA={0,3}
local f=sides(box(20,0),CAMERA);assert(f.top and f.left and not f.right and not f.bottom,'right of the camera')
f=sides(box(-20,0),CAMERA);assert(f.top and f.right and not f.left and not f.bottom,'left of the camera')
f=sides(box(0,20),CAMERA);assert(f.bottom and not f.top,'high above the camera its bottom shows')
-- 2. The front edge is the edge of the body, the back edge its place in the depth of the road; light from above.
f=sides(box(20,0),CAMERA).top;near(f[2],.5);near(f[4],.5);near(math.abs(f[1]-f[3]),2,'width');assert(f[6]>f[4] and f[8]>f[2],'depth runs up')
local bx,by=projection.project(f[3],f[4],depth.DEEP,CAMERA,LOOK);near(f[5],bx);near(f[6],by)
assert(depth.light(0,1)>depth.light(-1,0) and depth.light(-1,0)>depth.light(1,0) and depth.light(1,0)>depth.light(0,-1),'light from the upper left')
-- All depths run to one point; without perspective they are parallel.
local vx,vy,goes=depth.vanishing(CAMERA,LOOK)
for _,p in ipairs({{20,0},{-7,2},{3,11}}) do
    local x,y=projection.project(p[1],p[2],depth.DEEP,CAMERA,LOOK);assert(math.abs((x-p[1])*(vy-p[2])-(y-p[2])*(vx-p[1]))<1e-9,'one point');near(x,p[1]+(vx-p[1])*goes);near(y,p[2]+(vy-p[2])*goes)
end
local px=depth.vanishing(CAMERA,{version=1,mode='fixed',perspective=1,angle=30});assert(px>1e4)
-- 3. Turned by a quarter the faces change roles; a full turn changes nothing. Tables are used again.
local a,b=box(5,2,{width=1,height=1}),turned(box(5,2,{width=1,height=1}),math.pi/2)
local p,q=faces(a,CAMERA),faces(b,CAMERA);assert(p.n==2 and q.n==2)
local r=faces(turned(box(5,2,{width=1,height=1}),2*math.pi),CAMERA);for i=1,p.n do for j,x in ipairs(p[i]) do near(r[i][j],x,'full turn') end end
local first=r[1];r.n=0;depth.faces(r,a,CAMERA,LOOK);assert(r[1]==first and r.n==2)
-- 4. A barrel shows one closed strip of its round side.
local e=turned(thing{type='barrel',position={3,0}},.3);local round=faces(e,CAMERA)
assert(round.n>=depth.STEPS/2-2 and round.n<=depth.STEPS/2+2,'half of it shows: '..round.n)
local ends=0;for _,x in ipairs(round) do local joined=false;for _,y in ipairs(round) do if x~=y and math.abs(x[3]-y[1])<1e-9 and math.abs(x[4]-y[2])<1e-9 then joined=true end end;if not joined then ends=ends+1 end end
assert(ends==1,'one strip, not '..ends)
-- 5. Every kind: a body with flat sides or a barrel has depth, balls, stones and zones stay pictures.
local has={box=1,barrel=1,conveyor=1,seesaw=1}
for kind in pairs(kinds.KINDS) do
    local o=kinds.defaults(kind);o.type,o.position=kind,{1,2};local list=depth.shapes(o)
    assert(#list==(kind=='bridge' and #kinds.pieces(o) or has[kind] or 0),kind..': '..#list)
    for _,s in ipairs(list) do assert(depth.ROW[s.row],kind..' has no picture');assert(s.size>0) end
end
assert(thing{type='gate',position={0,2},travel=3,initial_open=true}.y==5,'an open gate stands above')
-- A conveyor lies in the road and shows its top only; the planks of a bridge show no ends between them.
f=faces(thing{type='conveyor',position={20,0},length=8},CAMERA);assert(f.n==3);for i=1,3 do assert(math.min(f[i][2],f[i][4])>=0,'nothing of the belt below the road') end
for _,e in ipairs(depth.shapes{type='bridge',position={10,0},length=8}) do assert(faces(e,CAMERA).n==1,'a plank shows its top') end
-- 6. Order. What a look into the picture meets first is drawn last; looked up place by place, not by the rule itself.
local function inside(e,x,y)
    local dx,dy=x-e.x,y-e.y;if e.radius then return dx*dx+dy*dy<e.radius^2 end
    local c,s=math.cos(e.angle),math.sin(e.angle);local u,v=dx*c+dy*s,dy*c-dx*s
    for i,p in ipairs(e.corners) do local q=e.corners[i%#e.corners+1];if (q[1]-p[1])*(v-p[2])-(q[2]-p[2])*(u-p[1])<0 then return false end end
    return true
end
local function wrong(things,camera)
    local vx,vy,k=depth.vanishing(camera,LOOK);local place={};for i,e in ipairs(depth.order(things,vx,vy,k)) do place[e]=i end
    local x0,y0,x1,y1=math.huge,math.huge,-math.huge,-math.huge;for _,e in ipairs(things) do x0,y0,x1,y1=math.min(x0,e.x-e.size),math.min(y0,e.y-e.size),math.max(x1,e.x+e.size+1),math.max(y1,e.y+e.size+1) end
    local bad,step,a=0,.08,LOOK.perspective/projection.FOCAL
    for x=x0,x1,step do for y=y0,y1,step do
        local met,seen=nil,{}
        -- The place at depth z that appears at x, y: projection.project turned around.
        for z=.005,depth.DEEP,.02 do
            local w=1+a*z;local u,v=camera[1]+(x-camera[1])*w-z*.18,camera[2]+(y-camera[2])*w-z*math.tan(math.rad(LOOK.angle))
            for _,e in ipairs(things) do if not seen[e] and inside(e,u,v) then seen[e]=true;met=met or e end end
        end
        local top;for e in pairs(seen) do if not top or place[e]>place[top] then top=e end end
        if top~=met then bad=bad+1 end
    end end
    return bad*step*step
end
local function crate(x,y) return thing{type='crate',position={x,y}} end
for _,s in ipairs({
    {'two crates in driving direction',{crate(9,.6),crate(10.3,.6)}},{'three, behind the buggy',{crate(-9,.6),crate(-7.7,.6),crate(-8.4,1.8)}},
    {'a crate low on a slope',{turned(box(12,2,{width=10,height=.4}),math.rad(25)),turned(crate(8.762,1.373),math.rad(25))}},
    {'a crate at the left end of a long platform',{box(16,0,{width=14,height=.4}),crate(9.8,.8)}},
    {'a barrel between crates',{crate(6,.6),thing{type='barrel',position={7.1,.5}},crate(8.2,.6)}},
    {'above the camera',{crate(4,12),crate(5.25,12),crate(4.6,13.25)}}}) do
    assert(wrong(s[2],CAMERA)<.02,s[1]..': '..wrong(s[2],CAMERA)..' m2 in the wrong order')
end
-- Piles of tilted things: whatever does not meet in the picture must not get in the way of what does.
local seed=0;local function random() seed=(seed*1103+7919)%99991;return seed/99991 end
local function meet(a,b)
    if (a.x-b.x)^2+(a.y-b.y)^2>=(a.size+b.size)^2 then return false end
    for i=-1,1,.025 do for j=-1,1,.025 do local x,y=a.x+i*a.size,a.y+j*a.size;if inside(a,x,y) and inside(b,x,y) then return true end end end
    return false
end
for _,start in ipairs({86196,39893,30528}) do
    seed=start;local pile={}
    for _=1,60 do
        local e=random()<.3 and thing{type='barrel',position={3+random()*7,random()*5}} or turned(box(3+random()*7,random()*5,{width=.6+random()*2.4,height=.3+random()}),(random()-.5)*3)
        local free=#pile<15;for _,o in ipairs(pile) do free=free and not meet(e,o) end;if free then pile[#pile+1]=e end
    end
    local bad=wrong(pile,CAMERA);assert(bad<.03,'pile '..start..': '..bad..' m2 in the wrong order')
end
-- Neighbours that hide each other in a ring still give every thing once.
local ring={};for i=0,5 do ring[#ring+1]=turned(box(1.2+3*math.cos(i*math.pi/3),6.7+3*math.sin(i*math.pi/3),{width=3.6,height=.5}),i*math.pi/3+1.2) end
assert(#depth.order(ring,vx,vy,goes)==6)
-- 7. In the editor: a setting that changes the picture or the shape in place is drawn at once, and the number the
-- browser checks read is 0 when the engine has no room for the mesh.
local store,shown,full
hash=tostring;vmath={vector3=function() return {} end};msg={url=function() return 'url' end};go={set=function() end,delete=function() end}
sys={get_config_number=function(_,d) return d end,get_engine_info=function() return {is_debug=true} end}
html5={run=function(t) shown=tonumber(t:match('=(%d+)$')) end}
buffer={create=function() return {position={},color={},texcoord0={}} end,get_stream=function(b,name) return b[name] end,set_metadata=function() end}
resource={create_buffer=function(path,t) store=t.buffer;return path end,set_buffer=function(_,b) store=b end,get_buffer=function() return store end,release=function() end}
factory={create=function() if full then error('no room') end;return 'mesh' end}
local road,view={perspective=true,current_params=LOOK,look_camera=CAMERA},{-50,-50,50,50}
local function edit(self,o) depth.edit(self,{a={depth=depth.shapes(o)}},road,view) end
local owner={session_generation=1}
edit(owner,{type='box',position={5,0},width=2,height=1,material='wood'});assert(shown==2)
local wood,x=store.texcoord0[2],store.position[1]
edit(owner,{type='box',position={5,0},width=2,height=1,material='metal'});assert(store.texcoord0[2]~=wood,'the sides keep the old material')
edit(owner,{type='box',position={5,0},width=1,height=2,material='metal'});assert(store.position[1]~=x,'the sides keep the old shape')
full=true;edit({session_generation=2},{type='box',position={5,0}});assert(shown==0,'no mesh, no faces')
print('PASS depth of course objects: which sides show, their place, light and order')
