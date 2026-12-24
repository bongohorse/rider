-- O1: bounded typed crate/plate/gate data; version 2 adds the course objects of gadget_kinds.lua in d.gadgets. Metres, seconds and SI motor force at the source boundary.
-- Every list (crates, plates, gates, plate actors, links) must be a dense array (#394): a JSON null member
-- decodes to a hole that ipairs stops at, so entries after it would skip validation while `#t` (M.cost)
-- still counted them. main.game.dense checks the shape without `#t`; {} is a valid empty list.
local dense=require 'main.game.dense'
local gadgets=require 'main.game.gadget_kinds'
local M={MAX=8,MAX_LINKS=32,MAX_COORD=600,CRATE_HALF=.6,CRATE_MASS=8,PLATE_HALF=1.5,GATE_HALF=.3,GATE_HEIGHT=3,GUARD=1,FORCE=250}
local function finite(n) return type(n)=='number' and n==n and math.abs(n)<100000 end
local function point(p) return type(p)=='table' and #p==2 and finite(p[1]) and finite(p[2]) and math.abs(p[1])<=M.MAX_COORD and math.abs(p[2])<=M.MAX_COORD end
local function fields(t,allowed) for k in pairs(t) do if not allowed[k] then return nil,'Unsupported mechanism field '..tostring(k),true end end;return true end
local function id(v) return type(v)=='string' and #v<=64 and v:match('^[a-z][a-z0-9%-]*$') and v~='vehicle' end
function M.extents(d)
 local a={};if not d then return a end
 for _,v in ipairs(d.crates) do a[#a+1]={v.position[1]-.9,v.position[1]+.9,v.position[2]-.9,v.position[2]+.9} end
 for _,v in ipairs(d.plates) do a[#a+1]={v.position[1]-(v.width or 3)/2,v.position[1]+(v.width or 3)/2,v.position[2]-.05,v.position[2]+.55} end
 for _,v in ipairs(d.gates) do a[#a+1]={v.position[1]-M.GUARD,v.position[1]+M.GUARD,v.position[2]-1.5,v.position[2]+1.5+v.travel} end
 -- An effect is a picture: it moves no bounds, whose floor ends a run.
 for _,v in ipairs(d.gadgets or {}) do if v.kind~='effect' then a[#a+1]=gadgets.extents(v) end end
 return a
end
function M.validate(d,bounds)
 if d==nil then return true end
 if type(d)~='table' or (d.version~=1 and d.version~=2) then return nil,'Unsupported mechanism version',true end
 local ok,err,unknown=fields(d,{version=true,crates=true,plates=true,gates=true,links=true,gadgets=d.version==2 or nil});if not ok then return nil,err,unknown end
 local ids={vehicle='actor'}
 for _,kind in ipairs({'crates','plates','gates'}) do
  local n,why=dense.length(d[kind],M.MAX);if not n then return nil,'Mechanism '..kind..' '..why end
  for _,v in ipairs(d[kind]) do
   if type(v)~='table' or not id(v.id) or ids[v.id] or not point(v.position) then return nil,'Invalid/duplicate mechanism ID or position (within 600 m)' end
   ids[v.id]=kind
   local allowed={id=true,position=true};if kind=='crates' then allowed.angle=true;allowed.mass=true;allowed.friction=true;allowed.restitution=true elseif kind=='plates' then allowed.width=true;allowed.actors=true;allowed.mode=true;allowed.pulse_seconds=true;allowed.initial_on=true elseif kind=='gates' then allowed.travel=true;allowed.speed=true;allowed.initial_open=true;allowed.condition=true end
   local supported,why,future=fields(v,allowed);if not supported then return nil,why,future end
   if kind=='crates' and v.angle~=nil and (not finite(v.angle) or math.abs(v.angle)>math.pi) then return nil,'Crate angle must be between -pi and pi radians' end
   if kind=='gates' and v.condition~=nil and v.condition~='any' and v.condition~='all' then return nil,'Unsupported gate input rule (any/all)',true end
   if kind=='crates' and ((v.mass~=nil and (not finite(v.mass) or v.mass<1 or v.mass>40)) or (v.friction~=nil and (not finite(v.friction) or v.friction<0 or v.friction>1.5)) or (v.restitution~=nil and (not finite(v.restitution) or v.restitution<0 or v.restitution>.5))) then return nil,'Crate mass 1-40 kg, friction 0-1.5 and restitution 0-0.5 required' end
   if kind=='plates' and v.width~=nil and (not finite(v.width) or v.width<1 or v.width>8) then return nil,'Plate width must be 1-8 m' end
   if kind=='plates' and v.mode~=nil and v.mode~='pulse' and v.mode~='toggle' and v.mode~='hold' then return nil,'Unsupported plate mode',true end
   if kind=='plates' and ((v.pulse_seconds~=nil and (not finite(v.pulse_seconds) or v.pulse_seconds<.1 or v.pulse_seconds>30)) or (v.initial_on~=nil and type(v.initial_on)~='boolean')) then return nil,'Plate mode must be pulse, toggle or hold; pulse duration 0.1-30 s' end
   if kind=='gates' and v.initial_open~=nil and type(v.initial_open)~='boolean' then return nil,'Gate initial_open must be boolean' end
   if kind=='gates' and (not finite(v.travel) or v.travel<3.5 or v.travel>6 or v.position[2]+v.travel>M.MAX_COORD or not finite(v.speed) or v.speed<.25 or v.speed>2) then return nil,'Gate travel must be 3.5-6 m; speed 0.25-2 m/s' end
  end
 end
 if d.version==2 then local fine,reason,later=gadgets.validate(d.gadgets,ids,bounds);if not fine then return nil,reason,later end end
 for _,v in ipairs(d.plates) do
  local n,why=dense.length(v.actors,M.MAX+(d.version==2 and gadgets.MAX or 0)+1);if not n then return nil,'Plate '..v.id..' actors '..why end
  if n==0 then return nil,'Plate needs explicit accepted actor IDs' end
  local seen={};for _,actor in ipairs(v.actors) do if (actor~='vehicle' and ids[actor]~='crates' and not gadgets.loose(ids[actor])) or seen[actor] then return nil,'Unknown/duplicate plate actor' end;seen[actor]=true end
 end
 local links,why=dense.length(d.links,M.MAX_LINKS);if not links then return nil,'Mechanism links '..why end
 local pairs_seen={}
 for _,v in ipairs(d.links) do
  if type(v)~='table' then return nil,'Invalid mechanism link' end
  local supported,why,future=fields(v,{from=true,event=true,to=true,action=true});if not supported then return nil,why,future end
  if v.event~='active' or v.action~='open' then return nil,'Unsupported mechanism event/action',true end
  if ids[v.from]~='plates' or ids[v.to]~='gates' or v.event~='active' or v.action~='open' or pairs_seen[v.from..'/'..v.to] then return nil,'Link must connect a distinct plate active output to a gate open input' end
  pairs_seen[v.from..'/'..v.to]=true
 end
 if bounds then for _,b in ipairs(M.extents(d)) do if b[1]<=bounds[1] or b[2]>=bounds[2] or b[3]<=bounds[3] or b[4]>=bounds[4] then return nil,'Mechanism or gate travel exceeds safety bounds' end end end
 return true
end
function M.cost(d)
 if not d then return {bodies=0,shapes=0,joints=0,sprites=0,vertices=0,gadget_sprites=0,plain=0} end
 local c,p,g=#d.crates,#d.plates,#d.gates
 local r={bodies=c+p+g,shapes=c+2*p+2*g,joints=g,sprites=3*c+p+3*g,vertices=4*(c+2*p+2*g),gadget_sprites=0,plain=0}
 for _,o in ipairs(d.gadgets or {}) do
  local def=gadgets.KINDS[o.kind]
  if def.body then for _,p in ipairs(gadgets.pieces(o)) do r.bodies,r.shapes=r.bodies+1,r.shapes+1;r.vertices=r.vertices+(p.corners and #p.corners or 16) end end
  if gadgets.body_type(o)=='static' then r.plain=r.plain+1 end -- its object carries no sprite
  r.joints=r.joints+#gadgets.joints(o)
  -- The pieces of everything that can break are pictures of their own.
  if gadgets.field(o.kind,'breaks') and gadgets.get(o,'breaks')~='never' then r.gadget_sprites=r.gadget_sprites+gadgets.count(o)*require('main.game.gadget_look').SHARDS end
  r.gadget_sprites=r.gadget_sprites+#require('main.game.gadget_look').parts(o)
 end
 r.sprites=r.sprites+r.gadget_sprites
 return r
end
return M
