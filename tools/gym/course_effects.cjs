// #656, part of Gym ea2: an effect is placed like any object, its slider previews and stores one Undo step, its color
// and its look change, and in the game one that waits for the buggy starts when it comes near.
// Pointer/keyboard input only; page state is read.
const assert=require('node:assert/strict'),path=require('node:path');
const pointer=require('./pointer.cjs'),target=require('./editor_ui_target.cjs');
module.exports=async function(h){
 const {page,ed,doc,key,button,at,canvas,settle,edit,out}=h;const cases=[];
 const find=async id=>(await doc()).objects.find(o=>o.id===id);
 const place=async(tile,p)=>{await button('tool_'+tile);await target.ensureWorld(page,ed,canvas,p);await at(p);await settle();const o=(await doc()).objects.at(-1);assert.equal(o.type,'effect');return o;};
 const control=k=>page.locator(`#rider-chrome-insp [data-key="${k}"]`);
 await page.setViewportSize({width:1280,height:720});await pointer.frames(page);
 await button('new');await page.waitForFunction(()=>/^my-level-/.test(window.riderEditor.id)&&window.riderEditorDoc.objects.length===0);
 await key('d');for(const p of [[-4,0],[80,0]]){await target.ensureWorld(page,ed,canvas,p);await at(p);await settle();}await key('Enter');await settle();await key('s');

 const burst=await place('confetti',[30,1]),fire=await place('fire',[6,0]);assert.equal(fire.shape,'flame');assert.equal(burst.plays,'pass');
 const undo=(await ed()).undo;await control('size').scrollIntoViewIfNeeded();
 const r=await control('size').boundingBox(),x=k=>r.x+r.width*k,y=r.y+r.height/2;
 await page.mouse.move(x(.2),y);await page.mouse.down();for(const k of [.4,.6,.8]){await page.mouse.move(x(k),y);await pointer.frames(page);}
 assert.equal((await find(fire.id)).size,fire.size,'a drag only previews');await page.screenshot({path:path.join(out,'effect-slider.png')});
 await page.mouse.up();await settle();const size=(await find(fire.id)).size;assert.ok(size>3&&size<5,'the slider stores '+size);assert.equal((await ed()).undo,undo+1);
 await control('color').fill('#2060ff');await settle();assert.equal((await find(fire.id)).color,'#2060ff');
 await control('shape').selectOption('star');await settle();assert.equal((await find(fire.id)).shape,'star');
 await page.locator('canvas').focus();for(let i=0;i<3;i++){await key('z',['Control']);await settle();}
 assert.deepEqual(await find(fire.id),fire,'three changes, three Undo steps');
 cases.push('effect_placed_and_changed_live');

 await key('e');await page.waitForFunction(()=>window.riderTelemetry?.sequence>2&&window.riderEffects===1,null,{timeout:20000}); // the fire at the start
 await page.keyboard.down('ArrowUp');
 try{await page.waitForFunction(()=>window.riderEffects===0,null,{polling:30,timeout:20000});await page.waitForFunction(()=>window.riderEffects===1,null,{polling:30,timeout:20000});}
 finally{await page.keyboard.up('ArrowUp');}
 await page.screenshot({path:path.join(out,'effect-play.png')});
 cases.push('effect_starts_when_the_buggy_comes_near');
 await key('e');await edit();
 return cases;
};
