-- Resizing and turning course objects with the mouse (editor_object_handles.lua).
local H=require 'main.editor.editor_object_handles'
local M=require 'main.editor.editor_mechanisms'
local kinds=require 'main.game.gadget_kinds'
local function near(a,b,why) assert(math.abs(a-b)<1e-6,(why or '')..': '..tostring(a)..' ~= '..tostring(b)) end
local FREE={}
local function drag(o,name,to,steps)
    local v=H.values(o);local at;for _,h in ipairs(H.list(o)) do if h.name==name then at=h.p end end;assert(at,name)
    return H.assign(o,H.drag(o.type,name,v,{to[1]-at[1],to[2]-at[2]},steps or FREE))
end
-- Every object of the library has handles, and a drag of nothing changes nothing.
for _,t in ipairs(kinds.TILES) do
    local o=M.new_gadget(t,'o1',{10,0});assert(#H.list(o)>0,t.id)
    for _,h in ipairs(H.list(o)) do
        local v=H.values(o);local n=H.drag(o.type,h.name,v,{0,0},FREE)
        for k,x in pairs(n) do if type(x)=='number' then near(x,v[k] or kinds.get(o,k),t.id..' '..h.name..' '..k) end end
    end
end
for _,k in ipairs({'crate','plate','gate'}) do assert(#H.list(M.defaults(k,'o1',{0,0}))==1,k) end
-- A box grows from its opposite corner, also when it is turned.
local b=M.new_gadget({kind='box'},'o1',{10,0});drag(b,'corner',{12.4,3});near(b.width,3);near(b.height,3);near(b.position[1]-b.width/2,9.4);near(b.position[2]-b.height/2,0)
b=M.new_gadget({kind='box',set={width=2,height=1}},'o1',{0,0});b.angle=math.pi/2;b.position={0,0}
local c0={kinds.to_world(b,-1,-.5)};local tip={kinds.to_world(b,3,.5)};drag(b,'corner',tip);near(b.width,4);local c1={kinds.to_world(b,-2,-.5)};near(c0[1],c1[1]);near(c0[2],c1[2])
-- Limits and the grid.
drag(b,'corner',{100,100});assert(b.width<=8 and b.height<=8)
b=M.new_gadget({kind='box'},'o1',{0,0});drag(b,'corner',{.87,1.13},{length=.5});near(b.width,1.5);near(b.height,1.1)
-- A ball stays on the ground while it grows; the turn handle turns in steps.
local ball=M.new_gadget({kind='ball'},'o1',{0,0});drag(ball,'top',{0,2});near(ball.radius,1);near(ball.position[2],1)
b=M.new_gadget({kind='box'},'o1',{0,0});drag(b,'turn',{b.position[1]+5,b.position[2]+.1},{angle=15});near(b.angle,-math.pi/2)
drag(b,'turn',{b.position[1]+.2,b.position[2]-4},{angle=15});assert(math.abs(math.abs(b.angle)-math.pi)<1e-6 and math.abs(b.angle)<=kinds.MAX_ANGLE)
-- A conveyor's right end sets length and slope, the left end stays.
local belt=M.new_gadget({kind='conveyor'},'o1',{0,0});drag(belt,'slope',{5,8});near(belt.angle,math.pi/4);near(belt.length,8*math.sqrt(2));near(belt.position[1]-belt.length/2*math.cos(belt.angle),-3)
-- A seesaw keeps its low end on the ground.
local s=M.new_gadget({kind='seesaw'},'o1',{0,0});local before=s.position[2]-kinds.lift(s);drag(s,'both',{5,s.position[2]+1});near(s.position[2]-kinds.lift(s),before);assert(s.length>10)
local p=M.defaults('plate','o1',{0,0});drag(p,'both',{2.5,0});near(p.width,5);assert(p.actors[1]=='vehicle')
local g=M.defaults('gate','o1',{0,0});drag(g,'lift',{0,20});near(g.travel,6)
assert(H.describe('box',{x=0,y=0,width=2,height=1},{x=0,y=0,width=1,height=1})=='width 2.00 m')
print('PASS object handles: corner, top, end, slope, turn, limits, grid')
