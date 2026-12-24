-- Builds main/game/stations/<course>.json from tools/gameplay/courses.lua through the editor's own functions.
-- Run from the repository root:
--   env -i LUA_PATH='./?.lua' .cache/g1/luajit -joff tools/gameplay/build_courses.lua [course ...]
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
local source=require 'tools.gameplay.courses'
local mechanisms=require 'main.editor.editor_mechanisms'
local WORLDS={
    city={
        {assets={'tree-city','lamp','tree-city','cone','tyres'},placement='behind',tilt=false,density=.9,spacing=5,size_min=.9,size_max=1.15,slope=20,seed=11}},
    meadow={
        {assets={'tree-oak','tree-pine','bush-round'},placement='behind',tilt=false,density=1.6,spacing=3,size_min=.8,size_max=1.35,slope=35,seed=7},
        {assets={'hay','rock-large'},placement='behind',tilt=true,density=.35,spacing=3,size_min=.8,size_max=1.1,slope=15,seed=3},
        {assets={'cow','sheep','cow','pig'},placement='behind',tilt=false,offset=.2,density=1.2,spacing=2.4,size_min=.9,size_max=1.05,slope=8,seed=5},
        {assets={'grass-tuft','grass-tall','flowers','mushrooms'},placement='behind',tilt=true,density=4,spacing=1.2,size_min=.7,size_max=1.1,slope=40,seed=21}},
    quarry={
        {assets={'rock-red','cactus','rock-red','cactus','tree-pine'},placement='behind',tilt=false,density=1.6,spacing=3,size_min=.8,size_max=1.4,slope=40,seed=11},
        {assets={'dry-bush','grass-tall'},placement='behind',tilt=true,density=2,spacing=1.6,size_min=.7,size_max=1.1,slope=40,seed=5}},
    volcano={
        {assets={'spire-lava','tree-dead','spire-lava','rock-lava'},placement='behind',tilt=false,density=1.4,spacing=3,size_min=.7,size_max=1.4,slope=45,seed=13},
        {assets={'rock-lava'},placement='behind',tilt=true,density=1.4,spacing=2,size_min=.35,size_max=.7,slope=45,seed=17}}}
local CLIFF=4 -- m: height of the solid face at a jump gap
local function round(v) return math.floor(v*1000+.5)/1000 end
-- Anchors {x, y, slope in, slope out}; the tangents reach a third of the way to the neighbour.
local function anchors(run)
    local out={}
    for i,a in ipairs(run) do
        local before,after=run[i-1],run[i+1]
        local s_in,s_out=math.tan(math.rad(a[3] or 0)),math.tan(math.rad(a[4] or a[3] or 0))
        local l=before and (a[1]-before[1])/3 or 0
        local r=after and (after[1]-a[1])/3 or 0
        out[i]={p={a[1],a[2]},['in']={round(-l),round(-l*s_in)},out={round(r),round(r*s_out)},mode=a[4] and 'free' or 'smooth'}
    end
    return out
end
local ANIMALS={cow=true,sheep=true,pig=true}
-- The road at x, the way along it from its beginning (rounded down, never past its end), its slope and the point.
local function anchor(pieces,x)
    for _,piece in ipairs(pieces) do
        local way=0
        for _,part in ipairs(piece.parts) do for i=2,#part do
            local p,q=part[i-1],part[i];local l=math.sqrt((q[1]-p[1])^2+(q[2]-p[2])^2)
            if q[1]-p[1]>1e-6 and x>=p[1] and x<=q[1] then return piece.id,math.floor((way+l*(x-p[1])/(q[1]-p[1]))*1000)/1000,math.deg(math.atan2(q[2]-p[2],q[1]-p[1])),{x,p[2]+(q[2]-p[2])*(x-p[1])/(q[1]-p[1])} end
            way=way+l
        end end
    end
    error('no road at '..x)
