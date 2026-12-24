// #694-#697, part of Gym ea2: bridges, hanging weights, platforms and what breaks. First through the editor with the
// mouse, then in the engine. Pointer/keyboard input only; page state is read, never written.
const assert=require('node:assert/strict'),path=require('node:path');
const pointer=require('./pointer.cjs'),target=require('./editor_ui_target.cjs');
const O=(id,kind,x,y,set)=>({id,kind,position:[x,y],...set});
const RAD=Math.PI/180,FIXED={hold:'fixed'};
// Two gaps with bridges on the way, a weak crate between them; behind them things that fall on glass and weak floors.
const COURSE={schema:5,units:'metres',id:'objects-break',name:'Bridges and breaking things',spawn:[2,1.7],start_speed:0,run_in:0,run_out:0,bounds:[-40,210,-20,40],
 chains:[[[20,0],[-30,0]],[[60,1],[32,1]],[[200,1],[70,1]]],hulls:[],labels:[],checkpoints:[],
 mechanisms:{version:2,crates:[],plates:[],gates:[],links:[],gadgets:[
  O('rope','bridge',20,0,{length:12,rise:1}),O('soft','box',42,1.6,{width:1.2,height:1.2,breaks:'hit'}),
  O('frail','bridge',60,1,{length:10,rise:0,breaks:'load',delay:.5}),O('block','box',65,2.4,{width:1.1,height:1.1,material:'metal'}),
  O('glass','box',100,5,{width:3,height:.25,material:'glass',breaks:'hit',...FIXED}),O('drop','ball',100,9,{radius:.7,material:'metal'}),
  O('glass2','box',110,5,{width:3,height:.25,material:'glass',breaks:'hit',...FIXED}),O('laid','ball',110,5.9,{radius:.7,material:'metal'}),
  O('floor','box',120,5,{width:3,height:.3,breaks:'load',delay:.8,...FIXED}),O('heavy','box',120,5.8,{width:1.2,height:1.2,material:'stone'}),
  O('floor2','box',130,5,{width:3,height:.3,breaks:'load',delay:.8,...FIXED}),O('light','box',130,5.8,{width:1.2,height:1.2}),
  O('swing','pendulum',160,7.2,{length:5,radius:.7,material:'metal',angle:70*RAD}),O('target','ball',160.2,1.6,{radius:.6})]}};
