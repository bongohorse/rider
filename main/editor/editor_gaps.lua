-- Gaps in the road, for objects that span one (a rope bridge). Pure: metres.
local doc=require 'main.editor.editor_doc'
local kinds=require 'main.game.gadget_kinds'
local M={REACH=1.5}
-- The left and right edges of the road: where a chain ends and where one starts. An open jump gap ends one too.
local function edges(e)
    local ends,starts={},{};local pieces=doc.pieces(e)
    for _,run in ipairs(doc.runs(e)) do for _,c in ipairs(doc.run_chains(e,run,pieces)) do
        local a,b=c.points[1],c.points[#c.points]
        if a and b then if a[1]>b[1] then a,b=b,a end;starts[#starts+1]=a;ends[#ends+1]=b end
    end end
    return ends,starts
end
-- The gap around p, up to M.REACH beyond its edges: {from={x,y},length,rise}, or nil if a bridge does not fit.
function M.at(e,p)
    local ends,starts=edges(e);local l,r=kinds.field('bridge','length'),kinds.field('bridge','rise');local best
    for _,a in ipairs(ends) do for _,b in ipairs(starts) do
        local dx,dy=b[1]-a[1],b[2]-a[2]
        if dx>=l.min and dx<=l.max and dy>=r.min and dy<=r.max and p[1]>=a[1]-M.REACH and p[1]<=b[1]+M.REACH then
            -- The gap whose line passes nearest above or below the point; the shorter one of two equal ones.
            local t=math.max(0,math.min(1,(p[1]-a[1])/dx));local d=math.abs(a[2]+dy*t-p[2])+dx*1e-3
            if not best or d<best.d then best={from={a[1],a[2]},length=dx,rise=dy,d=d} end
        end
    end end
    return best
end
return M
