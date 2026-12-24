local socket=require 'socket'
-- Editor A1b: fixed-size desktop chrome. A fixed pool is reused between the inspector and every
-- modal/list; disabling a node never frees its budget. Coordinates here are canvas pixels, top-left.
local M={BOXES=128,TEXTS=128}
local function colour(hex,a)
    local n=tonumber(hex,16)
    return vmath.vector4(math.floor(n/65536)/255,math.floor(n/256)%256/255,n%256/255,a or 1)
end
M.c={canvas=colour('101e26'),panel=colour('192c36'),control=colour('223b47'),border=colour('35515f'),
    text=colour('edf4f6'),secondary=colour('b0c3cc'),active=colour('8de0c5'),hover=colour('d5f3e9'),
    selected=colour('ffc66d'),connected=colour('72dbe9'),error=colour('ff9298')}
local C=M.c
-- Code-native 24 px line icons: no font-dependent Unicode glyphs or external artwork.
local ICONS={
 eye={{2,12,7,7},{7,7,17,7},{17,7,22,12},{22,12,17,17},{17,17,7,17},{7,17,2,12},{10,10,14,10},{14,10,14,14},{14,14,10,14},{10,14,10,10}},
 eye_off={{2,12,7,7},{7,7,17,7},{17,7,22,12},{22,12,17,17},{17,17,7,17},{7,17,2,12},{3,3,21,21}},
 lock={{5,10,19,10},{19,10,19,21},{19,21,5,21},{5,21,5,10},{8,10,8,5},{8,5,11,2},{11,2,15,3},{15,3,16,6},{16,6,16,10},{12,14,12,17}},
 unlock={{5,10,19,10},{19,10,19,21},{19,21,5,21},{5,21,5,10},{8,10,8,5},{8,5,11,2},{11,2,15,3},{15,3,16,6},{12,14,12,17}},
 new={{5,3,15,3},{15,3,20,8},{20,8,20,21},{20,21,5,21},{5,21,5,3},{15,3,15,8},{15,8,20,8},{8,14,17,14},{12,10,12,18}},
 open={{3,7,10,7},{10,7,12,10},{12,10,21,10},{3,7,3,21},{3,21,19,21},{19,21,22,12},{22,12,7,12},{7,12,3,21}},
 import={{12,3,12,16},{7,11,12,16},{12,16,17,11},{3,16,3,21},{3,21,21,21},{21,21,21,16}},
 export={{12,17,12,3},{7,8,12,3},{12,3,17,8},{3,16,3,21},{3,21,21,21},{21,21,21,16}},
 undo={{9,4,3,10},{3,10,9,16},{3,10,15,10},{15,10,20,14},{20,14,20,20}},
 redo={{15,4,21,10},{21,10,15,16},{21,10,9,10},{9,10,4,14},{4,14,4,20}},
 play={{6,3,21,12},{21,12,6,21},{6,21,6,3}},
 tool_select={{5,3,20,14},{20,14,13,15},{13,15,10,22},{10,22,5,3}},
 tool_draw={{4,20,7,13},{7,13,17,3},{17,3,21,7},{21,7,11,17},{11,17,4,20}},
 tool_curve={{3,20,7,10},{7,10,12,5},{12,5,18,7},{18,7,21,18}},
 tool_pen={{2,20,7,20},{7,20,11,13},{11,13,15,13},{15,13,18,20},{18,20,22,20},{12,10,18,2},{18,2,21,5},{21,5,14,11},{14,11,12,10}},
 tool_smooth={{2,16,8,16},{8,16,12,12},{12,12,16,16},{16,16,22,16},{4,8,8,4},{8,4,12,3},{12,3,16,4},{16,4,20,8}},
 tool_prefab={{3,7,12,3},{12,3,21,7},{21,7,21,18},{21,18,12,22},{12,22,3,18},{3,18,3,7},{3,7,12,12},{12,12,21,7},{12,12,12,22}},
 tool_start={{5,22,5,3},{5,3,20,3},{20,3,20,12},{20,12,5,12}},
 tool_finish={{5,22,5,3},{5,3,20,3},{20,3,20,12},{20,12,5,12},{10,3,10,12},{15,3,15,12},{5,7,20,7}},
 tool_crate={{3,3,21,3},{21,3,21,21},{21,21,3,21},{3,21,3,3},{5,5,19,19},{5,19,19,5}},
 tool_plate={{2,17,22,17},{22,17,22,21},{22,21,2,21},{2,21,2,17},{12,2,12,13},{8,9,12,13},{12,13,16,9}},
 tool_gate={{3,22,3,2},{3,2,21,2},{21,2,21,22},{7,6,7,22},{12,6,12,22},{17,6,17,22}},
 tool_fuel={{6,4,16,4},{16,4,20,8},{20,8,20,22},{20,22,4,22},{4,22,4,8},{4,8,6,4},{7,12,17,12},{7,12,17,20},{17,12,7,20}},
 tool_gem={{12,1,22,10},{22,10,12,23},{12,23,2,10},{2,10,12,1},{2,10,22,10}},
 tool_coin={{12,2,19,5},{19,5,22,12},{22,12,19,19},{19,19,12,22},{12,22,5,19},{5,19,2,12},{2,12,5,5},{5,5,12,2},{12,7,12,17}},
 tool_label={{3,5,21,5},{12,5,12,21},{7,21,17,21}},
 tool_pan={{3,12,21,12},{12,3,12,21},{3,12,7,8},{3,12,7,16},{21,12,17,8},{21,12,17,16},{12,3,8,7},{12,3,16,7},{12,21,8,17},{12,21,16,17}},
 view_fit={{3,9,3,3},{3,3,9,3},{15,3,21,3},{21,3,21,9},{21,15,21,21},{21,21,15,21},{9,21,3,21},{3,21,3,15}},
 view_centre={{12,2,12,8},{12,16,12,22},{2,12,8,12},{16,12,22,12},{8,8,16,8},{16,8,16,16},{16,16,8,16},{8,16,8,8}},
 view_bounds={{3,3,21,3},{21,3,21,21},{21,21,3,21},{3,21,3,3}},
 view_start={{5,22,5,3},{5,3,20,3},{20,3,20,12},{20,12,5,12}},
 view_test={{12,3,19,6},{19,6,22,12},{22,12,19,19},{19,19,12,22},{12,22,5,19},{5,19,2,12},{2,12,5,6},{5,6,12,3},{12,6,12,12},{12,12,17,15}},
 view_ghost={{3,16,5,8},{5,8,18,8},{18,8,22,16},{22,16,3,16},{6,16,6,20},{6,20,9,20},{9,20,9,16},{16,16,16,20},{16,20,19,20},{19,20,19,16}},
}
local THUMBS={flat={{0,12,42,12}},ramp={{0,20,42,0}},step={{0,20,20,20},{20,20,20,0},{20,0,42,0}},
            gap={{0,4,12,4},{30,4,42,4}},kicker={{0,20,16,0},{30,12,42,12}},
            platform={{0,20,0,0},{0,0,42,0},{42,0,42,20},{42,20,0,20}},
            wave={{0,12,7,1},{7,1,14,1},{14,1,28,22},{28,22,35,22},{35,22,42,12}}}
