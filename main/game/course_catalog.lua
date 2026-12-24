-- Bounded shipped progression; the Gym station list and custom/editor identities stay separate.
-- free: open from the start and no step of the progression, so no level leads to it.
local M={ids={'first-run','rolling-hills','ridge-run','playground'},free={playground=true}}
function M.index(id) for i,k in ipairs(M.ids) do if k==id then return i end end end
function M.next(id) local i=M.index(id);local n=i and M.ids[i+1];return n and not M.free[n] and n or nil end
function M.unlocked(completed,id)
 local i=M.index(id);return i~=nil and (i==1 or M.free[id] or completed[M.ids[i-1]]==true)
end
return M
