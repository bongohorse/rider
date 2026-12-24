-- Course objects in the editor (#689-#693): place, save, reopen, compile, change, mirror, copy and remove.
local J=require 'tests.gameplay.lib.json'
local function enc(v)
    if type(v)=='string' then return string.format('%q',v) end
    if type(v)~='table' then return tostring(v) end
    if #v>0 or next(v)==nil then local o={};for i,x in ipairs(v) do o[i]=enc(x) end;return '['..table.concat(o,',')..']' end
    local keys={};for k in pairs(v) do keys[#keys+1]=k end;table.sort(keys,function(a,b) return tostring(a)<tostring(b) end)
    local o={};for i,k in ipairs(keys) do o[i]=string.format('%q',tostring(k))..':'..enc(v[k]) end
    return '{'..table.concat(o,',')..'}'
end
json={decode=J.decode,encode=enc}
sys=sys or {get_config_number=function(_,d) return d end,get_engine_info=function() return {is_debug=false} end,get_config_int=function(_,d) return d end,get_config_string=function(_,d) return d end}
html5=nil
local D=require 'main.editor.editor_doc'
local E=require 'main.editor.editor_edit'
local M=require 'main.editor.editor_mechanisms'
local kinds=require 'main.game.gadget_kinds'
local looks=require 'main.game.gadget_look'
local data=require 'main.game.station_data'
local function near(a,b,why) assert(math.abs(a-b)<1e-6,(why or '')..': '..tostring(a)..' ~= '..tostring(b)) end
local function base()
    local d=D.blank('things','Things');d.editor.objects[1]={id='o1',type='line',points={{-20,0},{200,0}}};d.editor.next_id=2
    return d
end
local function add(d,tile,x) local e=d.editor;local id='o'..e.next_id;e.next_id=e.next_id+1;e.objects[#e.objects+1]=M.new_gadget(M.tile(tile),id,{x,0});D.refresh_version(e);return e.objects[#e.objects] end

-- One of every tile: valid, version 20 (19 without chains and effects), compiled as mechanism version 2, and the same after a reload.
local d=base();assert(D.validate(d) and d.editor.editor_version==13,'a level without objects keeps its version')
for i,t in ipairs(kinds.TILES) do
    local o=add(d,t.id,10+i*12)
    -- An effect is made of particles, not of pictures (course_effects.lua).
    assert((#looks.parts(o)>0)==(t.kind~='effect') and #M.outline(o)>=4 and M.distance(o,o.position)==0,t.id)
end
assert(d.editor.editor_version==20 and D.validate(d))
local nineteen=D.copy(d);for i=#nineteen.editor.objects,1,-1 do local t=nineteen.editor.objects[i].type;if t=='chain' or t=='effect' then table.remove(nineteen.editor.objects,i) end end
D.refresh_version(nineteen.editor);assert(nineteen.editor.editor_version==19 and D.validate(nineteen))
add(nineteen,'chain',500);assert(nineteen.editor.editor_version==20)
-- A level with a chain that was saved as 19 still opens.
nineteen.editor.editor_version,nineteen.editor.compiler_version=19,19;assert(D.validate(nineteen))
local out=assert(D.compile(d));assert(out.mechanisms.version==2 and #out.mechanisms.gadgets==#kinds.TILES and out.schema==5,'compiled')
assert(data.validate(out))
local again=assert(D.open_level(J.decode(enc(out))));assert(#again.editor.objects==#d.editor.objects and again.editor.editor_version==20)
assert(enc(assert(D.compile(again)).mechanisms)==enc(out.mechanisms),'the same after saving and opening')
-- An older version number refuses the objects instead of dropping them.
local old=D.copy(d);old.editor.editor_version,old.editor.compiler_version=17,17
local ok,err,future=D.validate(old);assert(not ok and future and err:match('19'),err)
-- An editor-12 block cannot hold them either, and says so instead of losing them.
local twelve=D.copy(d);twelve.editor.objects,twelve.editor.mechanism_links={d.editor.objects[1]},nil
twelve.editor.editor_version,twelve.editor.compiler_version,twelve.editor.mechanisms=12,12,D.copy(out.mechanisms)
ok,err,future=D.validate(twelve);assert(not ok and future and err:match('19'),err)
-- Opened as lines, a level keeps every object with its ID and settings: a file without editor data, a file
-- from a newer editor, and the compiled side of a conflict. New objects never reuse their IDs.
local function lines_keep(level,why)
    local opened=assert(D.open_level(level));local n,top=0,0
    for _,o in ipairs(opened.editor.objects) do
        if M.gadget(o) then n=n+1;assert(o.kind==nil and enc(o)==enc(d.editor.objects[n+1]),why..': '..o.id) end
        top=math.max(top,tonumber(o.id:match('^o(%d+)$') or 0))
    end
    assert(n==#kinds.TILES and opened.editor.next_id>top and opened.editor.editor_version==20,why)
    assert(D.validate(opened));assert(enc(assert(D.compile(opened)).mechanisms)==enc(out.mechanisms),why..' compiles the same objects')
    return opened
end
local plain=D.copy(out);plain.editor=nil;lines_keep(plain,'no editor data')
local newer=D.copy(out);newer.editor.editor_version=99;lines_keep(newer,'a newer editor')
local clash=D.copy(out);clash.chains[1][1][2]=clash.chains[1][1][2]+1
local _,_,conflict=D.open_level(clash);assert(conflict and conflict.lines,'a conflict offers its lines')
local kept=0;for _,o in ipairs(conflict.lines.editor.objects) do if M.gadget(o) then kept=kept+1 end end;assert(kept==#kinds.TILES,'the conflict lines keep the objects')
-- A plate that a ball presses stays valid on the way.
local pressed=base();local presser=add(pressed,'ball',5);local pad=M.defaults('plate','o'..pressed.editor.next_id,{9,0});pressed.editor.next_id=pressed.editor.next_id+1
pad.actors={'vehicle',presser.id};pressed.editor.objects[#pressed.editor.objects+1]=pad
local flat=assert(D.compile(pressed));flat.editor=nil;assert(D.validate((assert(D.open_level(flat)))))
-- Together with a ground texture, a background and the 3D look they bring.
local full=base();add(full,'ball',5);assert(D.set_material(full.editor,{version=1,preset='meadow'}));assert(full.editor.editor_version==19)
local compiled,why=D.compile(full);assert(compiled,why);assert(D.open_level(J.decode(enc(compiled))))
-- Crates, plates and gates alone stay mechanism version 1.
local o1=base();o1.editor.objects[2]=M.defaults('crate','o2',{4,0});o1.editor.next_id=3
assert(D.validate(o1) and o1.editor.editor_version==13 and D.compile(o1).mechanisms.version==1)

-- Properties: degrees are typed, radians are stored; limits and choices as in the table.
local s=base();local ball,spring,belt,turbo,seesaw=add(s,'ball',5),add(s,'spring',15),add(s,'conveyor',30),add(s,'turbo',50),add(s,'seesaw',80)
local e=s.editor
assert(M.set(e,spring.id,'angle','30'));near(spring.angle,math.rad(30));assert(M.display(spring,'angle')=='30.0')
ok,err=M.set(e,spring.id,'power',99);assert(not ok and err:match('Launch speed must be 3 to 20'),err)
assert(M.set(e,ball.id,'material') and ball.material=='wood','a choice steps on');assert(M.display(ball,'material')=='Wood')
assert(M.set(e,seesaw.id,'x',82) and seesaw.position[1]==82)
-- A new size leaves the object standing on its ground; turning a box keeps its middle, a seesaw's foot grows.
local function low(o) return kinds.extents(o)[3] end
local ground=low(ball);assert(M.set(e,ball.id,'radius',2));near(low(ball),ground,'a bigger ball stands');assert(ball.position[2]>1.9)
local crate=add(s,'box',95);assert(M.set(e,crate.id,'height',6));near(low(crate),0,'a taller box stands')
local middle=crate.position[2];assert(M.set(e,crate.id,'angle',20));near(crate.position[2],middle,'turned about its middle')
assert(M.set(e,belt.id,'length',12));near(belt.position[2],0,'a pad stays in the road')
assert(M.set(e,seesaw.id,'limit',10));near(seesaw.position[2],kinds.lift(seesaw),'the foot fits the new limit')
assert(M.set(e,seesaw.id,'length',10));near(seesaw.position[2],kinds.lift(seesaw),'the foot fits the new length')
assert(D.validate(s))
local zone=add(s,'motor',120);assert(D.label(zone)=='Motor zone '..zone.id and D.label(ball)=='Ball '..ball.id)
-- A zone is picked at its rim and its middle, not anywhere inside.
assert(M.distance(turbo,{turbo.position[1]+1.6,turbo.position[2]})>.5 and M.distance(turbo,{turbo.position[1]+2.5,turbo.position[2]})<1e-9)
-- A ball can press a plate; removing it takes it off the plate.
local plate=M.defaults('plate','o'..e.next_id,{100,0});e.next_id=e.next_id+1;e.objects[#e.objects+1]=plate
assert(M.set(e,plate.id,'actor:'..ball.id) and D.validate(s) and D.compile(s));near(#plate.actors,2)
assert(not M.set(e,plate.id,'actor:'..turbo.id),'a zone cannot')
local _,actors=E.remove(e,{ball.id});assert(actors==1 and #plate.actors==1 and D.validate(s))
-- Mirror: a spring tilts the other way, a conveyor and a turbo push the other way.
local ids=E.mirror(e,{spring.id,belt.id,turbo.id},1);assert(D.validate(s))
local seen={};for _,o in ipairs(e.objects) do for _,id in ipairs(type(ids)=='table' and ids or {}) do if o.id==id then seen[o.type]=o end end end
near(seen.spring.angle,-spring.angle);near(seen.conveyor.speed,-belt.speed);near(math.cos(seen.turbo.angle),-1)
-- START is blocked by a boulder, not by a zone.
local b=base();local rock=add(b,'boulder',0);assert(D.blocked(b.editor,{rock.position[1],.7}).id==rock.id)
b=base();add(b,'turbo',0);local hit=D.blocked(b.editor,{0,1.2});assert(not hit or hit.type~='turbo')
-- The cap names its limit.
local many=base();for i=1,kinds.MAX+1 do add(many,'ball',i*2) end;ok,err=D.validate(many);assert(not ok and err:match('at most 48'),err)
print('PASS course objects in the editor')
