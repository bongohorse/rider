-- Depth of course objects (#698): the tops and sides behind their flat pictures, drawn with the projection of the road
-- (docs/contracts/road-look.md). Pictures only: the front stays where the body is, nothing here touches physics.
-- M.shapes and M.faces are pure; everything after them feeds one mesh.
local kinds=require 'main.game.gadget_kinds'
local projection=require 'main.terrain_perspective.projection'
local M={DEEP=.5,STEPS=24,REPEAT=2,ROWS=8,Z=-.4,QUADS={24,96,320}}
-- Rows of main/gadgets/depth/sides.png (tools/art/gadgets.py, SIDES).
M.ROW={wood=0,metal=1,stone=2,rubber=3,glass=4,barrel=5,belt=6}
local CRATE={{-.6,-.6},{.6,-.6},{.6,.6},{-.6,.6}}
local GATE={{-.3,-1.5},{.3,-1.5},{.3,1.5},{-.3,1.5}}
-- What of an object has depth, one entry per body in the order of gadget_kinds.pieces, at its start: x, y, angle;
-- outline in body axes, counterclockwise, or a radius; row of the picture; deep in metres; reach around x, y.
local function reach(p)
    local r=p.radius or 0;for _,q in ipairs(p.corners or {}) do r=math.max(r,math.sqrt(q[1]^2+q[2]^2)) end
    p.reach=r+2;return p
end
function M.shapes(o)
    local k=o.kind and kinds.is(o.kind) and o.kind or o.type;local x,y=o.position[1],o.position[2]
    if k=='crate' then return {reach{x=x,y=y,angle=o.angle or 0,corners=CRATE,row='wood',deep=M.DEEP,alpha=1}} end
    if k=='gate' then return {reach{x=x,y=y+(o.initial_open and o.travel or 0),angle=0,corners=GATE,row='metal',deep=M.DEEP,alpha=1}} end
    local row=k=='box' and kinds.get(o,'material') or k=='barrel' and 'barrel' or k=='conveyor' and 'belt' or (k=='seesaw' or k=='bridge') and 'wood'
    if not row then return {} end
    local list={}
    for i,p in ipairs(kinds.pieces(o)) do list[i]=reach{x=p.x,y=p.y,angle=p.angle,corners=p.corners,radius=p.radius,row=row,deep=M.DEEP,alpha=row=='glass' and .55 or 1} end
    return list
end
-- Light from the upper left, as in every picture.
function M.light(nx,ny) return math.max(.42,.80+.30*ny-.17*nx) end
-- Adds the faces that can be seen of one shape: {x1,y1,x2,y2,x3,y3,x4,y4, u1,u2, light, row, alpha}, front edge first.
-- camera: {x,y} in metres, params: the look of the road.
function M.faces(out,shape,x,y,angle,camera,params)
    local c,s=math.cos(angle),math.sin(angle)
    local function side(ax,ay,bx,by,u,nx,ny)
        local cx,cy=projection.project(bx,by,shape.deep,camera,params)
        local dx,dy=projection.project(ax,ay,shape.deep,camera,params)
        -- Seen when the back edge comes out on the side the face looks to.
        if (cx+dx-ax-bx)*nx+(cy+dy-ay-by)*ny<=1e-4 then return end
        local length=math.sqrt((bx-ax)^2+(by-ay)^2)
        out[#out+1]={ax,ay,bx,by,cx,cy,dx,dy,u/M.REPEAT,(u+length)/M.REPEAT,M.light(nx,ny),M.ROW[shape.row],shape.alpha}
    end
    if shape.radius then
        local n,r=M.STEPS,shape.radius
        for i=1,n do
            local a,b=(i-1)/n*2*math.pi+angle,i/n*2*math.pi+angle;local m=(a+b)/2
            side(x+r*math.cos(a),y+r*math.sin(a),x+r*math.cos(b),y+r*math.sin(b),(i-1)/n*2*math.pi*r,math.cos(m),math.sin(m))
        end
        return out
    end
    local n,u=#shape.corners,0
    for i,p in ipairs(shape.corners) do
        local q=shape.corners[i%n+1];local dx,dy=q[1]-p[1],q[2]-p[2];local l=math.sqrt(dx*dx+dy*dy)
        local nx,ny=(dy*c+dx*s)/l,(dy*s-dx*c)/l
        side(x+p[1]*c-p[2]*s,y+p[1]*s+p[2]*c,x+q[1]*c-q[2]*s,y+q[1]*s+q[2]*c,u,nx,ny);u=u+l
    end
    return out
end
-- What stands behind goes first: the depth runs up the picture, so a lower object lies behind the one on top of it.
function M.order(list) table.sort(list,function(a,b) local p,q=a.y+.18*a.x,b.y+.18*b.x;if p~=q then return p<q end;return a.x<b.x end);return list end
local function scale() return sys.get_config_number('physics.scale',.01) end
local function streams()
    local t={};for i,v in ipairs({{'position',3},{'color',4},{'texcoord0',2}}) do t[i]={name=hash(v[1]),type=buffer.VALUE_TYPE_FLOAT32,count=v[2]} end
    return t
end
local CORNER={1,2,3,1,3,4}
local function upload(state,faces)
    local quads=M.QUADS[#M.QUADS];for _,n in ipairs(M.QUADS) do if n>=#faces then quads=n;break end end
    local k=scale();local b
    if state.quads and state.quads>=quads then b=resource.get_buffer(state.resource)
    else
        b=buffer.create(quads*6,streams());state.quads=quads;state.used=quads
        buffer.set_metadata(b,hash('AABB'),{-1e6,-1e6,-1,1e6,1e6,1},buffer.VALUE_TYPE_FLOAT32)
    end
    local position,color,uv=buffer.get_stream(b,'position'),buffer.get_stream(b,'color'),buffer.get_stream(b,'texcoord0')
    local count=math.min(#faces,state.quads)
    for i=1,count do
        local f=faces[i];local front=1-(f[12]*80+72)/640;local back=1-(f[12]*80+8)/640
        for j=1,6 do
            local v=CORNER[j];local n=(i-1)*6+j-1
            position[n*3+1],position[n*3+2],position[n*3+3]=f[v*2-1]/k,f[v*2]/k,0
            color[n*4+1],color[n*4+2],color[n*4+3],color[n*4+4]=f[11],f[11],f[11],f[13]
            uv[n*2+1]=(v==1 or v==4) and f[9] or f[10];uv[n*2+2]=v<=2 and front or back
        end
    end
    for n=count*18+1,state.used*18 do position[n]=0 end
    state.used=count
    if state.resource then resource.set_buffer(state.resource,b,{transfer_ownership=true})
    else
        state.resource=resource.create_buffer(state.path,{buffer=b,transfer_ownership=true})
        state.object=factory.create('#gadget_depth',vmath.vector3(0,0,M.Z));go.set(msg.url(nil,state.object,'mesh'),'vertices',state.resource)
    end
end
-- list: shapes of M.shapes at their present x, y and angle; road: the state of the road's meshes, prepared for this frame.
local function draw(self,list,road)
    local state=self.depth_mesh
    if #list==0 and not (state and state.used and state.used>0) then return end
    if not state then state={path='/gadget_depth/g'..self.session_generation..'.bufferc'};self.depth_mesh=state end
    local faces={};for _,e in ipairs(M.order(list)) do M.faces(faces,e,e.x,e.y,e.angle,road.look_camera,road.current_params) end
    if #faces>0 or state.resource and state.used>0 then upload(state,faces) end
    if html5 and sys.get_engine_info().is_debug and state.shown~=#faces then state.shown=#faces;html5.run('window.riderDepthFaces='..#faces) end
end
local function deep(road) return road and road.perspective and road.current_params and road.look_camera end
local function seen(view,e,x,y) return x>view[1]-e.reach and x<view[3]+e.reach and y>view[2]-e.reach and y<view[4]+e.reach end
-- Play, once per frame after the camera and the road. view: the visible part of the world in metres.
function M.update(self,view)
    local s,road=self.mechanisms,self.terrain_mesh
    if not (s and s.ready and deep(road)) then return end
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
    if s and s.resource then resource.release(s.resource);if remove then go.delete(s.object) end end
    self.depth_mesh,self.depth_things=nil,nil
end
return M
