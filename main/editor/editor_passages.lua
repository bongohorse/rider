-- Passages (#175): named stretches of course that are put into any level. Pure: metres, no engine calls.
-- A passage holds authoring data like the clipboard (edit.copy) plus the decorations that stand on its pieces; its start
-- lies at 0,0. On the ground the course opens where it is placed and everything behind it moves on: nothing is replaced.
local doc=require 'main.editor.editor_doc'
local edit=require 'main.editor.editor_edit'
local stroke=require 'main.editor.editor_stroke'
local mechanisms=require 'main.editor.editor_mechanisms'
local decorations=require 'main.decorations.source'
-- CORNER: a click this close to the end of the ground means the end. FLAT: slopes that differ less than this meet
-- directly; others are led over within EASE metres per unit of slope. MIN: the shortest passage.
-- RUN_OUT: FINISH this close to the end of the course moves on to the new end.
local M={VERSION=1,CORNER=.5,FLAT=.02,EASE={per=10,min=2,max=12},MIN=2,RUN_OUT=15,CLIFF=4}
local find=edit.find
local function clamp(v,a,b) return math.max(a,math.min(b,v)) end
local function round(v) return math.floor(v*1000+.5)/1000 end
-- A road from anchors {x, y, slope[, slope after a kink]} in metres and degrees: the tangents reach a third of the way to
-- the neighbour. The shipped courses are written the same way (tools/gameplay/courses.lua).
function M.anchors(run)
    local out={}
    for i,a in ipairs(run) do
        local before,after=run[i-1],run[i+1]
        local s_in,s_out=math.tan(math.rad(a[3] or 0)),math.tan(math.rad(a[4] or a[3] or 0))
        local l=before and (a[1]-before[1])/3 or 0
        local r=after and (after[1]-a[1])/3 or 0
        out[i]={p={a[1],a[2]},['in']={round(-l),round(-l*s_in)},out={round(r),round(r*s_out)},mode=a[4] and 'free' or 'smooth'}
    end
    return out
end
-- A passage from a spec (main/editor/editor_passages_ready.lua). Between two runs is an open gap with solid faces.
function M.build(spec)
    local c={version=M.VERSION,objects={},connections={},mechanism_links={},external_links={}};local n=0
    local function add(o) n=n+1;o.id='o'..n;c.objects[n]=o;return o end
    local function wall(a,b) return add({type='line',name='Cliff',points={a,b}}) end
    local function link(a,b) c.connections[#c.connections+1]={from=a.id,to=b.id} end
    for i,run in ipairs(spec.runs) do
        local a,b=run[1],run[#run]
        local first=i>1 and wall({a[1],a[2]-M.CLIFF},{a[1],a[2]})
        local road=add({type='curve',name=spec.name,anchors=M.anchors(run)})
        if first then link(first,road) end
        if i<#spec.runs then link(road,wall({b[1],b[2]},{b[1],b[2]-M.CLIFF})) end
    end
    local ids={}
    for i,t in ipairs(spec.things or {}) do
        local tile=mechanisms.tile(t[1]);local o
        if tile then
            local set={};for _,list in ipairs({tile.set or {},t[4] or {}}) do for k,v in pairs(list) do set[k]=v end end
            o=mechanisms.new_gadget({kind=tile.kind,set=set},'',{t[2],t[3]})
        else o=mechanisms.defaults(t[1],'',{t[2],t[3]});for k,v in pairs(t[4] or {}) do o[k]=v end end
        ids[i]=add(o).id
    end
    for _,l in ipairs(spec.links or {}) do c.mechanism_links[#c.mechanism_links+1]={from=ids[l[1]],event='active',to=ids[l[2]],action='open'} end
    for _,p in ipairs(spec.coins or {}) do add({type='coin',position={round(p[1]),round(p[2])}}) end
    for _,p in ipairs(spec.fuel or {}) do add({type='coin',kind='fuel',position={round(p[1]),round(p[2])}}) end
    return c
end
local function points(o) return doc.terrain(o) and doc.path(o) or o.vertices or {o.position} end
local function reach(o)
    local x0,x1=math.huge,-math.huge
    for _,p in ipairs(points(o)) do x0,x1=math.min(x0,p[1]),math.max(x1,p[1]) end
    return x0,x1
end
-- What a passage looks like and where it joins: entry and exit {id, p, slope} of its road (slope nil: a wall), its box,
-- lines (polylines) and things (points {x, y, kind}). Kept with the passage.
local shapes=setmetatable({},{__mode='k'})
function M.shape(c)
    if shapes[c] then return shapes[c] end
    local s={lines={},things={},box={math.huge,-math.huge,math.huge,-math.huge}}
    local function grow(p) local b=s.box;b[1],b[2],b[3],b[4]=math.min(b[1],p[1]),math.max(b[2],p[1]),math.min(b[3],p[2]),math.max(b[4],p[2]) end
    for _,run in ipairs(doc.runs(c)) do
        local a,b=find(c,run[1]),find(c,run[#run]);local p,q=doc.entry(a),doc.exit(b)
        if not s.entry or p[1]<s.entry.p[1] then s.entry={id=a.id,p=p,slope=stroke.slope(c,a.id,'out')} end
        if not s.exit or q[1]>s.exit.p[1] then s.exit={id=b.id,p=q,slope=stroke.slope(c,b.id,'in')} end
        for _,chain in ipairs(doc.run_chains(c,run)) do s.lines[#s.lines+1]=chain.points end
    end
    for _,line in ipairs(s.lines) do for _,p in ipairs(line) do grow(p) end end
    for _,o in ipairs(c.objects) do if not doc.terrain(o) then
        local outline=doc.drawn_outline(o)
        if outline then local l={};for i=1,#outline do l[i]=outline[i];grow(outline[i]) end;l[#l+1]=outline[1];s.lines[#s.lines+1]=l;l.thing=true
        else grow(o.position);s.things[#s.things+1]={o.position[1],o.position[2],o.type=='coin' and (o.kind or 'coin') or o.type} end
    end end
    shapes[c]=s
    return s
end
-- The ground a click at p means: the visible run that passes above or below it within `reach`, or the end of one that
-- close. {id, q, first, last (q is an end of its run)}; a corner where a wall begins counts like an end.
function M.ground(e,p,within)
    local best
    for _,run in ipairs(doc.runs(e)) do
        local pts,own={},{}
        for _,id in ipairs(run) do local o=find(e,id);if not o.hidden then for j,part in ipairs(doc.parts(o)) do for i,q in ipairs(part) do pts[#pts+1]=q;own[#pts]=i>1 and id or false end end end end
        local n=#pts
        for i=2,n do if own[i] then
            local a,b=pts[i-1],pts[i];local l,r=a,b;if a[1]>b[1] then l,r=b,a end
            local w=r[1]-l[1]
            if w>1e-6 and math.abs(r[2]-l[2])<w*3 then
                local x=clamp(p[1],l[1],r[1]);local q={x,l[2]+(r[2]-l[2])*(x-l[1])/w}
                local d=math.abs(p[1]-x)+math.abs(p[2]-q[2])
                if d<=within and (not best or d<best.d) then best={id=own[i],q=q,d=d,pts=pts,own=own,i=i} end
            end
        end end
    end
    if not best then return nil end
    -- The end of the ground, or the edge of a wall.
    local function steep(k) local a,b=best.pts[k-1],best.pts[k];return not best.own[k] or math.abs(b[2]-a[2])>=math.abs(b[1]-a[1])*3 end
    local near=M.CORNER
    for k=1,#best.pts do
        local a=best.pts[k];local d=math.sqrt((a[1]-best.q[1])^2+(a[2]-best.q[2])^2)
        if d<near and (k==1 or k==#best.pts or steep(k)~=steep(k+1)) then best.q,near={a[1],a[2]},d end
    end
    local first,last=best.pts[1],best.pts[#best.pts]
    if first[1]>last[1] then first,last=last,first end
    return {id=best.id,q=best.q,first=doc.same(first,best.q),last=doc.same(last,best.q)}
end
-- A smooth way from slope a to slope b: its length and its rise.
local function ease(a,b)
    if not a or not b or math.abs(a-b)<=M.FLAT then return 0,0 end
    local l=clamp(math.abs(a-b)*M.EASE.per,M.EASE.min,M.EASE.max)
    return l,l*(a+b)/2
end
-- Where everything goes if the ground at q arrives with slope a and goes on with slope b (nil: nothing there).
local function layout(s,q,a,b)
    local l,r=ease(a,s.entry.slope);local from={q[1]+l,q[2]+r}
    local d={from[1]-s.entry.p[1],from[2]-s.entry.p[2]}
    local to={s.exit.p[1]+d[1],s.exit.p[2]+d[2]};local w,h=ease(s.exit.slope,b)
    return {d=d,q=q,from=from,to=to,rest={to[1]+w,to[2]+h},a=a,b=b}
end
-- What a click at p would do, for the preview: the shift d of the passage, and on the ground also where it starts (q), its
-- road begins and ends (from, to), and where the course goes on (rest).
function M.plan(e,c,p,within)
    local s=M.shape(c);local at=within and M.ground(e,p,within)
    if not s.entry then local q=at and at.q or p;return {d={q[1],q[2]},shape=s,stands=at~=nil} end
    if not at then return {d={p[1]-s.entry.p[1],p[2]-s.entry.p[2]},shape=s} end
    local slope
    for i,part in ipairs(doc.parts(find(e,at.id))) do for k=2,#part do
        local a,b=part[k-1],part[k];if a[1]>b[1] then a,b=b,a end
        if b[1]>a[1] and at.q[1]>=a[1]-1e-6 and at.q[1]<=b[1]+1e-6 then local v=(b[2]-a[2])/(b[1]-a[1]);if not slope or math.abs(a[2]+v*(at.q[1]-a[1])-at.q[2])<.05 then slope=v end end
    end end
    local out=layout(s,at.q,not at.first and slope or nil,not at.last and slope or nil)
    out.shape,out.at=s,at
    return out
end
-- New objects from a passage moved by d, with its decorations. Returns the ids and the map old id -> new id.
local function put(e,c,d)
    local ids=edit.paste(e,c,d,true);local map={}
    for i,o in ipairs(c.objects) do
        map[o.id]=ids[i]
        if o.kind=='fuel' and o.type=='coin' and not e.fuel then e.fuel=require('main.game.fuel').defaults() end
    end
    if c.decorations and #c.decorations>0 then
        local b=e.decorations or {version=decorations.VERSION,next_id=1,items={}};e.decorations=b
        for _,o in ipairs(c.decorations) do
            local n=doc.copy(o);n.id,n.source,n.at='d'..b.next_id,map[o.source],nil;b.next_id=b.next_id+1;b.items[#b.items+1]=n
        end
    end
    return ids,map
end
local function link(e,a,b) e.connections[#e.connections+1]={from=a,to=b} end
local function unlink(e,a,b) for i,x in ipairs(e.connections) do if x.from==a and x.to==b then table.remove(e.connections,i);return end end end
-- A curve from p (slope a) to q (slope b), as the first or last part of piece `id` or as a piece of its own.
local function lead(e,id,p,a,q,b,front)
    local o=find(e,id);local l=(q[1]-p[1])/3
    local out,arrive={l,l*a},{-l,-l*b}
    if o.type=='curve' then
        local parts=e.decorations and decorations.length(doc.parts(o))
        if front then
            local first=o.anchors[1];o.anchors[1]=stroke.joint(q,arrive,first.out);table.insert(o.anchors,1,stroke.joint(p,{0,0},out))
        else
            local last=o.anchors[#o.anchors];o.anchors[#o.anchors]=stroke.joint(p,last['in'],out);o.anchors[#o.anchors+1]=stroke.joint(q,arrive,{0,0})
        end
        o.anchors=stroke.finished(o.anchors)
        if parts and front then
            local more=decorations.length(doc.parts(o))-parts
            for _,x in ipairs(e.decorations.items) do if x.source==id then x.distance=x.distance+more;if x.to then x.to=x.to+more end end end
        end
        return id
    end
    local n=edit.new_id(e)
    e.objects[#e.objects+1]={id=n,type='curve',anchors=stroke.finished({stroke.joint(p,{0,0},out),stroke.joint(q,arrive,{0,0})})}
    if front then link(e,n,id) else link(e,id,n) end
    return n
end
local function set_end(o,first,p)
    if o.type=='line' then o.points[first and 1 or #o.points]={p[1],p[2]}
    elseif o.type=='curve' then o.anchors[first and 1 or #o.anchors].p={p[1],p[2]}
    elseif first then o.at={p[1],p[2]} end
end
-- The piece whose ground or top lies directly below p.
local function below(e,p)
    local best,id
    doc.each_segment(e,function(a,b,o)
        local l,r=a,b;if a[1]>b[1] then l,r=b,a end
        if r[1]-l[1]<1e-9 or p[1]<l[1] or p[1]>r[1] then return end
        local y=l[2]+(r[2]-l[2])*(p[1]-l[1])/(r[1]-l[1])
        if y<=p[2]+.3 and (not best or y>best) then best,id=y,o.id end
    end)
    return id
end
-- Everything behind x: the pieces of the opened run from `first` on, other ground that starts there, and what stands there.
-- Ground that passes above or below the place stays, and so does what stands on it.
local function behind(e,x,first,own)
    local move,stay,any={},{},false
    for _,id in ipairs(own) do stay[id]=true end
    if first then for _,id in ipairs(edit.run_of(e,first)) do if id==first then any=true end;if any then stay[id]=nil;move[id]=true end end end
    local passes=false
    for _,run in ipairs(doc.runs(e)) do if not move[run[#run]] and not stay[run[1]] then
        local x0,x1=math.huge,-math.huge
        for _,id in ipairs(run) do local a,b=reach(find(e,id));x0,x1=math.min(x0,a),math.max(x1,b) end
        for _,id in ipairs(run) do if x0>=x-.05 then move[id]=true else stay[id]=true end end
        if x0<x-.05 and x1>x+.05 then passes=true end
    end end
    for _,o in ipairs(e.objects) do if o.vertices then
        local x0,x1=reach(o);if x0>=x-.05 then move[o.id]=true else stay[o.id]=true;passes=passes or x1>x+.05 end
    end end
    local function goes(p)
        if p[1]<x-.05 then return false end
        local id=passes and below(e,p);return not (id and stay[id])
    end
    local paths={}
    for _,b in ipairs(e.coin_paths and e.coin_paths.items or {}) do
        -- A coin path is one thing: it goes with its middle.
        local x0,x1=math.huge,-math.huge;for _,p in ipairs(b.points) do x0,x1=math.min(x0,p[1]),math.max(x1,p[1]) end
        paths[b.id]=(x0+x1)/2>=x
    end
    for _,o in ipairs(e.objects) do if o.position then
        if o.path then if paths[o.path] then move[o.id]=true end elseif goes(o.position) then move[o.id]=true end
    end end
    return {objects=move,paths=paths,start=goes(e.start.position),finish=e.finish and goes(e.finish.position)}
end
local function shift(e,set,d)
    for _,o in ipairs(e.objects) do if set.objects[o.id] then edit.translate_object(o,d) end end
    for _,b in ipairs(e.coin_paths and e.coin_paths.items or {}) do if set.paths[b.id] then for _,p in ipairs(b.points) do p[1],p[2]=p[1]+d[1],p[2]+d[2] end end end
    local function go(p) p[1],p[2]=p[1]+d[1],p[2]+d[2] end
    if set.start then go(e.start.position) end
    if set.finish then go(e.finish.position) end
end
-- Puts a passage at p. within: how far from p the ground may be (nil: never join it). Returns the new ids, a note and, if the
-- course now ends there, its new end; or nil and the reason.
function M.insert(e,c,p,within)
    local plan=M.plan(e,c,p,within);local s=plan.shape
    if not plan.at then return put(e,c,plan.d),s.entry and 'It stands on its own: click on the ground to join it.' or '' end
    local memory=stroke.remember(e)
    edit.orient(e,plan.at.id)
    local own=edit.run_of(e,plan.at.id);local only={};for _,id in ipairs(own) do only[id]=true end
    local at=stroke.locate(e,plan.at.q,.05,only)
    if not at or not at.forward then return nil,'The ground runs back here. Click where it runs to the right.' end
    local a,b,err=stroke.part(e,at)
    if err then return nil,err end
    if memory.list[1] then stroke.follow(e,memory,a or b) end
    -- The whole run may have new pieces now.
    own=edit.run_of(e,a or b)
    local q=a and doc.exit(find(e,a)) or doc.entry(find(e,b));q={q[1],q[2]}
    local set=behind(e,q[1],b,own)
    if a and b then unlink(e,a,b) end
    local l=layout(s,q,a and stroke.slope(e,a,'in'),b and stroke.slope(e,b,'out'))
    local ids,map=put(e,c,l.d)
    local first,last=map[s.entry.id],map[s.exit.id]
    if l.from[1]>q[1] then
        first=lead(e,first,q,l.a,doc.entry(find(e,first)),s.entry.slope,true)
    elseif a then set_end(find(e,first),true,q) end
    if l.rest[1]>l.to[1] then last=lead(e,last,doc.exit(find(e,last)),s.exit.slope,l.rest,l.b,false) end
    local rest=doc.exit(find(e,last))
    local d={rest[1]-q[1],rest[2]-q[2]}
    shift(e,set,d)
    if a then link(e,a,first) end
    if b then set_end(find(e,b),true,rest);link(e,last,b) end
    local note=string.format('Placed: %.0f m.',rest[1]-q[1])
    if b then note=note..' The course behind it moved on.' end
    -- FINISH at the end of the course stays at the end of the course.
    local f=e.finish
    if not b and f and not set.finish and f.position[1]<=q[1] and q[1]-f.position[1]<=M.RUN_OUT then
        local back=math.min(q[1]-f.position[1],(rest[1]-q[1])/2);local g=M.ground(e,{rest[1]-back,rest[2]},50)
        if g then f.position={rest[1]-back,g.q[2]};note=note..' FINISH moved to the new end.' end
    end
    return ids,note,not b and rest or nil
end
-- A wall at the start or end of the road closes a gap that is not part of the passage: it goes, so the road can join.
local function trim(c)
    local function wall(o) for i,p in ipairs(doc.path(o)) do if math.abs(p[1]-doc.path(o)[1][1])>.05 then return false,i end end;return true end
    for _,side in ipairs({'entry','exit'}) do while true do
        shapes[c]=nil;local at=M.shape(c)[side];local road=false
        for _,o in ipairs(c.objects) do if doc.terrain(o) and not wall(o) then road=true end end
        if not at or not road or not wall(find(c,at.id)) then break end
        edit.remove(c,{at.id})
    end end
    shapes[c]=nil
end
-- A passage from chosen objects: their own copy, starting at 0,0. e is not changed.
function M.from(e,ids)
    local set,list={},{}
    for _,id in ipairs(ids) do set[id]=true end
    for _,o in ipairs(e.objects) do if set[o.id] then list[#list+1]=o.id end end
    if #list==0 then return nil,'Select objects first.' end
    local copy=doc.copy(e);local done={}
    for _,id in ipairs(list) do if doc.terrain(find(copy,id)) and not done[id] then for _,x in ipairs(edit.run_of(copy,id)) do done[x]=true end;edit.orient(copy,id) end end
    local c=edit.copy(copy,list)
    c.version,c.external_links=M.VERSION,{}
    for _,o in ipairs(c.objects) do o.hidden,o.locked,o.path,o.pickup_id,o.indicator=nil,nil,nil,nil,nil end
    trim(c)
    local s=M.shape(c);shapes[c]=nil
    local p=s.entry and s.entry.p
    if not p then
        -- Without a road the passage stands on the ground below it: its left end counts.
        local x,y=s.box[1],s.box[3];local g=M.ground(e,{x,y},12);p={x,g and math.abs(g.q[1]-x)<1e-6 and g.q[2] or y}
    end
    for _,o in ipairs(copy.decorations and copy.decorations.items or {}) do if set[o.source] then c.decorations=c.decorations or {};c.decorations[#c.decorations+1]=o end end
    local d={-p[1],-p[2]}
    for _,o in ipairs(c.objects) do edit.translate_object(o,d) end
    return c
end
-- The course from p to q as a passage: the road in between, cut where it has to be, and everything on it. e is not changed.
function M.cut(e,p,q,within)
    if p[1]>q[1] then p,q=q,p end
    local a,b=M.ground(e,p,within),M.ground(e,q,within)
    if not a or not b then return nil,'Drag from ground to ground along the course.' end
    if b.q[1]-a.q[1]<M.MIN then return nil,'Drag further along the course.' end
    local c=doc.copy(e);local memory=stroke.remember(c)
    for _,o in ipairs(c.objects) do o.locked=nil end
    local x0,x1=a.q[1],b.q[1]
    local function open(at)
        edit.orient(c,at.id);local only={};for _,id in ipairs(edit.run_of(c,at.id)) do only[id]=true end
        local found=stroke.locate(c,at.q,.05,only)
        if not found then return nil,nil,'The ground changed.' end
        return stroke.part(c,found)
    end
    local _,first,err=open(a)
    if err then return nil,err end
    -- The first cut may have given the piece at q a new id.
    local again=M.ground(c,b.q,.05)
    if not first or not again then return nil,'Drag from left to right along the course.' end
    local last,_,why=open(again)
    if why or not last then return nil,why or 'Drag further along the course.' end
    if memory.list[1] then stroke.follow(c,memory,first) end
    local ids,joined={},false
    for _,id in ipairs(edit.run_of(c,first)) do if id==first then joined=true end;if joined then ids[#ids+1]=id end;if id==last then break end end
    local taken={};for _,id in ipairs(ids) do taken[id]=true end
    if not taken[last] then for _,id in ipairs(edit.run_of(c,last)) do ids[#ids+1]=id;taken[id]=true;if id==last then break end end end
    for _,run in ipairs(doc.runs(c)) do if not taken[run[1]] then
        local inside=true
        for _,id in ipairs(run) do local u,v=reach(find(c,id));if taken[id] or find(c,id).hidden or u<x0-.05 or v>x1+.05 then inside=false end end
        if inside then for _,id in ipairs(run) do ids[#ids+1]=id end end
    end end
    for _,o in ipairs(c.objects) do if not doc.terrain(o) and not o.hidden then
        local u,v=reach(o);if u>=x0-.05 and (o.vertices and v<=x1+.05 or o.position and u<x1-.05) then ids[#ids+1]=o.id end
    end end
    return M.from(c,ids)
end
-- Whether a stored passage can be placed at all: a level that holds only it has to be valid.
function M.usable(c)
    local ok,err=pcall(function()
        assert(type(c)=='table' and c.version==M.VERSION,'made by another version of the editor')
        assert(type(c.objects)=='table' and #c.objects>0 and type(c.connections)=='table','empty')
        local d=doc.blank('passage','Passage');assert(put(d.editor,c,{0,0}));doc.refresh_version(d.editor)
        assert(doc.validate(d))
        M.shape(c)
    end)
    if ok then return true end
    return nil,tostring(err):gsub('^[^:]*:%d+: ','')
end
return M
