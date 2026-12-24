-- #175: the library of own passages keeps its last good state whatever a write does.
local J=require 'tests.gameplay.lib.json'
local files,fail,cut={},false,false
local function encode(v) if type(v)=='string' then return string.format('%q',v):gsub('\\\n','\\n') end;if type(v)~='table' then return tostring(v) end;if #v>0 then local o={};for i,x in ipairs(v) do o[i]=encode(x) end;return '['..table.concat(o,',')..']' end;local o={};for k,x in pairs(v) do o[#o+1]=string.format('%q',tostring(k))..':'..encode(x) end;table.sort(o);return '{'..table.concat(o,',')..'}' end
json={encode=function(v) return (encode(v)) end,decode=J.decode}
sys={get_save_file=function(_,n) return n end,load=function(p) return files[p] or {} end,save=function(p,t) if cut then files[p]={broken=true} end;if fail then error('disk full') end;files[p]=t end,get_config_number=function(_,d) return d end,get_config_int=function(_,d) return d end,get_config_string=function(_,d) return d end,get_engine_info=function() return {is_debug=true} end,exists=function(p) return files[p]~=nil end}
local S=require 'main.editor.editor_passage_store'
local function again() S.store,S.data,S.blocked=nil,nil,nil;return S.list() end
local clip={version=1,objects={{id='o1',type='line',points={{0,0},{20,0}}}},connections={}}
assert(#S.list()==0 and not S.blocked)
local a=assert(S.add(nil,clip));assert(S.find(a).name=='Passage 1');local b=assert(S.add('  Big\njump ',clip));assert(S.find(b).name=='Big jump' and S.list()[1].id==b)
assert(S.rename(a,('ä'):rep(40)));assert(#S.find(a).name<=S.NAME and S.find(a).name==('ä'):rep(16));assert(S.rename(a,'x'..('ä'):rep(40)) and S.find(a).name=='x'..('ä'):rep(15));local no,why=S.rename(a,'  ');assert(not no and why:find('name'))
assert(#again()==2 and S.find(b).clip.objects[1].points[2][1]==20)
-- A write that fails, also one that destroys its slot, changes nothing.
fail,cut=true,true;no,why=S.add('Lost',clip);assert(not no and why:find('disk full') and #S.list()==2);no=S.remove(b);assert(not no and S.find(b));fail,cut=false,false;assert(#again()==2 and S.find(a) and S.find(b))
assert(S.remove(b));assert(#again()==1 and not S.find(b));local c=assert(S.add('Next',clip));assert(c~=b,'an id is never used again')
-- Limits: number and size.
while #S.list()<S.MAX do assert(S.add('x',clip)) end;no,why=S.add('x',clip);assert(not no and why:find('At most'));assert(S.remove(S.list()[1].id))
local big={version=1,objects={{id='o1',type='label',text=('x'):rep(S.BYTES)}},connections={}};no,why=S.add('big',big);assert(not no and why:find('room') and #S.list()==S.MAX-1)
-- A library from a newer Rider or a damaged one is never written over.
local kept={files['editor-passages-a'],files['editor-passages-b']}
for i,n in ipairs({'editor-passages-a','editor-passages-b'}) do files[n]={format=1,seq=90+i,text='{"version":2,"items":[],"next":1}'} end
assert(#again()==0 and S.blocked);no,why=S.add('x',clip);assert(not no and why:find('another version') and files['editor-passages-a'].seq==91)
files={['editor-passages-a']={odd=1}};assert(#again()==0 and S.blocked and not S.add('x',clip) and files['editor-passages-a'].odd==1)
files={['editor-passages-a']=kept[1],['editor-passages-b']=kept[2]};assert(#again()==S.MAX-1 and not S.blocked)
print('PASS passage library: names, order, failed and destroyed writes, limits, newer and damaged files')
