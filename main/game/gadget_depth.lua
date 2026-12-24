-- Depth of course objects (#698): the tops and sides behind their flat pictures, drawn with the projection of the road
-- (docs/contracts/road-look.md). Pictures only: the front stays where the body is, nothing here touches physics.
-- M.shapes and M.faces are pure; everything after them feeds one mesh.
local kinds=require 'main.game.gadget_kinds'
local projection=require 'main.terrain_perspective.projection'
local M={DEEP=.5,STEPS=24,REPEAT=2,ROWS=8,Z=-.4,QUADS={24,96,320},CALM=60,TOUCH=1e-6}
-- Rows of main/gadgets/depth/sides.png (tools/art/gadgets.py, SIDES).
M.ROW={wood=0,metal=1,stone=2,rubber=3,glass=4,barrel=5,belt=6}
local CRATE={{-.6,-.6},{.6,-.6},{.6,.6},{-.6,.6}}
local GATE={{-.3,-1.5},{.3,-1.5},{.3,1.5},{-.3,1.5}}
-- What of an object has depth, one entry per body in the order of gadget_kinds.pieces, at its start: x, y, angle;
-- outline in body axes, counterclockwise, or a radius; row of the picture; deep in metres; size around x, y.
-- show='top': only the upper side (a conveyor lies in the road); 'long': no ends (planks meet end to end).
-- group: planks of one bridge never hide each other.
local function sized(p)
    local r=p.radius or 0;for _,q in ipairs(p.corners or {}) do r=math.max(r,math.sqrt(q[1]^2+q[2]^2)) end
    p.size=r;return p
end
function M.shapes(o)
    local k=o.kind and kinds.is(o.kind) and o.kind or o.type;local x,y=o.position[1],o.position[2]
    if k=='crate' then return {sized{x=x,y=y,angle=o.angle or 0,corners=CRATE,row='wood',deep=M.DEEP}} end
    if k=='gate' then return {sized{x=x,y=y+(o.initial_open and o.travel or 0),angle=0,corners=GATE,row='metal',deep=M.DEEP}} end
    local row=k=='box' and kinds.get(o,'material') or k=='barrel' and 'barrel' or k=='conveyor' and 'belt' or (k=='seesaw' or k=='bridge') and 'wood'
    if not row then return {} end
    local list={}
    for i,p in ipairs(kinds.pieces(o)) do
        list[i]=sized{x=p.x,y=p.y,angle=p.angle,corners=p.corners,radius=p.radius,row=row,deep=M.DEEP,show=k=='conveyor' and 'top' or k=='bridge' and 'long' or nil,group=k=='bridge' and list or nil}
    end
    return list
end
-- Light from the upper left, as in every picture.
function M.light(nx,ny) return math.max(.42,.80+.30*ny-.17*nx) end
-- Where the depth of every point runs to, and how much of the way it goes. Without perspective all depths are
-- parallel: a point very far away.
function M.vanishing(camera,params)
    local x,y=camera[1],camera[2];local ax,ay=projection.project(x,y,M.DEEP,camera,params);local bx=projection.project(x+1,y,M.DEEP,camera,params)
    local k=math.max(1e-6,1-(bx-ax));return x+(ax-x)/k,y+(ay-y)/k,k
end
-- Where a shape stands now: corners in e.at {x1,y1,x2,y2,...}, sides in e.side {nx,ny,c,...} (outward, nx*x+ny*y=c).
local function stand(e)
    if e.stood_x==e.x and e.stood_y==e.y and e.stood_angle==e.angle then return end
    e.stood_x,e.stood_y,e.stood_angle=e.x,e.y,e.angle
    if not e.corners then return end
    local at,side,c,s=e.at or {},e.side or {},math.cos(e.angle),math.sin(e.angle);e.at,e.side=at,side
    for i,p in ipairs(e.corners) do at[2*i-1],at[2*i]=e.x+p[1]*c-p[2]*s,e.y+p[1]*s+p[2]*c end
    local n,m=#at,0
    for i=1,n,2 do
        local x,y,j=at[i],at[i+1],(i+1)%n+1;local dx,dy=at[j]-x,at[j+1]-y;local l=math.sqrt(dx*dx+dy*dy)
        side[m+1],side[m+2],side[m+3]=dy/l,-dx/l,(dy*x-dx*y)/l;m=m+3
    end
end
-- The line that keeps p and q apart best, taken from the sides of p: how far apart, its normal away from p, its place.
local function apart(p,q)
    local at=q.at
    if p.radius then
        local x,y=q.x,q.y
        if at then local near=math.huge;for i=1,#at,2 do local d=(at[i]-p.x)^2+(at[i+1]-p.y)^2;if d<near then x,y,near=at[i],at[i+1],d end end end
        local dx,dy=x-p.x,y-p.y;local l=math.sqrt(dx*dx+dy*dy);if l==0 then return -math.huge,1,0,p.x end
        dx,dy=dx/l,dy/l;local c,gap=p.x*dx+p.y*dy+p.radius,math.huge
        if at then for i=1,#at,2 do gap=math.min(gap,dx*at[i]+dy*at[i+1]) end else gap=l+p.x*dx+p.y*dy-q.radius end
        return gap-c,dx,dy,c
    end
    local side,best,bx,by,bc=p.side,-math.huge,0,0,0
    for k=1,#side,3 do
        local nx,ny,c=side[k],side[k+1],side[k+2];local gap
        if at then gap=nx*at[1]+ny*at[2];for i=3,#at,2 do local v=nx*at[i]+ny*at[i+1];if v<gap then gap=v end end
        else gap=nx*q.x+ny*q.y-q.radius end
        if gap-c>best then best,bx,by,bc=gap-c,nx,ny,c end
    end
    return best,bx,by,bc
end
-- Whether a line keeps the ways of p and q apart, from their fronts to the place where their depths end: then they never
-- meet in the picture. Tried are the sides of both, the edges their corners draw and the line between two middles.
local function reach(e,nx,ny,vx,vy,deep)
    local to=nx*vx+ny*vy;local low,high=math.huge,-math.huge
    local function put(v,r) local w=v+(to-v)*deep;low,high=math.min(low,v-r,w-r*(1-deep)),math.max(high,v+r,w+r*(1-deep)) end
    if e.radius then put(nx*e.x+ny*e.y,e.radius) else local at=e.at;for i=1,#at,2 do put(nx*at[i]+ny*at[i+1],0) end end
    return low,high
end
local function clear(p,q,vx,vy,deep)
    local function line(nx,ny)
        local a,b=reach(p,nx,ny,vx,vy,deep);local c,d=reach(q,nx,ny,vx,vy,deep)
        return b<=c+M.TOUCH or d<=a+M.TOUCH
    end
    for i=1,2 do
        local e=i==1 and p or q
        if e.radius then
            local dx,dy=vx-e.x,vy-e.y;local l=math.sqrt(dx*dx+dy*dy)
            if l>e.radius then
                dx,dy=dx/l,dy/l;local a=e.radius/l;local b=math.sqrt(1-a*a)
                if line(dx*a-dy*b,dy*a+dx*b) or line(dx*a+dy*b,dy*a-dx*b) then return true end
            end
        else
            local side,at=e.side,e.at
            for k=1,#side,3 do if line(side[k],side[k+1]) then return true end end
            for k=1,#at,2 do local dx,dy=vx-at[k],vy-at[k+1];local l=math.sqrt(dx*dx+dy*dy);if l>0 and line(-dy/l,dx/l) then return true end end
        end
    end
    local dx,dy=q.x-p.x,q.y-p.y;local l=math.sqrt(dx*dx+dy*dy)
    return (p.radius or q.radius) and l>0 and line(dx/l,dy/l)
end
-- Whether a hides b where both lie behind one place of the picture. Looking there goes away from the vanishing point
-- (vx, vy), so of two things the one on its side of the line between them comes first.
function M.before(a,b,vx,vy)
    local g,x,y,c=apart(a,b);local h,u,v,d=apart(b,a)
    if g>=h then return x*vx+y*vy<c+g/2 end
    return u*vx+v*vy>=d+h/2
end
-- The order to draw in: what is hidden first. Far from the vanishing point first; of two whose sides meet in the
-- picture, the line between them decides. deep: how far a point goes towards the vanishing point, 0..1.
function M.order(list,vx,vy,deep)
    for _,e in ipairs(list) do
        e.far=(e.x-vx)^2+(e.y-vy)^2;e.hides,e.drawn=nil,nil;stand(e)
        local r=e.radius;local x0,y0,x1,y1=e.x-(r or 0),e.y-(r or 0),e.x+(r or 0),e.y+(r or 0)
        if not r then for i=1,#e.at,2 do local x,y=e.at[i],e.at[i+1];if x<x0 then x0=x end;if x>x1 then x1=x end;if y<y0 then y0=y end;if y>y1 then y1=y end end end
        -- With the place where its depth ends.
        e.x0,e.x1,e.y0,e.y1=math.min(x0,x0+(vx-x0)*deep),math.max(x1,x1+(vx-x1)*deep),math.min(y0,y0+(vy-y0)*deep),math.max(y1,y1+(vy-y1)*deep)
    end
    table.sort(list,function(a,b) if a.far~=b.far then return a.far>b.far end;return a.x<b.x end)
    for i,a in ipairs(list) do for j=i+1,#list do
        local b=list[j]
        if a.x0<b.x1 and b.x0<a.x1 and a.y0<b.y1 and b.y0<a.y1 and not (a.group and a.group==b.group) then
            local over,under=b,a;if M.before(a,b,vx,vy) then over,under=a,b end
            local h=over.hides;if h then h[#h+1]=under else over.hides={under} end
        end
    end end
    local out,ring={},false
    local function draw(e)
        if e.drawn then ring=ring or e.drawn=='open';return end
        e.drawn='open';if e.hides then for _,u in ipairs(e.hides) do draw(u) end end;e.drawn='done';out[#out+1]=e
    end
    for _,e in ipairs(list) do draw(e) end
    if not ring then return out end
    -- Things that hide each other in a ring: mostly some of them never meet, which only a closer look shows.
    for _,e in ipairs(list) do
        e.drawn=nil;local h=e.hides
        if h then for i=#h,1,-1 do if clear(e,h[i],vx,vy,deep) then table.remove(h,i) end end end
    end
    out={};for _,e in ipairs(list) do draw(e) end
    return out
end
local ROUND={};for i=0,M.STEPS do local a=i/M.STEPS*2*math.pi;ROUND[i]={math.cos(a),math.sin(a),math.cos(a+math.pi/M.STEPS),math.sin(a+math.pi/M.STEPS)} end
-- Adds the faces of one shape that can be seen to out[1..out.n], reusing its tables:
-- {x1,y1,x2,y2,x3,y3,x4,y4, u1,u2, light, row}, front edge first. camera: {x,y} in metres, params: the look of the road.
function M.faces(out,e,camera,params)
    out.n=out.n or 0
    local row,deep=M.ROW[e.row],e.deep
    local function side(ax,ay,bx,by,u,length,nx,ny)
        local cx,cy=projection.project(bx,by,deep,camera,params)
        local dx,dy=projection.project(ax,ay,deep,camera,params)
        -- Seen when the back edge comes out on the side the face looks to.
        if (cx+dx-ax-bx)*nx+(cy+dy-ay-by)*ny<=1e-4 then return end
        local f=out[out.n+1] or {};out.n=out.n+1;out[out.n]=f
        f[1],f[2],f[3],f[4],f[5],f[6],f[7],f[8]=ax,ay,bx,by,cx,cy,dx,dy
        f[9],f[10],f[11],f[12]=u/M.REPEAT,(u+length)/M.REPEAT,M.light(nx,ny),row
    end
    local c,s=math.cos(e.angle),math.sin(e.angle)
    if e.radius then
        local r=e.radius;local l=2*math.pi*r/M.STEPS
        for i=1,M.STEPS do
            local a,b=ROUND[i-1],ROUND[i]
            side(e.x+r*(a[1]*c-a[2]*s),e.y+r*(a[1]*s+a[2]*c),e.x+r*(b[1]*c-b[2]*s),e.y+r*(b[1]*s+b[2]*c),(i-1)*l,l,a[3]*c-a[4]*s,a[3]*s+a[4]*c)
        end
        return out
    end
    stand(e)
    local at,n,u,m=e.at,#e.at,0,0
    for i=1,n,2 do
        local x,y,j=at[i],at[i+1],(i+1)%n+1;local p,q,nx,ny=at[j],at[j+1],e.side[m+1],e.side[m+2];local l=(p-x)*-ny+(q-y)*nx
        local up=ny*c-nx*s -- how much this side looks up when the thing stands straight
        if not e.show or up>.5 or e.show=='long' and up<-.5 then side(x,y,p,q,u,l,nx,ny) end
        u=u+l;m=m+3
    end
    return out
end
local function scale() return sys.get_config_number('physics.scale',.01) end
local function streams()
    local t={};for i,v in ipairs({{'position',3},{'color',4},{'texcoord0',2}}) do t[i]={name=hash(v[1]),type=buffer.VALUE_TYPE_FLOAT32,count=v[2]} end
    return t
end
local CORNER={1,2,3,1,3,4}
local function upload(self,state,faces)
    local wanted=M.QUADS[#M.QUADS];for _,n in ipairs(M.QUADS) do if n>=faces.n then wanted=n;break end end
    -- Grows at once, shrinks after a calm second.
    state.calm=state.quads and wanted<state.quads and (state.calm or 0)+1 or 0
    local quads=state.quads and (wanted<=state.quads and state.calm<M.CALM) and state.quads or wanted
    local k,used=scale(),state.used or 0;local b
    if state.quads==quads then b=resource.get_buffer(state.resource)
    else
        b=buffer.create(quads*6,streams());used=quads
        buffer.set_metadata(b,hash('AABB'),{-1e6,-1e6,-1,1e6,1e6,1},buffer.VALUE_TYPE_FLOAT32)
    end
    local position,color,uv=buffer.get_stream(b,'position'),buffer.get_stream(b,'color'),buffer.get_stream(b,'texcoord0')
    local count=math.min(faces.n,quads)
    for i=1,count do
        local f=faces[i];local front=1-(f[12]*80+72)/640;local back=1-(f[12]*80+8)/640
        for j=1,6 do
            local v=CORNER[j];local n=(i-1)*6+j-1
            position[n*3+1],position[n*3+2],position[n*3+3]=f[v*2-1]/k,f[v*2]/k,0
            color[n*4+1],color[n*4+2],color[n*4+3],color[n*4+4]=f[11],f[11],f[11],1
            uv[n*2+1]=(v==1 or v==4) and f[9] or f[10];uv[n*2+2]=v<=2 and front or back
        end
    end
    for n=count*18+1,used*18 do position[n]=0 end
    if state.resource then resource.set_buffer(state.resource,b,{transfer_ownership=true})
    else
        -- A path is never used twice: an old handle keeps its resource alive until Lua collects it.
        self.depth_serial=(self.depth_serial or 0)+1
        state.resource=resource.create_buffer('/gadget_depth/g'..self.session_generation..'_'..self.depth_serial..'.bufferc',{buffer=b,transfer_ownership=true})
        state.object=factory.create('#gadget_depth',vmath.vector3(0,0,M.Z));go.set(msg.url(nil,state.object,'mesh'),'vertices',state.resource)
    end
    state.quads,state.used=quads,count
end
-- Nothing moved since the last picture: its numbers are the same.
local function same(state,list,road)
    local last,n,changed=state.last,0,false
    local function put(v) n=n+1;if last[n]~=v then last[n]=v;changed=true end end
    put(#list);put(road.look_camera[1]);put(road.look_camera[2]);for _,k in ipairs({'width','perspective','angle','mode'}) do put(road.current_params[k]) end
    -- The editor makes new entries when a setting changes, so the entry stands for its shape and material.
    for _,e in ipairs(list) do put(e);put(e.x);put(e.y);put(e.angle) end
    return not changed and not (state.calm and state.calm>0)
end
-- list: shapes of M.shapes at their present x, y and angle; road: the state of the road's meshes, prepared for this frame.
local function draw(self,list,road)
    local state=self.depth_mesh
    if #list==0 and not (state and state.used and state.used>0) then return end
    if not state then state={last={},faces={}};self.depth_mesh=state end
    if state.off or #list>0 and same(state,list,road) then return end
    local faces=state.faces;faces.n=0
    if #list>0 then for _,e in ipairs(M.order(list,M.vanishing(road.look_camera,road.current_params))) do M.faces(faces,e,road.look_camera,road.current_params) end
    else state.last={} end
    -- Pictures only: when the engine has no room for one more mesh, the course is played without depth.
    local ok,err=pcall(upload,self,state,faces)
    if not ok then
        state.off=true;if state.object then go.delete(state.object);state.object=nil end
        print('GADGET_DEPTH_OFF '..tostring(err))
    end
    local shown=state.off and 0 or faces.n
    if html5 and sys.get_engine_info().is_debug and state.shown~=shown then state.shown=shown;html5.run('window.riderDepthFaces='..shown) end
end
local function deep(road) return road and road.perspective and road.current_params and road.look_camera end
local function seen(view,e,x,y) local r=e.size+2;return x>view[1]-r and x<view[3]+r and y>view[2]-r and y<view[4]+r end
-- Play, once per frame after the camera and the road. view: the visible part of the world in metres.
function M.update(self,view)
    local s,road=self.mechanisms,self.terrain_mesh
    if not (s and s.ready) then return end
    if not deep(road) then draw(self,{},road);return end
    if not self.depth_things then
        local list={};self.depth_things=list
        for _,kind in ipairs({'crates','gates'}) do for _,o in ipairs(s[kind]) do local e=M.shapes(kind=='crates' and {type='crate',position=o.spec.position} or {type='gate',position=o.spec.position})[1];e.id=o.id;list[#list+1]=e end end
        for _,item in ipairs(s.gadgets and s.gadgets.items or {}) do for i,e in ipairs(M.shapes(item.spec)) do e.id,e.part=item.parts[i].id,item.parts[i];list[#list+1]=e end end
    end
    local k,near=scale(),{}
    for _,e in ipairs(self.depth_things) do if not (e.part and e.part.strength and e.part.strength.broken) then
        local p=go.get_position(e.id);e.x,e.y=p.x*k,p.y*k
        if seen(view,e,e.x,e.y) then local q=go.get_rotation(e.id);e.angle=2*math.atan2(q.z,q.w);near[#near+1]=e end
    end end
    draw(self,near,road)
end
-- Edit: records of editor_view.lua, whose depth list is M.shapes of what is shown.
function M.edit(self,records,road,view)
    local near={}
    if deep(road) then for _,r in pairs(records) do if r.depth and not r.hidden then
        for _,e in ipairs(r.depth) do if seen(view,e,e.x,e.y) then near[#near+1]=e end end
    end end end
    draw(self,near,road)
end
function M.final(self,remove)
    local s=self.depth_mesh
    if s and s.resource then resource.release(s.resource);if remove and s.object then go.delete(s.object) end end
    if s and s.shown and html5 then html5.run('window.riderDepthFaces=0') end
    self.depth_mesh,self.depth_things=nil,nil
end
return M
