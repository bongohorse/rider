-- Passages (#175) in the editor. Tool `passage`: a click puts the chosen one into the course. Tool `passage_cut`: dragging
-- along the course keeps that stretch as an own passage. Each placement is one Undo step.
local editor=require 'main.editor.editor'
local P=require 'main.editor.editor_passages'
local ready=require 'main.editor.editor_passages_ready'
local store=require 'main.editor.editor_passage_store'
-- REACH: how far above or below the ground a click still means it (metres, or pixels when zoomed out). LINES: what the
-- overlay leaves for the preview (64 lines in all); DOTS: its points.
local M={raw=true,REACH={m=4,px=60},LINES=48,DOTS=14,sent=nil}
local built={}
local function clip(id)
    if built[id] then return built[id] end
    for _,s in ipairs(ready.items) do if s.id==id then built[id]=P.build(s);return built[id] end end
    local own=store.find(id);return own and own.clip
end
local function name(id)
    for _,s in ipairs(ready.items) do if s.id==id then return s.name end end
    local own=store.find(id);return own and own.name
end
local function cutting() return editor.tool=='passage_cut' end
local function within(px) return math.max(M.REACH.m,M.REACH.px*px) end
local function changed() M.stale=true;editor.touch() end
-- Chooses a passage; false if it cannot be used.
function M.arm(id)
    local c=clip(id);local ok,err
    if c then ok,err=P.usable(c) end
    if not ok then M.armed=nil;editor.message=c and 'This passage cannot be used here: '..err or 'This passage no longer exists.';changed();return false end
    M.armed=id;changed();return true
end
local function preview()
    M.stale,M.seen,M.plan=false,editor.doc.editor.revision,nil
    if cutting() then
        local a=M.hover and P.ground(editor.doc.editor,M.from or M.hover,within(M.px));local b=M.from and P.ground(editor.doc.editor,M.hover,within(M.px))
        M.plan={a=a and a.q,b=b and b.q}
    elseif M.armed and M.hover then M.plan=P.plan(editor.doc.editor,clip(M.armed),M.hover,not M.free and within(M.px) or nil) end
end
function M.press(p,_,held,px)
    M.hover,M.free,M.px,M.opened={p[1],p[2]},held.ctrl,px,editor.opened
    if cutting() then M.from=M.hover;M.drag=true;editor.message='';changed();return end
    if not M.armed or not clip(M.armed) then editor.message='Choose a passage in the library first.';changed();return end
    local note
    M.landed=nil
    local ok,err=editor.commit(function(e) local ids,said,new_end=P.insert(e,clip(M.armed),M.hover,not M.free and within(px) or nil);if not ids then return nil,said end;note,M.landed=said,new_end end,true)
    M.said=ok and note or nil;editor.message=ok and note or err or 'Edit refused';changed()
end
function M.hover_at(p,held,px) M.hover,M.free,M.px={p[1],p[2]},held.ctrl,px;changed() end
function M.leave() if M.hover and not M.drag then M.hover=nil;changed() end end
function M.move(p,_,held) if M.drag then M.hover,M.free={p[1],p[2]},held.ctrl;changed() end end
function M.release(p)
    if not M.drag then return end
    local from,to=M.from,p or M.hover;M.drag,M.from=false,nil
    if M.opened~=editor.opened then return end
    local c,err=P.cut(editor.doc.editor,from,to,within(M.px))
    if c then M.keep(c) else editor.message=err;changed() end
end
-- Saves a passage and takes it in hand.
function M.keep(c)
    local ok,err=P.usable(c);local id
    if ok then id,err=store.add(nil,c) end
    if not id then editor.message=err;changed();return end
    M.kept=M.arm(id) and id or nil
    return M.kept
end
function M.keep_selection()
    local ids=editor.selected_ids()
    local c,err=P.from(editor.doc.editor,ids)
    if not c then editor.message=err;changed();return end
    return M.keep(c)
end
function M.rename(id,text) local ok,err=store.rename(id,text);editor.message=ok and 'Named "'..name(id)..'".' or err;changed() end
function M.remove(id)
    local was=name(id);local ok,err=store.remove(id)
    if ok and M.armed==id then M.armed=nil end
    editor.message=ok and 'Deleted "'..was..'" from your passages. Placed copies stay.' or err;changed()
end
function M.busy() return M.drag==true end
function M.cancel() M.drag,M.from=false,nil;editor.message='';changed() end
function M.reset() M.drag,M.from,M.hover,M.plan=false,nil,nil,nil end
function M.hint()
    local kept=M.kept;M.kept=nil
    M.said=kept and 'Kept as "'..name(kept)..'": click where it goes. Name it in the library.' or cutting() and 'Drag along the course from where the passage starts to where it ends; the course stays as it is.'
        or M.armed and 'Click where "'..tostring(name(M.armed))..'" goes: the course opens there and the rest moves on. Ctrl: on its own.' or 'Choose a passage in the library.'
    return M.said
end
function M.quiet() if M.said and editor.message==M.said then editor.message='' end;M.said=nil end
function M.text() end
function M.draw(line,handle,colors)
    if not editor.doc then return end
    if M.stale or M.seen~=editor.doc.editor.revision then preview() end
    local v=M.plan
    if not v then return end
    if cutting() then
        if v.a then handle(v.a,colors.preview,11) end
        if v.a and v.b then handle(v.b,colors.preview,11);line(v.a,v.b,colors.active,2) end
        return
    end
    local s,d=v.shape,v.d;local total=0
    for _,l in ipairs(s.lines) do total=total+#l-1 end
    local left=M.LINES
    for _,l in ipairs(s.lines) do
        local n=math.min(#l-1,math.max(1,math.floor((#l-1)*M.LINES/math.max(total,M.LINES))));local last=l[1]
        for i=1,n do if left>0 then
            local q=l[1+math.floor(i*(#l-1)/n+.5)];line({last[1]+d[1],last[2]+d[2]},{q[1]+d[1],q[2]+d[2]},colors.active,l.thing and 2 or 3);last=q;left=left-1
        end end
    end
    for i=1,math.min(M.DOTS,#s.things) do local t=s.things[i];handle({t[1]+d[1],t[2]+d[2]},colors.point,7) end
    if v.at then
        if v.from[1]>v.q[1] then line(v.q,v.from,colors.active,3) end
        if v.rest[1]>v.to[1] then line(v.to,v.rest,colors.active,3) end
        handle(v.q,colors.preview,11);handle(v.rest,colors.preview,11)
    end
end
function M.describe()
    if cutting() then return {'Keep a passage','Hold the button and drag along the','course: the road between, with all','that stands on it, becomes a passage','of your own. The course does not','change. Esc drops it.'} end
    local lines={'Passage','Click on the ground: the course opens','there and everything behind it moves','on. Nothing is replaced.','At the end of the course FINISH','moves along. Ctrl: on its own.'}
    if M.armed and clip(M.armed) then local b=P.shape(clip(M.armed)).box;table.insert(lines,2,string.format('%s, %.0f m',tostring(name(M.armed)),b[2]-b[1])) end
    return lines
end
-- For the library tab: outlines small enough to send, once per change.
local function tile(id,label,c,group)
    local s=P.shape(c);local b=s.box;local function r(v) return math.floor(v*10+.5)/10 end
    local t={id=id,name=label,group=group,box={r(b[1]),r(b[2]),r(b[3]),r(b[4])},lines={},dots={}}
    for i=1,math.min(#s.lines,60) do
        local l=s.lines[i];local out={};local step=math.max(1,math.floor(#l/30))
        for k=1,#l-1,step do out[#out+1]=r(l[k][1]);out[#out+1]=r(l[k][2]) end
        out[#out+1]=r(l[#l][1]);out[#out+1]=r(l[#l][2]);t.lines[i]={thing=l.thing or false,p=out}
    end
    for i=1,math.min(#s.things,40) do local q=s.things[i];t.dots[i]={r(q[1]),r(q[2]),q[3]} end
    return t
end
function M.tiles()
    local list={groups=ready.groups,items={},own={}}
    for i,s in ipairs(ready.items) do list.items[i]=tile(s.id,s.name,clip(s.id),s.group) end
    for _,o in ipairs(store.list()) do
        local ok,t=pcall(tile,o.id,o.name,o.clip)
        list.own[#list.own+1]=ok and t or {id=o.id,name=o.name,box={0,1,0,1},lines={},dots={}}
    end
    return list
end
-- Changes with every change of the own passages.
function M.version() return store.data or store.open() end
return M
