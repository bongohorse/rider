-- How decorations move: in the wind (#662) and as picture loops (#663). The bending itself happens in
-- decoration.vp, so a level with hundreds of plants costs no work per plant and frame, on or off the screen.
local M={
    -- sway: metres the top of the picture moves to each side. period: seconds of one sway. bob: metres up and down.
    ASSETS={
        ['tree-oak']={sway=.07,period=4.6},['tree-pine']={sway=.08,period=4.2},['tree-city']={sway=.05,period=4.4},['tree-dead']={sway=.03,period=5},
        ['bush-round']={sway=.03,period=3.2},['bush-berry']={sway=.035,period=3.2},['dry-bush']={sway=.04,period=2.6},
        ['grass-tuft']={sway=.045,period=2.2},['grass-tall']={sway=.09,period=2.4},['flowers']={sway=.055,period=2.3},
    },
    WAVE=.55, -- radians per metre: neighbours move one after the other, like a gust running over a meadow
    -- A passing car takes grass and bushes with it: at PUSH_MPS or faster by PUSH times their sway.
    -- REACH: metres at which that has faded, three times as far behind the car.
    PUSH=5,PUSH_MPS=12,REACH=1.6,
}
-- Whether the player's system asks for less motion (known in the browser): then every plant and animal stands still.
local calm
function M.calm()
    if calm==nil then calm=html5~=nil and html5.run("matchMedia('(prefers-reduced-motion:reduce)').matches")=='true' end
    return calm
end
-- The vertex attribute `motion` of a decoration at x metres: sway and bob in picture pixels, angular speed, phase.
function M.attribute(asset,x,ppm)
    local a=M.ASSETS[asset]
    if not a or M.calm() then return 0,0,0,0 end
    return (a.sway or 0)*ppm,(a.bob or 0)*ppm,2*math.pi/a.period,(x*M.WAVE)%(2*math.pi)
end
-- Where in its loop an animal at x metres begins and how fast it goes: a herd does not chew in step.
function M.loop(x) if M.calm() then return {offset=0,playback_rate=0} end;return {offset=(x*.37)%1,playback_rate=.9+(x*.73)%1*.2} end
-- How hard a car at vx m/s pushes, -PUSH..PUSH in the direction it drives.
function M.push(vx) return math.max(-1,math.min(1,vx/M.PUSH_MPS))*M.PUSH end
return M
