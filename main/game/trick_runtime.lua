-- #667: feeds the trick detector from the vehicle after each completed step, in runs and in free driving. Reads contacts and
-- poses only; the commands, the bodies and a recording never see it.
local tricks=require 'main.game.tricks'
local feel=require 'main.game.feel'
local M={}
-- Loaded contact (touching or carrying impulse, the rule of air_metrics) and the slope of that ground.
local function ground(body)
    for _,c in ipairs(b2d.body.get_contact_data(body)) do
        for _,p in ipairs(c.points) do
            if p.separation<=0 or p.normal_impulse>0 or p.total_normal_impulse>0 then
                local n=c.normal
                return true,n and math.abs(n.y)>1e-6 and math.atan(-n.x/n.y) or nil
            end
        end
    end
    return false
end
local function sample(self,state)
    local v=self.vehicle;local rear,slope=ground(v.wheels[1])
    return {rear=rear,slope=slope,front=ground(v.wheels[2]),body=ground(v.chassis),angle=state.angle,vx=feel.metres(state.vx)}
end
local function publish(self,events)
    local t=self.tricks
    for _,e in ipairs(events or {}) do msg.post('main:/loader#ui','trick',{callouts=tricks.callouts(e)}) end
    msg.post('main:/loader#ui','trick_state',{generation=self.session_generation,bonus=t.bonus,count=t.count,flips=t.flips,air=t.air,wheelie=t.wheelie,last_air=t.last_air,last_turn=t.last_turn,last_gap=t.last_gap})
end
function M.reset(self) self.tricks=tricks.new();publish(self) end
function M.observe(self,state,dt)
    local t=self.tricks
    if not t or self.race and self.race.state~='running' and self.race.state~='ready' then return end
    local air=t.last_air;local events=tricks.step(t,sample(self,state),dt)
    if events[1] or t.last_air~=air then publish(self,events) end
end
-- Called at the finish line, before the result is made.
function M.finish(self,state) if self.tricks then publish(self,tricks.finish(self.tricks,sample(self,state))) end end
function M.bonus(self) return self.tricks and self.tricks.bonus or 0 end
return M
