-- Anchor panel roots; keep every child in the same uniformly scaled local space.
-- Anchoring each child separately scales its position by the full axis ratio,
-- while FIT scales its size uniformly: tracks/knobs/bars then disagree at 20:9.
local M={}
local specs={
    right_top={960,540,gui.ANCHOR_RIGHT,gui.ANCHOR_TOP},
    right_bottom={960,0,gui.ANCHOR_RIGHT,gui.ANCHOR_BOTTOM},
    left_top={0,540,gui.ANCHOR_LEFT,gui.ANCHOR_TOP},
    left_bottom={0,0,gui.ANCHOR_LEFT,gui.ANCHOR_BOTTOM},
    top={480,540,gui.ANCHOR_NONE,gui.ANCHOR_TOP},
    bottom={480,0,gui.ANCHOR_NONE,gui.ANCHOR_BOTTOM},
    centre={480,270,gui.ANCHOR_NONE,gui.ANCHOR_NONE}}
-- created: every node this module made (roots included), for the HUD node budget (#443).
function M.init() M.roots={};M.nodes={};M.parents={};M.text_nodes={};M.authored_scales={};M.ems={};M.created=0 end
local function group(name)
    if M.roots[name] then return M.roots[name] end
    local s=specs[name]
    -- right_top_inset (#678): the whole top-right group starts lower, below the HTML5 play bar; children keep
    -- their authored positions relative to the group (M.position).
    local dy=name=='right_top' and M.right_top_inset or 0
    local root=gui.new_box_node(vmath.vector3(s[1],s[2]-dy,0),vmath.vector3(1,1,0))
    M.created=M.created+1
    gui.set_color(root,vmath.vector4(0,0,0,0))
    gui.set_xanchor(root,s[3]);gui.set_yanchor(root,s[4])
    M.roots[name]=root
    return root
end
function M.position(node,pos)
    local s=specs[M.parents[node]]
    gui.set_position(node,vmath.vector3(pos.x-s[1],pos.y-s[2],pos.z))
end
local function attach(node,pos,name)
    name=name or (pos.x>=640 and (pos.y>=260 and 'right_top' or 'right_bottom')
        or pos.x<=320 and (pos.y>=260 and 'left_top' or 'left_bottom')
        or pos.y>=400 and 'top' or pos.y<=40 and 'bottom' or 'centre')
    gui.set_parent(node,group(name),false)
    M.created=M.created+1
    M.parents[node]=name;M.nodes[#M.nodes+1]=node
    M.position(node,pos)
    return node
end
function M.visible(visible)
    for _,node in ipairs(M.nodes) do gui.set_visible(node,visible) end
end
-- font: "default" (the built-in font, 14 units per em) or "display" (display.font, 48 units).
local EM={default=14,display=48}
function M.text(pos,value,name,font)
    local n=attach(gui.new_text_node(pos,value),pos,name)
    M.text_nodes[#M.text_nodes+1]=n
    if font then gui.set_font(n,font);M.ems[n]=EM[font] end
    return n
end
function M.readable(css_per_unit)
    -- FIT alone makes phone text tiny: at least 11 CSS px per em.
    for _,n in ipairs(M.text_nodes) do
        local factor=gui.get_scale(M.roots[M.parents[n]]).x
        local minimum=11/((M.ems[n] or EM.default)*math.max(0.01,css_per_unit*factor))
        local s=M.authored_scales[n]
        if not s then s=gui.get_scale(n);M.authored_scales[n]=s end
        gui.set_scale(n,vmath.vector3(math.max(s.x,minimum),math.max(s.y,minimum),1))
    end
end
function M.box(pos,size,name) return attach(gui.new_box_node(pos,size),pos,name) end
return M
