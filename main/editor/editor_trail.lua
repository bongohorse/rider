-- #179: draws the way of the last run (main/game/drive_trail.lua) in the edit world: one mesh for the line, a ring where the
-- buggy takes off, a dot where it lands and a red dot where it crashed. View only: it takes no picks and is no part of the
-- course. The shader keeps the width in screen pixels, so zooming changes one constant and no vertex.
local editor=require 'main.editor.editor'
local doc=require 'main.editor.editor_doc'
local trail=require 'main.game.drive_trail'
local M={LINE=2.6,DOT=7,Z=5}
local ROAD,AIR,CRASH={.55,.86,1},{1,.84,.2},{1,.3,.26}
function M.current()
    if not editor.show_path or not editor.doc then return nil end
    return trail.of(editor.opened,editor.compiled,doc.course_changed)
end
-- Whether a run of this document can be shown at all (the button).
function M.known() return editor.doc and trail.of(editor.opened,editor.compiled,doc.course_changed)~=nil end
-- What the path says at a place: the jump there, or the speed. cursor in metres, px in pixels, s: the screen mapping, u: the
-- free area of the editor, reach in pixels, brief: jumps only.
function M.text(cursor,px,s,u,reach,brief)
    local a,stale=M.current()
    if not a or not s or px[1]<u.x0 or px[1]>u.x1 or px[2]<u.y0 or px[2]>u.y1 then return '' end
    local i=trail.near(a,cursor[1],cursor[2],reach/math.abs(s.ppm_x))
    local text=i and trail.describe(a,i,brief)
    return text and text..(stale and ' (before your last changes)' or '') or ''
end
-- For the browser test (debug builds).
function M.published()
    local a,stale=M.current()
    if not a then return {known=M.known() or false,drawn=editor.path_drawn or 0} end
    local n=#a.x
    return {known=true,stale=stale,drawn=editor.path_drawn or 0,points=n,length=a.length,first={a.x[1],a.y[1]},last={a.x[n],a.y[n]},jumps=a.jumps,crash=a.crash or false}
end
-- Vertices as flat lists: place in metres, offset in pixels, half width in pixels, 1 for a ring, color. Pure.
function M.vertices(a)
    local out={n=0}
    local function put(x,y,ox,oy,half,ring,c)
        local n=out.n;out.n=n+1
        for k,v in ipairs({x,y,ox,oy,half,ring,c[1],c[2],c[3]}) do out[n*9+k]=v end
    end
    local n=#a.x
    local nx,ny={},{}
    for i=1,n do
        local p,q=math.max(1,i-1),math.min(n,i+1)
        local dx,dy=a.x[q]-a.x[p],a.y[q]-a.y[p];local l=math.sqrt(dx*dx+dy*dy)
        -- Standing still or turning back on the spot has no direction: keep the last one.
        if l>1e-6 then nx[i],ny[i]=-dy/l,dx/l else nx[i],ny[i]=nx[i-1] or 0,ny[i-1] or 1 end
    end
    local h=M.LINE
    for i=2,n do
        local c=a.air[i] and a.air[i]==a.air[i-1] and AIR or ROAD
        local p,q=i-1,i
        for _,v in ipairs({{p,h},{p,-h},{q,-h},{p,h},{q,-h},{q,h}}) do local k=v[1];put(a.x[k],a.y[k],nx[k]*v[2],ny[k]*v[2],h,0,c) end
    end
    local function dot(p,ring,c)
        local d=M.DOT
        for _,v in ipairs({{-d,-d},{d,-d},{d,d},{-d,-d},{d,d},{-d,d}}) do put(p[1],p[2],v[1],v[2],d,ring,c) end
    end
    for _,j in ipairs(a.jumps) do if j.from then dot(j.from,1,AIR) end;dot(j.to,0,AIR) end
    if a.crash then dot(a.crash,0,CRASH) end
    return out
end
local function build(self,a)
    local list=M.vertices(a)
    if list.n==0 then return nil end
    local k=sys.get_config_number('physics.scale',.01)
    local b=buffer.create(list.n,{{name=hash('position'),type=buffer.VALUE_TYPE_FLOAT32,count=3},{name=hash('color'),type=buffer.VALUE_TYPE_FLOAT32,count=4},{name=hash('texcoord0'),type=buffer.VALUE_TYPE_FLOAT32,count=2}})
    buffer.set_metadata(b,hash('AABB'),{-1e6,-1e6,-1,1e6,1e6,1},buffer.VALUE_TYPE_FLOAT32)
    local position,color,offset=buffer.get_stream(b,'position'),buffer.get_stream(b,'color'),buffer.get_stream(b,'texcoord0')
    for i=0,list.n-1 do
        local v=i*9
        position[i*3+1],position[i*3+2],position[i*3+3]=list[v+1]/k,list[v+2]/k,list[v+5]
        offset[i*2+1],offset[i*2+2]=list[v+3],list[v+4]
        color[i*4+1],color[i*4+2],color[i*4+3],color[i*4+4]=list[v+7],list[v+8],list[v+9],list[v+6]
    end
    -- A path is never used twice: an old handle keeps its resource alive until Lua collects it.
    self.trail_serial=(self.trail_serial or 0)+1
    local r={run=a,vertices=list.n}
    r.resource=resource.create_buffer('/drive_trail/t'..self.session_generation..'_'..self.trail_serial..'.bufferc',{buffer=b,transfer_ownership=true})
    r.object=factory.create('#drive_trail',vmath.vector3(0,0,M.Z))
    r.url=msg.url(nil,r.object,'mesh');go.set(r.url,'vertices',r.resource)
    return r
end
function M.final(self,remove)
    local r=self.trail_mesh
    if not r then return end
    if r.resource then resource.release(r.resource) end
    if remove and r.object then go.delete(r.object) end
    self.trail_mesh=nil
end
function M.update(self)
    local a,stale=M.current()
    local r=self.trail_mesh
    if r and r.run~=a then M.final(self,true);r=nil end
    if a and not r and self.trail_off~=a then
        -- A picture only: without room for one more mesh the editor works without it.
        local ok,made=pcall(build,self,a)
        if ok then r=made;self.trail_mesh=r else self.trail_off=a;print('DRIVE_TRAIL_OFF '..tostring(made)) end
    end
    editor.path_drawn=r and r.vertices or 0
    if not r then return end
    local s=editor.screen
    if not s or s.ppm_x==0 then return end
    -- Engine units per pixel; pixels follow the size of the editor's own handles.
    local unit=(editor.ui_scale or 1)/(math.abs(s.ppm_x)*sys.get_config_number('physics.scale',.01))
    local alpha=stale and .4 or 1
    if r.unit~=unit or r.alpha~=alpha then
        r.unit,r.alpha=unit,alpha
        go.set(r.url,'trail',vmath.vector4(unit,alpha,0,0))
    end
end
return M
