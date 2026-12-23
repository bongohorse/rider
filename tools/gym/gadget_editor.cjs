// #689-#693, part of Gym ea2: place every course object with its tile in the Objects tab, change its settings,
// and drive over them. Pointer/keyboard input only, as in mechanism_editor.cjs.
const assert=require('node:assert/strict'),path=require('node:path');
const pointer=require('./pointer.cjs'),target=require('./editor_ui_target.cjs');
// tile, x on the flat road, stored type and the settings that differ from the kind's defaults
const TILES=[['turbo',8,'turbo'],['conveyor',22,'conveyor'],['spring',34,'spring'],['ball',52,'ball'],['steel_ball',55,'ball',{material:'metal',radius:.7}],['box',58,'box',{width:2,height:2}],
 ['metal_box',61,'box',{material:'metal'}],['beam',65,'box',{width:4,height:.3}],['barrel',69,'barrel'],['boulder',72,'boulder'],['seesaw',79,'seesaw'],['motor',90,'motor']];
const LOOSE=['ball','box','barrel','boulder'];
module.exports=async function(h){
 const {page,ed,doc,key,button,at,canvas,settle,snapshot,unchanged,edit,importText,exportFile,out,measurements}=h;
 const cases=[],find=async id=>(await doc()).objects.find(o=>o.id===id);
 const to=async p=>{await target.ensureWorld(page,ed,canvas,p);await at(p);await settle();};
 const state=()=>page.evaluate(()=>window.riderMechanisms?.gadgets);
 async function param(id,label,value){
  if((await ed()).selection!==id)await to((await find(id)).position);
  assert.equal((await ed()).selection,id);
  const rows=(await ed()).rows,i=rows.findIndex(r=>r.startsWith(label+':'));assert.ok(i>=0,label+' row missing: '+rows.join(' | '));
  await button('param_'+(i+1));if(value!==undefined){await page.keyboard.type(String(value),{delay:30});await key('Enter');}
  return settle();
 }

 // 1. One tile click and one course click place one object with its bottom on the road; one Undo step each.
 await page.setViewportSize({width:1280,height:720});await pointer.frames(page);
 await button('new');await page.waitForFunction(()=>/^my-level-/.test(window.riderEditor.id)&&window.riderEditorDoc.objects.length===0);
 await key('d');await to([-4,0]);await to([110,0]);await key('Enter');await settle();await key('s');
 const ids={};
 for(const [tile,x,type,set] of TILES){
  const before=await doc(),undo=(await ed()).undo;
  await button('tool_'+tile);assert.equal((await ed()).tool,tile);await to([x,0]);
  const d=await doc(),o=d.objects.at(-1),e=await ed();
  assert.equal(d.objects.length,before.objects.length+1,'one '+tile+' placed');assert.equal(o.type,type);
  for(const [k,v] of Object.entries(set||{}))assert.equal(o[k],v,tile+' '+k);
  assert.ok(Math.abs(o.position[0]-x)<1e-9&&o.position[1]>=0&&o.position[1]<=2.01,tile+' stands at '+o.position);
  assert.equal(e.selection,o.id);assert.equal(e.tool,'select');assert.equal(e.undo,undo+1);ids[tile]=o.id;
 }
 let d=await doc();assert.equal(d.editor_version,19);
 await page.mouse.move(700,90);await pointer.frames(page);await page.screenshot({path:path.join(out,'objects-tab.png')});
 await key('z',['Control']);await settle();assert.ok(!await find(ids.motor));await key('y',['Control']);await settle();assert.deepEqual(await find(ids.motor),d.objects.at(-1));
 cases.push('course_objects_placed_by_tile_one_undo_each');

 // 2. Settings: numbers with limits, choices, a refusal that keeps the value.
 await param(ids.ball,'Radius','1');assert.equal((await find(ids.ball)).radius,1);
 await param(ids.ball,'Material');assert.equal((await find(ids.ball)).material,'wood');
 await param(ids.spring,'Launch speed','11');assert.equal((await find(ids.spring)).power,11);
 const before=await snapshot();
 await param(ids.ball,'Radius','9');let e=await ed();assert.match(e.message,/Radius must be 0\.2 to 2 m\. The previous value is kept\./);await key('Escape');await settle();await unchanged(before,'radius over its limit');
 cases.push('course_object_settings_bounded');

 // 3. Save, reload, export and import keep the objects; Play runs them, Restart puts everything back.
 await page.waitForFunction(()=>!window.riderEditor.dirty&&window.riderEditor.status==='Saved'&&!window.riderEditor.unsynced,null,{timeout:15000});
 const saved=await doc();await page.reload();await edit();await page.locator('canvas').focus();assert.deepEqual((await doc()).objects,saved.objects);
 const file=await exportFile();assert.equal(file.mechanisms.version,2);assert.equal(file.mechanisms.gadgets.length,TILES.length);
 await key('e');await page.waitForFunction(n=>window.riderMechanisms?.gadgets?.objects?.length===n&&window.riderMechanisms.sequence>=2,TILES.length,{timeout:20000});
 const start=await state();for(const o of start.objects)if(LOOSE.includes(o.kind)||o.kind==='seesaw')assert.ok(o.mass>0,o.id+' has mass');
 assert.equal(start.objects.find(o=>o.id===ids.seesaw).joints,1);assert.equal(start.launches,0);
 await page.locator('canvas').focus();await page.keyboard.down('ArrowUp');
 try{
  await page.waitForFunction(()=>window.riderMechanisms.gadgets.launches>0,null,{timeout:40000});
  await page.waitForFunction(([id,x])=>window.riderMechanisms.gadgets.objects.find(o=>o.id===id).x>x+1,[ids.ball,52],{timeout:40000});
 }finally{await page.keyboard.up('ArrowUp');}
 await page.screenshot({path:path.join(out,'objects-driven.png')});
 const g=await page.evaluate(()=>window.riderMechanisms.generation);
 await key('r');await page.waitForFunction(g=>window.riderMechanisms?.generation>g&&window.riderMechanisms.sequence>=2,g,{timeout:20000});
 const again=await state();assert.equal(again.launches,0);assert.equal(again.objects.find(o=>o.id===ids.seesaw).joints,1);
 for(const o of start.objects)if(LOOSE.includes(o.kind)){const n=again.objects.find(x=>x.id===o.id);assert.ok(Math.abs(n.x-o.x)<.1&&Math.abs(n.y-o.y)<.1,o.id+' is back at its start');}
 await key('e');await edit();
 await importText(JSON.stringify(file),'objects-689.json');await settle();assert.deepEqual((await doc()).objects,file.editor.objects);
 measurements.gadgets=start.objects.map(o=>({kind:o.kind,mass:o.mass}));
 cases.push('course_objects_save_play_restart_import');
 return cases;
};
