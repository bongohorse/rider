-- Drag handles of course objects, crates, plates and gates: pull an end or a corner to resize, the round
-- handle above to turn. Pure: metres and radians. A drag works on a flat copy of the position and the
-- settings (M.values), so the editor can compare, preview and commit it in one Undo step.
local kinds=require 'main.game.gadget_kinds'
local spans=require 'main.game.gadget_spans'
local M={TURN=.8}
local MAX_ANGLE=kinds.MAX_ANGLE
-- Handles per type. corner: width and height, the opposite corner stays. top: a radius, the lowest point
-- stays. end: length, the other end stays; slope: that end also sets the angle. both: length around the
-- middle. turn: the angle. lift: a gate's travel. left, right: the ends of a bridge or a chain, sag: its slack.
-- weight: where a hanging weight starts, girth: its radius.
local HANDLES={
    ball={'top'},barrel={'top'},boulder={'top','turn'},box={'corner','turn'},turbo={'corner','turn'},motor={'corner'},
    spring={'end','turn'},conveyor={'slope'},seesaw={'both'},crate={'turn'},plate={'both'},gate={'lift'},
    bridge={'left','right','sag'},pendulum={'weight','girth'},
    chain={'left','right','sag'},effect={'both','turn'},
}
-- A drag of these goes to the snapped point: road ends attract the ends of a bridge.
M.SNAPS={left=true,right=true}
local LABELS={corner='size',top='size',['end']='width',slope='length and slope',both='length',turn='turn',lift='lift height',left='left end',right='right end',sag='slack',weight='chain length and start',girth='size'}
-- Limits of the O1 settings, which have no table of kinds.
local O1={plate={width={1,8,3}},gate={travel={3.5,6,4.5}},crate={angle={-MAX_ANGLE,MAX_ANGLE,0}}}
local function copy(t) local r={};for k,v in pairs(t) do r[k]=v end;return r end
local function limits(type,key)
    if O1[type] then return unpack(O1[type][key]) end
    local f=kinds.field(type,key);local k=f.degrees and math.pi/180 or 1
    return f.min*k,f.max*k,kinds.default(f)
end
local function clamp(type,key,v)
    local lo,hi=limits(type,key)
    if key=='angle' then lo,hi=math.max(lo,-MAX_ANGLE),math.min(hi,MAX_ANGLE) end
    return math.max(lo,math.min(hi,v))
