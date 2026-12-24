-- The player's own passages (#175): one library in this browser or on this device, in two alternating save slots like the
-- levels (custom.slot_store), so a failed write keeps the last good one.
local custom=require 'main.game.custom'
local M={VERSION=1,MAX=40,BYTES=400000,NAME=32}
local SLOTS={'editor-passages-a','editor-passages-b'}
function M.parse(text)
    local ok,d=pcall(json.decode,text)
    if not ok or type(d)~='table' then return nil,'The passage library is damaged' end
    if d.version~=M.VERSION then return nil,'The passage library is from another version of Rider',true end
    if type(d.next)~='number' or type(d.items)~='table' or #d.items>M.MAX then return nil,'The passage library is damaged' end
    local seen={}
    for _,o in ipairs(d.items) do
        if type(o)~='table' or type(o.id)~='string' or not o.id:match('^own%d+$') or seen[o.id] or type(o.name)~='string' or type(o.clip)~='table' then return nil,'The passage library is damaged' end
        seen[o.id]=true
    end
    return d
end
-- The library {next, items={{id, name, clip}}}. blocked: why nothing can be saved here.
function M.open()
    M.store=M.store or custom.slot_store(SLOTS,M.parse)
    local found,err=M.store.restore();local newest=M.store.newest()
    M.blocked=err or newest and newest.unsupported or not found and M.store.exists() and 'The passage library cannot be read' or nil
    M.data=found and found.doc or {version=M.VERSION,next=1,items={}}
    return M.data
end
function M.list() return (M.data or M.open()).items end
function M.find(id) for i,o in ipairs(M.list()) do if o.id==id then return o,i end end end
local function clean(name)
    name=tostring(name or ''):gsub('%c',' '):gsub('^%s+',''):gsub('%s+$','')
    -- Cut at a whole character.
    if #name>M.NAME then
        local n=M.NAME
        while n>0 and name:byte(n+1)>=128 and name:byte(n+1)<192 do n=n-1 end
        name=name:sub(1,n)
    end
    return name~='' and name or nil
end
-- Writes a changed library; only then it counts.
local function change(fn)
    M.list()
    if M.blocked then return nil,M.blocked..'; nothing was changed.' end
    local d={version=M.VERSION,next=M.data.next,items={}}
    for i,o in ipairs(M.data.items) do d.items[i]={id=o.id,name=o.name,clip=o.clip} end
    local id,err=fn(d)
    if not id then return nil,err end
    local text=json.encode(d)
    if #text>M.BYTES then return nil,'Your passages take too much room. Delete one first.' end
    local ok,why=M.store.save(text)
    if not ok then return nil,'Not saved: '..tostring(why) end
    M.data=d
    return id
end
function M.add(name,clip)
    return change(function(d)
        if #d.items>=M.MAX then return nil,'At most '..M.MAX..' own passages. Delete one first.' end
        local id='own'..d.next
        table.insert(d.items,1,{id=id,name=clean(name) or 'Passage '..d.next,clip=clip});d.next=d.next+1
        return id
    end)
end
function M.rename(id,name)
    name=clean(name)
    if not name then return nil,'A passage needs a name.' end
    return change(function(d) for _,o in ipairs(d.items) do if o.id==id then o.name=name;return id end end return nil,'This passage no longer exists.' end)
end
function M.remove(id)
    return change(function(d) for i,o in ipairs(d.items) do if o.id==id then table.remove(d.items,i);return id end end return nil,'This passage no longer exists.' end)
end
return M
