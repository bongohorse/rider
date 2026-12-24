-- Terrain pen [B] (#563) and smoothing brush [N] (#564): hold the mouse button and drag. The level changes on release,
-- as one Undo step; until then only a preview line is drawn. Esc drops the running stroke.
local editor=require 'main.editor.editor'
local S=require 'main.editor.editor_stroke'
-- raw: the cursor itself counts, not the grid. SNAP_PX: an end this close to the ground joins it. PREVIEW: most lines of
-- a preview (the overlay has 64).
local M={raw=true,SNAP_PX=16,PREVIEW=44,radius=S.RADIUS.start,STEP=.5}
local function dist(a,b) return math.sqrt((a[1]-b[1])^2+(a[2]-b[2])^2) end
local function snap(px) return math.min(3,math.max(.3,M.SNAP_PX*px)) end
local function tremor(px) return math.min(2,math.max(.35,6*px)) end
local function smoothing() return editor.tool=='smooth' end
-- Where a stroke end would join the ground.
local function joint(p) local at=not M.free and M.locate_px and S.locate(editor.doc.editor,p,snap(M.locate_px));return at and at.q end
-- Worked out when it is drawn, once per frame however often the mouse reports.
local function preview()
    M.stale,M.seen=false,editor.doc.editor.revision;M.line,M.ends=nil,{}
    if smoothing() then
        local lo,hi=M.lo or M.hover,M.hi or M.hover
        if lo then M.line=S.softened(editor.doc.editor,lo,hi,M.radius) end
        return
    end
    if M.points then
        M.line=S.stroke(M.points,tremor(M.locate_px))
        if M.line then M.ends={joint(M.line[1]),joint(M.line[#M.line])} end
    elseif M.hover then M.ends={joint(M.hover)} end
end
local function add(p)
    if smoothing() then
        if p[1]<M.lo[1] then M.lo=p end
        if p[1]>M.hi[1] then M.hi=p end
    elseif dist(p,M.points[#M.points])>=2*M.locate_px then M.points[#M.points+1]=p end
end
local function clear() M.points,M.lo,M.hi,M.drag,M.line,M.ends=nil,nil,nil,nil,nil,nil;M.stale=true end
local function changed() M.stale=true;editor.touch() end
-- px: metres of one screen pixel. held: the modifier keys (Ctrl: the ends join nothing).
function M.press(p,_,held,px)
    clear();M.opened,M.locate_px,M.free,M.drag=editor.opened,px,held.ctrl,true
    p={p[1],p[2]};M.hover=p
    if smoothing() then M.lo,M.hi=p,p else M.points={p} end
    editor.message='';changed()
end
function M.hover_at(p,held,px)
    M.hover,M.free={p[1],p[2]},held.ctrl
    if not M.drag then M.locate_px=px end
    changed()
end
function M.move(p,_,held)
    if not M.drag then return end
    M.hover,M.free={p[1],p[2]},held.ctrl
    add(M.hover);changed()
end
function M.release(p)
    if not M.drag then return end
    if M.opened~=editor.opened then clear();return end
    if p then
        p={p[1],p[2]}
        if smoothing() then add(p) elseif dist(p,M.points[#M.points])>1e-6 then M.points[#M.points+1]=p end
    end
    local points,lo,hi,px=M.points,M.lo,M.hi,M.locate_px;local brush=smoothing();clear()
    local note
    local ok,err=editor.commit(function(e)
        local id,said
        if brush then id,said=S.smooth(e,lo,hi,M.radius)
        else id,said=S.draw(e,points,{snap=not M.free and snap(px) or nil,sigma=tremor(px),deviation=3*px}) end
        if not id then return nil,said end
        note=said
    end,true)
    M.said=ok and note or nil;editor.message=ok and (note or '') or err or 'Edit refused'
    changed()
end
function M.busy() return M.drag==true end
function M.cancel() clear();editor.message='';editor.touch() end
function M.reset() clear();M.hover=nil end
-- One line for the status bar when the tool is chosen or its brush changes.
function M.hint()
    M.said=smoothing() and string.format('Drag along the ground to soften it, again for more. Brush %.1f m: - / + change it.',M.radius)
        or 'Hold the button and drag a hill: from ground to ground it replaces the part between; ending in the air makes a ramp.'
    return M.said
end
-- Before Play and another tool: the hint goes with the tool, only refusals and save errors stay.
function M.quiet() if M.said and editor.message==M.said then editor.message='' end;M.said=nil end
-- Typed - and + change the brush (any keyboard layout).
function M.text(t)
    if not smoothing() or (t~='-' and t~='+') then return end
    M.radius=math.max(S.RADIUS.min,math.min(S.RADIUS.max,M.radius+(t=='+' and M.STEP or -M.STEP)))
    editor.message=M.hint();changed()
end
function M.draw(line,handle,colors)
    -- Also after Undo or another level, without a mouse move.
    if editor.doc and (M.stale or M.seen~=editor.doc.editor.revision) then preview() end
    if smoothing() and M.hover then
        local c,r=M.hover,M.radius;local last
        for i=0,16 do local a=i*math.pi/8;local q={c[1]+r*math.cos(a),c[2]+r*math.sin(a)};if last then line(last,q,colors.path,1) end;last=q end
    end
    local pts=M.line
    if pts and (M.drag or smoothing()) then
        local n=math.min(M.PREVIEW,#pts-1);local last=pts[1]
        for i=1,n do local q=pts[1+math.floor(i*(#pts-1)/n+.5)];line(last,q,colors.active,3);last=q end
    end
    for _,q in pairs(M.ends or {}) do handle(q,colors.preview,11) end
end
function M.describe()
    if smoothing() then
        return {'Smooth [N]','Hold the button and drag along the','ground: bumps and corners get softer,','again for more. Esc drops the stroke.',
            '- / + change the brush.',string.format('Brush %.1f m each way',M.radius)}
    end
    return {'Terrain pen [B]','Hold the button and drag to draw hills.','Start and end on the ground: the part','between is replaced, the rest stays.',
        'End in the air for a ramp or new ground.','Ctrl: do not join the ground.','Esc drops the stroke; Ctrl+Z undoes it.','Smooth [N] softens what you drew.'}
end
return M
