// #179, part of Gym ea2: after a jump the editor shows the way of that run at its real place, says what the jump was like,
// marks it as old while the course is changed, and never touches the course itself.
// Pointer/keyboard input only; page state is read.
const assert=require('node:assert/strict'),path=require('node:path');
const pointer=require('./pointer.cjs'),target=require('./editor_ui_target.cjs');
// Flat, a ramp up to 1 m at x 26, then flat again below it. A plain station file: it opens as lines.
const COURSE={schema:1,units:'metres',id:'last-path',name:'Last path',spawn:[0,.9],start_speed:0,run_in:0,run_out:0,bounds:[-30,120,-20,40],
 chains:[[[110,0],[26.4,0],[26,1],[20,0],[-20,0]]],hulls:[],labels:[],checkpoints:[]};
module.exports=async function(h){
 const {page,ed,doc,key,button,at,canvas,settle,snapshot,unchanged,edit,importText,out,measurements}=h;const cases=[];
 const shown=async()=>(await ed()).path;
 const hover=async p=>{await target.ensureWorld(page,ed,canvas,p);const s=(await ed()).screen,q=await canvas(s.ox+p[0]*s.ppm_x,s.oy+p[1]*s.ppm_y);await page.mouse.move(q.x,q.y);await pointer.frames(page);await settle();return (await ed()).readout;};
 await page.setViewportSize({width:1280,height:720});await pointer.frames(page);
 await importText(JSON.stringify(COURSE),'last-path.json');await settle();
 assert.deepEqual(await shown(),{known:false,drawn:0},'no run on this course yet');
 await button('view_path');assert.match((await ed()).message,/none yet/);
 const before=await snapshot();

 await key('e');await page.waitForFunction(()=>window.riderTelemetry?.station==='last-path'&&window.riderTelemetry.sequence>2,null,{timeout:20000});
 await page.keyboard.down('ArrowUp');
 // No gas in the air, so the buggy lands on its wheels and rolls on.
 try{await page.waitForFunction(()=>window.riderTelemetry.station_distance>24,null,{polling:30,timeout:20000});}finally{await page.keyboard.up('ArrowUp');}
 await page.waitForFunction(()=>window.riderTelemetry.station_distance>33,null,{polling:30,timeout:20000});
 const there=await page.evaluate(()=>window.riderTelemetry.station_distance);
 await key('e');await edit();await settle();
 let p=await shown();measurements.last_path=p;
 assert.ok(p.known&&!p.stale&&p.drawn>0,JSON.stringify(p));
 assert.ok(Math.abs(p.first[0])<.5&&p.last[0]>=there-.5&&p.last[0]<there+10,'from START to where E was pressed: '+JSON.stringify([p.first,p.last,there]));
 const jump=p.jumps.find(j=>j.from&&j.from[0]>25&&j.from[0]<27.5);
 assert.ok(jump&&jump.from[1]>1&&jump.to[1]<1&&jump.length>1&&Math.abs(jump.to[0]-jump.from[0]-jump.length)<.01,'the jump off the ramp: '+JSON.stringify(p.jumps));
 await unchanged(before,'the path of the last run');
 await button('view_start');const middle=jump.top;
 const said=await hover(middle);await page.screenshot({path:path.join(out,'last-path.png')});
 assert.equal(said,`Jump: ${jump.length.toFixed(1)} m long, ${jump.height>=.1?jump.height.toFixed(1)+' m high, ':''}${jump.time.toFixed(1)} s, lands at ${jump.speed.toFixed(1)} m/s`);
 cases.push('last_path_shows_the_jump');

 // The course changes below it: the path stays as a help, marked as old; Undo makes it current again.
 await button('tool_crate');await target.ensureWorld(page,ed,canvas,[60,1]);await at([60,1]);await settle();
 p=await shown();assert.ok(p.stale&&p.drawn>0,'old after a change: '+JSON.stringify(p));
 await page.locator('canvas').focus();await key('Escape');await key('s');assert.match(await hover(middle),/before your last changes/);await page.screenshot({path:path.join(out,'last-path-old.png')});
 await key('z',['Control']);await settle();assert.equal((await shown()).stale,false,'current again after Undo');
 // Off and on; another document has none, the way back has it again.
 await button('view_path');await settle();p=await shown();assert.ok(p.known&&p.drawn===0);assert.equal(await hover(middle),'');
 await button('view_path');await settle();assert.ok((await shown()).drawn>0);
 await button('new');await page.waitForFunction(()=>/^my-level-/.test(window.riderEditor.id));await edit();await settle();assert.deepEqual(await shown(),{known:false,drawn:0});
 await key('z',['Control']);await page.waitForFunction(()=>window.riderEditor.id==='last-path');await edit();await settle();await page.waitForFunction(()=>window.riderEditor.path.drawn>0,null,{timeout:10000});
 cases.push('last_path_old_undo_toggle_other_document');
 return cases;
};
