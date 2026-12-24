-- A new course in each world is valid, compiles without a warning that blocks Play, and has ground under START and FINISH.
local S=require 'main.editor.editor_starter';local D=require 'main.editor.editor_doc';local B=require 'main.backgrounds.source'
assert(#S.WORLDS==4)
for _,world in ipairs(S.WORLDS) do
    local d=assert(S.document('my-level-1','New level 1',world));assert(D.validate(d))
    local c,why=D.compile(d);assert(c,why);assert(require('main.game.station_data').validate(c))
    assert(c.backgrounds.preset==world and c.material.preset==world and B.validate(c.backgrounds))
    assert(c.backgrounds.layers[6].visible==false and c.backgrounds.layers[1].visible==true)
    local s=d.editor.start.position;assert(s[2]+D.VEHICLE[3]>0 and s[2]<1 and s[1]>S.GROUND[1]+5 and S.FINISH<S.GROUND[2])
    -- A second one shares nothing with the first.
    local again=assert(S.document('my-level-2','New level 2',world));again.editor.objects[1].points[1][1]=0;again.editor.backgrounds.layers[1].visible=false
    assert(d.editor.objects[1].points[1][1]==S.GROUND[1] and d.editor.backgrounds.layers[1].visible)
end
assert(not S.document('x','X','moon'))
print('PASS new course: four worlds, valid, drivable, independent')
