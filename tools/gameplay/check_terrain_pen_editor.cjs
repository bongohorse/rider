// #562-#564 terrain pen and smoothing brush through real pointer and keyboard input: draw a hill on flat ground (preview
// first, one Undo step on release), undo, redo, Esc; soften a spike, undo; the level then drives. #749: a new course in a world.
const assert=require('node:assert/strict'),path=require('node:path'),pointer=require('../gym/pointer.cjs');
module.exports=async function(h){
 const {page,ed,doc,key,played,importText,settle,revision,button,canvas,edit,out,cases,measurements}=h;
 const points=[[-5,0],[30,0],[32,2.5],[34,0],[60,0]];
 const fixture={schema:1,units:'metres',id:'terrain-pen',name:'Terrain pen',spawn:[0,2],start_speed:0,run_in:0,run_out:0,bounds:[-12,72,-10,22],chains:[[...points].reverse()],
  editor:{editor_version:13,compiler_version:13,revision:1,next_id:2,sampling:{tolerance:.005,max_segment:.5},objects:[{id:'o1',type:'line',points}],connections:[],start:{position:[0,2],speed:0},finish:{position:[55,0],direction:1}}};
 await importText(JSON.stringify(fixture),'terrain-pen.json');await key('Home');await settle();
 const screen=async q=>{const s=(await ed()).screen;return canvas(s.ox+q[0]*s.ppm_x,s.oy+q[1]*s.ppm_y);};
 // One gesture of a hand: press on the first point, one mouse position per rendered frame, release unless `hold`.
 const drag=async(list,hold)=>{
  const at=[];for(const q of list)at.push(await screen(q));
  await page.mouse.move(at[0].x,at[0].y);await pointer.frames(page);await page.mouse.down();await pointer.frames(page);
  for(const p of at.slice(1)){await page.mouse.move(p.x,p.y);await pointer.frames(page,1);}
  if(!hold){await page.mouse.up();await pointer.frames(page);}
 };
 const anchors=d=>d.objects.find(o=>o.id==='o1').anchors,top=(list,a,b)=>Math.max(...list.filter(x=>x.p[0]>=a&&x.p[0]<=b).map(x=>x.p[1]));
 const hill=[];for(let i=0;i<=30;i++){const x=6+i*.6;hill.push([x,4*Math.sin(Math.PI*i/30)**2+.05*Math.sin(i*2.1)]);}
 const first=(await ed()).revision;await key('b');assert.equal((await ed()).tool,'pen');assert.match((await ed()).message,/drag a hill/);
 // Nothing changes before the release; Esc drops the stroke.
 await drag(hill.slice(0,20),true);assert.equal((await ed()).revision,first);
 await page.screenshot({path:path.join(out,'terrain-pen-drawing.png')});
 await key('Escape');await page.mouse.up();await pointer.frames(page);assert.equal((await ed()).revision,first);assert.equal((await doc()).objects[0].type,'line');
 // Losing the keyboard focus drops it too: neither the button's release nor the next click finishes the old stroke.
 await drag(hill.slice(0,20),true);await page.evaluate(()=>document.querySelector('canvas').blur());await page.waitForTimeout(150);await page.mouse.up();await pointer.frames(page);
 const away=await screen([40,3]);await page.mouse.move(away.x,away.y);await page.mouse.down();await pointer.frames(page);await page.mouse.up();await pointer.frames(page,{n:8});
 assert.equal((await ed()).revision,first,'a stroke survived the focus loss');
 await page.waitForTimeout(1100);await drag(hill);await revision(first+1);let d=await doc();
 assert.equal(d.objects.length,1);let a=anchors(d);assert.ok(top(a,6,24)>3.5&&top(a,6,24)<4.4,'hill height '+top(a,6,24));
 for(const p of points)assert.ok(a.some(x=>x.p[0]===p[0]&&x.p[1]===p[1]),'the point '+p+' beside the stroke is gone');
 const drawn=a.length;await page.screenshot({path:path.join(out,'terrain-pen-hill.png')});
 await key('z',['Control']);await settle();assert.equal((await doc()).objects[0].type,'line');
 await key('y',['Control']);await settle();assert.equal(anchors(await doc()).length,drawn);
 // The brush: twice along the spike, lower each time, and the hill keeps every point.
 await button('tool_smooth');assert.equal((await ed()).tool,'smooth');await page.keyboard.type('-');await pointer.frames(page);assert.match((await ed()).message,/Brush 2\.0 m/);
 const before=(await ed()).revision,spike=[];for(let i=0;i<=8;i++)spike.push([31+i*.25,1.2]);
 const height=async()=>{const e=await doc();return Math.max(...anchors(e).filter(x=>x.p[0]>28&&x.p[0]<36).map(x=>x.p[1]));};
 await drag(spike);await revision(before+1);const once=await height();await drag(spike);await revision(before+2);const twice=await height();
 assert.ok(once<2.3&&twice<once,'spike '+[2.5,once,twice]);d=await doc();
 const kept=a.filter(x=>x.p[0]<26);for(const x of kept)assert.ok(anchors(d).some(y=>y.p[0]===x.p[0]&&y.p[1]===x.p[1]),'the hill moved');
 await key('z',['Control']);await settle();assert.ok(Math.abs(await height()-once)<1e-9);
 await page.screenshot({path:path.join(out,'terrain-pen-smooth.png')});
 // Drive it: START stands before the hill.
 await button('tool_select');assert.equal((await ed()).message,'','the hint goes with its tool');await key('e');await played('terrain-pen');
 // station_distance counts from START (x 0): past 25 m the buggy is over the hill, and it never got there under it.
 await page.keyboard.down('ArrowUp');
 try{await page.waitForFunction(()=>window.riderTelemetry.station_distance>25,null,{timeout:20000});}finally{await page.keyboard.up('ArrowUp');}
 const crossed=await page.evaluate(()=>window.riderTelemetry.station_distance);await page.screenshot({path:path.join(out,'terrain-pen-driven.png')});
 await key('e');await edit();
 // #749: New -> Quarry gives a course that drives at once, with the pen in hand; Empty is covered by the other cases.
 await button('new_quarry');await page.waitForFunction(()=>/^my-level-/.test(window.riderEditor.id)&&window.riderEditor.tool==='pen');await settle();d=await doc();
 assert.equal(d.backgrounds.preset,'quarry');assert.equal(d.material.preset,'quarry');assert.equal(d.objects.length,1);assert.equal(d.finish.position[0],55);assert.equal((await ed()).errors.length,0);
 const fresh=(await ed()).revision;await drag(hill);await revision(fresh+1);d=await doc();assert.equal(d.objects.length,1);assert.ok(top(anchors(d),6,24)>3.5);
 await page.screenshot({path:path.join(out,'new-course-quarry.png')});
 const made=(await ed()).id;assert.match((await ed()).message,/Replaced the ground/);await key('e');await played(made);assert.equal((await ed()).message,'','the hint stays in the editor');await page.keyboard.down('ArrowUp');
 try{await page.waitForFunction(()=>window.riderTelemetry.station_distance>12,null,{timeout:20000});await page.screenshot({path:path.join(out,'new-course-driven.png')});}finally{await page.keyboard.up('ArrowUp');}
 await key('e');await edit();
 measurements.terrain_pen={anchors:drawn,hill_m:top(a,6,24),spike_m:[2.5,once,twice],driven_m:crossed};
 cases.push('g563_terrain_pen_and_smooth_brush_undo_and_drive');
};
