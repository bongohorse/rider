-- The shape of a rope bridge at rest: planks of equal length along a sagging line between its two ends.
-- Pure, in metres, relative to the left end; the road surface meets the upper edge of the first plank.
-- A chain hangs along the same line, drawn anew while the things at its ends move (M.hang).
local M={PLANK=1.1,MAX=30,LINK=.55,LINKS=48}
local memo,count={},0
local function at(dx,dy,s,t) return dx*t,dy*t-4*s*t*(1-t) end
local function line(dx,dy,s,n)
    local pts,length={},0
    local px,py=0,0
    for i=0,n do
        local x,y=at(dx,dy,s,i/n)
        length=length+math.sqrt((x-px)^2+(y-py)^2);pts[#pts+1]={x,y,length};px,py=x,y
    end
    return pts,length
end
-- dx, dy: the right end; slack: extra length in percent. Returns the plank joints, left to right.
function M.points(dx,dy,slack)
    local key=string.format('%.17g|%.17g|%.17g',dx,dy,slack)
    if memo[key] then return memo[key] end
    local direct=math.sqrt(dx*dx+dy*dy);local want=direct*(1+slack/100)
    -- The depth of the sag that gives this length.
    local lo,hi=0,direct
    for _=1,40 do local mid=(lo+hi)/2;local _,l=line(dx,dy,mid,96);if l<want then lo=mid else hi=mid end end
    local fine,total=line(dx,dy,(lo+hi)/2,480)
    local n=math.max(3,math.min(M.MAX,math.ceil(total/M.PLANK)))
    local pts,j={{0,0}},1
    for i=1,n-1 do
        local goal=total*i/n
        while fine[j+1][3]<goal do j=j+1 end
        local a,b=fine[j],fine[j+1];local k=(goal-a[3])/math.max(1e-9,b[3]-a[3])
        pts[#pts+1]={a[1]+(b[1]-a[1])*k,a[2]+(b[2]-a[2])*k}
    end
    pts[#pts+1]={dx,dy}
    if count>200 then memo,count={},0 end
    memo[key]=pts;count=count+1
    return pts
end
-- Length of the line above with sag s: the integral of its slope, in closed form.
local area
function area(x,v)
    if v<0 then return -area(x,-v) end
    local r=math.sqrt(x*x+v*v)
    return x<1e-9 and v*r/2 or (v*r+x*x*math.log((v+r)/x))/2
end
function M.length(dx,dy,s)
    if s<1e-6 then return math.sqrt(dx*dx+dy*dy) end
    return (area(math.abs(dx),dy+4*s)-area(math.abs(dx),dy-4*s))/(8*s)
end
-- How deep a chain of this length hangs below the straight line between its ends, in the middle.
function M.depth(dx,dy,length)
    if length<=math.sqrt(dx*dx+dy*dy) then return 0 end
    local lo,hi=0,length
    for _=1,24 do local mid=(lo+hi)/2;if M.length(dx,dy,mid)<length then lo=mid else hi=mid end end
    return (lo+hi)/2
end
function M.links(length) return math.max(1,math.min(M.LINKS,math.ceil(length/M.LINK))) end
-- n links of equal length between two ends: n+1 points. A chain shorter than the way is drawn straight.
function M.hang(dx,dy,length,n)
    local s=M.depth(dx,dy,length);local pts={{0,0}}
    if s==0 then for i=1,n do pts[i+1]={dx*i/n,dy*i/n} end;return pts end
    local steps=math.max(16,3*n);local fine,total=line(dx,dy,s,steps);local j=1
    for i=1,n-1 do
        local goal=total*i/n
        while fine[j+1][3]<goal do j=j+1 end
        local a,b=fine[j],fine[j+1];local k=(goal-a[3])/math.max(1e-9,b[3]-a[3])
        pts[i+1]={a[1]+(b[1]-a[1])*k,a[2]+(b[2]-a[2])*k}
    end
    pts[n+1]={dx,dy}
    return pts
end
-- A chain with a loose end at x, y: straight down, and what is left of it lies on the ground to the left.
-- ground(x, y): the height of the ground at x below y, or nil.
function M.fall(x,y,length,n,ground)
    local pts,step={{x,y}},length/n
    for i=1,n do
        local g=ground(x,y);local low=y-step
        if g and low<g then
            local rest=step-math.max(0,y-g);x=x-rest;low=math.min(ground(x,y+rest) or g,y+rest)
        end
        y=low;pts[i+1]={x,y}
    end
    return pts
end
return M
