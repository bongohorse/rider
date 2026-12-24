-- Terrain by dragging (#562-#564): a stroke of the mouse becomes an ordinary curve piece, and a brush softens the
-- terrain it passes. Pure, in metres; the caller runs it inside editor.commit (one Undo step, refused as a whole).
-- Only the part between the two ends of the stroke changes: what lies before and after keeps its points.
local doc=require 'main.editor.editor_doc'
local edit=require 'main.editor.editor_edit'
local decorations=require 'main.decorations.source'
-- STEP: distance of the points a stroke is worked with. BLEND: the length over which a stroke that starts or ends on
-- terrain runs into it. MIN_LENGTH: shorter strokes are refused. DEVIATION: the largest distance the finished curve may
-- have from the smoothed stroke outside the blends (the fit gets this minus the sampling tolerance). MERGE: pieces are
-- joined into one curve only below this number of compiled points (a curve may have 2048). NEAR: ground beyond an end
-- of the stroke that is replaced with it lies at most this far above or below the stroke.
local M={STEP=.25,BLEND=2,MIN_LENGTH=1,DEVIATION={min=.05,max=.25},RADIUS={min=1,max=8,start=2.5},MERGE=1200,NEAR=5}
local function dist(a,b) return math.sqrt((a[1]-b[1])^2+(a[2]-b[2])^2) end
local function clamp(v,a,b) return math.max(a,math.min(b,v)) end
local function ease(t) t=clamp(t,0,1);return t*t*(3-2*t) end
local function find(e,id) for i,o in ipairs(e.objects) do if o.id==id then return o,i end end end
local function unit(x,y) local l=math.sqrt(x*x+y*y);if l<1e-9 then return nil end;return {x/l,y/l} end

-- Left to right without turning back: terrain has one direction (loops are for the Curve tool).
function M.tidy(samples)
    local n=#samples
    if n<2 then return {} end
    local a,b,d=1,n,1
    if samples[n][1]<samples[1][1] then a,b,d=n,1,-1 end
    local out={}
    for i=a,b,d do
        local p,q=samples[i],out[#out]
        if not q or p[1]>q[1]+.01 then out[#out+1]={p[1],p[2]} end
    end
    return out
end
local function lengths(pts)
    local s={0}
    for i=2,#pts do s[i]=s[i-1]+dist(pts[i-1],pts[i]) end
    return s
end
-- Points every `step` along the line, both ends included.
function M.resample(pts,step)
    if #pts<2 then return pts,{0} end
    local s=lengths(pts);local total=s[#s];local n=math.max(1,math.floor(total/step+.5))
    local out,at={},{};local j=1
    for i=0,n do
        local want=total*i/n
        while j<#pts-1 and s[j+1]<want do j=j+1 end
        local l=s[j+1]-s[j];local t=l>0 and clamp((want-s[j])/l,0,1) or 0
        out[i+1]={pts[j][1]+(pts[j+1][1]-pts[j][1])*t,pts[j][2]+(pts[j+1][2]-pts[j][2])*t};at[i+1]=want
    end
    out[1]={pts[1][1],pts[1][2]};out[n+1]={pts[#pts][1],pts[#pts][2]}
    return out,at
end
-- A weighted mean over the neighbours (evenly spaced points). The window shrinks towards the ends, which stay in place.
function M.soften(pts,step,sigma)
    local n=#pts;local reach=math.ceil(3*sigma/step);local w={}
    for k=0,reach do w[k]=math.exp(-.5*(k*step/sigma)^2) end
    local out={}
    for i=1,n do
        local r=math.min(reach,i-1,n-i);local x,y,sum=pts[i][1]*w[0],pts[i][2]*w[0],w[0]
        for k=1,r do x=x+(pts[i-k][1]+pts[i+k][1])*w[k];y=y+(pts[i-k][2]+pts[i+k][2])*w[k];sum=sum+2*w[k] end
        out[i]={x/sum,y/sum}
    end
    return out
end
-- What a stroke will become, before it is fitted: also the live preview. sigma: how much hand tremor is taken out.
function M.stroke(samples,sigma)
    local pts=M.tidy(samples)
    if #pts<2 then return nil end
    pts=M.resample(pts,M.STEP)
    return M.soften(pts,M.STEP,sigma)
end

-- One cubic per part, as few as the tolerance allows (least squares for the two handle lengths, split at the worst point).
local function bezier(p0,p1,p2,p3,t)
    local u=1-t;local a,b,c,d=u*u*u,3*u*u*t,3*u*t*t,t*t*t
    return a*p0[1]+b*p1[1]+c*p2[1]+d*p3[1],a*p0[2]+b*p1[2]+c*p2[2]+d*p3[2]
end
local function handles(pts,s,i,j,t0,t1)
    local p0,p3=pts[i],pts[j];local l=s[j]-s[i]
    local c00,c01,c11,x0,x1=0,0,0,0,0
    for k=i+1,j-1 do
        local t=(s[k]-s[i])/l;local u=1-t;local b0,b1,b2,b3=u*u*u,3*u*u*t,3*u*t*t,t*t*t
        local ax,ay,bx,by=t0[1]*b1,t0[2]*b1,-t1[1]*b2,-t1[2]*b2
        local rx,ry=pts[k][1]-p0[1]*(b0+b1)-p3[1]*(b2+b3),pts[k][2]-p0[2]*(b0+b1)-p3[2]*(b2+b3)
        c00=c00+ax*ax+ay*ay;c01=c01+ax*bx+ay*by;c11=c11+bx*bx+by*by;x0=x0+ax*rx+ay*ry;x1=x1+bx*rx+by*ry
    end
    local det=c00*c11-c01*c01;local a,b=l/3,l/3
    if math.abs(det)>1e-12 then
        local u,v=(x0*c11-x1*c01)/det,(c00*x1-c01*x0)/det
        if u>l*.05 and v>l*.05 and u<l and v<l then a,b=u,v end
    end
    return a,b
end
-- Anchors through pts within tol; t0, t1: directions (unit vectors) the ends must have, or nil to follow the points.
function M.fit(pts,tol,t0,t1)
    local s=lengths(pts);local n=#pts
    local function direction(i)
        if i==1 and t0 then return t0 end
        if i==n and t1 then return t1 end
        local a,b=pts[math.max(1,i-2)],pts[math.min(n,i+2)]
        return unit(b[1]-a[1],b[2]-a[2]) or {1,0}
    end
    local list={{p={pts[1][1],pts[1][2]},["in"]={0,0},out={0,0},mode='smooth'}}
    local function add(i,j)
        local d0,d1=direction(i),direction(j)
        local a,b=handles(pts,s,i,j,d0,d1)
        local p0,p3=pts[i],pts[j]
        -- Handles that do not pass each other in x: a part from left to right never turns back.
        local wide,both=p3[1]-p0[1],a*d0[1]+b*d1[1]
        if wide>0 and d0[1]>=0 and d1[1]>=0 and both>wide then a,b=a*wide/both,b*wide/both end
        local p1,p2={p0[1]+d0[1]*a,p0[2]+d0[2]*a},{p3[1]-d1[1]*b,p3[2]-d1[2]*b}
        local worst,at=0,nil
        for k=i+1,j-1 do
            local x,y=bezier(p0,p1,p2,p3,(s[k]-s[i])/(s[j]-s[i]));local d=math.sqrt((x-pts[k][1])^2+(y-pts[k][2])^2)
            if d>worst then worst,at=d,k end
        end
        if worst>tol and j-i>2 then
            at=clamp(at,i+1,j-1);add(i,at);add(at,j);return
        end
        list[#list].out={d0[1]*a,d0[2]*a}
        list[#list+1]={p={p3[1],p3[2]},["in"]={-d1[1]*b,-d1[2]*b},out={0,0},mode='smooth'}
    end
    add(1,n)
    return list
end

-- The nearest visible terrain within tol of p: id, j and i (part and segment in it), k (the segment in the piece's
-- path), t (0..1 on it), q (the point), forward (it runs to the right there).
function M.locate(e,p,tol,only)
    local best
    for _,o in ipairs(e.objects) do if doc.terrain(o) and not o.hidden and (not only or only[o.id]) then
        local before=0
        for j,pts in ipairs(doc.parts(o)) do
            for i=1,#pts-1 do
                local a,b=pts[i],pts[i+1];local dx,dy=b[1]-a[1],b[2]-a[2];local l=dx*dx+dy*dy
                local t=l>0 and clamp(((p[1]-a[1])*dx+(p[2]-a[2])*dy)/l,0,1) or 0
                local q={a[1]+dx*t,a[2]+dy*t};local d=dist(p,q)
                if d<=tol and (not best or d<best.d-1e-9 or d<best.d+1e-9 and dx>0 and not best.forward) then best={id=o.id,j=j,i=i,k=before+i,t=t,q=q,d=d,forward=dx>0} end
            end
            before=before+#pts
        end
    end end
    return best
end
-- Makes the piece at a located point a curve with an anchor there. Returns its index.
local function anchor_at(e,at)
    edit.to_curve(e,at.id)
    local a=find(e,at.id).anchors;local q=at.q
    for i,x in ipairs(a) do if dist(x.p,q)<.02 then return i end end
    local best,bi,bt=math.huge,1,0
    for i=1,#a-1 do
        local p0,p3=a[i].p,a[i+1].p;local p1,p2={p0[1]+a[i].out[1],p0[2]+a[i].out[2]},{p3[1]+a[i+1]["in"][1],p3[2]+a[i+1]["in"][2]}
        local function d(t) local x,y=bezier(p0,p1,p2,p3,t);return (x-q[1])^2+(y-q[2])^2 end
        for k=0,32 do local v=d(k/32);if v<best then best,bi,bt=v,i,k/32 end end
        if bi==i then
            local lo,hi=math.max(0,bt-1/32),math.min(1,bt+1/32)
            for _=1,30 do local u,v=lo+(hi-lo)/3,hi-(hi-lo)/3;if d(u)<d(v) then hi=v else lo=u end end
            bt=(lo+hi)/2;best=d(bt)
        end
    end
    -- A straight piece is cut where the point lies, so its height stays exact.
    if a[bi].mode=='corner' and a[bi+1].mode=='corner' then bt=dist(a[bi].p,q)/dist(a[bi].p,a[bi+1].p) end
    if bt<1e-6 then return bi elseif bt>1-1e-6 then return bi+1 end
    return assert(edit.insert_anchor(e,at.id,bi,bt))
end
-- Prefabs under the stroke become plain pieces first; the located points are looked up again on them. A prefab with a
-- jump becomes unconnected pieces: `split` lists them in order.
local function plain(e,ats)
    local only,split,changed={},{},false
    for _,at in ipairs(ats) do
        only[at.id]=true
        if find(e,at.id).type=='prefab' then
            local ids,err=edit.convert_prefab(e,at.id)
            if not ids then return nil,err end
            for _,id in ipairs(ids) do only[id]=true end
            changed,split[at.id]=true,ids
        end
    end
    if not changed then return ats,split end
    local out={}
    for i,at in ipairs(ats) do out[i]=M.locate(e,at.q,.3,only);if not out[i] then return nil,'The ground changed under the stroke.' end end
    return out,split
end
-- The direction the terrain has at anchor i of a piece: arriving (side "in") or leaving (side "out").
local function direction(e,id,i,side)
    local a=find(e,id).anchors;local h=a[i][side]
    local v=side=='in' and unit(-h[1],-h[2]) or unit(h[1],h[2])
    if v then return v end
    local other=side=='in' and a[i-1] or side=='out' and a[i+1]
    if other then
        if side=='in' then return unit(a[i].p[1]-other.p[1],a[i].p[2]-other.p[2]) end
        return unit(other.p[1]-a[i].p[1],other.p[2]-a[i].p[2])
    end
    local next,prev=doc.links(e);local n=side=='in' and prev[id] or side=='out' and next[id]
    if not n then return nil end
    local pts=doc.path(find(e,n))
    if side=='in' then return unit(pts[#pts][1]-pts[#pts-1][1],pts[#pts][2]-pts[#pts-1][2]) end
    return unit(pts[2][1]-pts[1][1],pts[2][2]-pts[1][2])
end
-- Position of a located point on its run, for comparing two of them.
local function before(run,a,b)
    local ia,ib;for i,id in ipairs(run) do if id==a.id then ia=i end;if id==b.id then ib=i end end
    if ia~=ib then return ia<ib end
    if a.k~=b.k then return a.k<b.k end
    return a.t<b.t
end
local function in_run(e,a,b) for _,id in ipairs(edit.run_of(e,a.id)) do if id==b.id then return true end end return false end
local function height(pts,x)
    local lo,hi=1,#pts
    while hi-lo>1 do local m=math.floor((lo+hi)/2);if pts[m][1]<=x then lo=m else hi=m end end
    local a,b=pts[lo],pts[hi]
    return a[2]+(b[2]-a[2])*clamp((x-a[1])/math.max(1e-9,b[1]-a[1]),0,1)
end
-- Everything of the run after (side 1) or before (side -1) a point lies along the stroke: the stroke replaces it.
local function covered(e,at,side,stroke)
    local x0,x1=stroke[1][1],stroke[#stroke][1]
    local run=edit.run_of(e,at.id);local own
    for i,id in ipairs(run) do if id==at.id then own=i end end
    for i=side>0 and own or 1,side>0 and #run or own do
        local pts=doc.path(find(e,run[i]));local a,b=1,#pts
        if i==own then if side>0 then a=at.k+1 else b=at.k end end
        for k=a,b do
            local p=pts[k]
            if p[1]<x0-.02 or p[1]>x1+.02 or math.abs(p[2]-height(stroke,p[1]))>M.NEAR then return false end
        end
    end
    return true
end
local function zero(h) return h[1]==0 and h[2]==0 end
local function joint(p,i,o) return {p={p[1],p[2]},["in"]={i[1],i[2]},out={o[1],o[2]},mode=not zero(i) and not zero(o) and 'smooth' or zero(i) and zero(o) and 'corner' or 'free',cut=true} end
-- The finished anchors of a piece. A straight stretch between two corners is one chord, however long; next to a joint
-- (marked `cut`) it would be sampled every half metre. A corner close to the joint keeps the rest of it one chord.
local function finished(list)
    local out={}
    for i,a in ipairs(list) do
        local b=list[i-1]
        if b and zero(b.out) and zero(a["in"]) and dist(a.p,b.p)>2*M.STEP and (a.cut and b.mode=='corner' or b.cut and a.mode=='corner') then
            local p,q=a.p,b.p;if not a.cut then p,q=q,p end
            local t=M.STEP/dist(p,q);out[#out+1]={p={p[1]+(q[1]-p[1])*t,p[2]+(q[2]-p[2])*t},["in"]={0,0},out={0,0},mode='corner'}
        end
        out[#out+1]=a
    end
    for _,a in ipairs(out) do a.cut=nil end
    return out
end
local function link(e,from,to) e.connections[#e.connections+1]={from=from,to=to} end
local function text(v)
    if type(v)~='table' then return tostring(v) end
    local k={};for n in pairs(v) do k[#k+1]=n end
    table.sort(k,function(a,b) return tostring(a)<tostring(b) end)
    for i,n in ipairs(k) do k[i]=tostring(n)..'='..text(v[n]) end
    return '{'..table.concat(k,',')..'}'
end
local function same_look(a,b)
    return text(a.road_look)==text(b.road_look) and (b.name==nil or a.name==b.name)
end
-- Moves both ends of pts onto q0 and q1 (or leaves them, nil). The shift fades out over M.BLEND, further if it goes far
-- sideways; the result never runs back. nil: too little is left between the two ends.
local function blend(pts,q0,q1)
    local s=lengths(pts);local total,n=s[#s],#pts
    local a,b=q0 or pts[1],q1 or pts[n]
    local u,v={a[1]-pts[1][1],a[2]-pts[1][2]},{b[1]-pts[n][1],b[2]-pts[n][2]}
    local r0,r1=math.min(total/2,math.max(M.BLEND,4*math.abs(u[1]))),math.min(total/2,math.max(M.BLEND,4*math.abs(v[1])))
    if b[1]-a[1]<math.max(M.MIN_LENGTH/2,(pts[n][1]-pts[1][1])/2) then return nil end
    local out={{a[1],a[2]}}
    for i=2,n-1 do
        local w0,w1=1-ease(s[i]/r0),1-ease((total-s[i])/r1)
        local x=pts[i][1]+u[1]*w0+v[1]*w1
        if x>out[#out][1]+.02 and x<b[1]-.02 then out[#out+1]={x,pts[i][2]+u[2]*w0+v[2]*w1} end
    end
    out[#out+1]={b[1],b[2]}
    return out
end
-- Decorations stand on a piece at a distance from its start. remember: where on the ground they stand before a change;
-- follow: the same places afterwards, on the run of `id` or a piece a prefab left behind a jump. Where the ground is new they keep their x.
local function remember(e)
    local list,parts,was,known={},{},{},{}
    for _,o in ipairs(e.objects) do known[o.id]=true end
    for _,o in ipairs(e.decorations and e.decorations.items or {}) do
        local id=o.source;local piece=find(e,id)
        if piece and doc.terrain(piece) then
            if not parts[id] then parts[id],was[id]=doc.parts(piece),text(piece) end
            local function spot(d) local x,y=decorations.resolve(parts[id],math.min(d,decorations.length(parts[id])),0,false);return x and {x,y} end
            if o.distance<=decorations.length(parts[id])+1e-6 then list[#list+1]={o=o,a=spot(o.distance),b=o.to and spot(o.to)} end
        end
    end
    return {list=list,was=was,known=known}
end
local function follow(e,memory,id)
    if #memory.list==0 then return end
    local run,parts,same=edit.run_of(e,id),{},{}
    local listed={};for _,x in ipairs(run) do listed[x]=true end
    for _,o in ipairs(e.objects) do if not memory.known[o.id] and not listed[o.id] and doc.terrain(o) then run[#run+1]=o.id end end
    local function parts_of(x) if not parts[x] then parts[x]=doc.parts(find(e,x)) end;return parts[x] end
    -- The place on piece x that is closest to p, or with `level` the closest one straight above or below it: distance, gap.
    local function spot(x,p,level)
        local best,gap,before=nil,math.huge,0
        for _,pts in ipairs(parts_of(x)) do for i=1,#pts-1 do
            local a,b=pts[i],pts[i+1];local dx,dy=b[1]-a[1],b[2]-a[2];local l=math.sqrt(dx*dx+dy*dy)
            if l>0 then
                local t=clamp(((p[1]-a[1])*dx+(p[2]-a[2])*dy)/(l*l),0,1)
                if level then t=dx~=0 and (p[1]-a[1])/dx or -1 end
                if t>=0 and t<=1 then
                    local d=dist(p,{a[1]+dx*t,a[2]+dy*t})
                    if d<gap then best,gap=before+l*t,d end
                end
                before=before+l
            end
        end end
        return best,gap
    end
    local function at(own,p)
        local ids={};if find(e,own) then ids[1]=own end
        for _,x in ipairs(run) do if x~=own then ids[#ids+1]=x end end
        for _,try in ipairs({{near=.02},{near=math.huge,level=true},{near=math.huge}}) do
            local id_,d_,g_
            for i,x in ipairs(ids) do
                local d,g=spot(x,p,try.level)
                if d and g<=try.near and (not g_ or g<g_-1e-6) then id_,d_,g_=x,d,g end
                if i==1 and x==own and try.near==.02 and d_ then break end
            end
            if d_ then return id_,d_ end
        end
    end
    for _,m in ipairs(memory.list) do
        local o=m.o;local own=o.source;local piece=find(e,own)
        if same[own]==nil then same[own]=piece~=nil and text(piece)==memory.was[own] end
        if not same[own] then
            local x,d=at(own,m.a)
            if o.to and x then
                local y,t=at(own,m.b)
                local function index(v) for i,w in ipairs(run) do if v==w then return i end end return 0 end
                if x==y then d,t=math.min(d,t),math.max(d,t)
                else
                    -- A fence belongs to one piece: it keeps its longer part.
                    if index(x)>index(y) then x,d,y,t=y,t,x,d end
                    local rest=decorations.length(parts_of(x))-d
                    if rest>=t then t=d+rest else x,d=y,0 end
                end
                if t-d>.01 then o.source,o.distance,o.to=x,d,t end
            elseif x then o.source,o.distance=x,d end
        end
    end
end
-- Puts pts (left to right) into the level. from, to: located points where it joins terrain, or nil for a free end; what
-- lies between them is replaced, neither side moves. Returns the id of the piece that holds the new part.
local function place(e,pts,from,to,tol)
    local before_a,before_b=from and edit.run_of(e,from.id),to and edit.run_of(e,to.id)
    local ats,split=plain(e,from and to and {from,to} or {from or to})
    if not ats then return nil,split end
    if from then from,to=ats[1],ats[2] else to=ats[1] end
    local ib=to and anchor_at(e,to);local ia
    if from then
        local count=#(find(e,from.id).anchors or {});ia=anchor_at(e,from)
        if to and from.id==to.id then
            if #find(e,from.id).anchors>count then ib=ib+1 end
            if ib<=ia then return nil,'Drag further along the track.' end
        end
    end
    local a,b=from and find(e,from.id),to and find(e,to.id)
    local p0,p1=a and a.anchors[ia].p,b and b.anchors[ib].p
    pts=blend(pts,p0,p1)
    if not pts then return nil,'Drag further along the track.' end
    local new=M.fit(pts,tol,a and direction(e,a.id,ia,'in'),b and direction(e,b.id,ib,'out'))
    local out,list=function(i) return new[i].out end,{}
    local function keep(src,i,j) for k=i,j do list[#list+1]=src[k] end end
    local function inner(i,j) for k=i,j do list[#list+1]=new[k] end end
    local gone={}
    if a and b and a.id==b.id then
        keep(a.anchors,1,ia-1);list[#list+1]=joint(p0,a.anchors[ia]["in"],out(1));inner(2,#new-1)
        list[#list+1]=joint(p1,new[#new]["in"],a.anchors[ib].out);keep(a.anchors,ib+1,#a.anchors);a.anchors=finished(list)
        return a.id
    end
    local next=doc.links(e)
    -- The rest of the run beyond a joined end goes, up to the other end if that is on the same run.
    local listed={}
    local function rest(run,own,other,side)
        local all,at={},nil
        for _,id in ipairs(run) do for _,x in ipairs(split[id] or {id}) do all[#all+1]=x;if x==own then at=#all end end end
        for i=at+side,side>0 and #all or 1,side do
            if all[i]==other then break end
            if not listed[all[i]] then listed[all[i]]=true;gone[#gone+1]=all[i] end
        end
    end
    if a then rest(before_a,a.id,b and b.id,1) end
    if b then rest(before_b,b.id,a and a.id,-1) end
    for _,id in ipairs(gone) do if find(e,id).hidden then return nil,'A hidden piece lies under the stroke. Show it first, or end the stroke before it.' end end
    if not b then
        keep(a.anchors,1,ia-1);list[#list+1]=joint(p0,a.anchors[ia]["in"],out(1));inner(2,#new);a.anchors=finished(list)
        edit.remove(e,gone);return a.id
    end
    if not a then
        inner(1,#new-1);list[#list+1]=joint(p1,new[#new]["in"],b.anchors[ib].out);keep(b.anchors,ib+1,#b.anchors);b.anchors=finished(list)
        edit.remove(e,gone);return b.id
    end
    -- Two pieces: one curve if nothing tells them apart, else two that stay connected.
    local after=next[b.id]
    keep(a.anchors,1,ia-1);list[#list+1]=joint(p0,a.anchors[ia]["in"],out(1));inner(2,#new-1)
    if ib==#b.anchors or same_look(a,b) and #doc.path(a)+#doc.path(b)<M.MERGE then
        list[#list+1]=joint(p1,new[#new]["in"],b.anchors[ib].out);keep(b.anchors,ib+1,#b.anchors);a.anchors=finished(list)
        gone[#gone+1]=b.id;edit.remove(e,gone)
        for i=#e.connections,1,-1 do if e.connections[i].from==a.id then table.remove(e.connections,i) end end
        if after then link(e,a.id,after) end
    else
        list[#list+1]=new[#new];a.anchors=finished(list)
        local kept={joint(p1,{0,0},b.anchors[ib].out)};for k=ib+1,#b.anchors do kept[#kept+1]=b.anchors[k] end;b.anchors=finished(kept)
        edit.remove(e,gone)
        for i=#e.connections,1,-1 do local c=e.connections[i];if c.from==a.id or c.to==b.id then table.remove(e.connections,i) end end
        link(e,a.id,b.id)
    end
    return a.id
end
-- Opens the run at a located point (it runs to the right there): the ids of the pieces that end and start there, still
-- connected; nil on a side where the run has none. A piece is only turned into a curve if it has to be cut.
function M.part(e,at)
    local next,prev=doc.links(e);local o=find(e,at.id)
    if dist(doc.entry(o),at.q)<.02 then return prev[o.id],o.id elseif dist(doc.exit(o),at.q)<.02 then return o.id,next[o.id] end
    local ats,err=plain(e,{at})
    if not ats then return nil,nil,err end
    at=ats[1];local i=anchor_at(e,at);next,prev=doc.links(e)
    if i==1 then return prev[at.id],at.id elseif i==#find(e,at.id).anchors then return at.id,next[at.id] end
    return at.id,assert(edit.split_curve(e,at.id,i))
end
-- The slope with which a piece starts (side "out") or arrives (side "in") at its end; nil if it is a wall there.
function M.slope(e,id,side)
    local o=find(e,id);local u
    if o.type=='curve' then u=direction(e,id,side=='in' and #o.anchors or 1,side)
    else local p=doc.path(o);local i=side=='in' and #p-1 or 1;u=unit(p[i+1][1]-p[i][1],p[i+1][2]-p[i][2]) end
    return u and u[1]>.3 and u[2]/u[1] or nil
end
M.remember,M.follow,M.joint,M.finished=remember,follow,joint,finished
local function fit_tolerance(deviation) return clamp(deviation,M.DEVIATION.min,M.DEVIATION.max)-doc.SAMPLING.tolerance end
-- A finished stroke. opts: snap (metres within which an end joins terrain, nil: never), sigma, deviation.
-- Returns the id of the piece, a note, or nil and the reason.
function M.draw(e,samples,opts)
    local pts=M.stroke(samples,opts.sigma)
    if not pts or lengths(pts)[#pts]<M.MIN_LENGTH then return nil,'Hold the mouse button and drag to draw the ground.' end
    local memory,turned=remember(e),{}
    local function join(p)
        local at=opts.snap and M.locate(e,p,opts.snap)
        if at and not at.forward then
            local was={ids={},objects={},connections={}}
            for _,id in ipairs(edit.run_of(e,at.id)) do was.ids[id]=true;was.objects[id]=doc.copy(find(e,id)) end
            for _,c in ipairs(e.connections) do if was.ids[c.from] then was.connections[#was.connections+1]={from=c.from,to=c.to} end end
            turned[#turned+1]=was
            edit.orient(e,at.id);at=M.locate(e,p,opts.snap)
        end
        return at and at.forward and at or nil,at and at.q
    end
    local from,q0=join(pts[1]);local to,q1=join(pts[#pts])
    -- The end may have turned the run the start lies on.
    if from then from=M.locate(e,pts[1],opts.snap);if not from.forward then from=nil end end
    if from and to and in_run(e,from,to) then
        if not before(edit.run_of(e,from.id),from,to) then from,to=nil,nil end
    else
        if from and not covered(e,from,1,pts) then from=nil end
        if to and not covered(e,to,-1,pts) then to=nil end
    end
    -- A run that the stroke only touches stays exactly as it was drawn; the last copy may be of a turned run, so the first wins.
    for k=#turned,1,-1 do local was=turned[k];if not (from and was.ids[from.id]) and not (to and was.ids[to.id]) then
        for i,o in ipairs(e.objects) do if was.ids[o.id] then e.objects[i]=was.objects[o.id] end end
        for i=#e.connections,1,-1 do if was.ids[e.connections[i].from] then table.remove(e.connections,i) end end
        for _,c in ipairs(was.connections) do e.connections[#e.connections+1]=c end
    end end
    local id,err
    pts=blend(pts,not from and q0 or nil,not to and q1 or nil)
    if not pts then return nil,'Drag further along the track.' end
    if from or to then
        id,err=place(e,pts,from,to,fit_tolerance(opts.deviation))
        if not id then return nil,err end
        follow(e,memory,id)
    else
        -- A free piece only touches the ground, like a ramp standing on it.
        id=edit.new_id(e)
        e.objects[#e.objects+1]={id=id,type='curve',anchors=M.fit(pts,fit_tolerance(opts.deviation))}
    end
    return id,from and to and 'Replaced the ground between both ends of the stroke.' or (from or to) and 'Joined to the ground.' or 'New ground of its own.'
end

-- The ground around a located point that is one unbroken line: pieces with their points and where along it they lie.
-- A hidden piece ends it: the brush never changes what is not seen.
local function stretch(e,at)
    local list,hit
    for _,id in ipairs(edit.run_of(e,at.id)) do
        local hidden=find(e,id).hidden
        if hidden then if hit then return list,hit end;list=nil end
        for j,pts in ipairs(hidden and {} or doc.parts(find(e,id))) do
            if not list or j>1 then
                if hit then return list,hit end
                list={len=0}
            end
            local s=lengths(pts);local piece={id=id,j=j,pts=pts,s=s,from=list.len,to=list.len+s[#s]}
            list[#list+1]=piece;list.len=piece.to
            if id==at.id and j==at.j then hit=piece end
        end
    end
    return list,hit
end
local function position(piece,at) return piece.from+piece.s[at.i]+(piece.s[at.i+1]-piece.s[at.i])*at.t end
local function along(pts,s,want)
    local lo,hi=1,#pts
    while hi-lo>1 do local m=math.floor((lo+hi)/2);if s[m]<=want then lo=m else hi=m end end
    local l=s[hi]-s[lo];local t=l>0 and clamp((want-s[lo])/l,0,1) or 0
    return {pts[lo][1]+(pts[hi][1]-pts[lo][1])*t,pts[lo][2]+(pts[hi][2]-pts[lo][2])*t}
end
local function point(list,want)
    for i,piece in ipairs(list) do if want<=piece.to or i==#list then return along(piece.pts,piece.s,want-piece.from) end end
end
-- What the brush makes of the ground between two cursor points: the softened points, else nil and the reason; also the
-- live preview. The third result holds what M.smooth needs.
function M.softened(e,p,q,radius)
    local at=M.locate(e,p,radius) or M.locate(e,q,radius)
    if not at then return nil,'Drag the brush along the ground.' end
    local list,piece=stretch(e,at);local a=position(piece,at);local b=a
    local other=M.locate(e,q,radius)
    if other then for _,x in ipairs(list) do if x.id==other.id and x.j==other.j then b=position(x,other) end end end
    if a>b then a,b=b,a end
    a,b=math.max(0,a-radius),math.min(list.len,b+radius)
    -- No slivers: an end close to a joint lies on it.
    for _,x in ipairs(list) do
        if math.abs(a-x.from)<.1 then a=x.from end
        if math.abs(b-x.to)<.1 then b=x.to end
    end
    if b-a<.5 then return nil,'This piece is too short to smooth.' end
    local n=math.max(4,math.floor((b-a)/M.STEP+.5));local step=(b-a)/n;local sigma=radius/2;local reach=math.ceil(3*sigma/step)
    local line,first={},0
    for k=-reach,n+reach do
        local s=a+k*step
        if s>-1e-9 and s<list.len+1e-9 then line[#line+1]=point(list,s);if k==0 then first=#line end end
    end
    local soft=M.soften(line,step,sigma);local out,at_s,moved={},{},0
    for k=0,n do
        local w=ease(math.min(k,n-k)*step/math.min(radius,(b-a)/2));local u,v=line[first+k],soft[first+k]
        local x={u[1]+(v[1]-u[1])*w,u[2]+(v[2]-u[2])*w}
        moved=math.max(moved,dist(x,u));out[k+1],at_s[k+1]=x,k*step
    end
    return out,nil,{list=list,a=a,b=b,s=at_s,moved=moved}
end
-- The brush, released. Every piece keeps its id, name, look and place in the run; only points under the brush change.
function M.smooth(e,p,q,radius)
    local pts,err,plan=M.softened(e,p,q,radius)
    if not pts then return nil,err end
    if plan.moved<.005 then return nil,'This part is smooth already.' end
    local memory=remember(e)
    local function touched() local t={};for _,x in ipairs(plan.list) do if x.to>plan.a+1e-6 and x.from<plan.b-1e-6 then t[#t+1]=x end end;return t end
    local again
    for _,x in ipairs(touched()) do if find(e,x.id).type=='prefab' then
        local ids,why=edit.convert_prefab(e,x.id);if not ids then return nil,why end
        again=true
    end end
    if again then pts,err,plan=M.softened(e,p,q,radius);if not pts then return nil,err end end
    local a,b,list=plan.a,plan.b,touched()
    local function value(s) return along(pts,plan.s,s-a) end
    local function slope(s) local u,v=value(s-.1),value(s+.1);return unit(v[1]-u[1],v[2]-u[2]) end
    local work={}
    -- First cut and ask for directions, then write: a joint's direction depends on both of its pieces.
    for i,x in ipairs(list) do
        local w={id=x.id,lo=math.max(a,x.from),hi=math.min(b,x.to)}
        local function located(s) return {id=x.id,q=point(plan.list,s)} end
        edit.to_curve(e,x.id);local list_a=find(e,x.id).anchors
        w.ib=w.hi>=x.to-1e-9 and #list_a or anchor_at(e,located(w.hi))
        local count=#list_a
        w.ia=w.lo<=x.from+1e-9 and 1 or anchor_at(e,located(w.lo));w.ib=w.ib+#list_a-count
        if w.ib<=w.ia then return nil,'This part cannot be smoothed.' end
        work[i]=w
    end
    for i,w in ipairs(work) do
        w.d0=i==1 and direction(e,w.id,w.ia,'in') or i>1 and slope(w.lo) or nil
        w.d1=i==#work and direction(e,w.id,w.ib,'out') or i<#work and slope(w.hi) or nil
    end
    for i,w in ipairs(work) do
        local old=find(e,w.id).anchors
        local line={i==1 and old[w.ia].p or value(w.lo)}
        for k,s in ipairs(plan.s) do if a+s>w.lo+.02 and a+s<w.hi-.02 then line[#line+1]=pts[k] end end
        line[#line+1]=i==#work and old[w.ib].p or value(w.hi)
        local new=M.fit(line,.02,w.d0,w.d1);local made={}
        for k=1,w.ia-1 do made[k]=old[k] end
        made[#made+1]=joint(line[1],old[w.ia]["in"],new[1].out)
        for k=2,#new-1 do made[#made+1]=new[k] end
        made[#made+1]=joint(line[#line],new[#new]["in"],old[w.ib].out)
        for k=w.ib+1,#old do made[#made+1]=old[k] end
        find(e,w.id).anchors=finished(made)
    end
    follow(e,memory,work[1].id)
    return work[1].id
end
return M
