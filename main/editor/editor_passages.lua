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
-- RUN_OUT: FINISH this close to the end of the course moves on to the new end. ACROSS: the widest gap a road leads across.
-- LIP: how much road a stretch keeps before a jump it begins with and behind one it ends with.
local M={VERSION=1,CORNER=.5,FLAT=.02,EASE={per=10,min=2,max=12},MIN=2,RUN_OUT=15,CLIFF=4,ACROSS=25,LIP=.6}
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
local function points(o) return doc.terrain(o) and doc.path(o) or doc.outline(o) or {o.position} end
local function reach(o)
    local x0,x1=math.huge,-math.huge
    for _,p in ipairs(points(o)) do x0,x1=math.min(x0,p[1]),math.max(x1,p[1]) end
    return x0,x1
end
-- What a passage looks like and where it joins: entry and exit {id, p, slope} of its road (slope nil: a wall), its box,
-- lines (polylines) and things (points {x, y, kind}). Kept with the passage. c.ends {entry, exit} names the pieces where a
-- stretch was cut; otherwise the leftmost start counts and the rightmost end, on equal terms that of the same road.
local shapes=setmetatable({},{__mode='k'})
function M.shape(c)
    if shapes[c] then return shapes[c] end
    local s={lines={},things={},box={math.huge,-math.huge,math.huge,-math.huge}}
    local function grow(p) local b=s.box;b[1],b[2],b[3],b[4]=math.min(b[1],p[1]),math.max(b[2],p[1]),math.min(b[3],p[2]),math.max(b[4],p[2]) end
    local first,last,tail
    for _,run in ipairs(doc.runs(c)) do
        local a,b=find(c,run[1]),find(c,run[#run])
        if not first or doc.entry(a)[1]<doc.entry(first)[1] then first,tail=a,b end
        if not last or doc.exit(b)[1]>doc.exit(last)[1] then last=b end
        for _,chain in ipairs(doc.run_chains(c,run)) do s.lines[#s.lines+1]=chain.points end
    end
    if first then
        if doc.exit(tail)[1]>=doc.exit(last)[1]-1e-6 then last=tail end
        local function named(id) local o=id and find(c,id);return o and doc.terrain(o) and o end
        local ends=type(c.ends)=='table' and c.ends or {}
        first,last=named(ends.entry) or first,named(ends.exit) or last
        s.entry={id=first.id,p=doc.entry(first),slope=stroke.slope(c,first.id,'out')}
        s.exit={id=last.id,p=doc.exit(last),slope=stroke.slope(c,last.id,'in')}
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
-- close. {id, q, a, b (the slope of the ground left and right of q, nil: none or a wall)}; a corner where a wall begins
-- counts like an end. side ('left', 'right'): where two roads meet, the one that lies on that side.
function M.ground(e,p,within,side)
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
                local on=side=='left' and l[1]<x-1e-6 or side=='right' and r[1]>x+1e-6 or false
                if d<=within and (not best or d<best.d-1e-9 or d<best.d+1e-9 and on and not best.on) then best={id=own[i],q=q,d=d,pts=pts,own=own,i=i,on=on} end
            end
        end end
    end
    if not best then return nil end
    -- The end of the ground, or the edge of a wall.
    local function steep(k) local a,b=best.pts[k-1],best.pts[k];return not best.own[k] or math.abs(b[2]-a[2])>=math.abs(b[1]-a[1])*3 end
    local near,corner,from=M.CORNER,nil,best.q
    for k=1,#best.pts do
        local a=best.pts[k];local d=math.sqrt((a[1]-from[1])^2+(a[2]-from[2])^2)
        if d<near and (k==1 or k==#best.pts or steep(k)~=steep(k+1)) then best.q,near,corner={a[1],a[2]},d,k end
    end
    -- At a point of the line the slopes left and right of it differ; between two pieces that point is there twice.
    if not corner then for _,k in ipairs({best.i-1,best.i}) do local a=best.pts[k];if (a[1]-best.q[1])^2+(a[2]-best.q[2])^2<4e-4 then corner=k end end end
    local function slope(k,step)
        if best.pts[k-1] and best.pts[k] and best.own[k]==false and doc.same(best.pts[k-1],best.pts[k]) then k=k+step end
        if k>1 and k<=#best.pts and not steep(k) then local a,b=best.pts[k-1],best.pts[k];return (b[2]-a[2])/(b[1]-a[1]) end
    end
    local left,right=slope(corner or best.i,-1),slope(corner and corner+1 or best.i,1)
    if best.pts[1][1]>best.pts[#best.pts][1] then left,right=right,left end
    return {id=best.id,q=best.q,a=left,b=right}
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
    local out=layout(s,at.q,at.a,at.b)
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
-- Which things belong to the pieces in `mine` and not to those in `other` (id -> true; a shape may join one of them later):
-- those whose ground is one of `mine`, the ground closest to their foot and not above them. A gap in a road counts as ground
-- of the piece behind it, as high as its lower side: what hangs over a jump or bridges it goes with the road that lands there,
-- however close another road is below. A gap lies between the end of a road and the start of the one nearest to it, each
-- with one partner; where a road is only cut there is none; a stretch that is cut out (whole) keeps its own jumps first. A shape that reaches into ground from above or is sunk into it
-- touches that ground as well: it counts as at most a metre from its foot, so what it really stands on comes first.
-- q: `mine` begins there. Returns belongs(x, foot, top, skip), skip: the id if the thing is a shape itself.
local function owner(e,mine,other,q,whole)
    local units,ends={},{}
    local function unit(pts,id)
        local u={pts=pts,id=id,x0=math.huge,x1=-math.huge}
        for _,p in ipairs(pts) do u.x0,u.x1=math.min(u.x0,p[1]),math.max(u.x1,p[1]) end
        units[#units+1]=u;return u
    end
    if q then unit({q,q}).side=true end
    for _,run in ipairs(doc.runs(e)) do for _,chain in ipairs(doc.run_chains(e,run)) do
        local all,pts,side=chain.points,nil,nil
        for i=2,#all do
            local s=mine[chain.owner[i]]==true
            if s~=side then if pts then unit(pts).side=side end;pts,side={all[i-1]},s end
            pts[#pts+1]=all[i]
        end
        if pts then
            unit(pts).side=side
            local x0,x1=math.huge,-math.huge;local c={left=-math.huge,right=-math.huge}
            for _,p in ipairs(all) do x0,x1=math.min(x0,p[1]),math.max(x1,p[1]) end
            for i,p in ipairs(all) do
                if p[1]<=x0+.05 then c.left=math.max(c.left,p[2]);c.id=chain.owner[i] end
                if p[1]>=x1-.05 then c.right=math.max(c.right,p[2]);c.last=chain.owner[i] end
            end
            c.x0,c.x1=x0,x1;ends[#ends+1]=c
        end
    end end
    local gaps={}
    for i,a in ipairs(ends) do for j,b in ipairs(ends) do if a~=b and b.x0>=a.x1 and b.x0-a.x1<=M.ACROSS then
        gaps[#gaps+1]={a=a,b=b,far=b.x0-a.x1+3*math.abs(b.left-a.right),i=i,j=j,own=whole and mine[a.last] and mine[b.id] or false}
    end end end
    table.sort(gaps,function(u,v) if u.own~=v.own then return u.own elseif u.far~=v.far then return u.far<v.far elseif u.i~=v.i then return u.i<v.i end;return u.j<v.j end)
    -- Each end has one partner, the nearest pair first. Roads lead across to about the same height, so height counts three times.
    for _,g in ipairs(gaps) do local a,b=g.a,g.b
        if not a.to and not b.from then
            a.to,b.from=b,a
            local y=math.min(a.right,b.left);unit({{a.x1,y},{b.x0,y}}).side=mine[b.id]==true
        end
    end
    for _,o in ipairs(e.objects) do local outline=doc.outline(o);if outline then local l={};for i=1,#outline do l[i]=outline[i] end;l[#l+1]=outline[1];unit(l,o.id) end end
    return function(x,foot,top,skip)
        local best={}
        for _,u in ipairs(units) do if x>=u.x0 and x<=u.x1 then
            local side=u.side
            if u.id and u.id~=skip then if mine[u.id] then side=true elseif other[u.id] then side=false end end
            if side~=nil then
                local function stand(y) local d=math.abs(y-foot);if skip and y>foot then d=math.min(d,1+d*1e-3) end;if y<=top+.3 and (not best[side] or d<best[side]) then best[side]=d end end
                local surface
                for i=2,#u.pts do
                    local a,b=u.pts[i-1],u.pts[i];if a[1]>b[1] then a,b=b,a end
                    if x>=a[1] and x<=b[1] then
                        local y=b[1]-a[1]<1e-9 and math.max(a[2],b[2]) or a[2]+(b[2]-a[2])*(x-a[1])/(b[1]-a[1])
                        -- Things stand on the upper side of a shape.
                        if u.id then surface=math.max(surface or y,y) else stand(y) end
                    end
                end
                if surface then stand(surface) end
            end
        end end
        return best[false]==nil or best[true]~=nil and best[true]<=best[false]+1e-6
    end
end
-- The lower and the upper edge of a thing. A bridge stands on its ends, however far it sags.
local function height(o)
    if o.type=='bridge' then local y=o.position[2];return y+math.min(0,o.rise or 0),y+math.max(0,o.rise or 0) end
    local a,b=math.huge,-math.huge;for _,p in ipairs(doc.drawn_outline(o) or {o.position}) do a,b=math.min(a,p[2]),math.max(b,p[2]) end;return a,b
end
-- The middle of a coin path: the path is one thing and goes with it.
local function middle(b)
    local x0,x1=math.huge,-math.huge;for _,p in ipairs(b.points) do x0,x1=math.min(x0,p[1]),math.max(x1,p[1]) end
    local x=(x0+x1)/2
    for i=2,#b.points do
        local u,v=b.points[i-1],b.points[i];if u[1]>v[1] then u,v=v,u end
        if x>=u[1] and x<=v[1] and v[1]>u[1] then return {x,u[2]+(v[2]-u[2])*(x-u[1])/(v[1]-u[1])} end
    end
    return {x,b.points[1][2]}
end
-- Everything behind q: the pieces of the opened run from `first` on, other ground that starts there, and what stands there.
-- Ground that passes above or below the place stays, and so does what stands on it.
local function behind(e,q,first,own)
    local x=q[1];local move,stay,any={},{},false
    for _,id in ipairs(own) do stay[id]=true end
    if first then for _,id in ipairs(edit.run_of(e,first)) do if id==first then any=true end;if any then stay[id]=nil;move[id]=true end end end
    local passes=false
    for _,run in ipairs(doc.runs(e)) do if not move[run[#run]] and not stay[run[1]] then
        local x0,x1=math.huge,-math.huge
        for _,id in ipairs(run) do local a,b=reach(find(e,id));x0,x1=math.min(x0,a),math.max(x1,b) end
        for _,id in ipairs(run) do if x0>=x-.05 then move[id]=true else stay[id]=true end end
        if x0<x-.05 and x1>x+.05 then passes=true end
    end end
    local belongs
    local function goes(at,foot,top,skip)
        if at<x-.05 then return false elseif not passes then return true end
        belongs=belongs or owner(e,move,stay,q)
        return belongs(math.max(at,x),foot,top,skip)
    end
    for _,o in ipairs(e.objects) do if doc.outline(o) then
        local x0,x1=reach(o);local foot,top=height(o);if x0>=x-.05 and goes((x0+x1)/2,foot,top,o.id) then move[o.id]=true else stay[o.id]=true;passes=passes or x1>x+.05 end
    end end
    local paths={}
    for _,b in ipairs(e.coin_paths and e.coin_paths.items or {}) do local m=middle(b);paths[b.id]=m[1]>=x and goes(m[1],m[2],m[2]) end
    for _,o in ipairs(e.objects) do if o.position then
        if o.path then if paths[o.path] then move[o.id]=true end elseif goes(o.position[1],height(o)) then move[o.id]=true end
    end end
    return {objects=move,paths=paths,start=goes(e.start.position[1],e.start.position[2],e.start.position[2]),finish=e.finish and goes(e.finish.position[1],e.finish.position[2],e.finish.position[2])}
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
    local set=behind(e,q,b,own)
    -- A FINISH near the end of this road, on this road.
    local f=e.finish;local ours,others,at_end={},{},false
    if f and not b and f.position[1]<=q[1] and q[1]-f.position[1]<=M.RUN_OUT then
        for _,o in ipairs(e.objects) do if doc.terrain(o) or doc.outline(o) then others[o.id]=true end end
        for _,id in ipairs(own) do ours[id],others[id]=true,nil end
        at_end=owner(e,ours,others)(f.position[1],f.position[2],f.position[2])
    end
    if a and b then unlink(e,a,b) end
    local l=layout(s,q,a and stroke.slope(e,a,'in'),b and stroke.slope(e,b,'out'))
    local ties=mechanisms.ties(e)
    local ids,map=put(e,c,l.d)
    local first,last=map[s.entry.id],map[s.exit.id]
    if l.from[1]>q[1] then
        first=lead(e,first,q,l.a,doc.entry(find(e,first)),s.entry.slope,true)
    elseif a then set_end(find(e,first),true,q) end
    if l.rest[1]>l.to[1] then last=lead(e,last,doc.exit(find(e,last)),s.exit.slope,l.rest,l.b,false) end
    local rest=doc.exit(find(e,last))
    local d={rest[1]-q[1],rest[2]-q[2]}
    shift(e,set,d)
    -- Chains stay on their things, on whichever side of the new stretch these are now.
    local loose=mechanisms.retie(e,ties)
    if a then link(e,a,first) end
    if b then set_end(find(e,b),true,rest);link(e,last,b) end
    local note=string.format('Placed: %.0f m.',rest[1]-q[1])
    if b then note=note..' The course behind it moved on.' end
    if loose>0 then note=note..' '..mechanisms.let_go(loose) end
    -- It stays at the end of the course: as far from it as before, but on the last unbroken ground.
    if at_end then
        local chains=doc.run_chains(e,edit.run_of(e,last));local pts=chains[#chains].points
        local x,y=rest[1]-math.min(q[1]-f.position[1],(rest[1]-pts[1][1])/2),nil
        for i=2,#pts do
            local u,v=pts[i-1],pts[i]
            if v[1]-u[1]>1e-9 and x>=u[1] and x<=v[1] then local h=u[2]+(v[2]-u[2])*(x-u[1])/(v[1]-u[1]);if not y or h>y then y=h end end
        end
        if y then f.position={x,y};note=note..' FINISH moved to the new end.' end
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
        if c.ends then local next,prev=doc.links(c);c.ends[side]=(side=='entry' and next or prev)[at.id] end
        edit.remove(c,{at.id})
    end end
    shapes[c]=nil
end
-- A passage from chosen objects: their own copy, starting at 0,0. e is not changed. ends: see M.shape.
function M.from(e,ids,ends)
    local set,list={},{}
    for _,id in ipairs(ids) do set[id]=true end
    for _,o in ipairs(e.objects) do if set[o.id] then list[#list+1]=o.id end end
    if #list==0 then return nil,'Select objects first.' end
    local copy=doc.copy(e);local memory=stroke.remember(copy);local done,any={}
    for _,id in ipairs(list) do if doc.terrain(find(copy,id)) and not done[id] then for _,x in ipairs(edit.run_of(copy,id)) do done[x]=true end;edit.orient(copy,id);any=id end end
    if any and memory.list[1] then stroke.follow(copy,memory,any) end
    local c=edit.copy(copy,list)
    c.version,c.external_links,c.ends=M.VERSION,{},ends
    for _,o in ipairs(c.objects) do o.hidden,o.locked,o.path,o.pickup_id,o.indicator=nil,nil,nil,nil,nil end
    trim(c)
    local s=M.shape(c);shapes[c]=nil
    local p=s.entry and s.entry.p
    if not p then
        -- Without a road the passage stands on the ground below it: its left end counts.
        local x,y=s.box[1],s.box[3];local g=M.ground(e,{x,y},12);p={x,g and math.abs(g.q[1]-x)<1e-6 and g.q[2] or y}
    end
    for _,o in ipairs(copy.decorations and copy.decorations.items or {}) do if find(c,o.source) then
        o.hidden,o.locked=nil,nil;c.decorations=c.decorations or {};c.decorations[#c.decorations+1]=o
    end end
    local d={-p[1],-p[2]}
    for _,o in ipairs(c.objects) do edit.translate_object(o,d) end
    return c
end
-- The course from p to q as a passage: the road in between, cut where it has to be, and everything on it. e is not changed.
function M.cut(e,p,q,within)
    if p[1]>q[1] then p,q=q,p end
    local a,b=M.ground(e,p,within,'right'),M.ground(e,q,within,'left')
    -- At the end of a road the next one may begin without being connected.
    if a and not a.b then a=M.ground(e,a.q,.05,'right') or a end
    if b and not b.a then b=M.ground(e,b.q,.05,'left') or b end
    -- From the edge of a jump, or up to where one lands: a little more road, so that the stretch holds the whole jump.
    if a and not a.b and a.a then a=M.ground(e,{a.q[1]-M.LIP,a.q[2]-M.LIP*a.a},.5,'right') or a end
    if b and not b.a and b.b then b=M.ground(e,{b.q[1]+M.LIP,b.q[2]+M.LIP*b.b},.5,'left') or b end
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
    local again=M.ground(c,b.q,.05,'left')
    if not first or not again then return nil,'Drag from left to right along the course.' end
    local last,_,why=open(again)
    if why or not last then return nil,why or 'Drag further along the course.' end
    if memory.list[1] then stroke.follow(c,memory,first) end
    local ids,taken,rest,joined={},{},{},false
    local function take(id) ids[#ids+1]=id;taken[id]=true end
    local function within_range(id) local u,v=reach(find(c,id));return u>=x0-.05 and v<=x1+.05 end
    -- The road from p to q; hidden pieces stay out, as everywhere.
    local road={}
    for _,id in ipairs(edit.run_of(c,first)) do if id==first then joined=true end;if joined then road[#road+1]=id end;if id==last then break end end
    if road[#road]~=last then
        for _,id in ipairs(edit.run_of(c,last)) do road[#road+1]=id;if id==last then break end end
        for _,id in ipairs(road) do if not within_range(id) then return nil,'Drag along one road.' end end
    end
    for _,id in ipairs(road) do if not find(c,id).hidden then take(id) end end
    for _,run in ipairs(doc.runs(c)) do
        local inside=true
        for _,id in ipairs(run) do if taken[id] or find(c,id).hidden or not within_range(id) then inside=false end end
        for _,id in ipairs(run) do if inside then take(id) elseif not taken[id] then rest[id]=true end end
    end
    local belongs=owner(c,taken,rest,nil,true)
    for _,o in ipairs(c.objects) do if doc.outline(o) then
        local u,v=reach(o);local foot,top=height(o)
        if not o.hidden and within_range(o.id) and belongs((u+v)/2,foot,top,o.id) then take(o.id) else rest[o.id]=true end
    end end
    for _,o in ipairs(c.objects) do local at=o.position
        if at and not o.hidden and at[1]>=x0-.05 and at[1]<x1-.05 and belongs(math.max(at[1],x0),height(o)) then ids[#ids+1]=o.id end
    end
    local items=c.decorations and c.decorations.items or {}
    for i=#items,1,-1 do if items[i].hidden then table.remove(items,i) end end
    return M.from(c,ids,{entry=first,exit=last})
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
