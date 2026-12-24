-- Effects of a course (#656): fire, smoke, sparks, snow and what else its settings give. Pictures only.
-- Every particle is where its age puts it, which the graphics card works out (main/gadgets/effect/effect.vp) from one
-- fixed mesh. So an effect costs the game one time value per frame, a changed setting shows at once, and an effect that
-- comes into view has always been running. M.constants and M.reach are pure; everything after them uses the engine.
local kinds=require 'main.game.gadget_kinds'
local motion=require 'main.decorations.motion'
local M={MAX=200,BURST=.12,WAIT=1.2,
    NEAR={4,15}, -- how close the buggy comes before one that waits for it starts: metres beside it and above or below
    -- Drawing depth: behind the road, behind the buggy, in front of it.
    LAYER={road=-3.05,buggy=-.3,front=2.5}}
-- Picture in main/gadgets/effect/shapes.png (tools/art/gadgets.py, SHAPES) and how it stands: 0 turns, 1 upright, 2 along its way;
-- how much it shines.
M.SHAPE={puff={0,0},glow={1,1,.7},dot={2,1},spark={3,2,.5},drop={4,2},star={5,0},leaf={6,0},flake={7,0},bubble={8,1},paper={9,0},flame={10,1},ring={11,1}}
local get=kinds.get
local function rgb(text) local n=tonumber(text:sub(2),16);return {math.floor(n/65536)/255,math.floor(n/256)%256/255,n%256/255,1} end
-- How many are there at once, and how many are born per second: many long-lived ones come slower than asked for.
function M.crowd(o)
    local amount,life=get(o,'amount'),get(o,'life')
    if get(o,'plays')=='pass' then local n=math.min(M.MAX,math.ceil(amount));return n,n/M.BURST end
    local rate=math.min(amount,M.MAX/life);return math.max(1,math.min(M.MAX,math.ceil(rate*life))),rate
end
-- The values of effect.vp in its order; time in seconds is the first number of beat.
function M.constants(o)
    local n,rate=M.crowd(o);local shape=M.SHAPE[get(o,'shape')]
    return {
        beat={0,rate,get(o,'life'),n},
        way={get(o,'angle'),get(o,'spread'),get(o,'speed'),get(o,'width')},
        force={get(o,'fall'),get(o,'drag'),get(o,'wobble'),get(o,'spin')},
        form={get(o,'size'),get(o,'size_end'),get(o,'opacity')/100,shape[1]},
        mode={get(o,'plays')=='pass' and 1 or 0,shape[2],get(o,'colors')=='mixed' and 1 or 0,shape[3] or 0},
        first=rgb(get(o,'color')),middle=rgb(get(o,'color_middle')),last=rgb(get(o,'color_end')),
    }
end
-- How far from its position something of it can show, in metres.
function M.reach(o)
    local life,drag=get(o,'life'),get(o,'drag')
    local travel=drag>.01 and (1-math.exp(-drag*life))/drag or life
    local fall=drag>.01 and (life-travel)/drag or .5*life*life
    return get(o,'width')/2+get(o,'speed')*travel+math.abs(get(o,'fall'))*fall+get(o,'wobble')+math.max(get(o,'size'),get(o,'size_end'))
end
-- How long one burst shows.
function M.length(o) return get(o,'life')+M.BURST end
local function scale() return sys.get_config_number('physics.scale',.01) end
local function place(o) local k=scale();return vmath.vector3(o.position[1]/k,o.position[2]/k,M.LAYER[get(o,'layer')]) end
local function vector(c) return vmath.vector4(c[1],c[2],c[3],c[4]) end
local function drop(e) if e.id then go.delete(e.id);e.id,e.url=nil,nil end end
-- Draws one effect. e: what is kept of it between frames; o: its settings; key: changes with them; time: its age, or nil
-- while it does not play; view: the visible part of the world in metres.
local function show(e,o,key,time,view)
    if e.key~=key then e.key,e.values,e.reach,e.new,e.off=key,M.constants(o),M.reach(o),true,false end
    local x,y,r=o.position[1],o.position[2],e.reach
    if e.off or not time or x+r<view[1] or x-r>view[3] or y+r<view[2] or y-r>view[4] then drop(e);return end
    if not e.id then
        -- A picture only: without room for one more mesh the course plays on without it.
        local k=1/scale();local ok,id=pcall(factory.create,'#gadget_effect',place(o),nil,nil,vmath.vector3(k,k,1))
        if not ok then e.off=true;print('COURSE_EFFECT_OFF '..tostring(id));return end
        e.id=id;e.url=msg.url(nil,id,'mesh');e.new=true
    elseif e.new or e.x~=x or e.y~=y then go.set_position(place(o),e.id) end
    if e.new then for name,value in pairs(e.values) do go.set(e.url,name,vector(value)) end end
    e.x,e.y,e.new=x,y,false
    e.beat=e.beat or vmath.vector4();local b=e.values.beat;e.beat.x,e.beat.y,e.beat.z,e.beat.w=time,b[2],b[3],b[4]
    go.set(e.url,'beat',e.beat)
end
-- A steady effect has been running for a while when it is first seen.
local function steady(o,clock) return 2*get(o,'life')+clock end
-- The clock of the wind: it stands still while a run is paused. Who wants less motion gets still pictures and no bursts.
local function tick(self,s) local now=self.wind_time or 0;s.clock=s.clock+(motion.calm() and 0 or math.max(0,now-(s.now or now)));s.now=now end
-- Play, once per frame. One that waits for the buggy starts each time it comes near.
function M.update(self,view)
    local d=self.station and self.station.mechanisms
    if not (d and d.gadgets) then return end
    local s=self.course_effects
    if s and s.data==d and s.resets~=self.reset_count then
        -- Retry: from the beginning, with the meshes that are there.
        s.resets,s.clock=self.reset_count,0;for _,e in ipairs(s.list) do e.began,e.near,e.off=nil,nil,nil end
    elseif not s or s.data~=d then
        M.final(self,true);s={data=d,resets=self.reset_count,clock=0,list={}};self.course_effects=s
        for _,o in ipairs(d.gadgets) do if o.kind=='effect' then s.list[#s.list+1]={o=o} end end
    end
    if #s.list==0 then return end
    tick(self,s)
    local v,x,y=self.vehicle,nil,nil
    if v and v.ready then local p=go.get_position(v.ids.chassis);local k=scale();x,y=p.x*k,p.y*k end
    for _,e in ipairs(s.list) do
        local o,time=e.o
        if get(o,'plays')=='pass' then
            local near=x~=nil and math.abs(x-o.position[1])<M.NEAR[1] and math.abs(y-o.position[2])<M.NEAR[2]
            if near and not e.near and not motion.calm() and not (e.began and s.clock-e.began<M.length(o)) then e.began=s.clock end
            e.near=near
            time=e.began and s.clock-e.began<M.length(o) and s.clock-e.began or nil
        else time=steady(o,s.clock) end
        show(e,o,o,time,view)
    end
    if html5 and sys.get_engine_info().is_debug then
        local n=0;for _,e in ipairs(s.list) do if e.id then n=n+1 end end
        if s.shown~=n then s.shown=n;html5.run('window.riderEffects='..n) end
    end
end
-- Edit: records of editor_view.lua. One that waits for the buggy plays again and again, so one sees what it does; with
-- less motion it is a still picture.
function M.edit(self,records,view)
    local s=self.course_effects or {list={},clock=0,frame=0};self.course_effects=s;tick(self,s);s.frame=s.frame+1
    for id,r in pairs(records) do if r.type=='effect' then
        local e=s.list[id] or {};s.list[id]=e;e.seen=s.frame
        local o=r.shown;local time=not r.hidden and (get(o,'plays')~='pass' and steady(o,s.clock) or motion.calm() and .4*get(o,'life') or s.clock%(M.length(o)+M.WAIT)) or nil
        show(e,o,r.key,time,view)
    end end
    for id,e in pairs(s.list) do if e.seen~=s.frame then drop(e);s.list[id]=nil end end
end
function M.final(self,remove)
    local s=self.course_effects;if s and remove then for _,e in pairs(s.list) do drop(e) end end
    if s and s.shown and html5 then html5.run('window.riderEffects=0') end
    self.course_effects=nil
end
return M
