// #689-#693, part of Gym ea2: what the course objects do in the engine. The course comes as a plain station file
// without editor data, so opening it as lines has to keep every object. Read-only state, keyboard input.
const assert=require('node:assert/strict'),path=require('node:path');
const pointer=require('./pointer.cjs');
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
// A fast belt against the buggy, and one that carries a box up a slope.
const AGAINST={...COURSE,id:'objects-against',name:'Against the belt',chains:[[[160,20],[60,0],[-30,0]]],hulls:[],
 mechanisms:{...COURSE.mechanisms,crates:[],gadgets:[O('fast','conveyor',22,0,{length:12,speed:-10}),
  O('up','conveyor',80,4.02,{length:14,speed:4,angle:Math.atan(.2)}),O('climber','box',76,3.9,{width:1,height:1})]}};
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
 // heavy, flat or tall (which falls over on the way, as it would), both ways; a stopped belt nothing. The boulder rolls down, the ball tips the seesaw.
 await page.setViewportSize({width:1280,height:720});await key('e');
 await wait(n=>window.riderMechanisms?.gadgets?.objects?.length===n&&window.riderMechanisms.sequence>=2,given.length);
 const first=await state();await wait(()=>window.riderMechanisms.ticks>=150);const s=await state(),moved={};
 for(const id of ['rubber','tall','iron','roller','still'])moved[id]=gadget(s,id).x-given.find(g=>g.id===id).position[0];
 moved.crate=s.crates[0].x-69;moved.rock=gadget(s,'rock').x+55;
 measurements.objects_motion={ticks:s.ticks,moved,seesaw:[gadget(first,'tilt').angle,gadget(s,'tilt').angle],lifted:gadget(s,'float').y};
 await page.screenshot({path:path.join(out,'objects-motion.png')});
 console.log(JSON.stringify(measurements.objects_motion));
 for(const id of ['rubber','tall','iron','roller'])assert.ok(moved[id]>4,id+' carried '+moved[id]+' m');
 assert.ok(moved.crate<-3,'crate carried back '+moved.crate);assert.ok(Math.abs(moved.still)<.05,'a stopped belt moved its box '+moved.still);
 assert.ok(moved.rock>2,'boulder rolled '+moved.rock);assert.ok(gadget(s,'tilt').angle<-.25,'seesaw tipped');assert.ok(gadget(s,'float').y>5,'turbo lifts');
 await press('r',g=>window.riderMechanisms?.generation>g&&window.riderMechanisms.sequence>=2,s.generation);
 const again=await state();for(const id of ['rock','tall','weight'])assert.ok(Math.abs(gadget(again,id).x-given.find(g=>g.id===id).position[0])<.3,id+' is back');assert.ok(gadget(again,'tilt').angle>.25,'the seesaw is back');
 cases.push('course_objects_move_loose_things');

 // 3. A run through the motor zone and the turbo, recorded and replayed twice: no drive inside the zone, a strong
 // push in the turbo, and the same commands give the same way both times.
 await press('b',()=>window.riderReplay.recording?.active&&window.riderReplay.recording.ticks>0);
 let off=false,on=false;
 // Speed along the way, measured from the position and the tick count of every frame.
 await page.evaluate(()=>{const way=window.riderWay=[];(function look(){const r=window.riderReplay;if(r&&r.ticks!==way.at(-1)?.t)way.push({x:r.x,t:r.ticks,off:window.riderMechanisms?.gadgets?.motor_off});if(way.length<2000)requestAnimationFrame(look);})();});
 await page.keyboard.down('ArrowUp');
 try{
  await wait(()=>window.riderMechanisms.gadgets.motor_off);off=true;await wait(()=>!window.riderMechanisms.gadgets.motor_off);on=true;
  await wait(()=>window.riderReplay.x>38);
 }finally{await page.keyboard.up('ArrowUp');}
 await press('b',()=>!window.riderReplay.recording.active);assert.ok(off&&on);
 const way=await page.evaluate(()=>window.riderWay),speed=x=>{const i=way.findIndex(p=>p.x>=x);return (way[i+3].x-way[i-3].x)*60/(way[i+3].t-way[i-3].t);};
 const drive=measurements.objects_speed={before:[speed(3),speed(8.5)],inside:[speed(9.5),speed(14.5)],after:[speed(15.5),speed(20.5)],turbo:[speed(21.5),speed(26.5)],kept:[speed(28),speed(36)]};
 console.log(JSON.stringify(drive));const gain=([a,b])=>b-a;
 assert.ok(gain(drive.before)>1,'drives up to the zone');assert.ok(gain(drive.inside)<=.05,'no drive inside the zone');assert.ok(gain(drive.after)>.5,'drives again behind it');
 assert.ok(gain(drive.turbo)>4,'the turbo pushes');
 assert.ok(drive.kept[0]>14&&gain(drive.kept)>-1.5&&gain(drive.kept)<.2,'the tyres keep most of its speed, above what the motor reaches');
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

 // 4. Against a belt of 10 m/s: it slows the buggy and pushes it back without throwing it into the air, also at the
 // end the wheels meet first. The belts are where they were, and the box climbs its slope.
 await importText(JSON.stringify(AGAINST),'objects-against.json');await settle();await key('e');
 await wait(()=>window.riderMechanisms?.gadgets?.objects?.length===3&&window.riderMechanisms.sequence>=2);
 await wait(()=>window.riderMechanisms.ticks>=60);const rest=(await replay()).y;
 await page.evaluate(()=>{const way=window.riderWay=[];(function look(){const r=window.riderReplay;if(r&&r.ticks!==way.at(-1)?.t)way.push({x:r.x,y:r.y,t:r.ticks});if(way.length<4000)requestAnimationFrame(look);})();});
 await page.keyboard.down('ArrowUp');try{await wait(()=>window.riderReplay.x>16.5);}finally{await page.keyboard.up('ArrowUp');}
 await page.waitForTimeout(3500);
 const met=await page.evaluate(()=>window.riderWay),after=await state();
 measurements.objects_against={furthest:Math.max(...met.map(p=>p.x)),end:met.at(-1).x,hop:Math.max(...met.map(p=>p.y))-rest,belts:['fast','up'].map(id=>[gadget(after,id).x,gadget(after,id).y]),climbed:gadget(after,'climber').x-76};
 console.log(JSON.stringify(measurements.objects_against));
 const ran=measurements.objects_against;
 assert.ok(ran.furthest>16.5&&ran.end<ran.furthest-5,'pushed back from '+ran.furthest+' to '+ran.end);assert.ok(ran.hop<.25,'thrown up '+ran.hop+' m');
 // A step may have moved a belt by its speed for one tick when the state was read.
 assert.ok(Math.abs(ran.belts[0][0]-22)<.2&&Math.abs(ran.belts[0][1])<.01&&Math.abs(ran.belts[1][0]-80)<.2&&Math.abs(ran.belts[1][1]-4.02)<.05,'belts moved to '+ran.belts);
 assert.ok(ran.climbed>4,'climbed '+ran.climbed);
 await key('e');await edit();
 cases.push('course_objects_belt_against_the_buggy');

 // 5. A fast screen: frames come without a physics step in between, also while a course loads. Every load has to
 // wait for the first step before it gives the bodies their shapes (engine pitfall 12).
 const last=(await replay()).generation;await key('e');
 // The counter is tapped once this session's own HUD is up.
 await wait(g=>window.riderReplay.generation>g&&window.riderReplay.ticks>60&&window.riderMechanisms?.sequence>=2&&window.riderFpsCounter,last);
 // First the taps: they are timed in browser frames, and a tap between two frames of the engine gets lost.
 for(const cap of [90,120,144,0]){
  await pointer.tap(page,await pointer.hudPoint(page,'fps'),{label:'cap '+cap});await wait(cap=>window.riderFpsCounter.cap===cap,cap);
 }
 // Frames come as fast as the machine can, without a cap, and the page's clocks run at 0.35 of their speed: for the
 // engine that is a screen almost three times as fast, on a busy runner too.
 await page.evaluate(()=>{
  const raf=window.requestAnimationFrame.bind(window);window.riderFast=true;
  window.requestAnimationFrame=cb=>window.riderFast?setTimeout(()=>cb(performance.now()),2):raf(cb);
  const slow=real=>{const from=real();let lag;return ()=>window.riderFast?from+(real()-from)*.35:real()-(lag??=(real()-from)*.65);};
  performance.now=slow(performance.now.bind(performance));Date.now=slow(Date.now.bind(Date));
 });
 await wait(()=>window.riderFpsCounter.fps>100);measurements.objects_fast_fps=(await page.evaluate(()=>window.riderFpsCounter)).fps;
 for(let i=0;i<12;i++){
  const before=(await state()).session_generation;await key('e');await edit();await key('e');
  await wait(g=>window.riderMechanisms?.session_generation>g&&window.riderMechanisms.sequence>=2,before);
 }
 await page.evaluate(()=>{window.riderFast=false;});console.log('fast '+measurements.objects_fast_fps);
 for(const cap of [30,60]){await pointer.tap(page,await pointer.hudPoint(page,'fps'),{label:'cap '+cap});await wait(cap=>window.riderFpsCounter.cap===cap,cap);}
 cases.push('course_objects_load_on_fast_screens');
 await key('e');await edit();
 return cases;
};
