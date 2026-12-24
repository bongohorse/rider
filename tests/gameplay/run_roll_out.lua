-- #742: after the finish of a shipped course the buggy brakes while the world runs on; a crash still stops at once.
local posted={}
msg={post=function(_,id,data) posted[#posted+1]={id=id,data=data} end}
package.loaded['main.game.run_best']={poll=function() end,new=function() return {} end}
package.loaded['main.game.course_catalog']={index=function(id) return id=='first-run' and 1 or nil end}
local M,run=require 'main.game.run_runtime',require 'main.game.run'
local function self_at(station,state)
    local r=run.new(1);local id=run.reset(r,true);run.start(r,id)
    if state=='finished' then run.finish(r,id) elseif state=='failed' then run.fail(r,id,'head') end
    return {station={id=station,name='x'},race=r,personal={},session_generation=1}
end
local cmd={throttle=1,brake_reverse=0,lean=1,allow_reverse=true}
local done=self_at('first-run','finished')
local c=M.command(done,cmd,1/60);assert(M.rolling(done) and c.throttle==0 and c.brake_reverse==M.ROLL_BRAKE and c.lean==0 and c.allow_reverse==false)
M.update(done,.1);assert(posted[1].id=='run_stop' and posted[1].data.after==M.ROLL_OUT and posted[1].data.id==done.race.id)
local before=#posted;M.update(done,.1);for i=before+1,#posted do assert(posted[i].id~='run_stop','one stop per attempt') end
posted={};local crashed=self_at('first-run','failed')
assert(not M.rolling(crashed) and M.command(crashed,cmd,1/60).brake_reverse==0);M.update(crashed,.1);assert(posted[1].data.after==0)
assert(not M.rolling(self_at('kicker','finished')),'the loader stops shipped courses only')
assert(not M.rolling(self_at('first-run','running')) and not M.rolling({station={id='first-run'}}))
print('PASS roll-out after the finish')
