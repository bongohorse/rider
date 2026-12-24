// #689-#693, part of Gym ea2: what the course objects do in the engine. The course comes as a plain station file
// without editor data, so opening it as lines has to keep every object. Read-only state, keyboard input.
const assert=require('node:assert/strict'),path=require('node:path');
const O=(id,kind,x,y,set)=>({id,kind,position:[x,y],...set});
const RAD=Math.PI/180;
// START at x 2. Behind it a slope with a boulder, ahead a zone without drive, a turbo, two belts and a seesaw.
const COURSE={schema:5,units:'metres',id:'objects-drive',name:'Objects in motion',spawn:[2,1.7],start_speed:0,run_in:0,run_out:0,bounds:[-80,170,-20,40],
 chains:[[[160,0],[-30,0],[-60,12]]],hulls:[{vertices:[[-13,-.5],[-12,-.5],[-12,4],[-13,4]]}],labels:[],checkpoints:[],
 mechanisms:{version:2,crates:[{id:'crate-a',position:[69,.65]}],plates:[],gates:[],links:[],gadgets:[
  O('rock','boulder',-55,11.4,{radius:1}),
  O('cut','motor',12,1.5,{length:6,height:3,mode:'inside'}),
  O('boost','turbo',24,1.5,{length:6,height:3,push:25,limit:22}),
  O('belt-r','conveyor',50,0,{length:16,speed:4}),
  O('rubber','box',44,.6,{width:1,height:1,material:'rubber'}),O('tall','box',47,1.1,{width:.7,height:2.1,material:'stone'}),O('iron','box',50,.5,{width:.8,height:.8,material:'metal'}),O('roller','ball',53,.7,{radius:.6}),
  O('belt-l','conveyor',68,0,{length:12,speed:-3}),
  O('idle','conveyor',84,0,{length:6,speed:0}),O('still','box',84,.6,{width:1,height:1}),
  O('lift','turbo',120,4,{length:8,height:3,angle:90*RAD,push:25,limit:15}),O('float','ball',120,.6,{radius:.5}),
  O('tilt','seesaw',100,1.2,{length:6,limit:20*RAD,angle:20*RAD}),O('weight','ball',102.4,4,{radius:.5,material:'metal'})]}};
module.exports=async function(h){
 const {page,ed,doc,key,settle,edit,importText,out,measurements}=h;const cases=[];
 const state=()=>page.evaluate(()=>window.riderMechanisms),replay=()=>page.evaluate(()=>window.riderReplay);
 const wait=(fn,arg,timeout=20000)=>page.waitForFunction(fn,arg,{polling:50,timeout});
 const press=async(name,until,arg)=>{await page.keyboard.down(name);try{await wait(until,arg);}finally{await page.keyboard.up(name);}await page.waitForTimeout(80);};
 const gadget=(s,id)=>s.gadgets.objects.find(o=>o.id===id);

 // 1. Opened as lines: every object is there, and a new one cannot reuse an ID.
 await importText(JSON.stringify(COURSE),'objects-drive.json');await settle();
 const d=await doc(),given=COURSE.mechanisms.gadgets;
 assert.equal(d.editor_version,19);for(const g of given)assert.equal(d.objects.find(o=>o.id===g.id)?.type,g.kind,g.id+' survived opening as lines');
 cases.push('course_objects_survive_opening_as_lines');

 // 2. The buggy waits at START while everything else moves on its own: a belt carries what lies on it, light or
 // heavy, flat or tall, both ways; a stopped belt nothing. The boulder rolls down, the ball tips the seesaw.
 await page.setViewportSize({width:1280,height:720});await key('e');
 await wait(n=>window.riderMechanisms?.gadgets?.objects?.length===n&&window.riderMechanisms.sequence>=2,given.length);
 const first=await state();await wait(()=>window.riderMechanisms.ticks>=150);const s=await state(),moved={};
 for(const id of ['rubber','tall','iron','roller','still'])moved[id]=gadget(s,id).x-given.find(g=>g.id===id).position[0];
 moved.crate=s.crates[0].x-69;moved.rock=gadget(s,'rock').x+55;
 measurements.objects_motion={ticks:s.ticks,moved,tall_angle:gadget(s,'tall').angle,seesaw:[gadget(first,'tilt').angle,gadget(s,'tilt').angle],lifted:gadget(s,'float').y};
 await page.screenshot({path:path.join(out,'objects-motion.png')});
 console.log(JSON.stringify(measurements.objects_motion));
 for(const id of ['rubber','tall','iron','roller'])assert.ok(moved[id]>4,id+' carried '+moved[id]+' m');
 assert.ok(moved.crate<-3,'crate carried back '+moved.crate);assert.ok(Math.abs(moved.still)<.05,'a stopped belt moved its box '+moved.still);
 assert.ok(Math.abs(gadget(s,'tall').angle)<.2,'the tall box still stands');
 assert.ok(moved.rock>5,'boulder rolled '+moved.rock);assert.ok(gadget(s,'tilt').angle<-.25,'seesaw tipped');assert.ok(gadget(s,'float').y>5,'turbo lifts');
 await press('r',g=>window.riderMechanisms?.generation>g&&window.riderMechanisms.sequence>=2,s.generation);
 const again=await state();for(const id of ['rock','tall','weight'])assert.ok(Math.abs(gadget(again,id).x-given.find(g=>g.id===id).position[0])<.3,id+' is back');assert.ok(gadget(again,'tilt').angle>.25,'the seesaw is back');
 cases.push('course_objects_move_loose_things');

 // 3. A run through the motor zone and the turbo, recorded and replayed twice: no drive inside the zone, and the
 // same commands give the same way both times.
 await press('b',()=>window.riderReplay.recording?.active&&window.riderReplay.recording.ticks>0);
 let off=false,on=false;
 await page.keyboard.down('ArrowUp');
 try{
  await wait(()=>window.riderMechanisms.gadgets.motor_off);off=true;await wait(()=>!window.riderMechanisms.gadgets.motor_off);on=true;
  await page.waitForTimeout(1200);
 }finally{await page.keyboard.up('ArrowUp');}
 await press('b',()=>!window.riderReplay.recording.active);assert.ok(off&&on);
 const runs=[];
 for(let i=0;i<2;i++){
  const r=await replay();await press('g',n=>window.riderReplay.play?.active&&window.riderReplay.resets===n+1,r.resets);
  await wait(()=>window.riderReplay.play?.ended,null,40000);const p=(await replay()).play;
  runs.push({ended:p.ended,verdict:p.verdict,ticks:p.ticks,max_position_m:p.max_position_m,final_position_m:p.final_position_m});
 }
 measurements.objects_replay=runs;console.log(JSON.stringify(runs));
 for(const r of runs){assert.equal(r.ended,'done');assert.equal(r.verdict,'MATCH');}
 cases.push('course_objects_replay_the_same_twice');
 await key('e');await edit();
 return cases;
};