-- Reuse the icon masks for prefab previews: one pooled quad per thumbnail, not one per edge.
for kind,paths in pairs(THUMBS) do
    local lines={}
    for _,p in ipairs(paths) do lines[#lines+1]={p[1]*.5+1,p[2]*.5+6,p[3]*.5+1,p[4]*.5+6} end
    ICONS['thumb_'..kind]=lines
end
-- Gameplay tools (O2 added Crate, Plate and Gate) bake control and icon into one 36 x 32 quad, so the
-- eight tiles take fewer pooled boxes than the five separate control + icon pairs did (Codex a10d648).
local TILES={tool_start=true,tool_finish=true,tool_coin=true,tool_gem=true,tool_fuel=true,tool_crate=true,tool_plate=true,tool_gate=true}
local function inside(r,x,y) return r and x and y and x>=r.x and x<=r.x+r.w and y>=r.y and y<=r.y+r.h end
function M.init()
    -- Three tiny code-native UI masks, uploaded once. Direct textures avoid sampling adjacent
    -- atlas frames when a solid panel is stretched to the viewport size.
    assert(gui.new_texture('editor_solid',1,1,'rgba',string.char(255,255,255,255),false))
    for _,spec in ipairs({{'editor_control',16},{'editor_ring',32}}) do
        local bytes={};local size=spec[2]
        for y=0,size-1 do for x=0,size-1 do
            local alpha
            if spec[1]=='editor_ring' then
                local r=math.sqrt((x-15.5)^2+(y-15.5)^2)
                alpha=math.max(0,math.min(1,math.min(r-10,15.5-r)))
            else
                local dx=math.max(3.5-x,0,x-11.5);local dy=math.max(3.5-y,0,y-11.5)
                alpha=math.max(0,math.min(1,4.5-math.sqrt(dx*dx+dy*dy)))
            end
            local v=math.floor(alpha*255);bytes[#bytes+1]=string.char(v,v,v,v)
        end end
        assert(gui.new_texture(spec[1],size,size,'rgba',table.concat(bytes),false))
    end
    for name,segments in pairs(ICONS) do
        local bytes={}
        for y=0,23 do for x=0,23 do
            local distance=100
            for _,v in ipairs(segments) do
                local dx,dy=v[3]-v[1],v[4]-v[2]
                local t=math.max(0,math.min(1,((x-v[1])*dx+(y-v[2])*dy)/(dx*dx+dy*dy)))
                distance=math.min(distance,math.sqrt((x-v[1]-t*dx)^2+(y-v[2]-t*dy)^2))
            end
            local a=math.floor(255*math.max(0,math.min(1,1.5-distance)))
            bytes[#bytes+1]=string.char(a,a,a,a)
        end end
        assert(gui.new_texture('editor_icon_'..name,24,24,'rgba',table.concat(bytes),false))
        if TILES[name] then for _,active in ipairs({false,true}) do
            -- Control colour (C.control / C.active) with the icon in the text colour, rounded 4 px corners.
            local tile={};local bg=active and {141,224,197} or {34,59,71};local fg=active and {16,30,38} or {237,244,246}
            for y=0,31 do for x=0,35 do
                local ix,iy=x-6,y-4;local mask=ix>=0 and ix<24 and iy>=0 and iy<24 and bytes[iy*24+ix+1]:byte(1)/255 or 0
                local dx,dy=math.max(4-x,0,x-31),math.max(4-y,0,y-27);local alpha=dx*dx+dy*dy<=16 and 255 or 0
                tile[#tile+1]=string.char(math.floor(bg[1]+(fg[1]-bg[1])*mask),math.floor(bg[2]+(fg[2]-bg[2])*mask),math.floor(bg[3]+(fg[3]-bg[3])*mask),alpha)
            end end
            assert(gui.new_texture('editor_tile_'..(active and 'active_' or '')..name,36,32,'rgba',table.concat(tile),false))
        end end
    end
    local u={boxes={},texts={},buttons={},visible={},rects={},labels={},scroll=0,tool_scroll=0,tools=false,properties=false,prefabs=false}
    for i=1,M.BOXES do u.boxes[i]=gui.new_box_node(vmath.vector3(),vmath.vector3(1,1,0));gui.set_size_mode(u.boxes[i],gui.SIZE_MODE_MANUAL);gui.set_enabled(u.boxes[i],false) end
    for i=1,M.TEXTS do
        local n=gui.new_text_node(vmath.vector3(),"");gui.set_font(n,'default');gui.set_pivot(n,gui.PIVOT_W)
        gui.set_enabled(n,false);u.texts[i]=n
    end
    M.size(u)
    return u
end
function M.hide(u)
    for _,pool in ipairs({u.boxes,u.texts}) do for _,n in ipairs(pool) do gui.set_enabled(n,false) end end
    u.buttons,u.visible,u.rects,u.labels={},{},{},{};u.scroll_drag=nil
end
function M.size(u)
    local w,h=window.get_size()
    -- Desktop sizes keep the approved CSS-pixel chrome. Tiny windows remain accessible by scaling
    -- the same desktop layout, without claiming a mobile-authoring UI.
    local density=html5 and tonumber(html5.run("(function(){var c=document.querySelector('canvas');return c&&c.clientWidth?c.width/c.clientWidth:1;})()")) or 1
    if not density or density<=0 or density~=density then density=1 end
    u.scale=density*math.min(1,math.max(1,w)/density/1280);u.density=density
    u.w,u.h=math.max(1,w)/u.scale,math.max(1,h)/u.scale
    return u.w,u.h
end
function M.usable(u)
    local w,h=M.size(u);local s=u.scale
    if u.chrome then
        -- #685: the HTML library dock (392 or 84 CSS px wide, zoomed like the chrome) covers the left edge.
        local css=s/(u.density or 1);local zoom=css>=0.5 and math.max(css,0.75) or css
        return {x0=(u.tools and 84 or 392)*zoom/css*s,x1=w*s-(u.properties and 72 or 312)*zoom/css*s,y0=80*s,y1=(h-104)*s}
    end
    return {x0=(u.tools and 72 or 216)*s,x1=(w-(u.properties and 72 or 312))*s,y0=80*s,y1=(h-104)*s}
end
function M.pointer(u,action)
    if action.screen_x then u.pointer={action.screen_x/u.scale,u.h-action.screen_y/u.scale} end
end
function M.object_area(u)
    return u.object_rect and u.pointer and inside(u.object_rect,u.pointer[1],u.pointer[2])
end
function M.in_panel(u)
    return u.modal_rect and u.pointer and inside(u.modal_rect,u.pointer[1],u.pointer[2])
end
function M.area(u,action)
    local p=action.screen_x and {action.screen_x/u.scale,u.h-action.screen_y/u.scale} or u.pointer
    if not p then return nil end
    if p[2]<104 or p[2]>u.h-80 then return 'chrome' end
    if u.tools_rect and inside(u.tools_rect,p[1],p[2]) then return 'tools' end
    if u.properties_rect and inside(u.properties_rect,p[1],p[2]) then return 'properties' end
    if u.error_banner and inside(u.error_banner,p[1],p[2]) then return 'chrome' end
end
local function shorten(t,width,size)
    local count=math.max(1,math.floor(width/((size or 14)*.57)))
    if #t>count then return t:sub(1,math.max(1,count-3)):gsub('[\128-\191]*$',''):gsub('[\192-\255]$','')..'...' end
    return t
end
local function wrap(t,width,size)
    local out={};local count=math.max(8,math.floor(width/((size or 14)*.57)))
    for line in (t..'\n'):gmatch('(.-)\n') do
        if line=='' then out[#out+1]='' end
        while #line>count do
            local cut=line:sub(1,count):match('.*()%s') or count
            out[#out+1]=line:sub(1,cut);line=line:sub(cut+1)
        end
        if line~='' then out[#out+1]=line end
    end
    return out
end
-- #444: screen rectangles (window pixels, origin bottom left) of the visible buttons of the last render, so the
-- FPS counter in the driving HUD can keep clear of them.
function M.screen_rects(u)
    local out={}
    for _,name in ipairs(u.visible or {}) do
        local r=u.rects and u.rects[name]
        if r and u.scale and u.h then out[#out+1]={x0=r.x*u.scale,y0=(u.h-r.y-r.h)*u.scale,x1=(r.x+r.w)*u.scale,y1=(u.h-r.y)*u.scale} end
    end
    return out
end
-- Preserve the existing driving-mode entry hint/message using the same text pool.
-- bar: the HTML5 play bar (main/game/play_bar.js) offers 3D and Edit level (#678), so they are not drawn here.
function M.play(u,k,message,session,legacy,status,bar)
    -- #678: with the play bar the open 3D look is a kit panel there (riderLook3D), not this modal.
    if bar then session=nil end
    M.render(u,{play=true,bar=bar,k=k,selection='',tool='',now=socket.gettime(),message=message or '',look=session,
        look_legacy=legacy,status=status or '',modal=session and session.open and 'terrain_look' or nil})
end
function M.scrollbar_hit(u)
    if not u.pointer then return false end
    for _,r in pairs(u.scrollbars or {}) do if inside(r,u.pointer[1],u.pointer[2]) then return true end end
    return false
end
-- Scrollbar tracks support both drag and a click to seek; only view state changes.
function M.scrollbar_input(u,id,action)
    local p=u.pointer
    if not p then return false end
    if id==hash('ui_pointer') and action.released and u.scroll_drag then u.scroll_drag=nil;return true end
    if id==hash('ui_pointer') and action.pressed then
        for key,r in pairs(u.scrollbars or {}) do
            if inside(r,p[1],p[2]) then
                local y=r.y+(r.h-r.knob)*(u[key] or 0)/r.maximum
                u.scroll_drag={key=key,offset=p[2]>=y and p[2]<=y+r.knob and p[2]-y or r.knob/2};break
            end
        end
    end
    if u.scroll_drag and (id==nil or id==hash('ui_pointer')) then
        local key=u.scroll_drag.key;local r=u.scrollbars[key]
        if r then u[key]=math.max(0,math.min(r.maximum,(p[2]-r.y-u.scroll_drag.offset)/math.max(1,r.h-r.knob)*r.maximum)) end
        if key=="object_scroll" then u[key]=math.floor(u[key]+.5) end
        return true
    end
    return false
end
function M.render(u,d)
    u.rec=nil -- never left over from an interrupted render
    u.look_rows=nil
    local w,h=M.size(u);u.k=d.k;u.chrome=d.chrome;u.nb,u.nt=0,0;u.buttons,u.visible,u.rects,u.tips={},{},{},{}
    u.scrollbars={};u.error_banner,u.error_text=nil,nil
    u.scroll_key=d.selection..':'..d.tool
    if u.scroll_key~=u.last_scroll_key then u.scroll,u.last_scroll_key=0,u.scroll_key end
    -- #686: while u.rec is set (Properties under the HTML chrome), primitives record rows instead of GUI nodes.
    local function role(c) return c==C.error and 'error' or c==C.secondary and 'muted' or c==C.selected and 'selected' or c==C.active and 'active' or 'text' end
    local function box(x,y,bw,bh,c)
        if u.rec then return nil end
        u.nb=u.nb+1;local n=assert(u.boxes[u.nb],'editor UI box pool exhausted')
        gui.set_enabled(n,true);gui.set_screen_position(n,vmath.vector3((x+bw/2)*u.scale,(h-y-bh/2)*u.scale,0))
        gui.set_texture(n,'editor_solid');gui.set_slice9(n,vmath.vector4())
        gui.set_size(n,vmath.vector3(bw*u.scale/u.k,bh*u.scale/u.k,0));gui.set_euler(n,vmath.vector3())
        gui.set_color(n,c or C.control);return n
    end
    local function text(x,y,t,c,size,width)
        if u.rec then u.rec[#u.rec+1]={k='t',y=y,t=t,role=role(c),size=size or 14};return nil end
        u.nt=u.nt+1;local n=assert(u.texts[u.nt],'editor UI text pool exhausted')
        gui.set_enabled(n,true);gui.set_screen_position(n,vmath.vector3(x*u.scale,(h-y)*u.scale,0))
        gui.set_text(n,width and shorten(t,width,size) or t);gui.set_color(n,c or C.text)
        local s=(size or 14)/14*u.scale/u.k;gui.set_scale(n,vmath.vector3(s,s,1));return n
    end
    local function button(name,x,y,bw,label,active,tip,bh,disabled)
        bh=bh or 32
        local icon_name=d.icons and d.icons[name] or name
        local icon=ICONS[icon_name]
        local field=name=='auto_count' or name=='auto_spacing' or name=='auto_randomness' or name=='auto_height' or name=='along_track' or name=='track_height' or name=='zoom_value' or name=='object_name' or name=='object_search' or name:match('^object_select_') or name=='rename' or name=='snapshot' or name=='speed' or name=='test_speed' or name:match('^param_') or name:match('^medal_') or name:match('^fuel_') or name:match('^look_value_')
        if not icon and not field and label~='' and not name:match('^collapse_') then bw=math.min(bw,math.max(32,#label*8+16)) end
        u.labels[name]=label
        if u.rec then
            u.tips[name]=tip or label;u.rec_labels[name]=label
            u.rec[#u.rec+1]={k='b',y=y,x=x,w=bw,name=name,label=label,active=active and true or false,tip=tip or label,disabled=disabled and true or false,
                field=field or false,focused=(d.field and d.field.key==name) or (d.look and d.look.field and 'look_value_'..d.look.field.key==name) or false,danger=(name=='delete' or label:match('^Sure%?')) and true or false,icon=icon and icon_name or false}
            return nil
        end
        local r={x=x,y=y,w=bw,h=bh};local hover=u.pointer and inside(r,u.pointer[1],u.pointer[2])
        if hover then box(x-1,y-1,bw+2,bh+2,C.hover) end
        local blocked=name=='warnings' and d.blocking
        local b=box(x,y,bw,bh,blocked and C.error or active and C.active or C.control)
        if name=='warnings' then u.problem_colour=blocked and 'error' or 'normal' end
        gui.set_texture(b,'editor_control');gui.set_slice9(b,vmath.vector4(4,4,4,4))
        local danger=name=='delete' or name:match('^libdel_') or label:match('^Sure%?')
        local fg=blocked and C.canvas or danger and C.error or disabled and colour('b0c3cc',.6) or active and C.canvas or C.text
        local t
        if icon and TILES[icon_name] then
            gui.set_texture(b,'editor_tile_'..(active and 'active_' or '')..icon_name);gui.set_slice9(b,vmath.vector4());gui.set_color(b,vmath.vector4(1,1,1,1))
        elseif icon then
            local n=box(x+(bw-24)/2,y+(bh-24)/2,24,24,fg)
            gui.set_texture(n,'editor_icon_'..icon_name)
        else t=text(x+8,y+bh/2,label,fg,14,bw-12) end
        u.tips[name]=tip or label
        u.buttons[name]={box=b,label=t};u.visible[#u.visible+1]=name;u.rects[name]=r
        if hover then u.hover=name;u.tip=tip or label end
        return b
    end
    local function paragraph(x,y,t,width,c,size,clip)
        size=size or 14;local line=size==12 and 16 or 20
        for _,s in ipairs(wrap(t,width,size)) do
            if not clip or (y-line/2>=clip[1] and y+line/2<=clip[2]) then text(x,y,s,c,size) end
            y=y+line
        end
        return y
    end
    local function thumb(kind,x,y)
        if not THUMBS[kind] then return end
        local n=box(x-2,y-10,42,42,kind==d.prefab_kind and C.selected or C.secondary)
        gui.set_texture(n,'editor_icon_thumb_'..kind)
    end
    -- 3D look panel: drawn as a Defold modal, or (#686, Edit under the HTML chrome) recorded for the inspector dock.
    local function draw_look(mx,my,mw,mh)
        local s=d.look
        if not u.rec then text(mx+16,my+24,'3D',C.active,18) end
        button('look_scope_level',mx+16,my+40,120,'Level',s.scope=='level')
        button('look_scope_selected',mx+148,my+40,200,'Selected sections',s.scope=='selected')
        text(mx+16,my+88,s.scope=='level' and (d.look_legacy and 'Legacy unchanged. A level change enables perspective.' or (d.play and 'Gym live preview; manual section looks stay intact.' or 'Level defaults; manual section looks stay intact.')) or ('Selected '..#(s.ids or {})..(s.mixed and ': mixed locals; a change unifies them.' or ' source sections')),C.secondary,12,mw-32)
        local top,bottom=my+104,my+mh-104
        local height=#require('main.terrain_perspective.projection').controls(s.params)*44;u.look_max=math.max(0,height-(bottom-top));u.look_scroll=math.max(0,math.min(u.look_max,u.look_scroll or 0))
        for i,spec in ipairs(require('main.terrain_perspective.projection').controls(s.params)) do
            local y=top+(i-1)*44-u.look_scroll;local key=spec.key
            if y>=top and y+40<=bottom then
                local disabled=s.scope=='selected' and (key=='perspective' or key=='angle' or key=='vehicle_position')
                local value=s.field and s.field.key==key and (s.field.text..'_') or string.format('%.4g',s.params[key])
                -- Recorded for the dock: the label shares the value's line and the slider is its own row.
                text(mx+16,u.rec and y or y+10,spec.label,disabled and C.secondary or C.text,12,268)
                button('look_value_'..key,mx+300,y,100,value,false,'Numeric '..spec.label,24,disabled)
                local r=require('main.terrain_perspective.projection').ranges(s.params)[key];local x=mx+16;local width=mw-36
                if u.rec then u.rec[#u.rec+1]={k='s',y=y+30,name='look_slider_'..key,label=spec.label,value=s.params[key],min=r[1],max=r[2],step=spec.step,disabled=disabled and true or false}
                else
                local track=box(x,y+30,width,8,C.border);u.buttons['look_slider_'..key]={box=track};u.visible[#u.visible+1]='look_slider_'..key
                u.rects['look_slider_'..key]={x=x,y=y+24,w=width,h=18}
                local fraction=(s.params[key]-r[1])/(r[2]-r[1]);box(x+fraction*(width-8),y+26,8,16,disabled and C.secondary or C.active)
                end
            end
        end
        if s.error then paragraph(mx+16,my+mh-96,s.error,mw-32,C.error,12,{my+mh-104,my+mh-40})
        else
            text(mx+16,my+mh-86,u.rec and 'Strength / angle: level-wide.' or 'Strength / angle: level-wide. Scroll for all controls.',C.secondary,12,mw-32)
            paragraph(mx+16,my+mh-68,'Each finished change is one Undo step: '..d.status,mw-32,C.secondary,12,{my+mh-84,my+mh-36})
        end
        button('look_reset',mx+16,my+mh-36,92,'Reset',false,'Reset this scope. Selected reset restores inheritance.',28)
        button('look_close',mx+mw-104,my+mh-36,88,'Close',false,'Close without resetting settings',28)
    end
    u.hover,u.tip=nil,nil
    -- In Edit, 3D look lies over the working editor: the chrome draws first, the panel on top.
    local overlay=d.modal=='terrain_look' and not d.play
    u.modal_rect=nil
    -- Properties folds to its tab meanwhile: text would show through the panel.
    local properties_open=u.properties
    if overlay then u.properties=true end
    for pass=1,overlay and 2 or 1 do
    local modal=d.modal
    if overlay and pass==1 then modal=nil end
    if modal and not overlay then u.scroll_drag=nil end
    -- Modal contents share the same pools; no underlying text can render above a modal box.
    if d.play and not modal then
        if not d.bar then
        text(16,h-40,'Edit level [E]',C.secondary,12)
        button('terrain_look',560,h-56,132,d.look and d.look.dirty and '3D *' or '3D',false,'Change the 3D look live in this run; changes save to the level.')
        end
        if d.message~='' then text(16,94,d.message,C.error,14,w-32) end
    elseif not modal then
        -- #684: with the HTML chrome the top bar and the Tools section live in main/editor/web/chrome.js.
        -- The chrome draws the Problems button; the shared problem colour stays published for it.
        if d.chrome then u.title_rect,u.status_rect=nil,nil;u.problem_colour=d.blocking and 'error' or 'normal' else
        box(0,0,w,48,C.panel);text(16,24,'RIDER',C.active,18)
        local title_width=math.min(160,math.max(96,#d.title*10.5+4))
        text(96,24,d.title,C.text,18,title_width)
        u.title_rect={x=96,y=8,w=title_width,h=32}
        local sx=112+title_width
        -- Undo, Redo and Play stay centred; a long status uses two lines beside them.
        local commands=(w-120)/2
        local status_width=math.max(0,commands-8-sx)
        local status_colour=d.status:lower():find('failed') and C.error or d.status:lower():find('only') and C.selected or C.active
        local status_lines=wrap(d.status,status_width,12)
        if #status_lines<=1 then text(sx,24,d.status,status_colour,12,status_width)
        else
            text(sx,16,status_lines[1],status_colour,12,status_width)
            text(sx,32,table.concat(status_lines,'',2),status_colour,12,status_width)
        end
        u.status_rect={x=sx,y=8,w=status_width,h=32}
        for i,v in ipairs({{'new','New level'},{'open','Open levels / templates'},{'import','Import JSON'},{'export','Export JSON'}}) do
            button(v[1],w-264+(i-1)*40,8,32,v[2],false,v[2])
        end
        button('warnings',w-104,8,48,d.blocking and ('! '..d.error_count) or d.warning_count>0 and ('! '..d.warning_count) or 'OK',false,d.diagnostics..': show problems and their sources')
        button('view_help',w-48,8,32,'?',false,'Help [H]')
        button('versions',w-352,8,80,'Versions',false,'Restore saved versions / named snapshots')
        button('undo',commands,8,32,'Undo',false,'Undo [Ctrl+Z]')
        button('redo',commands+40,8,32,'Redo',false,'Redo [Ctrl+Y]')
        button('play',commands+80,8,40,'Play',true,'Play from START [E]')
        end
        local function scrollbar(key,x,top,bottom,content)
            local height=math.max(24,bottom-top);local maximum=math.max(0,content-height)
            local value=math.max(0,math.min(maximum,u[key] or 0));u[key]=value
            if key=='scroll' then u.max_scroll=maximum else u.tool_max_scroll=maximum end
            if maximum<=0 then return end
            local knob=math.max(24,height*height/(height+maximum))
            local y=top+(height-knob)*value/maximum
            box(x,top,8,height,C.control);box(x+1,y,6,knob,C.secondary)
            u.scrollbars[key]={x=x-3,y=top,w=14,h=height,knob=knob,maximum=maximum}
        end
        -- #685: with the HTML chrome the library dock replaces this palette (Gameplay, Prefabs, Objects).
        if d.chrome then u.tools_rect,u.object_rect,u.tool_scroll,u.tool_max_scroll,u.object_max_scroll=nil,nil,0,0,0 else
        local lw=u.tools and 40 or 184
        local gameplay_top=d.chrome and 112 or 152+(u.tool_category and 0 or 80)
        -- Gameplay: eight 36 x 32 tiles in two rows of four (Start, Finish, Coin, Fuel / Gem, Crate, Plate,
        -- Gate), so the section keeps its pre-O2 height and every prefab kind stays visible at 1280 x 720.
        -- Gem keeps its first-column place in the second row.
        local prefabs_top=gameplay_top+40+(u.gameplay and 0 or 144)
        local objects_top=prefabs_top+40+(u.prefabs and 0 or math.ceil(#d.kinds/2)*56+8)
        local tools_end=u.tools and 160 or objects_top
        local object_rows=math.min(4,math.max(1,#d.objects))
        local object_height=u.objects_collapsed and 40 or 80+object_rows*36+24
        if not u.tools then tools_end=objects_top+object_height+12 end
        tools_end=math.min(h-80,tools_end)
        u.tools_rect={x=16,y=104,w=lw,h=math.max(56,tools_end-104)}
        box(16,104,lw,u.tools_rect.h,C.panel)
        button('collapse_tools',u.tools and 20 or 16,u.tools and 112 or 56,32,u.tools and '>' or '<',false,'Collapse or expand the whole tool palette')
        if not u.tools then
            local top,bottom=112,tools_end-12
            scrollbar('tool_scroll',190,top,bottom,objects_top+object_height-top)
            local function shown(y,bh) return y>=top and y+bh<=bottom end
            local ty=112-u.tool_scroll
            if not d.chrome and shown(ty,32) then button('collapse_tool_category',28,ty,152,u.tool_category and 'TOOLS  >' or 'TOOLS  v',false,'Collapse or expand Tools') end
            if not d.chrome and not u.tool_category then
                local i=0
                for _,tool in ipairs(d.tools) do
                    if tool[1]~='start' and tool[1]~='finish' then
                        local x,y=28+i%4*40,152+math.floor(i/4)*40-u.tool_scroll
                        if shown(y,32) then button('tool_'..tool[1],x,y,32,tool[2],d.tool==tool[1],tool[2]) end
                        i=i+1
                    end
                end
            end
            local gy=gameplay_top-u.tool_scroll
            if shown(gy,32) then button('collapse_gameplay',28,gy,152,u.gameplay and 'GAMEPLAY  >' or 'GAMEPLAY  v',false,'Collapse or expand Gameplay') end
            if not u.gameplay then
                for i,tool in ipairs({{'start','Start'},{'finish','Finish'},{'coin','Coin'},{'fuel','Fuel'},{'gem','Gem'},{'crate','Crate'},{'plate','Plate'},{'gate','Gate'}}) do
                    local x,y=28+(i-1)%4*39,gameplay_top+40+math.floor((i-1)/4)*56-u.tool_scroll
                    if shown(y,52) then
                        button('tool_'..tool[1],x,y,36,tool[2],d.tool==tool[1],'Place '..tool[2]..(tool[1]=='coin' and '; Select [S] to move, copy or delete' or ''))
                        text(x,y+44,tool[2],d.tool==tool[1] and C.active or C.secondary,11,39)
                    end
                end
            end
            if not u.gameplay then
                local cy=gameplay_top+160-u.tool_scroll
                if shown(cy,20) then local gold,gems=require('main.game.coin_data').counts(require('main.editor.editor').doc.editor.objects);text(28,cy,string.format('Gold %d  |  Gems %d',gold,gems),C.secondary,12) end
            end
            local py=prefabs_top-u.tool_scroll
            if shown(py,32) then button('collapse_prefabs',28,py,152,u.prefabs and 'PREFABS  >' or 'PREFABS  v',false,'Collapse or expand the prefab library') end
            if not u.prefabs then
                for i,kind in ipairs(d.kinds) do
                    local x,y=28+(i-1)%2*80,prefabs_top+40+math.floor((i-1)/2)*56-u.tool_scroll
                    if shown(y,52) then
                        button('kind_'..kind,x,y,72,'',false,tostring(i)..': '..d.full_names[kind]..' — click to place; Esc cancels',52)
                        thumb(kind,x+16,y+5);text(x+8,y+42,shorten(d.names[kind],56,12),kind==d.prefab_kind and C.selected or C.text,12)
                    end
                end
            end
            local oy=objects_top-u.tool_scroll
            if shown(oy,32) then button('collapse_objects',28,oy,152,u.objects_collapsed and 'OBJECTS  >' or 'OBJECTS  v',false,'Collapse or expand Objects') end
            if not u.objects_collapsed then
                if shown(oy+40,32) then button('object_search',28,oy+40,152,d.search~='' and d.search or 'Search objects',false,'Search by type, name or id; Esc cancels') end
                local count=#d.objects
                local rows=4;u.object_max_scroll=math.max(0,count-rows)
                u.object_scroll=math.max(0,math.min(u.object_scroll or 0,u.object_max_scroll))
                if u.list_selection~=d.selection or u.list_query~=d.search then
                    u.list_selection,u.list_query=d.selection,d.search
                    for i,obj in ipairs(d.objects) do if obj.id==d.selection then
                        if i<=u.object_scroll then u.object_scroll=i-1 elseif i>u.object_scroll+rows then u.object_scroll=i-rows end
                    end end
                end
                for i=1,rows do
                    local obj=d.objects[u.object_scroll+i];local y=oy+80+(i-1)*36
                    if obj and shown(y,32) then
                        button('object_select_'..obj.id,28,y,88,'',obj.selected,obj.tip)
                        text(34,y+10,obj.title,obj.selected and C.canvas or C.text,12,78)
                        text(34,y+24,obj.subtitle,obj.selected and C.canvas or C.secondary,12,78)
                        button('object_eye_'..obj.id,120,y,28,'',false,obj.hidden and 'Hidden: show '..obj.tip or 'Visible: hide '..obj.tip)
                        button('object_lock_'..obj.id,152,y,28,'',false,obj.locked and 'Locked: unlock '..obj.tip or 'Editable: lock '..obj.tip)
                    elseif not obj and i==1 and shown(y,24) then text(28,y+12,'No objects',C.secondary,12) end
                end
                -- The shared tools scrollbar reveals this bounded list. Wheel over its rows scrolls
                -- the object index, independently of the surrounding prefab/tool panel.
                u.object_rect={x=28,y=oy+80,w=152,h=object_rows*36}
                local last_y=oy+80+object_rows*36
                if count>rows and shown(last_y,16) then
                    local height=rows*36;local knob=math.max(16,height*rows/count)
                    local top=oy+80;local y=top+(height-knob)*u.object_scroll/u.object_max_scroll
                    if shown(top,height) then
                        box(182,top,4,height,C.control);box(182,y,4,knob,C.secondary)
                        u.scrollbars.object_scroll={x=180,y=top,w=6,h=height,knob=knob,maximum=u.object_max_scroll}
                    end
                end
                if count>rows and shown(oy+224,16) then text(28,oy+232,(u.object_scroll+1)..'-'..math.min(count,u.object_scroll+rows)..' / '..count,C.secondary,12) end
            else u.object_rect=nil end
        else u.tool_scroll,u.tool_max_scroll=0,0;u.object_rect=nil end
        end
        local rx=w-(u.properties and 56 or 296)
        local property_panel
        if d.chrome then
            -- #686: the HTML inspector dock shows these rows (recorded below); collapse is a chrome button.
            u.properties_rect,u.inspector=nil,nil
            if not u.properties then u.rec,u.rec_labels={},{} end
        else
        property_panel=box(rx,104,u.properties and 40 or 280,56,C.panel)
        u.properties_rect={x=rx,y=104,w=u.properties and 40 or 280,h=56}
        button('collapse_properties',rx+(u.properties and 4 or 12),112,u.properties and 32 or 256,u.properties and '<' or 'PROPERTIES  >',false,'Collapse or expand Properties')
        end
        if not u.properties then
            -- The inspector ends where a 1080-pixel-high window ends it (984): taller windows scroll it instead
            -- of showing more rows, so its worst content (e.g. the largest O2 plate) fits the fixed pools.
            local clip={156,math.min(h-96,984)};local start=170;local y=start-u.scroll
            if u.rec then clip,u.scroll,y={-1e9,1e9},0,start end
            local function row(name,label,unit,value,err,choices)
                local rowh=unit~=nil and 66 or 44
                if u.reveal==name then
                    if y<clip[1]+12 then u.scroll=math.max(0,u.scroll+y-clip[1]-12)
                    elseif y+48>clip[2] then u.scroll=u.scroll+y+48-clip[2] end
                    u.reveal=nil
                end
                if unit~=nil then
                    if y>=clip[1] and y+48<=clip[2] then
                        text(rx+16,y,label,C.secondary,12)
                        local focused=d.field and d.field.key==name
                        if focused then box(rx+14,y+12,252,36,err and C.error or C.active) end
                        button(name,rx+16,y+14,unit~='' and 184 or 248,value,false,label..(unit~='' and ' ('..unit..')' or '')..': type directly; Enter applies, Esc cancels')
                        if unit~='' then
                            text(rx+164,y+30,unit,C.secondary,12)
                            button('dec_'..name,rx+200,y+14,32,'-',false,d.disabled['dec_'..name] or 'Decrease '..label,32,d.disabled['dec_'..name])
                            button('inc_'..name,rx+232,y+14,32,'+',false,d.disabled['inc_'..name] or 'Increase '..label,32,d.disabled['inc_'..name])
                        end
                    end
                    y=y+rowh
                    if err then y=paragraph(rx+16,y-8,err,248,C.error,12,clip)+8 end
                else
                    if y>=clip[1] and y+32<=clip[2] then button(name,rx+16,y,248,label,false,choices) end
                    y=y+rowh
                end
            end
            -- The heading/summary wraps and scrolls as a single body with all actions reachable.
            local title,rest=d.description:match('([^\n]+)\n?(.*)')
            y=paragraph(rx+16,y,title or '',248,d.selection~='' and C.selected or C.text,18,clip)
            if rest~='' then y=paragraph(rx+16,y,rest,248,C.secondary,14,clip) end
            y=y+16
            if d.pickup_indicator~=nil then
                row('pickup_indicator',d.pickup_indicator and 'Off-screen indicator: ON' or 'Off-screen indicator: OFF',nil,nil,nil,'Show this pickup at the screen edge with its distance while it is ahead and off-screen.')
            end
            if d.auto then
                local a=d.auto;local c=a.settings
                row('auto_range','Range: '..(c.range=='whole' and 'Whole track' or 'Selected terrain'),nil,nil,nil,'Selected terrain uses the whole pieces selected with [S] before choosing Coin. Gaps stay empty; hulls and jump arcs are manual.')
                if y>=clip[1] and y+32<=clip[2] then
                    button('auto_preview',rx+16,y,80,'Preview',false,'Preview without changing the document')
                    button('auto_reroll',rx+100,y,80,'Re-roll',false,'Change seed and regenerate preview')
                    button('auto_apply',rx+184,y,80,'Apply',false,'Apply exactly the visible preview as one Undo action',nil,not a.plan)
                end;y=y+44
                local summary=a.plan and string.format('%d / %d new; %d removed. Seed %d',a.plan.possible,a.plan.desired,a.plan.removed,c.seed) or 'Preview required after settings or source changes.'
                y=paragraph(rx+16,y,summary,248,C.secondary,12,clip)+8
                if a.plan and a.plan.warning then y=paragraph(rx+16,y,a.plan.warning,248,C.error,12,clip)+8 end
                if a.density then y=paragraph(rx+16,y,string.format('Desired %d; %.2f coins/m. Driver: %s',a.desired,a.density,c.driver),248,C.secondary,12,clip)+8 end
                for _,v in ipairs({{'count','Count','#'},{'spacing','Spacing','m'},{'randomness','Randomness','%'},{'height','Height','m'}}) do
                    local key,label,unit=v[1],v[2],v[3]
                    local value=key=='count' and (a.desired or c.count) or key=='spacing' and (a.spacing or c.spacing) or c[key]
                    row('auto_'..key,label,unit,a.field==key and a.text..'_' or string.format('%.4g',value),a.field==key and a.error)
                end
                row('auto_replace',c.replace and 'Replace coins in range: ON' or 'Replace coins in range: OFF',nil,nil,nil,'Default adds. ON previews removal of unlocked coins over the chosen terrain; locked coins remain and constrain spacing.')
                y=paragraph(rx+16,y,'Min centre distance 0.75 m. Height is vertical from coin centre. Cyan diamonds: additions; red coins: removals. Apply selects new coins for Height / Along track.',248,C.secondary,12,clip)+8
            end
            for _,f in ipairs(d.fields) do
                if f.choices and f.ramp then
                    if y>=clip[1] and y+48<=clip[2] then
                        text(rx+16,y,'Input mode',C.secondary,12)
                        button('mode_angle',rx+16,y+12,64,'Angle',f.value=='angle')
                        button('mode_height',rx+88,y+12,72,'Height',f.value=='height')
                        -- Existing tests/keyboard actions retain a single choice-field target.
                        if u.rec then u.rec[#u.rec+1]={k='alias',name=f.name,target=f.value=='angle' and 'mode_height' or 'mode_angle'}
                        else
                        u.buttons[f.name]=u.buttons[f.value=='angle' and 'mode_height' or 'mode_angle']
                        u.visible[#u.visible+1]=f.name
                        end
                    end
                    y=y+64
                    if f.error then y=paragraph(rx+16,y-8,f.error,248,C.error,12,clip)+8 end
                elseif f.slide and u.rec then
                    -- The browser panel: name, slider or color, value in one line.
                    button(f.name,rx+16,y,248,f.value,false,f.label..(f.slide.list and '' or ': type directly; Enter applies, Esc cancels'));u.rec[#u.rec].slide=f.slide;y=y+44
                    if f.error then y=paragraph(rx+16,y-8,f.error,248,C.error,12,clip)+8 end
                elseif f.choices then row(f.name,f.label..': '..f.value,nil,nil,nil,'Cycle '..f.label)
                else row(f.name,f.label,f.unit,f.value,f.error) end
            end
            if d.track_alignment then
                y=paragraph(rx+16,y,'Track alignment',248,C.secondary,14,clip)+8
                row('track_height','Height','m',d.track_height,d.track_error)
                row('drop_to_track','Drop to Track',nil,nil,nil,'Project selected coins vertically onto the first driving surface below. Height is measured from the coin centre; locked/no-hit/unsupported elements stay unchanged. One Undo action.')
                row('along_track','Along track','m',d.along_text,d.along_error)
                u.tips.along_track='Signed route distance: positive to the right, negative back. Keeps individual heights; the first track end or gap limits the whole selection.'
            end
            if d.object_name~=nil then row('object_name','Object name','',d.object_name,d.object_name_error) end
            if d.level then row('rename','Name','',''..d.name,d.name_error);row('speed','START speed','m/s',d.speed,d.speed_error);row('test_speed','Test start speed','m/s',d.test_speed)
                row('collapse_fuel',u.fuel and 'FUEL  v' or 'FUEL  >',nil,nil,nil,'Configure starting tank and additive time / powered-input consumption.')
                if u.fuel then
                    local c=d.fuel or require('main.game.fuel').defaults()
                    row('fuel_enabled',d.fuel and d.fuel.enabled and 'Fuel: ON' or 'Fuel: OFF',nil,nil,nil,'Enable / disable fuel for this course; keeps authored values.')
                    for _,f in ipairs({{'start','Starting tank','%'},{'time','Time consumption','%/s'},{'drive','Powered consumption','%/s'},{'warning','Low warning','%'},{'refill','All canisters refill','%'}}) do
                        row('fuel_'..f[1],f[2],f[3],d.fuel_field==f[1] and d.fuel_text or tostring(c[f[1]]),d.fuel_field==f[1] and d.fuel_error)
                    end
                end
                row('collapse_medals',u.medals and 'MEDAL TARGETS  v' or 'MEDAL TARGETS  >',nil,nil,nil,'Edit Gold / Silver / Bronze. First edit enables 26 / 30 / 40 s defaults; editor starts remain practice.')
                if u.medals then
                for _,key in ipairs({'gold','silver','bronze'}) do
                    local label=key:sub(1,1):upper()..key:sub(2)..' target'
                    local value=d.medal_field==key and d.medal_text or d.medal_times and tostring(d.medal_times[key]) or '--'
                    row('medal_'..key,label,'s',value,d.medal_field==key and d.medal_error)
                end
                if d.medal_times then row('clear_medals','Remove medal targets') end
                end
            elseif d.start_selected then row('speed','START speed','m/s',d.speed,d.speed_error) end
            for i,v in ipairs(d.actions) do
                if v.name=='mirror_left' and d.actions[i+1] and d.actions[i+1].name=='mirror_right' then
                    if y>=clip[1] and y+32<=clip[2] then
                        button('mirror_left',rx+16,y,80,'Mirror <');button('mirror_right',rx+104,y,80,'Mirror >')
                    end
                    y=y+44
                elseif v.name~='mirror_right' then row(v.name,v.label,nil,nil,nil,v.tip) end
            end
            if u.rec then u.inspector,u.inspector_labels,u.rec=u.rec,u.rec_labels,nil;u.max_scroll=0
                -- #686: in Edit the open 3D look is recorded for the inspector dock instead of a modal.
                if d.look_dock then u.rec,u.rec_labels={},{};u.look_scroll=0;draw_look(0,0,276,100000);u.look_rows,u.look_labels,u.rec=u.rec,u.rec_labels,nil else u.look_rows=nil end
            else
            local content_end=y+u.scroll+8
            local panel_end=math.min(clip[2]+16,math.max(160,content_end+16))
            u.properties_rect.h=panel_end-104
            gui.set_screen_position(property_panel,vmath.vector3((rx+140)*u.scale,(h-104-u.properties_rect.h/2)*u.scale,0))
            gui.set_size(property_panel,vmath.vector3(280*u.scale/u.k,u.properties_rect.h*u.scale/u.k,0))
            scrollbar('scroll',w-26,156,panel_end-16,content_end-156)
            end
        else u.scroll,u.max_scroll=0,0 end
        if d.play_error then
            local width=math.max(240,w-528);local lines=wrap('Cannot play: '..d.play_error,width-24,14)
            local height=16+math.min(3,#lines)*20
            u.error_banner={x=216,y=52,w=width,h=height};u.error_text='Cannot play: '..d.play_error
            box(216,52,width,height,C.error)
            for i=1,math.min(3,#lines) do text(228,60+i*20-10,lines[i],C.canvas,14,width-24) end
        else u.error_text=nil end
        -- #688: with the HTML chrome the whole bottom bar is gone: view controls (#687), Decor, 3D and Texture
        -- are chrome buttons and the status line is the chrome's (main/editor/web/chrome.js).
        if not d.chrome then
        box(0,h-64,w,64,C.panel)
        local views={{'view_fit','Fit level [Home]'},{'view_centre','Centre selection [.]'},{'view_start','Go to START'},
            {'view_test','Go to last test start'},{'view_bounds','Show level bounds'},{'view_ghost','Ghost: preview test start (off by default)'}}
        for i,v in ipairs(views) do button(v[1],16+(i-1)*40,h-56,32,v[2],d.on[v[1]],d.reasons[v[1]] or v[2],32,d.reasons[v[1]]~=nil) end
        button('track_textures',616,h-56,132,'Texture',false,'Texture: choose the level material. Each choice is one Undo step')
        button('tool_decoration',696,h-56,132,'Decor',d.tool=='decoration','Decorations: place trees, rocks, signs and cones along the track. Each finished change is one Undo step.')
        button('terrain_look',560,h-56,132,d.look and d.look.dirty and '3D *' or '3D',false,'3D: level or selected terrain sections. Each finished change is one Undo step.')
        text(268,h-40,'Grid '..d.grid..' [G]',C.active,12)
        button('zoom_out',404,h-56,32,'-',false,'Zoom out to the previous step (minimum 1%).')
        if d.zoom_edit then box(442,h-58,76,36,d.zoom_error and C.error or C.active) end
        button('zoom_value',444,h-56,72,d.zoom_edit and d.zoom_text..'_' or d.zoom_text..'%',false,d.zoom_error or 'Zoom 1-400%: type a value; Enter applies, Esc cancels. 100% = standard view scale; the visible area depends on the window.')
        button('zoom_in',524,h-56,32,'+',false,'Zoom in to the next step (maximum 400%).')
        text(16,h-12,d.message~='' and d.message or d.readout,C.secondary,12,w-344)
        -- On the button row, after Decor and clear of the page's Quality/Fullscreen buttons.
        local room=math.min(296,w-768-300)
        if room>=140 then text(768,h-40,d.cursor_text,C.secondary,12,room) end
        end
    else
        if modal~='terrain_look' then box(0,0,w,h,C.canvas) end
        local mw,mh=math.min(1120,w-64),math.min(620,h-64);local mx,my=(w-mw)/2,(h-mh)/2
        if modal=='terrain_look' then mw=420;mh=math.min(580,h-96);mx=w-mw-16;my=16;if overlay then mx=w-mw-72;my=56;mh=math.min(580,h-136) end
            -- #678: while driving in HTML5 the 3D panel starts below the play bar's row.
            -- 72 CSS px in editor units (CSS px per unit is u.scale/u.density), whatever the window width.
            if d.play and d.bar then my=math.ceil(72*(u.density or 1)/(u.scale or 1));mh=math.min(580,h-my-16) end end
        local panel=box(mx,my,mw,mh,C.panel);u.modal_rect={x=mx,y=my,w=mw,h=mh}
        if modal=='terrain_look' then
            draw_look(mx,my,mw,mh)
        elseif modal=='help' then
            u.help_panel=panel
            for col,lines in ipairs(d.help) do
                local x=mx+20+(col-1)*mw/2
                local y=my+28-(u.help_scroll or 0)
                for _,line in ipairs(lines) do y=paragraph(x,y,line,mw/2-40,C.text,14,{my+16,my+mh-72}) end
                u.help_max=math.max(u.help_max or 0,y+(u.help_scroll or 0)-(my+mh-72))
            end
            button('help_close',mx+mw-148,my+mh-48,128,'Close [Esc]')
        elseif modal=='conflict' then
            paragraph(mx+24,my+36,d.conflict,mw-48,C.text,14)
            button('conflict_source',mx+24,my+mh-56,mw/2-36,'Recompile from source')
            button('conflict_lines',mx+mw/2+12,my+mh-56,mw/2-36,'Keep compiled (as lines)')
        elseif modal=='versions' then
            u.dialog_panel=panel
            text(mx+20,my+24,'Versions — '..d.title,C.text,16,mw-40)
            text(mx+20,my+52,(d.version_error and 'Save failed' or d.version_status)..' · 10 auto + 10 named / level · 16 MiB · Click a row to restore',d.version_error and C.error or C.secondary,12,mw-40)
            for i=1,d.version_per do
                local v=d.version_rows[d.version_page*d.version_per+i]
                if v then
                    local y=my+76+(i-1)*48
                    local label=os.date('%Y-%m-%d %H:%M',v.time)..'  '..v.name..'  ('..v.count..' objects, '..(v.named and 'named' or 'auto')..')'
                    button('restore_'..i,mx+20,y,mw-128,label,false,'Restore: '..label)
                    button('versiondel_'..i,mx+mw-96,y,76,d.version_delete==v.id and 'Sure?' or 'Delete')
                end
            end
            if d.version_page>0 then button('versions_prev',mx+20,my+mh-104,112,'< Newer') end
            if (d.version_page+1)*d.version_per<#d.version_rows then button('versions_next',mx+144,my+mh-104,112,'Older >') end
            paragraph(mx+20,my+mh-148,d.version_error or d.version_message or '',mw-40,d.version_error and C.error or C.secondary,12,{my+mh-160,my+mh-108})
            button('snapshot',mx+20,my+mh-56,mw-188,d.version_name and ('Name: '..d.version_name..'_  [Enter]') or 'Create named snapshot',false,'Type a snapshot name and press Enter')
            button('dialog_close',mx+mw-148,my+mh-56,128,'Close [Esc]')
        elseif modal=='open' then
            u.dialog_panel=panel
            text(mx+20,my+24,d.library_title,C.text,14,mw/2-40);text(mx+mw/2+20,my+24,'Templates (open as a copy)',C.text)
            for i,v in ipairs(d.library_rows) do
                local y=my+48+(i-1)*44
                button('lib_'..i,mx+20,y,mw/2-124,v.title,false,v.title)
                if v.remove then button('libdel_'..i,mx+mw/2-96,y,76,v.confirm and 'Sure?' or 'Delete') end
            end
            for i,v in ipairs(d.template_rows) do button(v.name,mx+mw/2+20,my+48+(i-1)*44,mw/2-40,v.title,false,v.title) end
            paragraph(mx+20,my+mh-140,d.dialog_message or '',mw-40,(d.dialog_message or ''):lower():find('failed') and C.error or C.secondary,12,{my+mh-144,my+mh-100})
            if d.page>0 then button('lib_newer',mx+20,my+mh-96,112,'< Newer') end
            if d.library_more then button('lib_older',mx+144,my+mh-96,112,'Older >') end
            if d.tpl_page>0 then button('tpl_prev',mx+mw/2+20,my+mh-96,120,'< Previous') end
            if d.template_more then button('tpl_next',mx+mw/2+152,my+mh-96,120,'More >') end
            button('dialog_close',mx+mw-148,my+mh-48,128,'Close [Esc]')
        else
            text(mx+20,my+24,d.diagnostics,C.text)
            for i,v in ipairs(d.problems) do
                local name='warn_'..i;local y=my+56+(i-1)*54
                button(name,mx+20,y,mw-40,'',false,v.text,48)
                paragraph(mx+28,y+13,(v.error and 'Error: ' or 'Warning: ')..v.text..(v.located and '  -> show' or ''),mw-70,v.error and C.error or C.selected,12)
            end
            if d.warn_page>0 then button('warn_prev',mx+20,my+mh-48,96,'<') end
            if d.warning_more then button('warn_next',mx+128,my+mh-48,96,'>') end
            button('open',mx+mw-280,my+mh-48,120,'Open')
            button('warnings',mx+mw-148,my+mh-48,128,'Close [Esc]')
        end
    end
    end
    if overlay then u.properties=properties_open end
    local modal=d.modal
    if not modal and not d.play and u.pointer and inside(u.status_rect,u.pointer[1],u.pointer[2]) then u.hover,u.tip='status',d.status end
    if not modal and not d.play and u.pointer and inside(u.title_rect,u.pointer[1],u.pointer[2]) then u.hover,u.tip='title',d.title end
    -- #686: the HTML inspector shows a focused field's tip itself (title); no canvas tooltip over the workspace.
    if d.field and not d.chrome and not u.hover and u.tips[d.field.key] then
        u.hover,u.tip=d.field.key,u.tips[d.field.key]
    end
    u.tooltip_text=nil
    if u.hover~=u.previous_hover then u.hover_at=d.now;u.previous_hover=u.hover end
    if u.hover and d.now-(u.hover_at or d.now)>=.5 and u.pointer then
        local area=M.usable(u)
        local left,right=modal and 16 or area.x0/u.scale,modal and w-16 or area.x1/u.scale
        local tw=math.min(336,right-left-16);local tx=math.max(left+8,math.min(right-tw-8,u.pointer[1]+16))
        local lines=wrap(u.tip,tw-24,12);local th=16+#lines*16;local ty=math.max(16,math.min(h-th-80,u.pointer[2]+24))
        box(tx-1,ty-1,tw+2,th+2,C.border);box(tx,ty,tw,th,C.panel)
        paragraph(tx+12,ty+16,u.tip,tw-24,C.text,12)
        u.tooltip_text=u.tip
    end
    for i=u.nb+1,#u.boxes do gui.set_size_mode(u.boxes[i],gui.SIZE_MODE_MANUAL);gui.set_enabled(u.boxes[i],false) end
    for i=u.nt+1,#u.texts do gui.set_enabled(u.texts[i],false) end
end
return M
