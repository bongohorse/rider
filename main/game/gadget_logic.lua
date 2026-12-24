-- What zones and pads do to the buggy and to loose bodies, decided once per physics tick. Pure: it reads
-- positions and velocities in metres and answers with velocity changes; gadgets.lua applies them.
-- A group moves as one: the buggy (chassis first, then its wheels) or a single loose body. A part with a
-- radius r, or with half sizes w and h and its angle a, can touch a pad.
local kinds=require 'main.game.gadget_kinds'
local M={REST=.4,REACH=.14,BELT=7,GRAVITY=9.81}
local get=kinds.get
function M.new(list)
    local s={list={},generation=0}
    for _,o in ipairs(list) do if kinds.KINDS[o.kind].group=='zones' then s.list[#s.list+1]=o end end
    M.reset(s);return s
end
function M.reset(s) s.generation=s.generation+1;s.motor=nil;s.motor_off=false;s.boost=false;s.rest={};s.fired={} end
local function inside(o,p) local a,b,c,d=kinds.box(o);local u,v=kinds.to_local(o,p.x,p.y);return u>=a and u<=b and v>=c and v<=d end
-- How far a part reaches down to the pad from its middle.
local function reach(o,p)
    if not p.w then return p.r or 0 end
    local _,_,a=kinds.axes(o);a=p.a-a
    return math.abs(p.w*math.sin(a))+math.abs(p.h*math.cos(a))
end
-- A part resting on the pad, or about to.
local function touches(o,p)
    local r=reach(o,p);if r<=0 then return false end
    local a,b=kinds.box(o);local u,v=kinds.to_local(o,p.x,p.y)
    return u>=a-.1 and u<=b+.1 and v>=0 and v<=r+M.REACH
end
local function touching(o,g) for _,p in ipairs(g.parts) do if touches(o,p) then return true end end;return false end
-- groups: {{key=,vehicle=bool,slides=bool,parts={{x,y,vx,vy,r | w,h,a}}}}; the first part speaks for the
-- group. Sets g.dx and g.dy (m/s) on every group, s.boost while a turbo pushes the buggy. What slides is carried by the friction of the moving belt
-- (gadgets.lua) alone; what rolls would only spin on it, so the belt pushes it here. s.fired holds the springs that launched in this tick.
function M.tick(s,dt,groups)
    s.fired={};s.boost=false
    local off_inside=false
    for _,g in ipairs(groups) do
        local lead=g.parts[1];local vx,vy=lead.vx,lead.vy
        for _,o in ipairs(s.list) do
            local c,sn=kinds.axes(o)
            if o.kind=='turbo' then
                if inside(o,lead) then
                    local add=math.min(get(o,'push')*dt,get(o,'limit')-(vx*c+vy*sn))
                    if add>0 then vx,vy=vx+c*add,vy+sn*add;s.boost=s.boost or g.vehicle==true end
                end
            elseif o.kind=='motor' then
                if g.vehicle and inside(o,lead) then
                    local mode=get(o,'mode')
                    if mode=='inside' then off_inside=true else s.motor=mode end
                end
            elseif o.kind=='conveyor' then
                local speed=get(o,'speed')
                if speed~=0 and not g.slides and touching(o,g) then
                    -- The belt carries, uphill as well: it never brakes something that already moves faster its way.
                    local way=speed<0 and -1 or 1
                    local add=math.min((M.BELT+M.GRAVITY*math.max(0,sn*way))*dt,math.abs(speed)-(vx*c+vy*sn)*way)
                    if add>0 then vx,vy=vx+c*add*way,vy+sn*add*way end
                end
            elseif o.kind=='spring' then
                local key=o.id..'/'..g.key;local rest=(s.rest[key] or 0)-dt
                s.rest[key]=rest>0 and rest or nil
                if rest<=0 and touching(o,g) then
                    -- Whatever the landing speed was, it leaves the pad with the same launch speed.
                    local add=get(o,'power')-(-vx*sn+vy*c)
                    if add>0 then vx,vy=vx-sn*add,vy+c*add;s.rest[key]=M.REST;s.fired[o.id]=true end
                end
            end
        end
        g.dx,g.dy=vx-lead.vx,vy-lead.vy
    end
    s.motor_off=off_inside or s.motor=='off'
end
return M
