-- How a course object looks: a list of flat pictures in local axes (gadget_kinds.lua). The game and the
-- editor draw the same list, so an object in Edit looks like the one that is driven. M.parts is pure.
local kinds=require 'main.game.gadget_kinds'
local spans=require 'main.game.gadget_spans'
local M={ARROWS=8,SHARDS=8,FALL=1.3}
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
        -- What can break shows cracks.
        local image=(get(o,'breaks')~='never' and 'weak-' or '')..(long and 'beam-' or 'box-')..get(o,'material')
        if long and h>w then list[1]=part(image,0,0,h,w,.2,{turn=math.pi/2}) else list[1]=part(image,0,0,w,h,.2) end
    elseif k=='bridge' then
        -- One picture per plank with its piece of the hand rope; all of it behind the buggy.
        for i,p in ipairs(kinds.pieces(o)) do list[i]=part(get(o,'breaks')~='never' and 'weak-bridge' or 'bridge',p.x-o.position[1],p.y-o.position[2],2*p.half+.02,2.2,-.5,{turn=p.angle}) end
        list[#list+1]=part('post',0,.35,.3,1.5,-.45)
        list[#list+1]=part('post',get(o,'length'),get(o,'rise')+.35,.3,1.5,-.45)
    elseif k=='pendulum' then
        local ball=get(o,'carries')=='ball'
        local l,r=get(o,'length'),get(o,'radius');local free=ball and math.max(.1,l-r*.9) or l;local n=math.max(1,math.ceil(free/.6))
        list[1]=ball and part('ball-'..get(o,'material'),0,-l,2*r,2*r,.2) or part('hook',0,-l,.3,.3,.2)
        for i=1,n do list[#list+1]=part('chain',0,-(i-.5)/n*free,.26,free/n+.02,.1) end
        list[#list+1]=part('hook',0,.05,.5,.5,.12,{fixed=true})
    elseif k=='chain' then
        -- Its links from end to end, then a bolt at each end: the things it holds are behind both.
        local dx,dy,l=get(o,'length'),get(o,'rise'),kinds.rope(o);local n=spans.links(l);local pts=spans.hang(dx,dy,l,n)
        for i=1,n do local a,b=pts[i],pts[i+1];list[i]=part('chain',(a[1]+b[1])/2,(a[2]+b[2])/2,.26,l/n+.03,.3,{turn=math.atan2(b[2]-a[2],b[1]-a[1])-math.pi/2}) end
        list[n+1]=part('hook',0,0,.38,.38,.32);list[n+2]=part('hook',dx,dy,.38,.38,.32)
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
-- Sprites of a body or a look on or off.
function M.show(ids,on) for _,id in ipairs(ids) do msg.post(msg.url(nil,id,'sprite'),on and 'enable' or 'disable') end end
-- A plank under weight turns red before it breaks.
function M.strain(id,k) go.set(msg.url(nil,id,'sprite'),'tint',vmath.vector4(1,1-.45*k,1-.6*k,1)) end
-- The pieces of something that broke: pictures only, thrown apart from where the body was (at: metres and m/s).
function M.shatter(o,piece,at)
    local k=sys.get_config_number('physics.scale',.01)
    local w,h=piece.half and piece.half*2 or get(o,'width'),piece.half and kinds.PLANK or get(o,'height')
    local seed=math.floor(math.abs(at.x*733+at.y*271))%9973+1
    local function random() seed=(seed*1103+7919)%99991;return seed/99991 end
    local look={ids={},parts={},bits={},time=0};local c,s=math.cos(at.angle),math.sin(at.angle)
    for i=1,M.SHARDS do
        local u,v=((i-.5)/M.SHARDS-.5)*w,(random()-.5)*h
        if h>w then u,v=(random()-.5)*w,((i-.5)/M.SHARDS-.5)*h end
        local size=math.max(.18,math.min(.7,math.sqrt(w*h/M.SHARDS)*1.5))*(.7+.6*random())
        local bit={x=at.x+u*c-v*s,y=at.y+u*s+v*c,vx=at.vx*.6+u*c*2+(random()-.5)*2,vy=at.vy*.4+1.5+random()*2.5,angle=random()*6.3,spin=(random()-.5)*12}
        local id=factory.create('#gadget_look',vmath.vector3(bit.x/k,bit.y/k,.4),vmath.quat_rotation_z(bit.angle));local url=msg.url(nil,id,'sprite')
        sprite.play_flipbook(url,hash('shard-'..(o.kind=='bridge' and 'wood' or get(o,'material'))));go.set(url,'size',vmath.vector3(size/k,size/k,0))
        look.ids[i]=id;look.bits[i]=bit
    end
    return look
end
-- Lets the pieces fall and fade; false once they are gone.
function M.fall(look,dt)
    local k=sys.get_config_number('physics.scale',.01);look.time=look.time+dt
    if look.time>=M.FALL then return false end
    local alpha=math.min(1,(M.FALL-look.time)/.5)
    for i,b in ipairs(look.bits) do
        b.vy=b.vy-9.81*dt;b.x,b.y,b.angle=b.x+b.vx*dt,b.y+b.vy*dt,b.angle+b.spin*dt
        go.set_position(vmath.vector3(b.x/k,b.y/k,.4),look.ids[i]);go.set_rotation(vmath.quat_rotation_z(b.angle),look.ids[i])
        go.set(msg.url(nil,look.ids[i],'sprite'),'tint',vmath.vector4(1,1,1,alpha))
    end
    return true
end
function M.place(look,o) for i,id in ipairs(look.ids) do dress(msg.url(nil,id,'sprite'),look.parts[i],place(id,look.parts[i],o,look.time or 0,look.out)) end end
-- Lays the links of a chain along the points (metres in the world); its last two pictures are the bolts at its ends.
function M.lay(look,pts)
    local k=sys.get_config_number('physics.scale',.01);local n=#pts-1
    for i=1,n do
        local a,b=pts[i],pts[i+1];local id=look.ids[i]
        go.set_position(vmath.vector3((a[1]+b[1])/2/k,(a[2]+b[2])/2/k,look.parts[i].z),id);go.set_rotation(vmath.quat_rotation_z(math.atan2(b[2]-a[2],b[1]-a[1])-math.pi/2),id)
    end
    for i,p in ipairs({pts[1],pts[n+1]}) do go.set_position(vmath.vector3(p[1]/k,p[2]/k,look.parts[n+i].z),look.ids[n+i]) end
end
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
