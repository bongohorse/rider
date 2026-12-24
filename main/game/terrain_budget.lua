-- Pure admission policy for the production depth renderer. No engine/physics mutation.
-- Limits are application headroom, not claims about physical GPU/process memory.
local M={MESHES=128,SPRITES=1024,LABELS=1024,INSTANCES=1024,
    PAYLOAD=1024*1024,CPU=16*1024*1024,PHYSICS_VERTICES=2048,RESERVE=64}
-- solids: the solid pieces to count (see M.solids); without it, the ones this level gets.
function M.measure(d,solids)
    local projected=M.COMPARISON or require('main.terrain_perspective.profile').enabled(d)
    -- #392: the textured route adds one float32 per uploaded vertex (52 B) and one retained Lua number
    -- (16 B: a Lua 5.1 array slot on HTML5; 8 B under LuaJIT).
    local textured=projected and require('main.terrain_perspective.material').spec_for(d)~=nil
    local stride,working=textured and 52 or projected and 48 or 36,textured and 576 or projected and 560 or 512
    local r={stride=stride,sections=0,vertices=0,segments=0,physics_vertices=0,physics_chains=0,hull_vertices=0,
        sprites=0,labels=#(d.labels or {}),largest_chain=0,largest_segments=0}
    for i,c in ipairs(d.chains) do
        local n=#c-1
        r.segments=r.segments+n;r.sections=r.sections+math.ceil(n/64)
        r.vertices=r.vertices+n*18+12
        local sides=d.two_sided and d.two_sided[i] and 2 or 1
        r.physics_vertices=r.physics_vertices+#c*sides;r.physics_chains=r.physics_chains+sides
        if n>r.largest_segments then r.largest_chain,r.largest_segments=i,n end
    end
    for _,h in ipairs(d.hulls or {}) do
        r.hull_vertices=r.hull_vertices+#h.vertices
    end
    -- The solid obstacle pieces, also on their own: the editor drops them before it gives up its mesh preview.
    r.solid_sections,r.solid_vertices=0,0
    for _,points in ipairs(solids or M.solids(d)) do r.solid_sections=r.solid_sections+1;r.solid_vertices=r.solid_vertices+(points-1)*18+12 end
    r.sections=r.sections+r.solid_sections;r.vertices=r.vertices+r.solid_vertices
    local mech=require('main.game.mechanism_data').cost(d.mechanisms)
    r.mechanism_bodies=mech.bodies;r.mechanism_shapes=mech.shapes;r.mechanism_joints=mech.joints
    r.physics_vertices=r.physics_vertices+r.hull_vertices+mech.vertices
    r.sprites=#(d.coins and d.coins.items or {})+r.hull_vertices+(d.finish and 1 or 0)+(d.seesaw and 1 or 0)
    if d.mechanisms then r.sprites=r.sprites+math.max(mech.sprites,4*#d.mechanisms.crates+4*#d.mechanisms.plates+5*#d.mechanisms.gates+mech.gadget_sprites) end
    r.decorations=#(d.decorations and d.decorations.items or {})
    r.sprites=r.sprites+r.decorations
    r.labels=r.labels+(d.finish and 1 or 0)
    if d.markers then
        local m=d.markers
        -- Same loop and major test as stations.decorate, including nonzero marker origins.
        for x=m.from_m,m.to_m,m.minor_m do
            r.sprites=r.sprites+1
            if math.abs(x/m.major_m-math.floor(x/m.major_m+0.5))<.001 then r.labels=r.labels+1 end
        end
    end
    if d.id and d.id:match('^straight') and not d.custom then r.sprites=r.sprites+48 end
    r.payload=r.vertices*stride
    -- Fit can activate everything; caching is a subset, never an extra two beyond all sections.
    r.visible_max=r.sections;r.allocated_max=r.sections;r.cached_max=math.min(2,r.sections)
    r.mesh_peak=2*r.sections -- retiring old + incoming, before end-of-frame deletion
    r.mesh_peak=r.mesh_peak+require('main.terrain_perspective.material').held_presets(d) -- hidden override chunks
    r.fences=#(d.decorations and d.decorations.fences or {})
    r.mesh_peak=r.mesh_peak+r.fences
    r.instances=r.sections+r.sprites+r.labels+r.fences+mech.plain+M.RESERVE
    -- One mesh for the depth of all course objects (gadget_depth.lua). A picture only: a course that needs every last
    -- place is not refused for it.
    r.depth=d.mechanisms and r.mesh_peak<M.MESHES and r.instances<M.INSTANCES and 1 or 0
    r.mesh_peak=r.mesh_peak+r.depth;r.instances=r.instances+r.depth
    -- Conservative CPU working envelope: retained editor arrays (including base colors),
    -- staging/replacement arrays, descriptors and two engine-owned buffer copies.
    r.cpu_estimate=r.vertices*working+r.physics_vertices*512+r.payload*2
    -- Pinned mesh-world VB freelist reuses handles but retains their uploaded size.
    -- Current editor planner emits <=96 intervals/section; one shared seed VB is extra.
    r.engine_pool_ceiling=(M.MESHES+1)*(96*18+12)*stride
    r.replacement_payload=2*r.payload
    return r
end
local function over(name,n,limit,fix)
    if n>limit then return string.format('Resource budget: %s needs %d; limit %d. %s',name,n,limit,fix) end
end
-- The first limit a measured level exceeds, or nil.
local function refusal(r)
    local target=string.format('Shorten or simplify chain %d (%d segments); keep sampling accuracy.',r.largest_chain,r.largest_segments)
    return over('mesh components at replacement peak',r.mesh_peak,M.MESHES,'Reduce separate terrain runs. '..target)
        or over('terrain vertex payload bytes at Fit',r.payload,M.PAYLOAD,target)
        or over('estimated CPU working bytes',r.cpu_estimate,M.CPU,'Reduce terrain/content; save separate courses. '..target)
        or over('physics vertices (two-sided copies and hulls included)',r.physics_vertices,M.PHYSICS_VERTICES,'Reduce runs, two-sided terrain or obstacles; split the course.')
        or over('sprites including vehicle/replay reserve',r.sprites+M.RESERVE,M.SPRITES,(r.decorations>0 and string.format('Remove decorations (%d placed), things that break (each reserves its pieces), obstacle edges or distance markers.',r.decorations) or 'Remove things that break (each reserves its pieces), obstacle edges or distance markers.'))
        or over('labels including reserve',r.labels+M.RESERVE,M.LABELS,'Remove labels or major distance markers.')
        or over('GameObjects including reserve',r.instances,M.INSTANCES,(r.decorations>0 and string.format('Remove decorations (%d placed), obstacle edges, labels or distance markers; split the course.',r.decorations) or 'Remove obstacle edges, labels or distance markers; split the course.'))
end
-- Obstacles are drawn as solid pieces (terrain_geometry.slab) on a level with a material. A level that only fits its
-- limits without them keeps the outlines it always had instead of being refused.
function M.solids(d)
    if not (M.COMPARISON or require('main.terrain_perspective.profile').enabled(d)) or not require('main.terrain_perspective.material').spec_for(d) then return {} end
    local slab,out=require('main.game.terrain_geometry').slab,{}
    for _,h in ipairs(d.hulls or {}) do local top=slab(h.vertices);if top then out[#out+1]=#top end end
    return #out>0 and not refusal(M.measure(d,out)) and out or {}
end
function M.check(d)
    local r=M.measure(d)
    local err=refusal(r)
    if err then return nil,err,r end
    return r
end
function M.preview(sections,vertices,sprites,labels,document)
    -- Edit updates can overlap old/new components. Leave START/FINISH/headroom independent.
    local projected=M.COMPARISON or require('main.terrain_perspective.profile').enabled({editor=document})
    -- Decorations are rebuilt whole, one copy at a time, so they count once.
    local placed,fences=0,0
    for _,o in ipairs(document and document.decorations and document.decorations.items or {}) do
        if type(o)=='table' and o.to then fences=fences+1 else placed=placed+1 end
    end
    return sections*2+fences<=M.MESHES and vertices*(projected and require('main.terrain_perspective.material').stride_for({editor=document}) or 36)<=M.PAYLOAD and
        2*sprites+placed+12<=M.SPRITES and 2*labels+4<=M.LABELS and
        2*(sections+sprites+labels)+placed+fences+16<=M.INSTANCES
end
return M
