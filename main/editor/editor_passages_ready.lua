-- The passages every level can use (#175). Roads are anchors {x, y, slope[, slope after a kink]} in metres and degrees
-- (editor_passages.anchors); between two runs is an open gap. Most are stretches of the shipped courses, so they have
-- been driven at the speeds a buggy has there; every one starts and ends flat. `things` are {library tile, x, ground y,
-- settings}; `links` name a plate and its gate by their place in `things`.
local function arc(x,y,v,deg,n,step)
    -- Coins along the flight of a jump that leaves (x, y) at v m/s and deg.
    local out,a={},math.rad(deg)
    for i=1,n do local t=i*step;out[i]={x+v*math.cos(a)*t,y+.75+v*math.sin(a)*t-4.905*t*t} end
    return out
end
return {
    groups={{id='hills',name='Hills'},{id='jumps',name='Jumps'},{id='things',name='With objects'}},
    items={
        {id='hill',group='hills',name='Small hill',runs={{{0,0,0},{15,1.8,0},{28,0,0}}},coins={{11,2.4},{15,2.6},{19,2.4}}},
        {id='rollers',group='hills',name='Rollers',runs={{{0,0,0},{14,2.4,0},{26,.4,0},{38,2.8,0},{50,.6,0},{64,3.4,0},{78,0,0}}},coins={{14,3.3},{38,3.7},{64,4.4}}},
        {id='valley',group='hills',name='Valley',runs={{{0,0,0},{16,-3.6,-8},{26,-4.6,0},{38,-2.6,14},{52,0,0}}},coins={{22,-3.6},{26,-3.8},{30,-3.6}}},
        {id='climb',group='hills',name='Big climb',runs={{{0,0,0},{12,4.1,26},{24,10.1,28},{34,13.2,0},{44,12.6,-6},{58,9.2,-18},{72,6.6,0}}},coins={{30,13.6},{34,14.2},{38,14.1}}},
        {id='descent',group='hills',name='Steep descent',runs={{{0,0,0},{14,3.4,24},{26,7.6,12},{34,8.4,0,-30},{48,.6,-20},{60,-1.4,0}}},coins={{18,5.6},{22,7}}},
        {id='table',group='jumps',name='Table jump',runs={{{0,0,0},{9,2.2,24,0},{18,2.2,0,-20},{29,0,0}}},coins=arc(9,2.2,11,24,4,.17)},
        {id='gap',group='jumps',name='Gap',runs={{{0,0,0},{14,2.6,9},{21,3.9,16}},{{26.5,3.6,-8},{40,1,0}}},coins=arc(21,3.9,11,16,3,.15)},
        {id='long_gap',group='jumps',name='Long jump',runs={{{0,0,0},{12,2.8,32}},{{15.8,2,0},{26.5,2.3,0},{43,0,0}}},coins=arc(12,2.8,8.6,32,4,.19)},
        {id='canyon',group='jumps',name='Canyon',runs={{{0,0,0},{14,2.8,20}},{{21,2.2,-20},{32,-.8,0},{44,-.8,0}}},coins=arc(14,2.8,10,20,4,.17)},
        {id='islands',group='jumps',name='Islands',runs={{{0,0,0},{10,2.2,26}},{{14,2,0},{24.5,2.4,10}},{{27.5,1.6,0},{38,1.8,10}},{{41,.8,-8},{54,-2.2,0}}},coins=arc(10,2.2,8.5,26,4,.17)},
        {id='drop',group='jumps',name='Drop',runs={{{0,0,0},{10,2.5,12},{20,5.5,0,-38},{27,.5,-26},{31,-.3,8}},{{35,-1.2,-14},{48,-3.5,0}}},coins={{23,3.7},{26,1.7},{29,.8}}},
        {id='bridge',group='things',name='Rope bridge',runs={{{0,0,0},{10,0,0}},{{22,1,0},{36,1,0}}},things={{'bridge',10,0,{length=12,rise=1}}},coins={{12,1.4},{14,1.6},{16,1.7},{18,1.9},{20,2.1}}},
        {id='crates',group='things',name='Crate wall',runs={{{0,0,0},{24,0,0}}},things={{'weak_crate',12,0},{'weak_crate',13.3,0},{'weak_crate',12.65,1.2}}},
        {id='pendulum',group='things',name='Swinging ball',runs={{{0,0,0},{12,1,0},{26,1,0},{40,0,0}}},things={{'pendulum',19,1.5,{length=5.2,radius=.8,material='rubber',angle=.9}}}},
        {id='turbo',group='things',name='Turbo jump',runs={{{0,0,0},{14,0,0},{22,1,12},{28,3,21}},{{41,2.4,-5},{50,1.4,-10},{66,-2,0}}},things={{'turbo',12,.2}},coins=arc(28,3,16.3,21,7,.17)},
        {id='seesaw',group='things',name='Seesaw',runs={{{0,0,0},{28,0,0}}},things={{'seesaw',14,0,{length=8}}}},
        {id='gate',group='things',name='Plate and gate',runs={{{0,0,0},{46,0,0}}},things={{'plate',10,0,{mode='toggle'}},{'gate',36,0,{speed=2,travel=3.5}}},links={{1,2}}},
        {id='barrels',group='things',name='Spring and barrels',runs={{{0,0,0},{36,0,0}}},things={{'spring',12,0},{'barrel',18,0},{'barrel',19.05,0},{'barrel',20.1,0}},coins=arc(12,-.4,15.2,36.4,5,.21)},
    }
}
