-- #698: which tops and sides of a course object show behind its picture, and in what order.
local depth=require 'main.game.gadget_depth'
local kinds=require 'main.game.gadget_kinds'
local LOOK={version=2,mode='perspective',width=.6,perspective=6,angle=45,side=64,shading=1.15,vehicle_position=.5}
local function near(a,b,why) assert(math.abs(a-b)<1e-9,(why or '')..': '..a..' is not '..b) end
local function box(x,y,set) local o={type='box',position={x,y},width=2,height=1};for k,v in pairs(set or {}) do o[k]=v end;return depth.shapes(o)[1] end
-- The faces by the side they look to: top, right, bottom, left.
local function sides(e,camera)
    local found={}
    for _,f in ipairs(depth.faces({},e,e.x,e.y,e.angle,camera,LOOK)) do
        local mx,my=(f[1]+f[3])/2-e.x,(f[2]+f[4])/2-e.y
        found[math.abs(mx)/2>math.abs(my) and (mx>0 and 'right' or 'left') or my>0 and 'top' or 'bottom']=f
    end
    return found
end
-- 1. The camera decides which side shows: from the left the left one, from the right the right one, never both.
local f=sides(box(20,0),{0,3});assert(f.top and f.left and not f.right and not f.bottom,'right of the camera')
f=sides(box(-20,0),{0,3});assert(f.top and f.right and not f.left and not f.bottom,'left of the camera')
f=sides(box(0,20),{0,3});assert(f.bottom and not f.top,'high above the camera its bottom shows')
-- 2. The front edge is the edge of the body, the back edge its place in the depth of the road; light from above.
local projection=require 'main.terrain_perspective.projection'
f=sides(box(20,0),{0,3}).top;near(f[2],.5);near(f[4],.5);near(math.abs(f[1]-f[3]),2,'width');assert(f[6]>f[4] and f[8]>f[2],'depth runs up')
local bx,by=projection.project(f[3],f[4],depth.DEEP,{0,3},LOOK);near(f[5],bx);near(f[6],by)
assert(depth.light(0,1)>depth.light(-1,0) and depth.light(-1,0)>depth.light(1,0) and depth.light(1,0)>depth.light(0,-1),'light from the upper left')
-- 3. Turned by a quarter the faces change roles; a full turn changes nothing.
local a,b=box(5,2,{width=1,height=1}),box(5,2,{width=1,height=1,angle=math.pi/2})
local p,q=depth.faces({},a,5,2,0,{0,3},LOOK),depth.faces({},b,5,2,math.pi/2,{0,3},LOOK);assert(#p==2 and #q==2)
local r=depth.faces({},a,5,2,2*math.pi,{0,3},LOOK);for i,v in ipairs(p) do for j,x in ipairs(v) do near(r[i][j],x,'full turn') end end
-- 4. A barrel shows one closed strip of its round side.
local e=depth.shapes{type='barrel',position={3,0}}[1];local round=depth.faces({},e,3,0,.3,{0,3},LOOK)
assert(#round>=depth.STEPS/2-2 and #round<=depth.STEPS/2+2,'half of it shows: '..#round)
local ends=0;for _,x in ipairs(round) do local joined=false;for _,y in ipairs(round) do if x~=y and math.abs(x[3]-y[1])<1e-9 and math.abs(x[4]-y[2])<1e-9 then joined=true end end;if not joined then ends=ends+1 end end
assert(ends==1,'one strip, not '..ends)
-- 5. Every kind: a body with flat sides or a barrel has depth, balls, stones and zones stay pictures.
local has={box=1,barrel=1,conveyor=1,seesaw=1}
for kind in pairs(kinds.KINDS) do
    local o=kinds.defaults(kind);o.type,o.position=kind,{1,2};local list=depth.shapes(o)
    assert(#list==(kind=='bridge' and #kinds.pieces(o) or has[kind] or 0),kind..': '..#list)
    for _,s in ipairs(list) do assert(depth.ROW[s.row],kind..' has no picture');assert(s.reach>0) end
end
assert(depth.shapes{type='gate',position={0,2},travel=3,initial_open=true}[1].y==5,'an open gate stands above')
-- 6. What stands on top is drawn after what carries it.
local low,high=box(0,0),box(.4,1);local order=depth.order{high,low};assert(order[1]==low and order[2]==high)
print('PASS depth of course objects: which sides show, their place, light and order')
