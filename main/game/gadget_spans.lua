-- The shape of a rope bridge at rest: planks of equal length along a sagging line between its two ends.
-- Pure, in metres, relative to the left end; the road surface meets the upper edge of the first plank.
local M={PLANK=1.1,MAX=30}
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
return M
