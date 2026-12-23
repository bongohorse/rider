-- #480: an unreadable official course is left out of the level menu instead of stopping the loader.
local files,encoded={},{};local serial=0
sys={get_save_file=function(app,name)return app..'/'..name end,exists=function(p)return files[p]~=nil end,
 get_engine_info=function()return {is_debug=true}end,load=function(p)return files[p] or {}end,
 save=function(p,d)files[p]=d;return true end}
json={encode=function(t)serial=serial+1;encoded[tostring(serial)]=t;return tostring(serial)end,decode=function(t)return encoded[t]end}
html5=nil
local logged={}
local real_print=print
print=function(...)local parts={};for i=1,select('#',...)do parts[#parts+1]=tostring(select(i,...))end;logged[#logged+1]=table.concat(parts,' ')end
require('main.game.custom').sync_state=function()return 'saved' end

local function course(id)
  return {id=id,name=id..' name',chains={{{0,0},{10,0},{20,1}}},coins={version=3,items={{id='g1',kind='gem',position={1,1}}}}}
end
local unavailable={}
package.loaded['main.game.stations']={resource=function(id)
  if unavailable[id] then return nil,'Station id mismatch' end
  return course(id)
end}
local L=require 'main.game.levels_runtime'
local C=require 'main.game.course_catalog'
local function self_at(station,finished)
  return {station=station,level_finished=finished,loading=false,coin_bank={claims={}}}
end
local function view(t,self)
  for _=1,3 do L.poll(t,self,.1) end
  return L.view
end

-- All courses readable: every catalogue course is listed in order, nothing is logged.
local t=L.new()
local v=view(t,self_at('first-run',false))
assert(#v.courses==#C.ids,'every readable course is listed')
for i,id in ipairs(C.ids) do assert(v.courses[i].id==id and v.courses[i].number==i,'catalogue order and number kept') end
assert(v.courses[1].requires==false and v.courses[2].requires=='first-run name','lock hint names the catalogue predecessor')
assert(#logged==0,'no error for readable courses')

-- The middle course is unreadable: no crash, it is left out and logged once with its cause.
unavailable['rolling-hills']=true;logged={}
local ok,broken=pcall(L.new)
assert(ok,'an unreadable course must not stop the loader: '..tostring(broken))
v=view(broken,self_at('first-run',true))
assert(#v.courses==#C.ids-1,'the unreadable course is left out')
for _,c in ipairs(v.courses) do assert(c.id~='rolling-hills') end
assert(#logged==1 and logged[1]:find('^ERROR:LEVELS: course rolling%-hills is unavailable: Station id mismatch'),'logged loudly: '..tostring(logged[1]))
-- Next Level never points at an unavailable course.
assert(v.next_id=='' and v.next_enabled==false,'next level skips an unavailable course')
-- Numbers and lock hints follow the catalogue, not the shortened list.
local ridge;for _,c in ipairs(v.courses) do if c.id=='ridge-run' then ridge=c end end
assert(ridge.number==3 and ridge.requires=='rolling-hills','ridge-run keeps number 3 and names its real predecessor: '..tostring(ridge.number)..' '..tostring(ridge.requires))
-- Next Level stays enabled for a readable successor once the current course is completed.
unavailable={};local all=L.new();all.progress.completed['first-run']=true;all.progress.checking=false
v=view(all,self_at('first-run',true));assert(v.next_id=='rolling-hills' and v.next_enabled==true,'readable successor stays reachable')
-- Records and the remaining courses keep working.
assert(broken.records['first-run'] and broken.records['ridge-run'] and not broken.records['rolling-hills'])

-- The level card shows the whole road, not only its first piece.
local card=L.preview({{{0,0},{10,2}},{{30,1},{14,5}},{{40,3},{100,4}}})
assert(card[1][1]==0 and card[#card][1]==100 and #card==48,'preview spans every run')
for i=2,#card do assert(card[i][1]>card[i-1][1],'preview runs left to right') end
assert(not L.dev_only(all,'rolling-hills') and not L.dev_only(all,'ridge-run'),'without ?dev=1 no course is open for practice only')
-- ?dev=1 opens every course, but a course that was not unlocked yet can only be practised.
html5={run=function(js) return js:find("has('dev')",1,true) and 'true' or '' end}
package.loaded['main.game.levels_runtime']=nil
local D=require 'main.game.levels_runtime'
local dev=D.new();dev.progress.checking=false
assert(D.allowed(dev,'ridge-run') and D.dev_only(dev,'ridge-run') and D.dev_only(dev,'rolling-hills') and not D.dev_only(dev,'first-run'))
dev.progress.completed['first-run']=true
assert(not D.dev_only(dev,'rolling-hills') and D.dev_only(dev,'ridge-run') and not D.dev_only(dev,'custom'))
html5=nil

print=real_print
print('PASS levels runtime: an unreadable official course is left out and logged; the loader and the other courses keep working')