module.exports=async function(h){
 const {page,ed,doc,key,button,at,canvas,settle,edit,importText,out,measurements}=h;const cases=[];
 const find=async id=>(await doc()).objects.find(o=>o.id===id),near=(a,b,why,by=1e-6)=>assert.ok(Math.abs(a-b)<=by,why+': '+a+' is not '+b);
 const to=async p=>{await target.ensureWorld(page,ed,canvas,p);await at(p);await settle();};
 const px=async p=>{const s=(await ed()).screen;return canvas(s.ox+p[0]*s.ppm_x,s.oy+p[1]*s.ppm_y);};
 async function drag(from,end){
  await target.ensureWorld(page,ed,canvas,from);await target.ensureWorld(page,ed,canvas,end);
  const a=await px(from),b=await px(end);
  await page.mouse.move(a.x,a.y);await pointer.frames(page);await page.mouse.down();await pointer.frames(page);
  for(let i=1;i<=6;i++){await page.mouse.move(a.x+(b.x-a.x)*i/6,a.y+(b.y-a.y)*i/6);await page.waitForTimeout(40);}
  await pointer.frames(page);await page.mouse.up();await pointer.frames(page);await settle();
 }
 async function place(tile,p){await button('tool_'+tile);await to(p);const o=(await doc()).objects.at(-1);assert.equal((await ed()).selection,o.id);return o;}

 // 1. A click into the gap spans the bridge from edge to edge; its ends and its slack follow the mouse.
 await page.setViewportSize({width:1280,height:720});await pointer.frames(page);
 await button('new');await page.waitForFunction(()=>/^my-level-/.test(window.riderEditor.id)&&window.riderEditorDoc.objects.length===0);
 await key('d');await to([-4,0]);await to([20,0]);await key('Enter');await settle();
 if((await ed()).tool!=='draw')await key('d');await to([32,1]);await to([44,1]);await key('Enter');await settle();await key('s');
 assert.equal((await doc()).objects.length,2);
 let o=await place('bridge',[26,-1]);const bridge=o.id;
 assert.deepEqual([o.type,o.position,o.length,o.rise],['bridge',[20,0],12,1]);assert.match((await ed()).message,/across the gap/);
 const undo=(await ed()).undo;
 await drag([32,1],[28,4]);o=await find(bridge);near(o.length,8,'shorter',.3);near(o.rise,4,'higher',.3);
 await drag([o.position[0]+o.length,o.position[1]+o.rise],[32.15,1.1]);o=await find(bridge);assert.deepEqual([o.position,o.length,o.rise],[[20,0],12,1],'its end snaps back to the road');
 assert.equal((await ed()).undo,undo+2);
 const deep=Math.hypot(12,1)*Math.sqrt(o.slack*3/800);await drag([26,.5-deep],[26,-1.5]);o=await find(bridge);near(o.slack,100*8/3*4/145,'slack',1);
 await page.screenshot({path:path.join(out,'bridge-edit.png')});
 cases.push('bridge_spans_the_gap_and_follows_the_mouse');

 // 2. A platform is resized at its corner and turned; the time under weight shows only where it counts.
 o=await place('platform',[8,4]);const slab=o.id;assert.equal(o.hold,'fixed');near(o.position[1],4.2,'stands on the click');
 await drag([o.position[0]+o.width/2,o.position[1]+o.height/2],[12,5]);o=await find(slab);near(o.width,6,'width',.3);near(o.height,1,'height',.15);near(o.position[1]-o.height/2,4,'the opposite corner stays',1e-6);
 await drag([o.position[0],o.position[1]+o.height/2+.8],[o.position[0]-2,o.position[1]+2]);near((await find(slab)).angle,45*RAD,'turned',3*RAD);
 const labels=async()=>(await ed()).rows.map(r=>r.split(':')[0]);
 assert.ok(!(await labels()).includes('Holds for'));const row=(await labels()).indexOf('Breaks');
 await button('param_'+(row+1));await settle();await button('param_'+(row+1));await settle();
 assert.equal((await find(slab)).breaks,'load');assert.ok((await labels()).includes('Holds for'));
 o=await place('pendulum',[38,1]);await drag([o.position[0]+o.length*Math.sin(o.angle),o.position[1]-o.length*Math.cos(o.angle)],[o.position[0]-3,o.position[1]-3]);
 const weight=await find(o.id);near(weight.angle,-45*RAD,'starts on the left',3*RAD);near(weight.length,3*Math.SQRT2,'chain',.3);assert.deepEqual(weight.position,o.position,'the hook stays');
 cases.push('platform_and_weight_follow_the_mouse');

 // 3. What breaks: a fall on glass, weight on a weak floor and on a bridge's planks. What does not: a ball laid on
 // glass, a light crate, the bridge that was not told to break.
 const state=()=>page.evaluate(()=>window.riderMechanisms),wait=(fn,arg,timeout=20000)=>page.waitForFunction(fn,arg,{polling:50,timeout});
 const gadget=(s,id)=>s.gadgets.objects.find(o=>o.id===id);
 await importText(JSON.stringify(COURSE),'objects-break.json');await settle();await key('e');
 await wait(n=>window.riderMechanisms?.gadgets?.objects?.length===n&&window.riderMechanisms.sequence>=2,COURSE.mechanisms.gadgets.length);
 const first=await state();
 await wait(()=>window.riderMechanisms.ticks>=240);let s=await state();
 const show=s=>s.gadgets.objects.filter(o=>o.broken!==undefined).map(o=>[o.id,o.broken,+o.hit.toFixed(2),Math.round(o.force)]);
 measurements.objects_broken=show(s);measurements.objects_ball={x:gadget(s,'target').x,swing:gadget(s,'swing').x};console.log(JSON.stringify([measurements.objects_broken,measurements.objects_ball]));
 assert.equal(gadget(s,'glass').broken,1);assert.equal(gadget(s,'glass2').broken,0);assert.equal(gadget(s,'floor').broken,1);assert.equal(gadget(s,'floor2').broken,0);
 near(gadget(s,'floor2').force,1.44*5.6*9.81,'weight of the light crate',3);near(gadget(s,'glass').hit,Math.sqrt(2*9.81*(9-.7-5.125)),'speed of the fall',.2);
 const frail=gadget(s,'frail');assert.ok(frail.broken>=1&&frail.broken<=4,'only the planks under the block broke: '+frail.broken+' of '+frail.parts);
 assert.ok(gadget(s,'block').y<-2,'the block fell through');assert.ok(gadget(s,'drop').y<4&&gadget(s,'heavy').y<4&&gadget(s,'laid').y>5&&gadget(s,'light').y>5);
 assert.ok(gadget(s,'target').x<158,'the weight kicked the ball away');
 const start=s.gadgets.broken;assert.equal(s.world.joints<first.world.joints,true,'broken planks lose their joints');
 cases.push('things_break_by_their_rule');

 // 4. Retry puts everything back; then the buggy crosses the bridge, which sags under it, and bursts the weak crate.
 await page.keyboard.down('r');await wait(g=>window.riderMechanisms?.generation>g&&window.riderMechanisms.sequence>=2,s.generation);await page.keyboard.up('r');
 s=await state();assert.equal(s.gadgets.broken,0);for(const o of s.gadgets.objects)if(o.broken!==undefined)assert.equal(o.broken,0,o.id+' is whole');
 assert.equal(s.world.joints,first.world.joints);assert.equal(s.world.bodies,first.world.bodies);
 await wait(()=>window.riderMechanisms.ticks>=60);const still=gadget(await state(),'rope').y;let lowest=still;
 await page.keyboard.down('ArrowUp');
 try{
  for(let shot=false;;){
   const x=(await page.evaluate(()=>window.riderReplay.x)),y=gadget(await state(),'rope').y;lowest=Math.min(lowest,y);
   if(!shot&&x>25){shot=true;await page.screenshot({path:path.join(out,'bridge-driven.png')});}
   if(x>34)break;await page.waitForTimeout(40);
  }
  await wait(()=>window.riderMechanisms.gadgets.objects.find(o=>o.id==='soft').broken===1);await page.screenshot({path:path.join(out,'crate-bursts.png')});
  await wait(()=>window.riderReplay.x>45);
 }finally{await page.keyboard.up('ArrowUp');}
 measurements.objects_bridge={rest:still,lowest,crate:show(await state()).find(r=>r[0]==='soft')};console.log(JSON.stringify(measurements.objects_bridge));
 assert.ok(lowest<still-.03,'the bridge sags under the buggy');
 // Again, right after something broke: its body was out of the world for the last steps (engine pitfall 13).
 await page.keyboard.down('r');await wait(g=>window.riderMechanisms?.generation>g&&window.riderMechanisms.sequence>=2,s.generation);await page.keyboard.up('r');
 assert.equal(gadget(await state(),'soft').broken,0);
 cases.push('bridge_carries_the_buggy_and_retry_mends');

 // 5. The same way over the bridge and through the crate, recorded and replayed: the same run to the millimetre, whatever
 // had already broken when Retry came.
 const press=async(name,until,arg)=>{await page.keyboard.down(name);try{await wait(until,arg);}finally{await page.keyboard.up(name);}await page.waitForTimeout(80);};
 const resets=()=>page.evaluate(()=>window.riderReplay.resets);
 // One recorded run and its replays, each after a Retry that many ticks into another run (0: straight after the last).
 async function repeats(after){
  await press('b',()=>window.riderReplay.recording?.active&&window.riderReplay.recording.ticks>0);
  await page.keyboard.down('ArrowUp');try{await wait(()=>window.riderReplay.x>48);}finally{await page.keyboard.up('ArrowUp');}
  await press('b',()=>!window.riderReplay.recording.active);assert.equal(gadget(await state(),'soft').broken,1);
  const runs=[];
  for(const before of after){
   if(before){await press('r',g=>window.riderMechanisms?.generation>g&&window.riderMechanisms.sequence>=1,(await state()).generation);await wait(n=>window.riderMechanisms.ticks>=n,before);}
   await press('g',n=>window.riderReplay.play?.active&&window.riderReplay.resets===n+1,await resets());
   await wait(()=>window.riderReplay.play?.ended,null,40000);const p=await page.evaluate(()=>window.riderReplay.play);
   runs.push({before,ended:p.ended,verdict:p.verdict,ticks:p.ticks,max_position_m:p.max_position_m,max_angle_rad:p.max_angle_rad});
  }
  console.log(JSON.stringify(runs));
  for(const r of runs){assert.equal(r.ended,'done');assert.equal(r.verdict,'MATCH','Retry after '+r.before+' ticks: apart by '+r.max_position_m+' m, '+r.max_angle_rad+' rad');}
  return runs;
 }
 for(const r of measurements.objects_bridge_replays=await repeats([0,20,100]))assert.ok(r.max_position_m<.001,'Retry after '+r.before+' ticks: apart by '+r.max_position_m);
 cases.push('bridge_and_breaking_replay_the_same');
 const session=(await state()).session_generation;await key('e');await edit();

 // 6. With a crate behind it, pushed along: within the tolerance declared in replay.lua (the verdict). Exact repeats are not
 // in the hands of the game there: the engine links contacts that begin together by ids it reuses (docs/contracts/physics.md).
 await importText(JSON.stringify({...COURSE,id:'objects-crate',name:'Breaking things and a crate',mechanisms:{...COURSE.mechanisms,crates:[{id:'crate',position:[46,1.6]}]}}),'objects-crate.json');await settle();await key('e');
 await wait(g=>window.riderMechanisms?.session_generation>g&&window.riderMechanisms.gadgets&&window.riderMechanisms.sequence>=2,session);
 measurements.objects_crate_replays=await repeats([0,100]);
 cases.push('crate_and_breaking_replay_within_tolerance');
 await key('e');await edit();
 return cases;
};
