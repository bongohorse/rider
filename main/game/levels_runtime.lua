-- Runs in the loader collection; world teardown cannot discard in-flight progress acknowledgement.
local catalog=require 'main.game.course_catalog'
local progress=require 'main.game.level_progress'
local best=require 'main.game.run_best'
local medals=require 'main.game.medals'
local stations=require 'main.game.stations'
local custom=require 'main.game.custom'
local M={view={open=false,courses={}}}
-- Developer mode (?dev=1) opens every course. Progress, records and the next level still follow what was finished.
local dev=html5 and html5.run("new URLSearchParams(location.search).has('dev')")=='true'
local function unlocked(t,id) return dev or catalog.unlocked(t.progress.completed,id) end
-- The whole road for the level card: the highest point in each of 48 equal steps; gaps keep the last height.
function M.preview(chains)
 local x0,x1=math.huge,-math.huge
 for _,c in ipairs(chains) do for _,p in ipairs(c) do x0,x1=math.min(x0,p[1]),math.max(x1,p[1]) end end
 local top,out,last={},{},nil
 for _,c in ipairs(chains) do for _,p in ipairs(c) do
  local i=math.min(47,math.floor((p[1]-x0)/math.max(1e-6,x1-x0)*48));if not top[i] or p[2]>top[i][2] then top[i]=p end
 end end
 for i=0,47 do
  local p=top[i];if p then last=p[2];out[#out+1]={p[1],p[2]} elseif last then out[#out+1]={x0+(i+.5)*(x1-x0)/48,last} end
 end
 return out
end
function M.new()
 local t={progress=progress.new(),levels={},records={},refresh=true}
 -- #480: an unreadable course is left out (logged loudly) instead of stopping the loader for every course.
 for _,id in ipairs(catalog.ids) do
  local d,err=stations.resource(id)
  if d then t.levels[id]=d;t.records[id]=best.new(medals.key(d))
  else print('ERROR:LEVELS: course '..id..' is unavailable: '..tostring(err)) end
 end
 t.legacy=best.new(best.KEY)
 return t
end
function M.poll(t,self,dt)
 for _,record in pairs(t.records) do best.poll(record) end;best.poll(t.legacy)
 if custom.sync_state()=='saved' then
  if t.refresh then
   for _,id in ipairs(catalog.ids) do if t.levels[id] then t.records[id]=best.new(medals.key(t.levels[id])) end end
   t.refresh=false
  end
  for id,record in pairs(t.records) do progress.legacy(t.progress,id,record) end
  progress.legacy(t.progress,'first-run',t.legacy)
 end
 progress.poll(t.progress)
 t.clock=(t.clock or 0)+dt;if t.clock<.1 then return end;t.clock=0
 local courses={}
 for _,id in ipairs(catalog.ids) do
  local d,r=t.levels[id],t.records[id]
  if d then
   local gems,total=0,0
   for _,p in ipairs(d.coins and d.coins.items or {}) do if p.kind=='gem' then total=total+1;if self.coin_bank.claims[id..'/'..p.id] then gems=gems+1 end end end
   local preview=M.preview(d.chains)
   local i=catalog.index(id);local prev=i>1 and catalog.ids[i-1] or nil
   -- number and requires follow the catalogue, not the list position, so a left-out course cannot shift them (#480).
   courses[#courses+1]={id=id,number=i,requires=prev and (t.levels[prev] and t.levels[prev].name or prev) or false,name=d.name,unlocked=unlocked(t,id) and not t.progress.checking,completed=t.progress.completed[id]==true,best=r.best or 0,medal=r.medal,gems=gems,total_gems=total,record_status=r.status,preview=preview,world=d.backgrounds and d.backgrounds.preset or ''}
  end
 end
 local next=catalog.next(self.station)
 if next and not t.levels[next] then next=nil end
 M.view={open=self.levels_open or false,courses=courses,status=t.progress.status,station=self.station,loading=self.loading,
  next_id=next or '',next_enabled=not self.loading and self.level_finished==true and next~=nil and catalog.unlocked(t.progress.completed,next) and not t.progress.checking or false}
 -- The pictures for the level cards, once and only when somebody opens the menu (#742).
 if html5 and self.levels_open and not t.worlds then
  t.worlds=true;local pictures={}
  for _,p in ipairs(require('main.editor.editor_background').presets()) do pictures[p.id]=p.thumb end
  html5.run('window.riderWorlds='..json.encode(pictures));t.published=nil
 end
 local encoded=json.encode(M.view)
 if html5 and encoded~=t.published then t.published=encoded;html5.run('window.riderLevels='..encoded..';window.riderLevelMenu?.render(window.riderLevels)') end
end
-- Open only because of ?dev=1: such a run is practice, so it can neither save a record nor prove a completion.
function M.dev_only(t,id) return catalog.index(id)~=nil and dev and not catalog.unlocked(t.progress.completed,id) end
function M.allowed(t,id) return not t.progress.checking and unlocked(t,id) end
function M.finish(t,id,official) t.refresh=true;return progress.offer(t.progress,id,official) end
return M
