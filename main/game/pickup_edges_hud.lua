-- #669: the off-screen pickup indicators of the native HUD (GUI side only; used by ui.gui_script).
-- One small pill per type (fuel, coins, gem): the pickup's own picture, the distance in metres and an arrow, on the
-- screen edge towards the nearest pickup ahead (#742). pickup_edges.lua chooses the pickups (controller side) and the
-- spots. Not a control: it takes no input.
local layout=require "main.game.layout"
local edges=require "main.game.pickup_edges"
local M={}
-- Local units in the left_top root, which the HUD scales to at least 1 CSS px per unit (as camera_hud).
M.W,M.H=92,34
local ICONS={fuel="fuel-canister",coin="coin",gem="wonder-gem"}
local TURN={right=0,top=90,left=180,bottom=270}
local function picture(texture,name,w,h)
    local n=layout.box(vmath.vector3(0,540,0),vmath.vector3(w,h,0),"left_top")
    gui.set_texture(n,texture);gui.play_flipbook(n,name);return n
end
function M.new()
    local h={items={}}
    for _,k in ipairs(edges.KINDS) do
        local i={bg=picture("effects","hint",M.W,M.H),icon=picture("gym",ICONS[k],26,26),arrow=picture("effects","hint-arrow",10,14)}
        i.text=layout.text(vmath.vector3(0,540,0),"","left_top");gui.set_font(i.text,"display");gui.set_scale(i.text,vmath.vector3(0.33,0.33,1))
        gui.set_pivot(i.text,gui.PIVOT_CENTER);gui.set_color(i.text,vmath.vector4(1,1,1,1))
        gui.set_outline(i.text,vmath.vector4(0,0,0,0));gui.set_shadow(i.text,vmath.vector4(0,0,0,0))
        i.nodes={i.bg,i.icon,i.arrow,i.text}
        for _,n in ipairs(i.nodes) do gui.set_visible(n,false) end
        h.items[k]=i
    end
    return h
end
-- Screen pixels per local unit (x, y) of the left_top root, from a node in it.
local function units(n)
    local p=gui.get_screen_position(n)
    local a,b=gui.screen_to_local(n,p),gui.screen_to_local(n,p+vmath.vector3(100,100,0))
    local ux,uy=math.abs(b.x-a.x),math.abs(b.y-a.y)
    if not (ux>0 and uy>0) then return nil end
    return 100/ux,100/uy
end
-- targets: the controller's list (nil hides all); area/screen: safe area and full screen; blocked: every control
-- and readout (screen rectangles); gap: clearance in screen pixels. Returns the placement (debug state).
function M.update(h,targets,area,screen,blocked,gap)
    local placed={}
    local first=h.items[edges.KINDS[1]]
    local ux,uy=units(first.bg)
    if targets and ux then placed=edges.place(area,screen,targets,M.W*ux,M.H*uy,blocked,gap) end
    local on={}
    for _,p in ipairs(placed) do
        if p.clear then
            on[p.kind]=true
            local i=h.items[p.kind]
            local origin=gui.screen_to_local(i.bg,vmath.vector3(p.left,p.top,0))
            gui.set_position(i.bg,origin+vmath.vector3(M.W/2,-M.H/2,0))
            -- The arrow sits on the outer side: left of the picture on the left edge, else at the right end.
            local left=p.edge=='left'
            gui.set_position(i.arrow,origin+vmath.vector3(left and 11 or M.W-11,-M.H/2,0));gui.set_euler(i.arrow,vmath.vector3(0,0,TURN[p.edge] or 0))
            gui.set_position(i.icon,origin+vmath.vector3(left and 32 or 19,-M.H/2,0))
            gui.set_position(i.text,origin+vmath.vector3(left and 64 or 53,-M.H/2-1,0))
            gui.set_text(i.text,p.metres..' m')
        end
    end
    for _,k in ipairs(edges.KINDS) do
        local i=h.items[k]
        for _,n in ipairs(i.nodes) do gui.set_visible(n,on[k] or false) end
    end
    h.placed=placed
    return placed
end
return M
