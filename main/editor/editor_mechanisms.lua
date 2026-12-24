-- O2 (#281): crate, plate and gate authoring in the level editor. Pure: no engine or GUI calls, metres and
-- radians throughout. Editor/compiler 13 keeps every O1 mechanism as an ordinary source object in
-- editor.objects ({id,type='crate'|'plate'|'gate',position,...O1 settings}) and the typed plate.active ->
-- gate.open links in editor.mechanism_links, so selection, transforms, locks, hide, names, copy/paste,
-- Undo and storage are the existing object paths. name/hidden/locked are the editor-only metadata;
-- M.runtime strips them and builds exactly the O1 `mechanisms` data (main.game.mechanism_data), which
-- the compiler emits unchanged as station schema 5. Nothing here creates bodies or runs plate logic.
-- Based on Codex's local O2 branch (a10d648, main/gym/editor_mechanism.lua).
-- The course objects of gadget_kinds.lua (#689-#693) are source objects of the same sort: their type is the
-- kind and their settings, limits, shape and look come from that table; M.runtime puts them into
-- `gadgets` of mechanism version 2.
local data=require 'main.game.mechanism_data'
local gadgets=require 'main.game.gadget_kinds'
local M={kinds={crate='crates',plate='plates',gate='gates'},ORDER={'crate','plate','gate'},CYCLE=5}
-- O1 settings per kind (mechanism_data's exact field list without id/position).
local FIELDS={crate={'angle','mass','friction','restitution'},plate={'width','actors','mode','pulse_seconds','initial_on'},gate={'travel','speed','initial_open','condition'}}
M.FIELDS=FIELDS
-- Defaults the runtime applies to an absent field; placement writes them explicitly.
local DEFAULTS={angle=0,mass=data.CRATE_MASS,friction=.5,restitution=0,width=3,mode='hold',pulse_seconds=4,initial_on=false,initial_open=false,condition='any'}
-- Placement puts the object's bottom (a plate's top: it lies flush in the ground) on the clicked point.
local LIFT={crate=data.CRATE_HALF,plate=-.05,gate=data.GATE_HEIGHT/2}
-- Largest |radians| that survives the engine's 14-significant-digit json.encode (lua-cjson %.14g) and
-- still passes the O1 |angle| <= pi check on reload: pi itself encodes as 3.1415926535898 > pi.
M.MAX_ANGLE=3.1415926535897
local function copy(v) if type(v)~='table' then return v end;local t={};for k,x in pairs(v) do t[k]=copy(x) end;return t end
function M.is(o) return type(o)=='table' and (M.kinds[o.type]~=nil or gadgets.is(o.type)) end
function M.gadget(o) return type(o)=='table' and gadgets.is(o.type) end
function M.kind_name(o) return gadgets.KINDS[o.type].name end
function M.any_gadget(e) for _,o in ipairs(e.objects or {}) do if M.gadget(o) then return true end end;return false end
-- Kinds that came after editor version 19 was out: a level with one gets version 20, so that an older build keeps the file.
function M.any_later(e) for _,o in ipairs(e.objects or {}) do if o.type=='chain' or o.type=='effect' then return true end end;return false end
-- Loose bodies that can press a plate, next to the vehicle.
function M.loose(o) return type(o)=='table' and (o.type=='crate' or gadgets.loose(o.type)) end
-- Source fields of a mechanism object: O1 settings plus the editor metadata. Anything else is an unknown
-- future field and stays protected (third result true, like an unknown mechanism field in O1).
function M.source_fields(o)
    local allowed={id=true,type=true,position=true,name=true,hidden=true,locked=true}
    if M.gadget(o) then for _,f in ipairs(gadgets.KINDS[o.type].fields) do allowed[f.key]=true end
    else for _,key in ipairs(FIELDS[o.type]) do allowed[key]=true end end
    for key in pairs(o) do if not allowed[key] then return nil,'Unsupported '..o.type..' setting '..tostring(key)..': '..tostring(o.id),true end end
    return true
end
-- The O1 mechanism data of an editor block: a version-12 block still holds it in e.mechanisms (before
-- validate migrates it); version 13 builds it from the objects in document order. nil without any.
function M.runtime(e)
    if e.mechanisms~=nil then return copy(e.mechanisms) end
    local links=e.mechanism_links
    local d={version=1,crates={},plates={},gates={},links=links==nil and {} or copy(links)}
    local any=links~=nil and (type(links)~='table' or next(links)~=nil)
    for _,o in ipairs(e.objects or {}) do if M.gadget(o) then
        local v={id=o.id,kind=o.type,position=copy(o.position)}
        for _,f in ipairs(gadgets.KINDS[o.type].fields) do v[f.key]=copy(o[f.key]) end
        d.version=2;d.gadgets=d.gadgets or {};d.gadgets[#d.gadgets+1]=v;any=true
    elseif M.is(o) then
        local v={id=o.id,position=copy(o.position)}
        for _,k in ipairs(FIELDS[o.type]) do v[k]=copy(o[k]) end
        local list=d[M.kinds[o.type]];list[#list+1]=v;any=true
    end end
    if any then return d end
end
-- Version 12 -> 13, and compiled data opened as lines: the validated mechanisms become objects with the same
-- IDs and settings, and their links become mechanism_links. Numeric oN IDs raise next_id, so new objects
-- never reuse them.
function M.migrate(e)
    local d=e.mechanisms
    if d==nil then return end
    local function add(v,kind)
        local o=copy(v);o.type,o.kind=kind,nil;e.objects[#e.objects+1]=o
        local n=tonumber(o.id:match('^o(%d+)$'));if n and n>=e.next_id then e.next_id=n+1 end
    end
    for _,kind in ipairs(M.ORDER) do for _,v in ipairs(d[M.kinds[kind]]) do add(v,kind) end end
    for _,v in ipairs(d.gadgets or {}) do add(v,v.kind) end
    e.mechanism_links=copy(d.links);e.mechanisms=nil
end
function M.count(e,kind) local n=0;for _,o in ipairs(e.objects) do if o.type==kind then n=n+1 end end;return n end
-- A new object of kind at the clicked point p with every O1 setting explicit. A plate accepts the vehicle.
function M.defaults(kind,id,p)
    if gadgets.is(kind) then return M.new_gadget({kind=kind},id,p) end
    local o={id=id,type=kind,position={p[1],p[2]+LIFT[kind]}}
    for _,k in ipairs(FIELDS[kind]) do o[k]=copy(DEFAULTS[k]) end
    if kind=='plate' then o.actors={'vehicle'} end
    if kind=='gate' then o.travel,o.speed=4.5,1.8 end
    return o
end
-- A library tile: a kind, perhaps with other settings than its defaults.
function M.tile(id) for _,t in ipairs(gadgets.TILES) do if t.id==id then return t end end end
function M.new_gadget(tile,id,p)
    local o=gadgets.defaults(tile.kind,tile.set);o.id,o.type=id,tile.kind;o.position={p[1],p[2]+gadgets.lift(o)}
    return o
end
function M.gadget_count(e) local n=0;for _,o in ipairs(e.objects) do if M.gadget(o) then n=n+1 end end;return n end
-- Half extents of the body box (the O1 convex shapes) and the rotation; gates are drawn at their initial pose.
local function half(o)
    if o.type=='crate' then return data.CRATE_HALF,data.CRATE_HALF end
    if o.type=='plate' then return (o.width or DEFAULTS.width)/2,.05 end
    return data.GATE_HALF,data.GATE_HEIGHT/2
end
local function centre(o) return o.position[1],o.position[2]+(o.type=='gate' and o.initial_open and o.travel or 0) end
-- Closed counter-clockwise outline in metres.
function M.outline(o)
    if M.gadget(o) then return gadgets.outline(o) end
    local w,h=half(o);local a=o.type=='crate' and (o.angle or 0) or 0
    local c,s=math.cos(a),math.sin(a);local x,y=centre(o)
    local pts={}
    for i,q in ipairs({{-w,-h},{w,-h},{w,h},{-w,h}}) do pts[i]={x+q[1]*c-q[2]*s,y+q[1]*s+q[2]*c} end
    return pts
end
-- Distance from p to the drawn body box (0 inside): picking treats a mechanism like a small solid.
function M.distance(o,p)
    if M.gadget(o) then
        -- A zone is picked at its rim or its middle, so things that stand inside it stay easy to click.
        local pts=gadgets.outline(o);local zone=not gadgets.KINDS[o.type].body
        local best,inside=math.huge,true
        for i,a in ipairs(pts) do
            local b=pts[i%#pts+1];local dx,dy=b[1]-a[1],b[2]-a[2]
            if dx*(p[2]-a[2])-dy*(p[1]-a[1])<0 then inside=false end
            local t=math.max(0,math.min(1,((p[1]-a[1])*dx+(p[2]-a[2])*dy)/math.max(1e-9,dx*dx+dy*dy)))
            best=math.min(best,math.sqrt((a[1]+dx*t-p[1])^2+(a[2]+dy*t-p[2])^2))
        end
        if not inside then return best end
        if not zone then return 0 end
        return math.min(best,math.max(0,math.sqrt((p[1]-o.position[1])^2+(p[2]-o.position[2])^2)-.7))
    end
    local w,h=half(o);local a=o.type=='crate' and (o.angle or 0) or 0
    local x,y=centre(o);local dx,dy=p[1]-x,p[2]-y
    local c,s=math.cos(a),math.sin(a)
    local u,v=math.abs(dx*c+dy*s)-w,math.abs(-dx*s+dy*c)-h
    return math.sqrt(math.max(0,u)^2+math.max(0,v)^2)
end
-- Link ends: a plate's top centre and a gate's top at its initial pose.
function M.port(o)
    local x,y=centre(o);local _,h=half(o)
    return {x,y+h}
end
-- A gate's full travel: its closed top to its open top, beside the gate.
function M.travel(o)
    local x=o.position[1]+data.GATE_HALF+.15;local y=o.position[2]+data.GATE_HEIGHT/2
    return {x,y},{x,y+o.travel}
end
-- Property rows (editor_props format): only O1-supported settings with their validator bounds.
local function number(key,label,min,max,unit) return {key=key,label=label,min=min,max=max,unit=unit or ''} end
local function crate_label(o) return o.name and o.name~='' and o.name..' ('..o.id..')' or (gadgets.is(o.type) and gadgets.KINDS[o.type].name:lower() or 'crate')..' '..o.id end
function M.rows(o,e)
    local list={number('x','Position X',-data.MAX_COORD,data.MAX_COORD,'m'),number('y','Position Y',-data.MAX_COORD,data.MAX_COORD,'m')}
    local function add(f) list[#list+1]=f end
    if M.gadget(o) then -- A setting that means nothing yet stays out of sight, like the time under weight of a box that never breaks.
        for _,f in ipairs(gadgets.KINDS[o.type].fields) do if not f.when or gadgets.get(o,f.when[1])==f.when[2] then add(f) end end
        return list
    end
    if o.type=='crate' then
        add(number('angle','Rotation',-180,180,'deg'));add(number('mass','Mass',1,40,'kg'));add(number('friction','Friction',0,1.5));add(number('restitution','Bounce',0,.5))
    elseif o.type=='plate' then
        add(number('width','Width',1,8,'m'));add({key='mode',label='Mode',choices={'hold','pulse','toggle'}})
        if o.mode=='pulse' then add(number('pulse_seconds','Button time',.1,30,'s')) end
        if o.mode=='toggle' then add({key='initial_on',label='Starts ON',choices={false,true}}) end
        add({key='actor:vehicle',label='Vehicle presses',choices={false,true}})
        for _,c in ipairs(e.objects) do if M.loose(c) then add({key='actor:'..c.id,label=crate_label(c)..' presses',choices={false,true}}) end end
    else
        add(number('travel','Lift height',3.5,6,'m'));add(number('speed','Speed',.25,2,'m/s'));add({key='initial_open',label='Starts open',choices={false,true}});add({key='condition',label='Opens when',choices={'any','all'}})
    end
    return list
end
function M.row(o,e,key) for _,r in ipairs(M.rows(o,e)) do if r.key==key then return r end end end
function M.value(o,key)
    if key=='x' or key=='y' then return o.position[key=='x' and 1 or 2] end
    if M.gadget(o) then local v=gadgets.get(o,key);return gadgets.field(o.type,key).degrees and math.deg(v) or v end
    if key=='angle' then return (o.angle or 0)*180/math.pi end
    if key:sub(1,6)=='actor:' then for _,id in ipairs(o.actors) do if id==key:sub(7) then return true end end;return false end
    if o[key]~=nil then return o[key] end
    return DEFAULTS[key]
end
-- Whether a value from the page is the one the object has. Angles are stored in radians, so they come back a little off.
function M.same(o,key,value)
    local v=M.value(o,key)
    if type(v)=='number' and type(value)=='number' then return math.abs(v-value)<1e-6 end
    return v==value
end
local NAMES={hold='Hold',pulse='Button',toggle='Switch',any='Any plate',all='All plates'}
function M.display(o,key)
    local v=M.value(o,key)
    if type(v)=='boolean' then return v and 'ON' or 'OFF' end
    local f=M.gadget(o) and gadgets.field(o.type,key)
    if f and f.names then return f.names[v] or tostring(v) end
    if f and f.color then return v end
    if f then return string.format(f.degrees and '%.1f' or '%.2f',v) end
    if NAMES[v] then return NAMES[v] end
    if key=='angle' then return string.format('%.1f',v) end
    return type(v)=='number' and string.format('%.2f',v) or tostring(v)
end
local function bound(n) return (string.format('%.2f',n):gsub('0+$',''):gsub('%.$','')) end
-- One validated setting change. A choice row steps to its next value when value is nil; a number row
-- takes a number or its text. Returns true, or nil and an actionable reason (nothing changed).
function M.set(e,id,key,value)
    local o;for _,v in ipairs(e.objects) do if v.id==id then o=v end end
    if not M.is(o) then return nil,'Select an object first' end
    local fd=M.row(o,e,key);if not fd then return nil,'This setting is not available for '..o.type..' '..id end
    if fd.color then
        value=tostring(value):lower():gsub('^%s*#?',''):gsub('%s+$','');value='#'..value
        if not value:match('^#%x%x%x%x%x%x$') then return nil,fd.label..' must be a color like #ffcc00' end
    elseif fd.choices then
        if value==nil then
            local old=M.value(o,key)
            for i,v in ipairs(fd.choices) do if v==old then value=fd.choices[i%#fd.choices+1] end end
            if value==nil then value=fd.choices[1] end
        end
        local known=false;for _,v in ipairs(fd.choices) do known=known or v==value end
        if not known then return nil,fd.label..': unsupported value '..tostring(value) end
    else
        value=tonumber(value)
        if not value or value~=value or value<fd.min or value>fd.max then
            return nil,fd.label..' must be '..bound(fd.min)..' to '..bound(fd.max)..(fd.unit~='' and ' '..fd.unit or '')
        end
    end
    local ties=M.ties(e)
    if key=='x' or key=='y' then
        o.position[key=='x' and 1 or 2]=value
    elseif M.gadget(o) then
        -- A new size keeps the object standing where it stands: its lowest point stays. A seesaw's foot grows with
        -- its angles as well; everything else turns about its middle. A hanging weight keeps its hook.
        local before=(key~='angle' or o.type=='seesaw') and o.type~='pendulum' and gadgets.lift(o)
        -- A slope ends just before 180 degrees; a spread or a turning speed goes further.
        o[key]=fd.degrees and (fd.max>180 and math.rad(value) or math.max(-M.MAX_ANGLE,math.min(M.MAX_ANGLE,math.rad(value)))) or value
        if before then o.position[2]=o.position[2]+gadgets.lift(o)-before end
    elseif key=='angle' then o.angle=math.max(-M.MAX_ANGLE,math.min(M.MAX_ANGLE,value*math.pi/180))
    elseif key:sub(1,6)=='actor:' then
        local actor=key:sub(7);local list={}
        for _,a in ipairs(o.actors) do if a~=actor then list[#list+1]=a end end
        if value then list[#list+1]=actor end
        if #list==0 then return nil,'A plate needs at least one actor that presses it; turn another one on first' end
        o.actors=list
    else o[key]=value end
    return true,nil,M.retie(e,ties,{[id]=true})
end
-- What the browser panel shows beside the value of a course object: a slider, a color or a list to choose from.
local function step(range) local e=10^math.floor(math.log10(range/200)+1e-9);local n=range/200/e;return (n>5 and 10 or n>2 and 5 or n>1 and 2 or 1)*e end
function M.slide(o,fd)
    if not M.gadget(o) then return nil end
    local s={id=o.id,key=fd.key,title=fd.label,unit=fd.unit or ''}
    if fd.color then s.color=M.value(o,fd.key)
    elseif fd.choices then
        -- A few choices change with a click on the row.
        if #fd.choices<=M.CYCLE then return nil end
        s.value,s.list=M.value(o,fd.key),{};for i,v in ipairs(fd.choices) do s.list[i]={v,fd.names and fd.names[v] or v} end
    elseif fd.key~='x' and fd.key~='y' then s.min,s.max,s.step,s.value=fd.min,fd.max,step(fd.max-fd.min),M.value(o,fd.key) end
    return s
end
-- The object with one setting changed, for the preview while a slider moves.
function M.preview(o,key,value)
    if o.locked or not M.gadget(o) then return nil end
    local t={};for k,v in pairs(o) do t[k]=v end;t.position={o.position[1],o.position[2]}
    return M.set({objects={t}},o.id,key,value) and t or nil
end
local function object(e,id) for _,o in ipairs(e.objects) do if o.id==id then return o end end end
-- What the ends of a chain hold: the object under each end or nil. list: the objects that can be held.
local function solids(e) local list={};for _,o in ipairs(e.objects) do if M.is(o) and o.type~='chain' then list[#list+1]=o end end;return list end
function M.holds(e,o)
    local list,t=solids(e),{}
    for i,p in ipairs(gadgets.ends(o)) do t[i]=list[gadgets.grab(list,p[1],p[2])] or false end
    return t[1] or nil,t[2] or nil
end
-- A new chain at p: on an object it starts at its middle and reaches to the nearest other one that a chain can hold,
-- loose things first. Returns {from={x,y},length,rise,to=object or nil}, or nil when nothing lies under p.
function M.chain_at(e,p)
    local list=solids(e);local first,_,pose=gadgets.grab(list,p[1],p[2])
    if not first then return nil end
    local x,y=pose.x,pose.y;local far=gadgets.field('chain','length').max
    local best,to,at
    for i,o in ipairs(list) do if i~=first and not o.hidden then for _,q in ipairs(gadgets.holders(o)) do
        local dx,dy=q.x-x,q.y-y;local d=math.sqrt(dx*dx+dy*dy)+(M.loose(o) and not (M.gadget(o) and gadgets.body_type(o)=='static') and 0 or 100)
        if math.abs(dx)<=far and math.abs(dy)<=far and d>.1 and (not best or d<best) then best,to,at=d,o,{dx,dy} end
    end end end
    return {from={x,y},length=at and at[1] or gadgets.field('chain','length').default,rise=at and at[2] or 0,held=list[first],to=to}
end
-- Half sizes of a piece in its own axes.
local function half(p)
    if p.radius then return p.radius,p.radius end
    local w,h=0,0;for _,q in ipairs(p.corners) do w,h=math.max(w,math.abs(q[1])),math.max(h,math.abs(q[2])) end
    return w,h
end
-- Where every end of every chain holds its thing: {chain id -> {[1 or 2]={id,at=0..1 along the pieces,u,v in half sizes}}}.
-- Taken before a change; M.follow then puts the ends back on their things, wherever these are and whatever size they have.
function M.ties(e)
    local list,ties=solids(e),{}
    for _,o in ipairs(e.objects) do if o.type=='chain' and not o.locked then for i,p in ipairs(gadgets.ends(o)) do
        local n,j,pose=gadgets.grab(list,p[1],p[2])
        if n then
            local pieces=gadgets.holders(list[n]);local w,h=half(pieces[j])
            ties[o.id]=ties[o.id] or {};ties[o.id][i]={id=list[n].id,at=(j-.5)/#pieces,u=pose.u/w,v=pose.v/h}
        end
    end end end
    return ties
end
-- objects: the list after the change; skip: chains that were moved themselves. Returns {id -> changed copy} and how many
-- chains let go of an end because they cannot reach that far.
function M.follow(objects,ties,skip)
    local by,changed,lost={},{},0
    for _,o in ipairs(objects) do by[o.id]=o end
    for _,o in ipairs(objects) do local t=ties[o.id];if t and not (skip and skip[o.id]) then
        local ends=gadgets.ends(o);local moved=false
        for i=1,2 do local held=t[i] and by[t[i].id];if held then
            local pieces=gadgets.holders(held);local p=pieces[math.max(1,math.min(#pieces,math.ceil(t[i].at*#pieces)))]
            local w,h=half(p);local u,v,c,s=t[i].u*w,t[i].v*h,math.cos(p.angle),math.sin(p.angle);local x,y=p.x+u*c-v*s,p.y+u*s+v*c
            if math.abs(x-ends[i][1])>1e-9 or math.abs(y-ends[i][2])>1e-9 then ends[i]={x,y};moved=true end
        end end
        if moved then
            local c=copy(o);c.position,c.length,c.rise=ends[1],ends[2][1]-ends[1][1],ends[2][2]-ends[1][2]
            if gadgets.check('chain',gadgets.field('chain','length'),c.length) and gadgets.check('chain',gadgets.field('chain','rise'),c.rise) then changed[o.id]=c else lost=lost+1 end
        end
    end end
    return changed,lost
end
local function replace(e,changed) for i,o in ipairs(e.objects) do if changed[o.id] then e.objects[i]=changed[o.id] end end end
-- After a change of e: the ends that lay on something before lie on it again. ids collects the changed chains.
function M.retie(e,ties,skip,ids)
    local changed,lost=M.follow(e.objects,ties,skip);replace(e,changed)
    for id in pairs(ids and changed or {}) do ids[#ids+1]=id end
    return lost
end
function M.let_go(n) return (n==1 and 'A chain' or n..' chains')..' cannot reach that far and let go of one end.' end
-- The chains that follow when the objects in set move by d, for a preview: {id -> changed copy}.
function M.carry(e,set,d)
    local after={}
    for i,o in ipairs(e.objects) do
        if set[o.id] and M.is(o) and o.type~='chain' then local c={};for k,v in pairs(o) do c[k]=v end;c.position={o.position[1]+d[1],o.position[2]+d[2]};after[i]=c else after[i]=o end
    end
    return (M.follow(after,M.ties(e),set))
end
-- Connect plate `from` to gate `to` (plate.active -> gate.open). Refuses wrong kinds and duplicates.
function M.link(e,from,to)
    local a,b=object(e,from),object(e,to)
    if not (a and a.type=='plate') then return nil,'Connect starts at a plate' end
    if not (b and b.type=='gate') then return nil,'Connect a plate to a gate: click a gate outline' end
    e.mechanism_links=e.mechanism_links or {}
    for _,l in ipairs(e.mechanism_links) do if l.from==from and l.to==to then return nil,'Plate '..from..' already opens gate '..to end end
    if #e.mechanism_links>=data.MAX_LINKS then return nil,'A course holds at most '..data.MAX_LINKS..' connections; remove one first' end
    e.mechanism_links[#e.mechanism_links+1]={from=from,event='active',to=to,action='open'}
    return true
end
function M.unlink(e,from,to)
    for i,l in ipairs(e.mechanism_links or {}) do
        if l.from==from and l.to==to then table.remove(e.mechanism_links,i);return true end
    end
    return nil,'No connection from plate '..tostring(from)..' to gate '..tostring(to)
end
-- The mirror image of a copied object: tilts turn over, a turbo and a conveyor push the other way.
function M.mirror(o)
    if o.type=='crate' then o.angle=-(o.angle or 0) end
    if not M.gadget(o) then return end
    if o.type=='turbo' then
        local a=math.pi-gadgets.get(o,'angle');if a>math.pi then a=a-2*math.pi end
        o.angle=math.max(-M.MAX_ANGLE,math.min(M.MAX_ANGLE,a))
    elseif gadgets.field(o.type,'angle') then o.angle=-gadgets.get(o,'angle') end
    -- A bridge and a chain are held at their first end, which was the other one.
    if o.type=='bridge' or o.type=='chain' then
        local l,r=gadgets.get(o,'length'),gadgets.get(o,'rise');o.position={o.position[1]-l,o.position[2]+r};o.rise=-r
    end
    if o.type=='conveyor' then o.speed=-gadgets.get(o,'speed') end
end
-- Links touching id, in document order.
function M.links_of(e,id)
    local list={}
    for _,l in ipairs(e.mechanism_links or {}) do if l.from==id or l.to==id then list[#list+1]=l end end
    return list
end
-- Removing objects (set: id -> true) drops their links and their crates from plate actors. A plate left
-- without an actor accepts the vehicle again. Returns the number of links and actor entries dropped and
-- the plates reset to the vehicle, for the caller's message.
function M.remove(e,set)
    local links,actors,reset=0,0,0
    for i=#(e.mechanism_links or {}),1,-1 do
        local l=e.mechanism_links[i]
        if set[l.from] or set[l.to] then table.remove(e.mechanism_links,i);links=links+1 end
    end
    for _,o in ipairs(e.objects) do if o.type=='plate' and not set[o.id] then
        local list={}
        for _,a in ipairs(o.actors) do if set[a] then actors=actors+1 else list[#list+1]=a end end
        if #list==0 then list={'vehicle'};reset=reset+1 end
        o.actors=list
    end end
    return links,actors,reset
end
-- Copy (set: copied ids): links with both ends copied, and links with one end copied (external).
function M.copy(e,set)
    local internal,external={},{}
    for _,l in ipairs(e.mechanism_links or {}) do
        if set[l.from] and set[l.to] then internal[#internal+1]=copy(l)
        elseif set[l.from] or set[l.to] then external[#external+1]=copy(l) end
    end
    return internal,external
end
-- Paste: map is old id -> new id of the pasted objects (ids: new ids). Internal links and copied crate
-- actors are remapped. An external reference is kept while its other end still exists in this course
-- with the right kind (the copy shares that gate, plate or crate); otherwise it is dropped and counted,
-- never silently lost. foreign: the clipboard comes from another document, whose IDs mean nothing here
-- (oN IDs repeat between levels), so every outside reference is dropped. A link to a locked object is
-- dropped too: it would change the locked object's connections. Returns kept, dropped.
function M.paste(e,clip,map,ids,foreign)
    local kept,dropped=0,0
    local function kind(id) if foreign then return nil end;local o=object(e,id);return o and o.type end
    local function open(id) local o=object(e,id);return o and not o.locked end
    for _,id in ipairs(ids) do
        local o=object(e,id)
        if o and o.type=='plate' then
            local list={}
            for _,a in ipairs(o.actors) do
                if a=='vehicle' then list[#list+1]=a
                elseif map[a] then list[#list+1]=map[a]
                elseif M.loose({type=kind(a)}) then list[#list+1]=a;kept=kept+1
                else dropped=dropped+1 end
            end
            if #list==0 then list={'vehicle'} end
            o.actors=list
        end
    end
    e.mechanism_links=e.mechanism_links or {}
    for _,l in ipairs(clip.mechanism_links or {}) do
        e.mechanism_links[#e.mechanism_links+1]={from=map[l.from],event='active',to=map[l.to],action='open'}
    end
    for _,l in ipairs(clip.external_links or {}) do
        local from,to=map[l.from] or l.from,map[l.to] or l.to
        if kind(from)=='plate' and kind(to)=='gate' and open(from) and open(to) then
            e.mechanism_links[#e.mechanism_links+1]={from=from,event='active',to=to,action='open'};kept=kept+1
        else dropped=dropped+1 end
    end
    return kept,dropped
end
return M
