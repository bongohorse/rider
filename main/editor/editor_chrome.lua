-- #684: drives the HTML editor chrome (main/editor/web/chrome.js): floating tool bar, level chip and system
-- buttons. The chrome only renders and queues the same button names the Defold editor uses; the editor
-- handles them through on_button, so commands, shortcuts and Undo stay in Lua (level-editor contract #682).
-- Outside HTML5 the Defold top bar and tool section remain as the fallback.
local kit=require 'main.editor.editor_ui_kit'
local M={loaded=false}
function M.ensure()
    if M.loaded or not html5 then return M.loaded end
    kit.ensure()
    html5.run(assert(sys.load_resource('/main/editor/web/chrome.js'),'Missing editor chrome'))
    M.loaded=true
    return true
end
function M.active() return M.loaded end
-- state: {visible, tool, undo, redo, title, status, warnings={count, blocking, label}}
function M.render(state)
    if not M.loaded then return end
    local text=json.encode(state)
    if text==M.last then return end
    M.last=text
    html5.run('window.riderChrome.render('..text..')')
end
function M.hide() if M.loaded and M.last~='hidden' then M.last='hidden';html5.run('window.riderChrome.render({visible:false})') end end
-- #705: the Decor tab's presets (thumbnails included) are sent once, not with every state.
function M.palette(list)
    if not M.loaded then return end
    local lib=require 'main.decorations.library'
    html5.run('window.riderChrome.palette('..json.encode({worlds=lib.WORLDS,categories=lib.CATEGORIES,items=list})..')')
end
-- #689: the Objects tab's groups and tiles (pictures included), sent once.
function M.things(list) if M.loaded then html5.run('window.riderChrome.things('..json.encode(list)..')') end end
-- #175: the Passages tab: {groups, items (ready), own}, each with its outline.
function M.passages(list) if M.loaded then html5.run('window.riderChrome.passages('..json.encode(list)..')') end end
-- #705: true once after the Decor search took the keyboard from the canvas (that blur is not a window switch).
function M.took_focus() return M.loaded and html5.run('window.riderChrome.tookFocus()')=='true' end
-- #706: Background and Texture presets (thumbnails included) for the library tabs, sent once.
function M.looks(bg,tex)
    if not M.loaded then return end
    html5.run('window.riderChrome.looks('..json.encode({bg=bg,tex=tex})..')')
end
-- #687: the course profile for the minimap (sent when the revision changes, not with every state).
function M.minimap(data)
    if not M.loaded then return end
    html5.run('window.riderChrome.minimap('..json.encode(data)..')')
end
function M.view_rect(rect)
    if not M.loaded then return end
    local text=json.encode(rect or false)
    if text==M.last_rect then return end
    M.last_rect=text
    html5.run('window.riderChrome.viewRect('..text..')')
end
-- #688: the bottom status line, sent only when it changes.
function M.status(s)
    if not M.loaded then return end
    local text=json.encode(s or false)
    if text==M.last_status then return end
    M.last_status=text
    html5.run('window.riderChrome.statusLine('..text..')')
end
-- #717: true while the pointer is over a chrome element (the world wheel zoom/scroll then stays off).
function M.over() return M.loaded and html5.run('window.riderChrome.over()')=='true' end
-- Button names clicked since the last call.
function M.take()
    if not M.loaded then return {} end
    local text=html5.run('window.riderChrome.take()')
    if text=='[]' or text=='' then return {} end
    local ok,list=pcall(json.decode,text)
    return ok and type(list)=='table' and list or {}
end
-- Chrome button centres in canvas space, for the debug test state (window.riderEditor.buttons).
function M.rects()
    if not M.loaded then return {} end
    local ok,r=pcall(json.decode,html5.run('window.riderChrome.rects()'))
    return ok and type(r)=='table' and r or {}
end
return M
