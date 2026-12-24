-- When something breaks: at once under a hard hit, or after a while under weight. Pure: it reads what the
-- contacts of one body did in the last physics tick and keeps the time under load.
local kinds=require 'main.game.gadget_kinds'
-- HIT: m/s of a hit that breaks; LIGHT: N s below which even a fast hit does not count (a coin-light ball).
-- WEIGHT: N that count as weight on a plank (the buggy alone brings about 470 N, a wooden crate 80 N).
-- KEEP: the share of the lost speed that something gets back when what it flew into breaks.
local M={HIT=4,LIGHT=12,WEIGHT=150,KEEP=.8}
function M.new() return {load=0,broken=false} end
-- hit: the fastest approach in m/s; impulse: N s of all contacts; own: the weight in N of a body
-- that rests on others, because those contacts carry it as well (a bridge's joints hold its planks). Returns true in the tick it breaks.
function M.step(s,o,dt,hit,impulse,own)
    if s.broken then return false end
    local mode=kinds.get(o,'breaks')
    if mode=='hit' then s.broken=hit>=M.HIT and impulse>=M.LIGHT
    elseif mode=='load' then
        if impulse/dt>M.WEIGHT+1.5*(own or 0) then s.load=s.load+dt else s.load=math.max(0,s.load-dt*.5) end
        s.broken=s.load>=kinds.get(o,'delay')
    end
    return s.broken
end
-- 0 to 1: how close a plank under weight is to breaking.
function M.strain(s,o) return kinds.get(o,'breaks')=='load' and math.min(1,s.load/kinds.get(o,'delay')) or 0 end
return M
