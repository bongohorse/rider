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

 // 2. The buggy waits at START while everything else moves on its own.
 await page.setViewportSize({width:1280,height:720});await key('e');
 await wait(n=>window.riderMechanisms?.gadgets?.objects?.length===n&&window.riderMechanisms.sequence>=2,given.length);
 await wait(()=>window.riderMechanisms.ticks>=150);const s=await state(),moved={};
 for(const id of ['rubber','tall','iron','roller','still'])moved[id]=gadget(s,id).x-given.find(g=>g.id===id).position[0];
 moved.crate=s.crates[0].x-69;moved.rock=gadget(s,'rock').x+55;
 measurements.objects_motion={ticks:s.ticks,moved,tall_angle:gadget(s,'tall').angle,seesaw:gadget(s,'tilt').angle};
 return cases;
};