end
local function get(type,v,key) if v[key]~=nil then return v[key] end;return (select(3,limits(type,key))) end
local function span(type) return (type=='turbo' or type=='motor' or type=='conveyor' or type=='seesaw') and 'length' or 'width' end
-- Position and settings as one flat table; lists (a plate's actors) stay with the object.
function M.values(o)
    local v={x=o.position[1],y=o.position[2]}
    for k,x in pairs(o) do if type(x)~='table' and k~='id' and k~='type' and k~='name' and k~='hidden' and k~='locked' then v[k]=x end end
    return v
end
function M.assign(o,v)
    o.position={v.x,v.y}
    for k,x in pairs(v) do if k~='x' and k~='y' then o[k]=x end end
    return o
end
local function object(type,v) local o=copy(v);o.type=type;o.position={v.x,v.y};return o end
local function angle(type,v)
    if type=='crate' or kinds.is(type) and kinds.field(type,'angle') then return get(type,v,'angle') end
    return 0
end
local function world(type,v,a,u,w) local c,s=math.cos(a),math.sin(a);return {v.x+u*c-w*s,v.y+u*s+w*c} end
-- Half height above the middle, for the turn handle.
local function top(type,v)
    if type=='crate' then return .6 end
    if type=='spring' then return 0 end
    if type=='effect' then return kinds.EDGE end
    return type=='boulder' and get(type,v,'radius') or get(type,v,'height')/2
end
-- A flat curve that hangs by a part d of its chord is about 8/3 d^2 longer; slack is in percent.
local SAG=800/3
local function chord(type,v) return math.sqrt(get(type,v,'length')^2+get(type,v,'rise')^2) end
-- How deep the middle hangs, and the slack in percent for a depth. A chain has no roadway: the exact length counts.
local function sag(type,v)
    if type=='chain' then return spans.depth(get(type,v,'length'),get(type,v,'rise'),kinds.rope(object(type,v))) end
    return chord(type,v)*math.sqrt(get(type,v,'slack')/SAG)
end
local function slack(type,v,depth)
    local way=math.max(1e-6,chord(type,v))
    if type=='chain' then return 100*(spans.length(get(type,v,'length'),get(type,v,'rise'),depth)/way-1) end
    return SAG*(depth/way)^2
end
local function place(type,v,name)
    local a=angle(type,v)
    if name=='turn' then return world(type,v,a,0,top(type,v)+M.TURN) end
    if name=='top' then return {v.x,v.y+get(type,v,'radius')} end
    if name=='corner' then return world(type,v,a,get(type,v,span(type))/2,get(type,v,'height')/2) end
    if name=='lift' then return {v.x,v.y+1.5+get(type,v,'travel')} end
    if name=='left' then return {v.x,v.y} end
    if name=='right' then return {v.x+get(type,v,'length'),v.y+get(type,v,'rise')} end
    if name=='sag' then return {v.x+get(type,v,'length')/2,v.y+get(type,v,'rise')/2-sag(type,v)} end
    if name=='weight' or name=='girth' then return world(type,v,a,0,-get(type,v,'length')-(name=='girth' and get(type,v,'radius') or 0)) end
    if type=='seesaw' then a=math.max(-get(type,v,'limit'),math.min(get(type,v,'limit'),a)) end
    -- Beside the source, which may be as narrow as a point.
    return world(type,v,a,get(type,v,span(type))/2+(type=='effect' and kinds.EDGE or 0),0)
end
function M.list(o)
    local v,list=M.values(o),{}
    for _,name in ipairs(HANDLES[o.type] or {}) do if name~='girth' or get(o.type,v,'carries')=='ball' then list[#list+1]={name=name,p=place(o.type,v,name),label=LABELS[name],round=name=='turn'} end end
    return list
end
function M.point(type,values,name) return place(type,values,name) end
local function step(v,s) if not s or s<=0 then return v end;return math.floor(v/s+.5)*s end
-- The values after the handle moved by d metres. steps: {length=grid step or nil, angle=degrees or nil}.
function M.drag(type,name,from,d,steps)
    local v=copy(from);local h=place(type,from,name);local p={h[1]+d[1],h[2]+d[2]}
    local grid=steps.length;local turn=steps.angle and math.rad(steps.angle)
    if name=='turn' then
        -- Beyond half a turn the direction continues on the other side.
        local a=math.atan2(p[2]-from.y,p[1]-from.x)-math.pi/2;if a<-math.pi then a=a+2*math.pi end
        v.angle=clamp(type,'angle',step(a,turn))
    elseif name=='top' then
        local r=get(type,from,'radius');local low=from.y-r
        v.radius=clamp(type,'radius',step((p[2]-low)/2,grid and grid/5));v.y=low+v.radius
    elseif name=='right' then
        v.length,v.rise=clamp(type,'length',p[1]-from.x),clamp(type,'rise',p[2]-from.y)
    elseif name=='left' then
        local r=place(type,from,'right')
        v.length,v.rise=clamp(type,'length',r[1]-p[1]),clamp(type,'rise',r[2]-p[2]);v.x,v.y=r[1]-v.length,r[2]-v.rise
    elseif name=='sag' then
        v.slack=clamp(type,'slack',step(slack(type,from,math.max(0,from.y+get(type,from,'rise')/2-p[2])),grid and 1))
    elseif name=='weight' then
        local dx,dy=p[1]-from.x,p[2]-from.y
        v.length=clamp(type,'length',step(math.sqrt(dx*dx+dy*dy),grid and grid/2));v.angle=clamp(type,'angle',step(math.atan2(dx,-dy),turn))
    elseif name=='girth' then
        v.radius=clamp(type,'radius',step(math.sqrt((p[1]-from.x)^2+(p[2]-from.y)^2)-get(type,from,'length'),grid and grid/5))
    elseif name=='lift' then v.travel=clamp(type,'travel',step(p[2]-from.y-1.5,grid and grid/2))
    elseif name=='corner' then
        local key,a=span(type),angle(type,from);local c,s=math.cos(a),math.sin(a)
        local w,t=get(type,from,key),get(type,from,'height')
        local fixed=world(type,from,a,-w/2,-t/2);local dx,dy=p[1]-fixed[1],p[2]-fixed[2]
        v[key]=clamp(type,key,step(dx*c+dy*s,grid and grid/2));v.height=clamp(type,'height',step(-dx*s+dy*c,grid and grid/5))
        v.x,v.y=fixed[1]+(v[key]*c-v.height*s)/2,fixed[2]+(v[key]*s+v.height*c)/2
    elseif name=='both' then
        local key=span(type);local l=p[1]-from.x
        if type=='effect' then local e=angle(type,from);l=l*math.cos(e)+(p[2]-from.y)*math.sin(e)-kinds.EDGE end
        if type=='seesaw' and l>0 then l=math.sqrt(l*l+(p[2]-from.y)^2) end
        v[key]=clamp(type,key,step(2*l,grid))
        if type=='seesaw' then
            -- The foot stays on the ground: a longer plank needs a taller one.
            v.angle=math.max(-get(type,from,'limit'),math.min(get(type,from,'limit'),step(math.atan2(p[2]-from.y,math.max(1e-6,p[1]-from.x)),turn)))
            v.y=from.y-kinds.lift(object(type,from))+kinds.lift(object(type,v))
        end
    else
        local key,a=span(type),angle(type,from);local w=get(type,from,key)
        local fixed=world(type,from,a,-w/2,0);local dx,dy=p[1]-fixed[1],p[2]-fixed[2]
        if name=='slope' then a=clamp(type,'angle',step(math.atan2(dy,math.max(1e-6,dx)),turn));v.angle=a end
        v[key]=clamp(type,key,step(dx*math.cos(a)+dy*math.sin(a),grid and grid/2))
        v.x,v.y=fixed[1]+v[key]/2*math.cos(a),fixed[2]+v[key]/2*math.sin(a)
    end
    return v
end
-- What a drag changed, in words: "width 2.50 m, height 1.20 m".
function M.describe(type,v,from)
    local t={}
    for _,k in ipairs({'length','rise','slack','width','height','radius','travel','angle'}) do if v[k]~=nil and v[k]~=from[k] then
        t[#t+1]=k=='angle' and string.format('angle %.0f deg',math.deg(v[k])) or k=='slack' and string.format('slack %.0f %%',v[k]) or string.format('%s %.2f m',k=='travel' and 'lift' or k,v[k])
    end end
    return table.concat(t,', ')
end
return M
