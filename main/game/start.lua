-- #668: the start of an official run: 3, 2, 1, GO!, and a small push for whoever steps on the gas right at GO.
-- Pure: advanced once per physics step with the throttle of that step, so the same presses give the same start again.
local M={
    BEATS=3,BEAT=.5,    -- three beats of half a second: short, because every Retry shows them
    EARLY=.10,LATE=.20, -- seconds before and after GO in which a press is perfect
    PUSH=4,PUSH_TIME=.5,-- m/s2 and seconds: 2 m/s more, worth about a quarter of a second
}
-- waits: hold the first beat until the player touches a control (the course has just been opened).
function M.new(waits) return {clock=-M.BEATS*M.BEAT,beat=M.BEATS+1,waits=waits==true,push=0} end
function M.counting(s) return s~=nil and s.clock<0 end
-- throttle, input, brake: this step's gas, whether any control is held and whether the brake is.
-- Returns events: {beat=3}, {beat=2}, {beat=1}, {go=true}, {perfect=true}.
function M.step(s,throttle,input,dt,brake)
    local events={}
    -- The brake wins over a held gas pedal: letting go of the brake is no press of the gas, and braking ends the push.
    local pressed=throttle>0 and not s.held;s.held=throttle>0 or brake==true
    if brake then s.push=0 end
    if s.waits then
        if not input then return events end
        s.waits=false
    end
    if s.push>0 then s.push=s.push-dt>1e-9 and s.push-dt or 0 end
    if s.done then return events end
    if pressed then
        -- A press during the last beat but before the window spoils it: hammering the pedal is no perfect start.
        if s.clock>=-M.EARLY-1e-9 then
            if not s.early then s.perfect=true end
        elseif s.clock>=-M.BEAT then s.early=true end
    elseif throttle<=0 and s.clock<0 then s.perfect=false end
    local before=s.clock;s.clock=s.clock+dt
    if s.clock<-1e-9 then
        local beat=math.ceil(-s.clock/M.BEAT-1e-6)
        if beat<s.beat then s.beat=beat;events[#events+1]={beat=beat} end
    elseif before<-1e-9 then s.clock=math.max(0,s.clock);s.went=true;events[#events+1]={go=true} end
    if s.went and s.perfect then s.push,s.done=M.PUSH_TIME,true;events[#events+1]={perfect=true}
    elseif s.clock>M.LATE then s.done=true end
    return events
end
-- The acceleration (m/s2) this step adds along the buggy.
function M.boost(s) return s and s.push>0 and M.PUSH or nil end
local LOOK={beat={1,.84,.2},go={.45,1,.4},perfect={.45,.85,1}}
-- What the player reads.
function M.callouts(events)
    local out={}
    for _,e in ipairs(events) do
        if e.beat then out[#out+1]={text=tostring(e.beat),color=LOOK.beat,size=5,tilt=0,duration=M.BEAT+.1,fade=.12,slot='count',always=true}
        elseif e.go then out[#out+1]={text='GO!',color=LOOK.go,size=5,tilt=-5,duration=.8,slot='count',always=true}
        elseif e.perfect then out[#out+1]={text='Perfect start!',color=LOOK.perfect,size=2.6,tilt=4,duration=1.3} end
    end
    return out
end
return M