end
local function build(id)
    local c=assert(source.courses[id],id)
    local doc=doc_lib.blank(id,c.name)
    local e=doc.editor
    local function add(o) o.id='o'..e.next_id;e.next_id=e.next_id+1;e.objects[#e.objects+1]=o;return o end
    -- A jump gap has solid faces: without them a wheel that lands short slips under the road and the car sits on its belly.
    local function wall(from,to)
        return add({type='line',name='Cliff',points={from,to}})
    end
    local function connect(a,b) e.connections[#e.connections+1]={from=a.id,to=b.id} end
    for i,run in ipairs(c.runs) do
        local a,b=run[1],run[#run]
        local first=i>1 and wall({a[1],a[2]-CLIFF},{a[1],a[2]}) or nil
        local road=add({type='curve',name='Road '..i,anchors=anchors(run)})
        if first then connect(first,road) end
        if i<#c.runs then connect(road,wall({b[1],b[2]},{b[1],b[2]-CLIFF})) end
    end
    for _,p in ipairs(c.platforms or {}) do add({type='prefab',kind='platform',name=p.name,at={p[1],p[2]},params={width=p[3],height=p[4]}}) end
    local ids={}
    local function thing(t)
        local tile=mechanisms.tile(t[1]);local gadget={}
        if tile then gadget={kind=tile.kind,set={}};for _,set in ipairs({tile.set or {},t[4] or {}}) do for k,v in pairs(set) do gadget.set[k]=v end end end
        local id='o'..e.next_id
        local o=tile and mechanisms.new_gadget(gadget,id,{t[2],t[3]}) or mechanisms.defaults(t[1],id,{t[2],t[3]})
        if not tile then for k,v in pairs(t[4] or {}) do o[k]=v end end
        o.position={round(o.position[1]),round(o.position[2])};return add(o).id
    end
    for i,t in ipairs(c.things or {}) do ids[i]=thing(t) end
    for _,l in ipairs(c.links or {}) do e.mechanism_links=e.mechanism_links or {};e.mechanism_links[#e.mechanism_links+1]={from=ids[l[1]],event='active',to=ids[l[2]],action='open'} end
    local function pickup(p,kind,id) local o=add({type='coin',kind=kind,position={round(p[1]),round(p[2])}});o.pickup_id=id or 'coin-'..o.id end
    for _,p in ipairs(c.coins or {}) do pickup(p) end
    -- A claimed gem is saved under its ID: the ID names the course revision and the gem, never its place in the file.
    for n,p in ipairs(c.gems or {}) do pickup(p,'gem',string.format('gem-r%d-%d',c.revision,n)) end
    for _,p in ipairs(c.fuel_cans or {}) do pickup(p,'fuel') end
    for _,s in ipairs(c.signs or {}) do add({type='label',position={s[1],s[2]},text=s[3]}) end
    for _,t in ipairs(c.effects or {}) do thing(t) end
    e.start={position={c.start[1],c.start[2]},speed=0}
    e.finish={position={c.finish[1],c.finish[2]},direction=1}
    e.fuel=c.fuel;e.medal_times=c.medals;e.revision=1
    assert(doc_lib.set_material(e,{version=1,preset=c.preset}))
    local layers=backgrounds.defaults(c.preset)
    -- Every foreground is tall enough to hide the road and pickups ahead on a downhill.
    layers.layers[6].visible=false
    assert(doc_lib.set_backgrounds(e,layers))
    local pieces={}
    for _,o in ipairs(e.objects) do if doc_lib.terrain(o) then pieces[#pieces+1]={id=o.id,parts=doc_lib.parts(o)} end end
    -- Nothing is scattered close to START, FINISH and the arrows.
    local free={e.start.position,e.finish.position}
    local block={version=1,next_id=1,items={}}
    for _,t in ipairs(c.scenes or {}) do
        local id,at,slope,point=anchor(pieces,t[1]);local item={id='d'..block.next_id,source=id,distance=at,placement='behind',tilt=false,offset=0,asset=t[2]}
        for k,v in pairs(t[3] or {}) do if k=='to' then local other;other,item.to=anchor(pieces,v);assert(other==id,'a fence stays on one road') else item[k]=v end end
        assert(not ANIMALS[t[2]] or math.abs(slope)<=8,'an animal stands upright, the road at '..t[1]..' is too steep')
        if t[2]=='arrow' then free[#free+1]=point end
        block.next_id=block.next_id+1;block.items[#block.items+1]=item
    end
    for _,pass in ipairs(c.dressing or WORLDS[c.preset]) do
        -- Earlier passes stay: populate replaces only items marked generated.
        for _,o in ipairs(block.items) do o.generated=nil end
        block=assert(populate.run(block,pieces,pass,pass.stretch,free))
    end
    assert(doc_lib.set_decorations(e,block))
    local d=assert(doc_lib.compile(doc))
    assert(#d.decorations.items+#(d.decorations.fences or {})==#block.items,'a decoration lies off its road')
    d.race_revision=c.revision
    local text=enc(d)
    assert(station.validate(J.decode(text)))
    local f=assert(io.open('main/game/stations/'..id..'.json','w'));f:write(text,'\n');f:close()
    local n=0;for _,chain in ipairs(d.chains) do n=n+#chain end
    print(id,c.preset,#d.chains..' runs',n..' points',#block.items..' decorations')
end
for _,id in ipairs(arg[1] and arg or source.order) do build(id) end
