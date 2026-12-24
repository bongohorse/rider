-- How a course object looks: a list of flat pictures in local axes (gadget_kinds.lua). The game and the
-- editor draw the same list, so an object in Edit looks like the one that is driven. M.parts is pure.
local kinds=require 'main.game.gadget_kinds'
local M={ARROWS=8}
local get=kinds.get
local WHITE={1,1,1,1}
local ORANGE,GREEN,RED={1,.62,.18,1},{.42,.86,.42,1},{.95,.36,.33,1}
local function shade(c,a) return {c[1],c[2],c[3],a} end
-- image, centre u/v, width, height in metres; turn in radians on top of the object's angle; z is the
-- drawing depth (the buggy is at 0 to 1, the ground mesh behind -2). flow/span: an arrow that travels.
local function part(image,u,v,w,h,z,o) local p=o or {};p.image,p.u,p.v,p.w,p.h,p.z=image,u,v,w,h,z;p.turn,p.tint=p.turn or 0,p.tint or WHITE;return p end
local function arrows(list,length,v,size,step,flow,tint,z)
    local n=math.max(1,math.min(M.ARROWS,math.floor(length/step)))
    for i=1,n do list[#list+1]=part('chevron',(i-.5)/n*length-length/2,v,size*.8,size,z,{turn=flow<0 and math.pi or 0,tint=tint,flow=flow,span=length}) end
end
function M.parts(o)
    local k=o.kind and kinds.is(o.kind) and o.kind or o.type;local list={}
    -- Crate, plate and gate (O1) are drawn here too, a gate at its first position.
    if k=='crate' then return {part('box-wood',0,0,1.2,1.2,.2)}
    elseif k=='plate' then return {part('plate',0,0,o.width or 3,.16,.2)}
    elseif k=='gate' then return {part('gate',0,o.initial_open and o.travel or 0,.6,3,.2)} end
    if k=='ball' then local r=get(o,'radius');list[1]=part('ball-'..get(o,'material'),0,0,2*r,2*r,.2)
    elseif k=='barrel' or k=='boulder' then local r=get(o,'radius');list[1]=part(k,0,0,2*r,2*r,.2)
    elseif k=='box' then
        local w,h=get(o,'width'),get(o,'height')
        local long=w>=2*h or h>=2*w
        if long and h>w then list[1]=part('beam-'..get(o,'material'),0,0,h,w,.2,{turn=math.pi/2})
        else list[1]=part((long and 'beam-' or 'box-')..get(o,'material'),0,0,w,h,.2) end
    elseif k=='turbo' then
        local w,h=get(o,'length'),get(o,'height')
        list[1]=part('zone',0,0,w,h,-.6,{tint=shade(ORANGE,.8),slice=true})
        arrows(list,w,0,math.min(1.3,h*.5),1.3,3+get(o,'push')*.12,shade(ORANGE,.95),-.55)
    elseif k=='motor' then
        local w,h,mode=get(o,'length'),get(o,'height'),get(o,'mode')
        local size=math.min(1.4,h*.6,w*.8)
        list[1]=part('zone',0,0,w,h,-.6,{tint=shade(mode=='on' and GREEN or RED,.75),slice=true})
        list[2]=part(mode=='on' and 'motor-on' or 'motor-off',0,0,size,size,-.55)
    elseif k=='spring' then
        local w=get(o,'width')
        -- The coil waits below the ground and shows while the pad flies out.
        list[1]=part('spring-coil',0,-.33,w*.86,.5,-2.95,{coil=true})
        list[2]=part('spring-pad',0,-.03,w,.18,.15,{pad=true})
    elseif k=='conveyor' then
        local w,speed=get(o,'length'),get(o,'speed')
        local n=math.ceil(w/2.6)
        for i=1,n do list[i]=part('belt',(i-.5)/n*w-w/2,-.125,w/n,.35,.15) end
        if speed~=0 then arrows(list,w,.34,.36,1.1,speed,shade(speed<0 and RED or GREEN,.95),.16) end
    elseif k=='seesaw' then
        list[1]=part('plank',0,0,get(o,'length'),kinds.PLANK,.2)
        -- The foot is as tall as the plank needs above level ground.
        local h=math.max(.45,kinds.lift(o));list[2]=part('pivot',0,.08-h/2,math.min(1.2,h),h+.04,.12,{fixed=true})
    end
    return list
end
-- Where a part is at time t (seconds): u, v, width, height, alpha. out: how far a spring's pad is out, 0 to 1.
function M.at(p,t,out)
    local u,v,h,a=p.u,p.v,p.h,p.tint[4]
    if p.flow then
        u=(p.u+t*p.flow+p.span/2)%p.span-p.span/2
        a=a*math.min(1,(p.span/2-math.abs(u))/.5)
    elseif out and out>0 then
        if p.pad then v=v+.45*out elseif p.coil then h=h+.45*out;v=v+.225*out end
    end
    return u,v,p.w,h,a
end
-- Everything below creates engine objects. Every part is its own sprite object of the calling owner.
local function place(id,p,o,t,out)
    local k=sys.get_config_number('physics.scale',.01)
    local frame=p.fixed and {kind=o.kind or o.type,position=o.position,angle=0} or o
    local u,v,w,h,a=M.at(p,t,out)
    local x,y=kinds.to_world(frame,u,v)
    local _,_,angle=kinds.axes(frame)
    go.set_position(vmath.vector3(x/k,y/k,p.z),id);go.set_rotation(vmath.quat_rotation_z(angle+p.turn),id)
    return w/k,h/k,a
end
local function dress(url,p,w,h,a)
    go.set(url,'size',vmath.vector3(w,h,0));go.set(url,'tint',vmath.vector4(p.tint[1],p.tint[2],p.tint[3],a))
end
-- The picture on a sprite that belongs to a body: it moves with the body.
function M.wear(url,p)
    local k=sys.get_config_number('physics.scale',.01)
    sprite.play_flipbook(url,hash(p.image));dress(url,p,p.w/k,p.h/k,p.tint[4])
end
-- Creates the pictures from index first on; returns {ids,parts}.
function M.create(o,first)
    local look={ids={},parts={},out=0}
    for i,p in ipairs(M.parts(o)) do if i>=(first or 1) then
        local id=factory.create('#gadget_look');look.ids[#look.ids+1]=id;look.parts[#look.parts+1]=p
        local url=msg.url(nil,id,'sprite')
        sprite.play_flipbook(url,hash(p.image))
        if p.slice then go.set(url,'slice',vmath.vector4(24,24,24,24)) end
        dress(url,p,place(id,p,o,0))
    end end
    return look
end
function M.place(look,o) for i,id in ipairs(look.ids) do dress(msg.url(nil,id,'sprite'),look.parts[i],place(id,look.parts[i],o,look.time or 0,look.out)) end end
-- Moves travelling arrows and a spring that is out; everything else stays untouched.
function M.animate(look,o,dt)
    look.time=(look.time or 0)+dt
    local was=look.out;look.out=math.max(0,look.out-dt*3)
    for i,p in ipairs(look.parts) do
        if p.flow or (p.pad or p.coil) and was>0 then dress(msg.url(nil,look.ids[i],'sprite'),p,place(look.ids[i],p,o,look.time,look.out)) end
    end
end
function M.remove(look) for _,id in ipairs(look.ids) do go.delete(id) end;look.ids,look.parts={},{} end
return M
