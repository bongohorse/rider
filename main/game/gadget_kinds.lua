-- Course objects beyond crate, plate and gate (#689-#693): one entry per kind declares its name, group,
-- settings with their limits, shape and body. The validator, the runtime (gadgets.lua), the look
-- (gadget_look.lua) and the editor (editor_mechanisms.lua) all read this table, so a new kind starts here.
-- Pure: metres, seconds and radians; no engine calls.
local dense=require 'main.game.dense'
local spans=require 'main.game.gadget_spans'
local M={MAX=48,MAX_BODIES=160,MAX_COORD=600,THICK=.3,PLANK=.18,TAPER=.2,LIP=.02,CHAIN=.26,EDGE=.3}
-- The largest angle that survives the engine's 14-digit json.encode and stays within pi on reload.
M.MAX_ANGLE=3.1415926535897
-- Mass per square metre, friction and bounce. The buggy weighs 48 kg, a 1.2 m wooden crate 8 kg.
M.MATERIALS={
    rubber={density=2.5,friction=.9,bounce=.65},
    wood={density=5.6,friction=.55,bounce=.1},
    stone={density=20,friction=.8,bounce=.05},
    metal={density=36,friction=.45,bounce=.05},
    glass={density=15,friction=.35,bounce=.05},
}
M.GROUPS={{id='bodies',name='Loose things'},{id='blocks',name='Platforms and things that break'},{id='zones',name='Zones and pads'},{id='moving',name='Moving parts'},{id='effects',name='Effects'}}
-- An irregular eight-sided boulder (the most corners one convex body may have), radius 1.
M.BOULDER={{1,.08},{.74,.66},{.12,.96},{-.58,.82},{-.98,.22},{-.86,-.46},{-.2,-.95},{.62,-.8}}
local function number(key,label,min,max,default,unit) return {key=key,label=label,min=min,max=max,default=default,unit=unit or ''} end
-- Stored in radians, shown and typed in degrees.
local function angle(key,label,min,max,default) local f=number(key,label,min,max,default,'deg');f.degrees=true;return f end
local function choice(key,label,default,choices,names) return {key=key,label=label,default=default,choices=choices,names=names} end
local function material(default,glass) return choice('material','Material',default,glass and {'rubber','wood','stone','metal','glass'} or {'rubber','wood','stone','metal'},{rubber='Rubber',wood='Wood',stone='Stone',metal='Metal',glass='Glass'}) end
local function color(key,label,default) return {key=key,label=label,default=default,color=true,unit=''} end
-- when: the row shows only while another setting has this value.
local function delay() local f=number('delay','Holds for',.1,10,.8,'s');f.when={'breaks','load'};return f end
local function ball_only(f) f.when={'carries','ball'};return f end
M.KINDS={
    ball={name='Ball',group='bodies',body='dynamic',fields={number('radius','Radius',.2,2,.6,'m'),material('rubber')}},
    box={name='Box',group='bodies',body='dynamic',fields={number('width','Width',.3,8,1.2,'m'),number('height','Height',.2,8,1.2,'m'),angle('angle','Rotation',-180,180,0),material('wood',true),
        choice('hold','Stands','loose',{'loose','fixed'},{loose='Loose',fixed='Fixed in place'}),choice('breaks','Breaks','never',{'never','hit','load'},{never='Never',hit='When hit hard',load='Under weight'}),delay()}},
    barrel={name='Barrel',group='bodies',body='dynamic',density=9,friction=.6,bounce=.1,fields={number('radius','Radius',.25,1.2,.5,'m')}},
    boulder={name='Boulder',group='bodies',body='dynamic',density=20,friction=.8,bounce=.02,fields={number('radius','Radius',.4,2.5,1,'m'),angle('angle','Rotation',-180,180,0)}},
    turbo={name='Turbo',group='zones',fields={number('length','Length',1,30,5,'m'),number('height','Height',1,10,3,'m'),angle('angle','Direction',-180,180,0),number('push','Strength',2,60,25,'m/s2'),number('limit','Up to speed',5,40,22,'m/s')}},
    motor={name='Motor zone',group='zones',fields={number('length','Length',1,30,5,'m'),number('height','Height',1,10,3,'m'),choice('mode','Motor','inside',{'inside','off','on'},{inside='Off inside',off='Turns off',on='Turns on'})}},
    spring={name='Spring',group='zones',body='static',fields={number('width','Width',1,6,2,'m'),angle('angle','Tilt',-60,60,0),number('power','Launch speed',3,20,9,'m/s')}},
    conveyor={name='Conveyor',group='zones',body='static',fields={number('length','Length',2,30,6,'m'),angle('angle','Slope',-45,45,0),number('speed','Speed',-10,10,4,'m/s')}},
    seesaw={name='Seesaw',group='moving',body='dynamic',joint=true,friction=.8,bounce=0,fields={number('length','Length',3,14,6,'m'),angle('limit','Tips up to',5,45,20),angle('angle','Starts at',-45,45,20)}},
    bridge={name='Rope bridge',group='moving',body='dynamic',joint=true,friction=.8,bounce=0,fields={number('length','Length',3,30,8,'m'),number('rise','Right end higher by',-8,8,0,'m'),number('slack','Slack',0,25,2,'%'),
        choice('breaks','Planks break','never',{'never','load'},{never='Never',load='Under weight'}),delay()}},
    pendulum={name='Hanging weight',group='moving',body='dynamic',joint=true,fields={number('length','Chain length',1,15,4,'m'),choice('carries','Carries','ball',{'ball','nothing'},{ball='A ball',nothing='Nothing'}),ball_only(number('radius','Radius',.3,2,.7,'m')),ball_only(material('metal')),angle('angle','Starts at',-90,90,50)}},
    -- Its ends hold what they lie on at the start (M.grab); it has no body of its own.
    chain={name='Chain',group='moving',joint=true,fields={number('length','Second end to the right by',-12,12,4,'m'),number('rise','Second end higher by',-12,12,0,'m'),number('slack','Slack',0,60,5,'%')}},
    -- Pictures only (course_effects.lua): particles that come out of a line across its direction.
    effect={name='Effect',group='effects',fields={
        choice('shape','Looks like','puff',{'puff','flame','glow','dot','spark','drop','star','ring','bubble','flake','leaf','paper'},
            {puff='Puff',flame='Flame',glow='Glow',dot='Dot',spark='Spark',drop='Drop',star='Star',ring='Ring',bubble='Bubble',flake='Snowflake',leaf='Leaf',paper='Paper'}),
        choice('plays','Plays','always',{'always','pass'},{always='Always',pass='When the buggy comes past'}),
        choice('layer','Drawn','buggy',{'road','buggy','front'},{road='Behind the road',buggy='Behind the buggy',front='In front'}),
        color('color','Color at first','#ffffff'),color('color_middle','Color later','#e6e6ee'),color('color_end','Color at the end','#b4b4c0'),choice('colors','Colors','life',{'life','mixed'},{life='Change with age',mixed='One each'}),number('opacity','Opacity',5,100,80,'%'),
        number('amount','Amount',1,200,20),number('life','Lives for',.2,8,2,'s'),number('size','Size at first',.05,5,.6,'m'),number('size_end','Size at the end',0,8,1.6,'m'),
        number('width','Source width',0,60,.4,'m'),angle('angle','Direction',-180,180,0),angle('spread','Spread',0,360,30),number('speed','Speed',0,25,2,'m/s'),
        number('fall','Falls',-15,20,0,'m/s2'),number('drag','Slowed by air',0,6,.5),number('wobble','Wobble',0,4,.2,'m'),angle('spin','Turns',0,720,40)}},
}
-- Tiles of the library in display order; a tile may place a kind with other settings.
M.TILES={
    {id='ball',kind='ball'},{id='steel_ball',kind='ball',name='Steel ball',set={material='metal',radius=.7}},
    {id='box',kind='box',name='Big crate',set={width=2,height=2}},{id='metal_box',kind='box',name='Metal box',set={material='metal'}},
    {id='beam',kind='box',name='Plank',set={width=4,height=.3}},{id='barrel',kind='barrel'},{id='boulder',kind='boulder'},
    {id='platform',kind='box',name='Platform',group='blocks',set={width=4,height=.4,hold='fixed'}},{id='weak_crate',kind='box',name='Weak crate',group='blocks',set={breaks='hit'}},
    {id='weak_floor',kind='box',name='Weak floor',group='blocks',set={width=3,height=.3,hold='fixed',breaks='load'}},{id='glass',kind='box',name='Glass',group='blocks',set={width=3,height=.25,material='glass',hold='fixed',breaks='hit'}},
    {id='turbo',kind='turbo'},{id='motor',kind='motor'},{id='spring',kind='spring'},{id='conveyor',kind='conveyor'},
    {id='seesaw',kind='seesaw'},{id='bridge',kind='bridge'},{id='pendulum',kind='pendulum'},{id='chain',kind='chain'},
    {id='fire',kind='effect',name='Fire',set={shape='flame',color='#ffe27a',color_middle='#ff8f1f',color_end='#c92a16',opacity=90,amount=50,life=1,size=.75,size_end=.2,width=1,spread=math.rad(20),speed=3.2,fall=-2,drag=.8,wobble=.1}},
    {id='smoke',kind='effect',name='Smoke',set={color='#8a8a96',color_middle='#6c6c78',color_end='#4c4c58',opacity=60,amount=14,life=3.2,size=.5,size_end=2.6,spread=math.rad(24),speed=1.8,fall=-.6,drag=.3,wobble=.4}},
    {id='steam',kind='effect',name='Steam',set={amount=40,life=1.3,size=.25,size_end=1.5,width=.2,spread=math.rad(18),speed=8,drag=2.4,opacity=70,wobble=.1}},
    {id='sparks',kind='effect',name='Sparks',set={shape='spark',color='#fffbe0',color_middle='#ffd24a',color_end='#ff6a1a',opacity=100,amount=45,life=.9,size=.5,size_end=.15,width=.1,spread=math.rad(110),speed=9,fall=14,drag=.4,wobble=0,layer='front'}},
    {id='water',kind='effect',name='Waterfall',set={shape='drop',color='#eafaff',color_middle='#8fd8f6',color_end='#5ab4e6',opacity=85,amount=130,life=1.4,size=.5,size_end=.7,width=3,angle=M.MAX_ANGLE,spread=math.rad(8),speed=2,fall=9.8,drag=.1,wobble=0,layer='road'}},
    {id='snow',kind='effect',name='Snow',set={shape='flake',color_middle='#ffffff',color_end='#e4f2ff',opacity=95,amount=30,life=6.5,size=.3,size_end=.3,width=24,angle=M.MAX_ANGLE,spread=math.rad(20),speed=1.6,drag=0,wobble=.6,spin=math.rad(60),layer='front'}},
    {id='leaves',kind='effect',name='Leaves',set={shape='leaf',colors='mixed',color='#8fcf4a',color_middle='#e8b93a',color_end='#d8702a',opacity=100,amount=5,life=5,size=.42,size_end=.42,width=6,angle=M.MAX_ANGLE,spread=math.rad(50),speed=1.2,fall=.2,drag=.2,wobble=1,spin=math.rad(150)}},
    {id='fireflies',kind='effect',name='Fireflies',set={shape='glow',color='#f6ffb0',color_middle='#d8ff62',color_end='#9ee83a',opacity=95,amount=6,life=4,size=.35,size_end=.2,width=9,spread=math.rad(360),speed=.5,drag=.2,wobble=1.4}},
    {id='bubbles',kind='effect',name='Bubbles',set={shape='bubble',color='#ffffff',color_middle='#d8f6ff',color_end='#c0e8ff',opacity=90,amount=8,life=3.5,size=.25,size_end=.65,width=1.5,spread=math.rad(30),speed=1.2,fall=-.3,drag=.3,wobble=.5}},
    {id='confetti',kind='effect',name='Confetti',set={plays='pass',shape='paper',colors='mixed',color='#ffd23f',color_middle='#ff5d8f',color_end='#4cc9f0',opacity=100,amount=80,life=3,size=.3,size_end=.3,width=1,spread=math.rad(70),speed=16,fall=6,drag=1.6,wobble=.4,spin=math.rad(540),layer='front'}},
    {id='firework',kind='effect',name='Firework',set={plays='pass',shape='star',colors='mixed',color='#fff3b8',color_middle='#ffd23f',color_end='#ff5d5d',opacity=100,amount=90,life=1.8,size=.6,size_end=.15,width=0,spread=math.rad(360),speed=11,fall=3,drag=2.2,wobble=0,spin=math.rad(200),layer='road'}},
}
for _,t in ipairs(M.TILES) do t.name=t.name or M.KINDS[t.kind].name;t.group=t.group or M.KINDS[t.kind].group end
local function finite(n) return type(n)=='number' and n==n and math.abs(n)<100000 end
local function field(kind,key) for _,f in ipairs(M.KINDS[kind].fields) do if f.key==key then return f end end end
M.field=field
function M.is(kind) return M.KINDS[kind]~=nil end
-- A loose body: it rolls and falls, and it can press a plate.
function M.loose(kind) local d=M.KINDS[kind];return d~=nil and d.group=='bodies' end
-- The stored default: degrees become radians once, here.
function M.default(f) return f.degrees and math.rad(f.default) or f.default end
-- A setting with its default, so a missing optional value and its default behave the same.
function M.get(o,key) if o[key]~=nil then return o[key] end;return M.default(field(o.kind or o.type,key)) end
local function kind_of(o) return M.KINDS[o.kind] and o.kind or o.type end
local get=M.get
-- Whether the body moves: a box can stand fixed in place.
function M.body_type(o) local k=kind_of(o);return k=='box' and get(o,'hold')=='fixed' and 'static' or M.KINDS[k].body end
-- What hangs on a pendulum's chain: a ball, or only the last link, which weighs little.
local function weight(o) return get(o,'carries')=='nothing' and .15 or get(o,'radius') end
-- How long a chain is: the way between its ends and its slack.
function M.rope(o) return math.max(.3,math.sqrt(get(o,'length')^2+get(o,'rise')^2)*(1+get(o,'slack')/100)) end
-- Both ends of a chain in the world.
function M.ends(o) local x,y=o.position[1],o.position[2];return {{x,y},{x+get(o,'length'),y+get(o,'rise')}} end
-- The joints of a bridge at rest in local axes, on the middle line of its planks.
local function rest(o) return spans.points(get(o,'length'),get(o,'rise'),get(o,'slack')) end
-- Local axes: u along the object, v away from the ground, turned by its angle (a crate has one as well).
function M.axes(o)
    local k=kind_of(o);local a
    if M.KINDS[k] then a=field(k,'angle') and get(o,'angle') or 0
        -- A seesaw stops at its limit, whatever angle it starts at.
        if k=='seesaw' then local limit=get(o,'limit');a=math.max(-limit,math.min(limit,a)) end
    else a=k=='crate' and o.angle or 0 end
    return math.cos(a),math.sin(a),a
end
function M.to_local(o,x,y)
    local c,s=M.axes(o);local dx,dy=x-o.position[1],y-o.position[2]
    return dx*c+dy*s,-dx*s+dy*c
end
function M.to_world(o,u,v)
    local c,s=M.axes(o)
    return o.position[1]+u*c-v*s,o.position[2]+u*s+v*c
end
-- LIP: how far a pad stands out of the road. It has to be higher than the road for the wheels to touch it, but every
-- centimetre throws a fast buggy into the air.
-- The box around the shape in local axes: u from, u to, v from, v to. Spring and conveyor hold their
-- surface at v=0, so they are placed flush with the ground like a plate.
function M.box(o)
    local k=kind_of(o)
    if k=='ball' or k=='barrel' or k=='boulder' then local r=get(o,'radius');return -r,r,-r,r end
    if k=='box' then local w,h=get(o,'width')/2,get(o,'height')/2;return -w,w,-h,h end
    if k=='turbo' or k=='motor' then local w,h=get(o,'length')/2,get(o,'height')/2;return -w,w,-h,h end
    if k=='spring' then local w=get(o,'width')/2;return -w,w,-.12,M.LIP end
    if k=='conveyor' then local w=get(o,'length')/2;return -w,w,-M.THICK,M.LIP end
    -- The line the particles come out of, wide enough to be picked.
    if k=='effect' then local w=get(o,'width')/2+M.EDGE;return -w,w,-M.EDGE,M.EDGE end
    -- The weight hangs below its anchor.
    if k=='pendulum' then local r=weight(o);return -r,r,-get(o,'length')-r,.15 end
    local w=get(o,'length')/2;return -w,w,-M.PLANK/2,M.PLANK/2
end
-- Corners of the convex body or of the zone in local axes, counter-clockwise.
function M.corners(o)
    local k=kind_of(o);local pts={}
    if k=='ball' or k=='barrel' then
        local r=get(o,'radius');for i=0,15 do local a=i/16*2*math.pi;pts[#pts+1]={r*math.cos(a),r*math.sin(a)} end
        return pts
    elseif k=='boulder' then
        local r=get(o,'radius');for i,p in ipairs(M.BOULDER) do pts[i]={p[1]*r,p[2]*r} end
        return pts
    end
    if k=='bridge' then
        local line=rest(o)
        for _,p in ipairs(line) do pts[#pts+1]={p[1],p[2]-M.PLANK} end
        for i=#line,1,-1 do pts[#pts+1]={line[i][1],line[i][2]} end
        return pts
    end
    if k=='chain' then
        local line=spans.hang(get(o,'length'),get(o,'rise'),M.rope(o),10)
        for side=1,-1,-2 do for i=side>0 and 1 or #line,side>0 and #line or 1,side do
            local a,b=line[math.max(1,i-1)],line[math.min(#line,i+1)];local dx,dy=b[1]-a[1],b[2]-a[2]
            local l=math.max(1e-6,math.sqrt(dx*dx+dy*dy))/(M.CHAIN/2)*side
            pts[#pts+1]={line[i][1]+dy/l,line[i][2]-dx/l}
        end end
        return pts
    end
    local a,b,c,d=M.box(o)
    -- A seesaw's plank thins out towards its ends, so a wheel rolls onto the end that lies on the ground.
    if k=='seesaw' then local w=(b-a)*M.TAPER;return {{a+w,c},{b-w,c},{b,d},{a,d}} end
    -- Pads lie in the road: their short ends slope, so a wheel rolls on instead of hitting an edge.
    if k=='spring' or k=='conveyor' then return {{a,c},{b,c},{b,0},{b-.2,d},{a+.2,d},{a,0}} end
    return {{a,c},{b,c},{b,d},{a,d}}
end
function M.outline(o)
    local pts={};for i,p in ipairs(M.corners(o)) do local x,y=M.to_world(o,p[1],p[2]);pts[i]={x,y} end
    return pts
end
-- World box of the object, for the course bounds, Fit level and the start's clearance.
function M.extents(o)
    if kind_of(o)=='seesaw' then
        local w=get(o,'length')/2;local h=math.sin(math.min(get(o,'limit'),math.pi/2))*w+M.PLANK
        return {o.position[1]-w,o.position[1]+w,o.position[2]-h,o.position[2]+h}
    end
    if kind_of(o)=='pendulum' then local r=weight(o);local w=get(o,'length')+r;return {o.position[1]-w,o.position[1]+w,o.position[2]-w,o.position[2]+r} end
    local r={math.huge,-math.huge,math.huge,-math.huge}
    for _,p in ipairs(M.outline(o)) do r[1]=math.min(r[1],p[1]);r[2]=math.max(r[2],p[1]);r[3]=math.min(r[3],p[2]);r[4]=math.max(r[4],p[2]) end
    return r
end
-- Something the buggy can hit: zones and pads are driven through or over.
function M.solid(o) return M.KINDS[kind_of(o)].body=='dynamic' end
-- Material values of a loose body: mass in kg, friction, bounce.
function M.body(o)
    local k=kind_of(o);local d=M.KINDS[k];local m=field(k,'material') and M.MATERIALS[get(o,'material')] or d
    local area
    if k=='seesaw' then return {mass=3.4*get(o,'length'),friction=d.friction,bounce=0} end
    if k=='bridge' then return {mass=5.5,friction=d.friction,bounce=0} end
    if k=='pendulum' and get(o,'carries')=='nothing' then return {mass=1.5,friction=.5,bounce=0} end
    if not m.density then return {mass=0,friction=.8,bounce=0} end -- pads stand still
    if k=='box' then area=get(o,'width')*get(o,'height')
    elseif k=='boulder' then area=2.6*get(o,'radius')^2
    else area=math.pi*get(o,'radius')^2 end
    return {mass=math.max(1,area*m.density),friction=m.friction,bounce=m.bounce}
end
-- How far a new object's position lies above the clicked point, so it stands on the ground.
function M.lift(o)
    local k=kind_of(o)
    if k=='spring' or k=='conveyor' or k=='bridge' or k=='chain' or k=='effect' then return 0 end
    -- The weight clears the ground when it swings through.
    if k=='pendulum' then return get(o,'length')+weight(o)+.15 end
    if k=='seesaw' then
        -- The upper edge of the low end meets the ground.
        local a=math.min(math.abs(get(o,'angle')),get(o,'limit'))
        return math.max(M.PLANK/2,math.sin(a)*get(o,'length')/2-math.cos(a)*M.PLANK/2+.01)
    end
    local low=math.huge;for _,p in ipairs(M.corners(o)) do local _,y=M.to_world({kind=k,position={0,0},angle=o.angle},p[1],p[2]);low=math.min(low,y) end
    return -low
end
-- The bodies of an object at its start: world pose, shape (corners in body axes or a radius) and mass.
function M.pieces(o)
    local k=kind_of(o);if k=='chain' then return {} end
    local v=M.body(o);local list={}
    if k=='bridge' then
        local line=rest(o)
        for i=2,#line do
            local a,b=line[i-1],line[i];local w=math.sqrt((b[1]-a[1])^2+(b[2]-a[2])^2)/2;local h=M.PLANK/2
            list[#list+1]={x=o.position[1]+(a[1]+b[1])/2,y=o.position[2]+(a[2]+b[2])/2-h,angle=math.atan2(b[2]-a[2],b[1]-a[1]),half=w,
                corners={{-w,-h},{w,-h},{w,h},{-w,h}},mass=v.mass,friction=v.friction,bounce=0}
        end
        return list
    end
    local _,_,a=M.axes(o);local p={x=o.position[1],y=o.position[2],angle=a,mass=v.mass,friction=v.friction,bounce=v.bounce}
    if k=='pendulum' then p.x,p.y=M.to_world(o,0,-get(o,'length')) end
    if k=='pendulum' then p.radius=weight(o) elseif k=='ball' or k=='barrel' then p.radius=get(o,'radius') else p.corners=M.corners(o) end
    -- How far it reaches to a pad: a radius, or the half sizes of a box.
    if k=='box' then p.half_size={get(o,'width')/2,get(o,'height')/2} else p.reach=p.radius or k=='boulder' and get(o,'radius') or nil end
    return {p}
end
-- The world box of every body at its start: a plank of a bridge, the weight without its chain.
function M.boxes(o)
    local list={}
    for i,p in ipairs(M.pieces(o)) do
        local r={math.huge,-math.huge,math.huge,-math.huge};local c,s=math.cos(p.angle),math.sin(p.angle)
        for _,q in ipairs(p.corners or {}) do
            local x,y=p.x+q[1]*c-q[2]*s,p.y+q[1]*s+q[2]*c
            r[1]=math.min(r[1],x);r[2]=math.max(r[2],x);r[3]=math.min(r[3],y);r[4]=math.max(r[4],y)
        end
        list[i]=p.radius and {p.x-p.radius,p.x+p.radius,p.y-p.radius,p.y+p.radius} or r
    end
    return list
end
-- What a chain's end can hold: the pieces of a course object or a crate ({type='crate',position,angle}), or none.
-- Pads lie in the road and count as ground.
local CRATE={{-.6,-.6},{.6,-.6},{.6,.6},{-.6,.6}}
function M.holders(o)
    local k=kind_of(o);if k=='crate' then return {{x=o.position[1],y=o.position[2],angle=o.angle or 0,corners=CRATE}} end
    local d=M.KINDS[k];return (k=='box' or d and d.body=='dynamic') and M.pieces(o) or {}
end
-- An end on the very edge of a thing holds it, however the last digit was rounded.
local HOLD=.01
local function under(p,x,y)
    local c,s=math.cos(p.angle),math.sin(p.angle);local dx,dy=x-p.x,y-p.y;local u,v=dx*c+dy*s,-dx*s+dy*c
    if p.radius then return dx*dx+dy*dy<=(p.radius+HOLD)^2 and dx*dx+dy*dy,u,v end
    for i,a in ipairs(p.corners) do
        local b=p.corners[i%#p.corners+1];local ex,ey=b[1]-a[1],b[2]-a[2]
        if ex*(v-a[2])-ey*(u-a[1])<-HOLD*math.sqrt(ex*ex+ey*ey) then return false end
    end
    return dx*dx+dy*dy,u,v
end
-- The place in the list and the piece whose body lies under the point, the one with the nearest middle, and its pose;
-- nil: nothing there, the end is fixed in the air or in the ground. Between two equally near the left one, then the
-- lower one counts, so the editor and the game agree whatever order they list things in.
function M.grab(list,x,y)
    local best,index,piece,pose
    for i,o in ipairs(list) do for j,p in ipairs(M.holders(o)) do
        local far,u,v=under(p,x,y)
        if far then
            local better=not best or far<best-1e-6
            if best and not better and far<best+1e-6 then better=p.x<pose.x-1e-6 or p.x<pose.x+1e-6 and p.y<pose.y-1e-6 end
            if better then best,index,piece,pose=far,i,j,{x=p.x,y=p.y,u=u,v=v} end
        end
    end end
    return index,piece,pose
end
-- What holds the bodies: a and b count the pieces, 0 is the ground; x, y in the world. A chain finds its bodies in the
-- game (gadgets.lua, tie).
function M.joints(o)
    local k,list=kind_of(o),{}
    if k=='seesaw' then return {{a=0,b=1,x=o.position[1],y=o.position[2],limit=get(o,'limit'),collide=true}} end
    if k=='pendulum' then return {{a=0,b=1,x=o.position[1],y=o.position[2],length=get(o,'length')}} end
    if k=='chain' then return {{ends=M.ends(o),rope=M.rope(o)}} end
    if k=='bridge' then
        local line=rest(o)
        for i,p in ipairs(line) do list[i]={a=i-1,b=i<#line and i or 0,x=o.position[1]+p[1],y=o.position[2]+p[2]-M.PLANK/2} end
    end
    return list
end
-- Bodies the object needs.
function M.count(o) local k=kind_of(o);return not M.KINDS[k].body and 0 or k=='bridge' and #rest(o)-1 or 1 end
function M.defaults(kind,set)
    local o={};for _,f in ipairs(M.KINDS[kind].fields) do o[f.key]=M.default(f) end
    for k,v in pairs(set or {}) do o[k]=v end
    return o
end
-- One setting against its limits; the reason names the setting and its range in the shown unit.
function M.check(kind,f,v)
    if f.choices then
        for _,c in ipairs(f.choices) do if v==c then return true end end
        return nil,M.KINDS[kind].name..': unsupported '..f.label:lower()..' '..tostring(v):sub(1,40),true
    end
    if f.color then if type(v)=='string' and v:match('^#%x%x%x%x%x%x$') then return true end;return nil,M.KINDS[kind].name..': '..f.label:lower()..' must be a color like #ffcc00' end
    local shown=finite(v) and (f.degrees and math.deg(v) or v)
    if not shown or shown<f.min-1e-6 or shown>f.max+1e-6 then
        return nil,string.format('%s: %s must be %g to %g%s',M.KINDS[kind].name,f.label:lower(),f.min,f.max,f.unit~='' and ' '..f.unit or '')
    end
    return true
end
-- Validates the compiled list {id,kind,position,...settings}. ids holds the names already used by the
-- crates, plates and gates of the course. Unknown kinds and fields belong to a newer version.
function M.validate(list,ids,bounds)
    local n,why=dense.length(list,M.MAX);if not n then return nil,'Course objects '..why..' (at most '..M.MAX..')' end
    local bodies=0
    for _,o in ipairs(list) do
        if type(o)~='table' or type(o.id)~='string' or #o.id>64 or not o.id:match('^[a-z][a-z0-9%-]*$') or ids[o.id] then return nil,'Invalid/duplicate course object ID' end
        if type(o.kind)~='string' or not M.KINDS[o.kind] then return nil,'Unsupported course object '..tostring(o.kind):sub(1,40),true end
        ids[o.id]=o.kind
        local p=o.position
        if type(p)~='table' or #p~=2 or not finite(p[1]) or not finite(p[2]) or math.abs(p[1])>M.MAX_COORD or math.abs(p[2])>M.MAX_COORD then return nil,M.KINDS[o.kind].name..' '..o.id..': position must be within '..M.MAX_COORD..' m' end
        for key,v in pairs(o) do if key~='id' and key~='kind' and key~='position' then
            local f=field(o.kind,key);if not f then return nil,'Unsupported '..o.kind..' setting '..tostring(key):sub(1,40),true end
            local ok,err,future=M.check(o.kind,f,v);if not ok then return nil,err..' ('..o.id..')',future end
        end end
        bodies=bodies+M.count(o);if bodies>M.MAX_BODIES then return nil,'Course objects need more than '..M.MAX_BODIES..' moving parts (a bridge counts its planks)' end
        if bounds and o.kind~='effect' then local b=M.extents(o);if b[1]<=bounds[1] or b[2]>=bounds[2] or b[3]<=bounds[3] or b[4]>=bounds[4] then return nil,M.KINDS[o.kind].name..' '..o.id..' exceeds the safety bounds' end end
    end
    return true
end
return M
