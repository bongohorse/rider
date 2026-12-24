// #695, part of Gym ea2: chains between two things. First in the editor with the mouse, then in the engine: a box in
// tow, a ball that swings on its chain, and a chain whose glass breaks. Pointer/keyboard input only; page state is read.
const assert=require('node:assert/strict'),path=require('node:path');
const pointer=require('./pointer.cjs'),target=require('./editor_ui_target.cjs');
const O=(id,kind,x,y,set)=>({id,kind,position:[x,y],...set});
// The first box stands behind the buggy, the second in front of it: whoever pushes one pulls the other.
const COURSE={schema:5,units:'metres',id:'chains',name:'Chains',spawn:[2,1.7],start_speed:0,run_in:0,run_out:0,bounds:[-40,120,-20,40],
 chains:[[[100,0],[-30,0]]],hulls:[],labels:[],checkpoints:[],
 mechanisms:{version:2,crates:[{id:'swing',position:[62,6]}],plates:[],gates:[],links:[],gadgets:[
  O('back','box',-3,.25,{width:.8,height:.5}),O('front','box',6,.25,{width:.8,height:.5}),O('tow','chain',-3,.25,{length:9,rise:0,slack:15}),
  O('glass','box',50,6,{width:3,height:.25,material:'glass',breaks:'hit',hold:'fixed'}),O('hung','barrel',50,3,{radius:.5}),O('thread','chain',50,6,{length:0,rise:-3,slack:0}),
  O('stone','ball',50.8,10,{radius:.6,material:'stone'}),O('hook','chain',60,9,{length:2,rise:-3,slack:0})]}};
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

 // 1. A click on a box connects it to the next one; the chain follows a moved box; its end can be put elsewhere.
 await page.setViewportSize({width:1280,height:720});await pointer.frames(page);
 await button('new');await page.waitForFunction(()=>/^my-level-/.test(window.riderEditor.id)&&window.riderEditorDoc.objects.length===0);
 await key('d');await to([-4,0]);await to([30,0]);await key('Enter');await settle();await key('s');
 const one=await place('box',[8,0]),two=await place('box',[14,0]);let o=await place('chain',[8.4,1.2]);const chain=o.id;
 assert.deepEqual([o.type,o.position,o.length,o.rise],['chain',one.position,6,0]);assert.match((await ed()).message,/It connects box/);
 await page.waitForFunction(()=>window.riderDepthFaces>=2,null,{timeout:10000}); // #698: the two boxes have depth in the editor too
 await page.screenshot({path:path.join(out,'chain-edit.png')});
 await key('s');await to([20,8]);const undo=(await ed()).undo;await drag([14.6,1.6],[17.6,2.6]);const moved=await find(two.id);o=await find(chain);
 near(o.position[0]+o.length,moved.position[0],'the end moved along');near(o.position[1]+o.rise,moved.position[1],'the end moved along');assert.notDeepEqual(moved.position,two.position);assert.equal((await ed()).undo,undo+1);
 await key('z',['Control']);await settle();assert.equal((await find(chain)).length,6);assert.deepEqual((await find(two.id)).position,two.position);
 // #698: and when driving, while a course with the old flat ground (the one below) keeps flat objects.
 const faces=n=>page.waitForFunction(n=>n?window.riderDepthFaces>=n:!window.riderDepthFaces,n,{timeout:20000});
 await key('e');await page.waitForFunction(()=>window.riderEditor?.mode!=='edit'&&window.riderMechanisms?.sequence>=2,null,{timeout:20000});
 await page.keyboard.down('ArrowUp');try{await faces(2);}finally{await page.keyboard.up('ArrowUp');} // the boxes come into view
 await key('e');await edit();await faces(2);
 cases.push('chain_connects_two_boxes_and_follows_them');

 // 2. In the engine: the ends hold what they lie on, the taut chain tows without stretching, broken glass lets go.
 const state=()=>page.evaluate(()=>window.riderMechanisms),wait=(fn,arg,timeout=20000)=>page.waitForFunction(fn,arg,{polling:30,timeout});
 const gadget=(s,id)=>s.gadgets.objects.find(o=>o.id===id);
 await importText(JSON.stringify(COURSE),'chains.json');await settle();await key('e');
 await wait(n=>window.riderMechanisms?.gadgets?.objects?.length===n&&window.riderMechanisms.sequence>=2,COURSE.mechanisms.gadgets.length);
 await faces(0);
 const first=await state();assert.deepEqual([gadget(first,'tow').holds,gadget(first,'thread').holds,gadget(first,'hook').holds],[['back','front'],['glass','hung'],[false,'swing']]);
 for(const id of ['tow','thread','hook'])assert.equal(gadget(first,id).joints,1,id+' has its joint');
 await wait(()=>window.riderMechanisms.gadgets.objects.find(o=>o.id==='glass').broken===1);let s=await state();
 assert.equal(gadget(s,'thread').joints,0,'broken glass holds nothing');await wait(()=>window.riderMechanisms.gadgets.objects.find(o=>o.id==='hung').y<.7);
 let stretched=0;const deadline=Date.now()+20000;await page.keyboard.down('ArrowUp');
 try{for(;;){assert.ok(Date.now()<deadline,'the buggy tows both boxes away');s=await state();const tow=gadget(s,'tow');stretched=Math.max(stretched,tow.span-tow.rope,gadget(s,'hook').span-gadget(s,'hook').rope);if(gadget(s,'back').x>12)break;await page.waitForTimeout(30);}}
 finally{await page.keyboard.up('ArrowUp');}
 await page.screenshot({path:path.join(out,'chain-tow.png')});measurements.objects_chain={stretched,front:gadget(s,'front').x,back:gadget(s,'back').x};console.log(JSON.stringify(measurements.objects_chain));
 near(gadget(s,'front').x-gadget(s,'back').x,gadget(s,'tow').rope,'towed at the length of the chain',.1);assert.ok(stretched<.01,'no chain stretches: '+stretched);
 await page.keyboard.down('r');await wait(g=>window.riderMechanisms?.generation>g&&window.riderMechanisms.sequence>=2,s.generation);await page.keyboard.up('r');
 s=await state();for(const id of ['tow','thread','hook'])assert.equal(gadget(s,id).joints,1,id+' is back');near(gadget(s,'back').x,-3,'back at its place',.05);assert.equal(s.world.joints,first.world.joints);
 cases.push('chain_tows_swings_and_lets_go');
 await key('e');await edit();
 return cases;
};
