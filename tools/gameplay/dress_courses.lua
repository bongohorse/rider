-- Gives the three shipped courses their world: background, track material and decorations.
-- Visual only: it stops if the driving line, start, finish, pickups, fuel or medals would change.
-- Run from the repository root: LUA_PATH='./?.lua' .cache/g1/luajit... tools/gameplay/dress_courses.lua
local J=require 'tests.gameplay.lib.json'
local function enc(v)
    if type(v)=='string' then return (string.format('%q',v):gsub('\\\n','\\n')) end
    -- Shortest text that reads back as the same number.
    if type(v)=='number' then for n=14,17 do local s=string.format('%.'..n..'g',v);if tonumber(s)==v then return s end end end
    if type(v)~='table' then return tostring(v) end
    if #v>0 then local o={};for i,x in ipairs(v) do o[i]=enc(x) end;return '['..table.concat(o,',')..']' end
    local keys={};for k in pairs(v) do keys[#keys+1]=k end;table.sort(keys,function(a,b) return tostring(a)<tostring(b) end)
    local o={};for i,k in ipairs(keys) do o[i]=string.format('%q',tostring(k))..':'..enc(v[k]) end
    return '{'..table.concat(o,',')..'}'
end
json={decode=J.decode,encode=enc}
sys={get_config_number=function(_,d) return d end,get_engine_info=function() return {is_debug=false} end,get_config_int=function(_,d) return d end,get_config_string=function(_,d) return d end}
local doc_lib=require 'main.editor.editor_doc'
local populate=require 'main.decorations.populate'
local backgrounds=require 'main.backgrounds.source'
local station=require 'main.game.station_data'
local WORLDS={
    ['first-run']={preset='meadow',passes={
        {assets={'tree-oak','tree-pine','bush-round'},placement='behind',tilt=false,density=1.6,spacing=3,size_min=.8,size_max=1.35,slope=35,seed=7},
        {assets={'grass-tuft','grass-tall','flowers','mushrooms'},placement='behind',tilt=true,density=4,spacing=1.2,size_min=.7,size_max=1.1,slope=40,seed=21}}},
    ['rolling-hills']={preset='quarry',passes={
        {assets={'rock-large','rock-small','stump'},placement='behind',tilt=true,density=1.8,spacing=2.5,size_min=.7,size_max=1.4,slope=40,seed=11},
        {assets={'grass-tuft'},placement='behind',tilt=true,density=1.5,spacing=2,size_min=.7,size_max=1,slope=40,seed=5}}},
    ['ridge-run']={preset='volcano',passes={
        {assets={'rock-large','rock-small'},placement='behind',tilt=true,density=2.2,spacing=2,size_min=.6,size_max=1.5,slope=45,seed=13}}}}
-- Largest numeric difference between two values; huge when their shape differs.
local function distance(a,b)
    if type(a)=='number' and type(b)=='number' then return math.abs(a-b) end
    if type(a)~='table' or type(b)~='table' then return a==b and 0 or math.huge end
    local worst=0
    for k in pairs(a) do worst=math.max(worst,distance(a[k],b[k])) end
    for k in pairs(b) do if a[k]==nil then return math.huge end end
    return worst
end
local KEEP={'chains','spawn','start_speed','coins','fuel','medal_times','race_revision'}
for _,id in ipairs({'first-run','rolling-hills','ridge-run'}) do
    local path='main/game/stations/'..id..'.json'
    local f=assert(io.open(path));local old=J.decode(f:read('*a'));f:close()
    local world=WORLDS[id]
    local doc=doc_lib.open_level(old);local e=doc.editor
    doc.id,doc.name=old.id,old.name
    e.fuel=e.fuel or old.fuel;e.medal_times=e.medal_times or old.medal_times
    assert(doc_lib.set_material(e,{version=1,preset=world.preset}))
    local layers=backgrounds.defaults(world.preset)
    -- The quarry and volcano foregrounds are tall enough to hide the road ahead.
    layers.layers[6].visible=world.preset=='meadow'
    assert(doc_lib.set_backgrounds(e,layers))
    local pieces={}
    for _,o in ipairs(e.objects) do if doc_lib.terrain(o) then pieces[#pieces+1]={id=o.id,parts=doc_lib.parts(o)} end end
    local block={version=1,next_id=1,items={}}
    for _,pass in ipairs(world.passes) do
        -- Earlier passes stay: populate replaces only items marked generated.
        for _,o in ipairs(block.items) do o.generated=nil end
        block=assert(populate.run(block,pieces,pass,nil,{e.start.position,old.finish.position}))
    end
    assert(doc_lib.set_decorations(e,block))
    local new=assert(doc_lib.compile(doc))
    new.race_revision=old.race_revision
    -- A recompile may differ in the last printed digit only; the file then keeps its original numbers.
    for _,k in ipairs(KEEP) do
        local off=distance(new[k],old[k])
        assert(off<1e-9,id..': '..k..' would change by '..off)
        new[k]=old[k]
    end
    assert(distance(new.finish.line,old.finish.line)<1e-9,id..': finish would change');new.finish=old.finish
    new.bounds=old.bounds
    assert(station.validate(J.decode(enc(new))))
    f=assert(io.open(path,'w'));f:write(enc(new),'\n');f:close()
    print(id,world.preset,#block.items..' decorations','schema '..new.schema)
end
