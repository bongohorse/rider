-- A new course that can be driven and drawn on at once: a world (sky and matching ground), a flat stretch, START and
-- FINISH. "Empty" stays doc.blank: nothing but the origin.
local doc=require 'main.editor.editor_doc'
local material=require 'main.terrain_perspective.material'
local backgrounds=require 'main.backgrounds.source'
local M={WORLDS=backgrounds.PRESETS,GROUND={-10,60},FINISH=55}
local known={};for _,id in ipairs(M.WORLDS) do known[id]=true end
function M.document(id,name,world)
    if not known[world] then return nil,'Unknown world '..tostring(world) end
    local d=doc.blank(id,name);local e=d.editor
    e.objects={{id='o1',type='line',points={{M.GROUND[1],0},{M.GROUND[2],0}}}};e.next_id=2
    e.start={position={0,-doc.VEHICLE[3]+.1},speed=0};e.finish={position={M.FINISH,0},direction=1}
    local ok,err=doc.set_material(e,{version=material.MATERIAL_VERSION,preset=world})
    if not ok then return nil,err end
    local b=backgrounds.defaults(world)
    -- The nearest layer runs across the buggy; a course switches it on when it wants it.
    b.layers[6].visible=false
    ok,err=doc.set_backgrounds(e,b)
    if not ok then return nil,err end
    return d
end
return M
