// Editor A2 (#172): exercise the actual object-list controls, source protection and persistence.
const {configure}=require('./launch.cjs');
const pointer=require('./pointer.cjs');
const {chromium}=require('playwright');
const fs=require('node:fs'),path=require('node:path'),http=require('node:http'),assert=require('node:assert/strict');
(async()=>{
 const [root,sha,runId]=process.argv.slice(2);const out=path.resolve(root);let browser;
 function find(dir){for(const e of fs.readdirSync(dir,{withFileTypes:true})){const p=path.join(dir,e.name);if(e.isDirectory()){const v=find(p);if(v)return v;}else if(e.name==='index.html')return p;}}
 const web=path.dirname(find(path.resolve(process.argv[6]))),errors=[],logs=[],cases=[],measurements={};
 const server=http.createServer((req,res)=>{const file=path.resolve(web,'.'+new URL(req.url,'http://localhost').pathname);if(!file.startsWith(web+path.sep)||!fs.existsSync(file)){res.writeHead(404);res.end();return;}res.setHeader('Content-Type',file.endsWith('.wasm')?'application/wasm':file.endsWith('.js')?'text/javascript':'text/html');fs.createReadStream(file).pipe(res);});
 await new Promise(r=>server.listen(0,'127.0.0.1',r));
 try{
  browser=await chromium.launch();const page=await browser.newPage({viewport:{width:1280,height:720}});
  await configure(page,runId,process.argv[5]);
  page.on('pageerror',e=>errors.push(e.message));
  page.on('console',m=>{const t=m.text();logs.push(t);if(logs.length>60)logs.shift();if(/ERROR:SCRIPT|ERROR:RESOURCE|ERROR:GAMEOBJECT/.test(t))errors.push(t);});
  const base='http://127.0.0.1:'+server.address().port+'/index.html';
  const ed=()=>page.evaluate(()=>window.riderEditor);
  const doc=()=>page.evaluate(()=>window.riderEditorDoc);
  async function key(name,mods=[]){
   for(const m of mods)await page.keyboard.down(m);
   if(mods.length)await page.waitForTimeout(60);
   await page.keyboard.down(name);await page.waitForTimeout(90);await page.keyboard.up(name);
   for(const m of [...mods].reverse())await page.keyboard.up(m);
   await page.waitForTimeout(120);
  }
  const canvas=(x,y)=>page.evaluate(([x,y])=>{const c=document.querySelector('canvas'),r=c.getBoundingClientRect();return {x:r.x+x/c.width*r.width,y:r.y+(1-y/c.height)*r.height};},[x,y]);
  async function world(p){const s=(await ed()).screen;return canvas(s.ox+p[0]*s.ppm_x,s.oy+p[1]*s.ppm_y);}
  async function hover(p){const a=await world(p);await page.mouse.move(a.x,a.y);await page.waitForTimeout(150);}
  async function click(at,mods=[]){
   for(const m of mods)await page.keyboard.down(m);
   if(mods.length)await page.waitForTimeout(60);
   await pointer.tap(page,at);
   for(const m of mods)await page.keyboard.up(m);
  }
  const at=async(p,mods)=>click(await world(p),mods);
  async function button(name){await require('./editor_ui_target.cjs').reveal(page,name);
   if(/^warn_\d+$/.test(name)&&!(await ed()).warnings_open){await button('warnings');await page.waitForFunction(()=>window.riderEditor.warnings_open);}
   const e=await ed();assert.ok(e.visible.includes(name),name+' not visible: '+e.visible.join(','));
   const b=e.buttons[name];await click(await canvas(b.x,b.y));
  }
  async function edit(){await page.waitForFunction(()=>window.riderEditor?.mode==='edit'&&window.riderEditor.view&&window.riderEditor.screen,null,{timeout:20000});await page.waitForTimeout(150);return ed();}
  async function played(id){
   const after=(await ed())?.view?.generation??0;
   await page.waitForFunction(({id,after})=>window.riderEditor?.mode==='play'&&window.riderTelemetry?.station===id&&window.riderTelemetry.sequence>2&&window.riderTelemetry.session_generation>after,{id,after},{timeout:20000});
   return page.evaluate(()=>window.riderTelemetry);
  }
  async function revision(n){await page.waitForFunction(n=>window.riderEditor.revision===n&&window.riderEditorDoc?.revision===n,n);return ed();}
  const refocused=()=>page.waitForTimeout(1100);
  async function importText(text,name){
   await button('import');await page.waitForFunction(()=>window.riderCustom.visible&&document.getElementById('rider-custom-file'));
   await page.locator('#rider-custom-file').setInputFiles({name,mimeType:'application/json',buffer:Buffer.from(text)});
   await page.waitForFunction(()=>!window.riderCustom.visible);await refocused();
   return ed();
  }
  // View only: same source, revision, dirty state and Undo/Redo depth.
  async function unchanged(before,what){
   const e=await ed(),d=await doc();
   assert.equal(JSON.stringify(d),before.doc,what+' changed the document');
   assert.equal(e.revision,before.revision,what+' changed the revision');assert.equal(e.dirty,before.dirty,what+' dirtied the document');
   assert.equal(e.undo,before.undo,what+' added an Undo step');assert.equal(e.redo,before.redo,what+' changed Redo');
  }
  // The baseline is taken once the last action is saved: a pending autosave (0.4 s after an edit, Undo or
  // document switch) would otherwise clear dirty during the view action and look like a change.
  async function snapshot(){
   await page.waitForFunction(()=>!window.riderEditor.dirty&&window.riderEditor.status!=='Unsaved',null,{timeout:10000})
    .catch(async()=>{const e=await ed();throw new Error('view-only baseline: the document was not saved within 10 s (dirty '+e.dirty+', status '+e.status+')');});
   const e=await ed();assert.equal(e.dirty,false,'view-only baseline taken while the document is unsaved');return {doc:JSON.stringify(await doc()),revision:e.revision,dirty:e.dirty,undo:e.undo,redo:e.redo};
  }
  async function settle(){await page.waitForTimeout(200);return ed();}

  async function type(text){await page.keyboard.type(text,{delay:40});await page.waitForFunction(t=>window.riderEditor.field===t,text);}
  const rise=8*Math.tan(10*Math.PI/180);
  const fixture={schema:1,units:'metres',id:'ea2-objects',name:'Object browser practice',spawn:[2,1],start_speed:0,run_in:0,run_out:0,bounds:[-10,60,-20,40],chains:[[[30,0],[0,0]]],hulls:[],labels:[],checkpoints:[],
   editor:{editor_version:6,compiler_version:6,revision:1,next_id:5,sampling:{tolerance:.005,max_segment:.5},start:{position:[2,1],speed:0},connections:[{from:'o1',to:'o2'},{from:'o2',to:'o3'}],objects:[
    {id:'o1',type:'line',points:[[0,0],[12,0]]},{id:'o2',type:'prefab',kind:'ramp',at:[12,0],params:{length:8,mode:'angle',angle:10}},
    {id:'o3',type:'line',points:[[20,rise],[35,rise]]},{id:'o4',type:'label',text:'A marker',position:[8,3]}]}};
  await page.goto(base+'?station=straight');await page.waitForFunction(()=>window.riderTelemetry?.station==='straight'&&window.riderTelemetry.sequence>2);
  await page.locator('canvas').focus();await key('e');let e=await edit();
  e=await importText(JSON.stringify(fixture),'ea2.json');await settle();assert.equal((await doc()).editor_version,13);
  await button('object_select_o2');e=await settle();assert.equal(e.selection,'o2');
  let before=await snapshot();await button('view_centre');await unchanged(before,'list selection centre');
  await button('object_name');await type('Main ramp');await key('Enter');e=await settle();
  assert.equal((await doc()).objects.find(o=>o.id==='o2').name,'Main ramp');assert.equal(e.undo,before.undo+1);
  await button('object_search');await type('Main');await key('Enter');e=await settle();
  assert.ok(e.visible.includes('object_select_o2'));assert.ok(!e.visible.includes('object_select_o1'));
  before=await snapshot();await button('object_search');await type('label');await key('Escape');await unchanged(before,'cancel search');
  await button('object_search');await key('Backspace');await key('Enter');
  cases.push('list_selection_search_naming');

  before=await snapshot();await button('object_eye_o2');e=await settle();
  assert.equal((await doc()).objects.find(o=>o.id==='o2').hidden,true);assert.equal(e.hidden_objects.o2,true);
  await key('Escape');await key('s');
  await require('./editor_ui_target.cjs').ensureWorld(page,ed,canvas,[16,rise/2]);await at([16,rise/2]);e=await settle();
  assert.notEqual(e.selection,'o2','hidden ramp remains pickable');
  await button('object_select_o2');assert.equal((await ed()).selection,'o2');
  await key('z',['Control']);await settle();assert.equal((await doc()).objects.find(o=>o.id==='o2').hidden,undefined);
  await key('y',['Control']);await settle();assert.equal((await doc()).objects.find(o=>o.id==='o2').hidden,true);
  await button('object_eye_o4');e=await settle();assert.equal(e.hidden_objects.o4,true);await page.screenshot({path:path.join(out,'objects-hidden-ramp-label.png')});
  // Hide changes neither compiled terrain nor labels. Export uses the normal user file flow.
  const exportFile=async()=>{const download=page.waitForEvent('download');await button('export');const f=await download;const data=JSON.parse(fs.readFileSync(await f.path(),'utf8'));await page.getByRole('button',{name:'Close export',exact:true}).click();await page.locator('canvas').focus();await refocused();return data;};
  const saved=await exportFile();assert.equal(saved.editor.editor_version,13);assert.ok(saved.labels.some(l=>l.text==='A marker'));
  assert.ok(saved.chains.flat().some(p=>Math.abs(p[0]-20)<1e-6&&Math.abs(p[1]-rise)<1e-6));
  assert.equal(saved.editor.objects.find(o=>o.id==='o2').hidden,true);
  await button('object_eye_o2');await button('object_eye_o4');
  cases.push('hide_undo_export_geometry');

  await button('object_lock_o4');await button('object_select_o4');before=await snapshot();
  await button('param_1');e=await settle();assert.equal(e.field,false);assert.match(e.message,/Locked: Label o4/i);await unchanged(before,'locked label edit');await button('object_lock_o4');
  await button('object_lock_o3');await button('object_select_o2');before=await snapshot();
  await button('inc_param_2');e=await settle();assert.match(e.message,/Locked: Line o3/i);await unchanged(before,'indirect locked parameter edit');
  await require('./editor_ui_target.cjs').ensureWorld(page,ed,canvas,[16,rise/2]);before=await snapshot();
  const da=await world([16,rise/2]),db=await world([18,rise/2+1]);
  await page.mouse.move(da.x,da.y);await pointer.frames(page);await page.mouse.down();await pointer.frames(page);
  await page.mouse.move(db.x,db.y,{steps:6});await pointer.frames(page);await page.mouse.up();await pointer.frames(page);
  await unchanged(before,'drag run containing a locked object');
  await button('object_select_o3');before=await snapshot();await key('Delete');e=await settle();
  assert.match(e.message,/Locked: Line o3/i);await unchanged(before,'delete locked object');
  // A direct rename is refused too; unlocking and visibility remain available.
  await button('object_name');assert.equal((await ed()).field,false);await unchanged(before,'rename locked object');
  await button('object_eye_o3');assert.equal((await doc()).objects.find(o=>o.id==='o3').hidden,true);await button('object_eye_o3');
  await button('object_lock_o3');await button('object_select_o2');before=await snapshot();await button('inc_param_2');e=await settle();
  assert.equal(e.undo,before.undo+1);assert.ok((await doc()).objects.find(o=>o.id==='o3').points[0][0]>20);
  await key('z',['Control']);await settle();
  cases.push('lock_direct_and_connected_changes');

  await button('object_lock_o2');await key('c',['Control']);await key('v',['Control']);await settle();
  let d=await doc(),copy=d.objects.find(o=>o.id!=='o2'&&o.name==='Main ramp');assert.ok(copy);assert.ok(!copy.hidden&&!copy.locked);
  await key('z',['Control']);await settle();
  await button('object_select_o2');await button('mirror_right');await settle();d=await doc();copy=d.objects.find(o=>o.id!=='o2'&&o.name==='Main ramp');
  assert.ok(copy);assert.ok(!copy.hidden&&!copy.locked);await key('z',['Control']);await settle();
  cases.push('copy_mirror_new_ids_unlocked_visible');

  await button('object_eye_o2');const stored=await exportFile();
  for(const size of [{width:1280,height:720},{width:1920,height:1080}]){
   await page.setViewportSize(size);await pointer.frames(page);await button('object_search');await key('Escape');await settle();
   await page.mouse.move(800,90);await pointer.frames(page);
   await page.screenshot({path:path.join(out,`objects-named-locked-${size.width}x${size.height}.png`)});
  }
  await page.setViewportSize({width:1280,height:720});
  await page.waitForFunction(()=>!window.riderEditor.dirty&&!window.riderEditor.unsynced,null,{timeout:10000});
  await page.reload();await edit();await page.locator('canvas').focus();
  d=await doc();assert.equal(d.objects.find(o=>o.id==='o2').name,'Main ramp');assert.equal(d.objects.find(o=>o.id==='o2').locked,true);assert.equal(d.objects.find(o=>o.id==='o2').hidden,true);
  e=await importText(JSON.stringify(stored),'ea2-export.json');await settle();d=await doc();
  assert.deepEqual(d.objects,stored.editor.objects);assert.deepEqual(d.connections,stored.editor.connections);
  await key('Enter');await played('ea2-objects');await key('e');e=await edit();assert.equal((await doc()).objects.find(o=>o.id==='o2').locked,true);
  cases.push('save_reload_import_drive_roundtrip');

  // Worst visible inspector plus all prefab cards and four object rows share the fixed pools.
  const seven=JSON.parse(JSON.stringify(fixture));seven.id='ea2-seven';seven.editor.connections=[];
  seven.editor.objects[1]={id:'o2',type:'prefab',kind:'kicker',at:[12,0],params:{facing:'right',angle:15,lip:1,gap:2,landing:'down',landing_length:6,landing_angle:15}};
  await page.setViewportSize({width:1920,height:1080});await pointer.frames(page);
  await importText(JSON.stringify(seven),'ea2-seven.json');await button('object_select_o2');e=await settle();
  assert.ok(e.visible.includes('param_7'));assert.ok(e.visible.includes('object_lock_o4'));
  // #685: prefab cards live in the library's Track parts tab; the inspector keeps its fields meanwhile.
  await require('./editor_ui_target.cjs').reveal(page,'kind_wave');e=await settle();assert.ok(e.visible.includes('kind_wave'));assert.ok(e.visible.includes('param_7'));
  assert.ok(e.ui.boxes<=128&&e.ui.texts<=128);measurements.seven_fields={boxes:e.ui.boxes,texts:e.ui.texts};
  await page.mouse.move(800,90);await pointer.frames(page);await page.screenshot({path:path.join(out,'objects-seven-fields-1920x1080.png')});
  await page.setViewportSize({width:1280,height:720});await pointer.frames(page);

  // Maximum list length uses the same fixed pools; search and scrolling can reach the final object.
  const large=JSON.parse(JSON.stringify(fixture));large.id='ea2-many';large.editor.next_id=257;
  large.editor.objects=Array.from({length:256},(_,i)=>({id:'o'+(i+1),type:'line',points:[[i*2,0],[i*2+2,0]]}));large.editor.connections=[];
  e=await importText(JSON.stringify(large),'ea2-many.json');await settle();
  // Collapse/expand state is view-only and the object rows never allocate per source object.
  if(!(await ed()).visible.includes('object_search'))await require('./editor_ui_target.cjs').reveal(page,'object_search');
  before=await snapshot();await button('object_search');await type('o256');await key('Enter');e=await settle();
  assert.ok(e.visible.includes('object_select_o256'));await button('object_select_o256');assert.equal((await ed()).selection,'o256');await unchanged(before,'search 256 objects');
  await button('object_search');await key('Backspace');await key('Enter');
  for(const size of [{width:1280,height:720},{width:1920,height:1080},{width:1280,height:480}]){
   await page.setViewportSize(size);await pointer.frames(page);await button('object_search');await key('Escape');e=await settle();
   if(size.height===480){
    // #685: the library list scrolls inside the dock; the final row is reachable in a short window.
    await require('./editor_ui_target.cjs').reveal(page,'object_lock_o256');e=await settle();
    assert.ok(e.visible.includes('object_lock_o256'),'short window cannot reach the final object row');
   }
   assert.equal(e.overlay.nodes,628);assert.ok(e.ui.boxes<=128&&e.ui.texts<=128);
   for(const r of Object.values(e.ui.rects))assert.ok(r.x>=0&&r.y>=0&&r.x+r.w<=size.width&&r.y+r.h<=size.height);
   await page.mouse.move(800,90);await pointer.frames(page);
   await page.screenshot({path:path.join(out,`objects-${size.width}x${size.height}.png`)});
  }
  await page.setViewportSize({width:1280,height:720});await pointer.frames(page);await button('object_search');await key('Escape');e=await settle();
  // Search expansion keeps the selected row visible; the wheel scrolls the library list to both ends.
  assert.ok(e.visible.includes('object_select_o256'),'selected row visible after the search is cleared');
  before=await snapshot();
  const list=await page.locator('#rider-chrome .chrome-dock .lib-rows').boundingBox();assert.ok(list,'library list');
  await page.mouse.move(list.x+list.width/2,list.y+list.height/2);await pointer.frames(page);
  for(let i=0;i<120&&!(await ed()).visible.includes('object_select_o1');i++){await page.mouse.wheel(0,-600);await pointer.frames(page,{n:2});}
  e=await ed();assert.ok(e.visible.includes('object_select_o1')&&!e.visible.includes('object_select_o256'),'wheel reaches the first row');
  for(let i=0;i<120&&!(await ed()).visible.includes('object_select_o256');i++){await page.mouse.wheel(0,600);await pointer.frames(page,{n:2});}
  e=await ed();assert.ok(e.visible.includes('object_select_o256')&&!e.visible.includes('object_select_o1'),'wheel reaches the last row');
  await unchanged(before,'object list wheel');
  await button('object_select_o256');before=await snapshot();await key('Delete');await settle();assert.ok(!(await doc()).objects.some(o=>o.id==='o256'));
  await key('z',['Control']);await settle();assert.ok((await doc()).objects.some(o=>o.id==='o256'));
  measurements.budget={gui_nodes:628,max_nodes:640,objects:256,world_sprites_added:0};cases.push('bounded_list_and_viewports');

  const invalid=JSON.parse(JSON.stringify(stored));invalid.editor.objects[0].hidden='yes';
  await page.setViewportSize({width:1280,height:720});await importText(JSON.stringify(invalid),'ea2-invalid.json');e=await settle();
  // Invalid authoring data opens only as the explicit compiled line copy, never as malformed metadata.
  assert.ok((await doc()).objects.every(o=>typeof o.hidden!=='string'));assert.match(e.message,/visibility|Invalid editor|editable|source/i);
  cases.push('invalid_metadata_preserved_or_refused');

  // #394: mechanism lists must be dense arrays. The pinned engine's json.decode makes a hole of a null
  // member and string keys of an object. Before the fix [A,null,X] was refused only by chance (with a
  // wrong cause) while [A,B,null,X] was imported unvalidated; every outcome is collected, then compared.
  const mech=JSON.parse(fs.readFileSync(path.resolve(__dirname,'../../tests/objects/fixtures/base.json'),'utf8'));mech.id='ea2-mechanisms';
  // Two valid entries in every list, so a hole can follow a dense part of two.
  mech.mechanisms.crates.push({id:'crate-b',position:[6.5,.65]});mech.mechanisms.gates.push({id:'gate-b',position:[22,1.5],travel:4.5,speed:1.8});
  mech.mechanisms.plates[0].actors.push('crate-b');mech.mechanisms.links.push({from:'plate-a',event:'active',to:'gate-b',action:'open'});
  const variant=(edit)=>{const v=JSON.parse(JSON.stringify(mech));edit(v.mechanisms);return v;};
  const badCrate={id:'Bad ID',position:[0]},badLink={from:'gate-a',event:'active',to:'plate-a',action:'open'};
  const refused=[
   ['crates [A,null,invalid]',variant(m=>{m.crates=[m.crates[0],null,badCrate];}),'Mechanism crates has a gap at entry 2'],
   ['crates [A,B,null,invalid]',variant(m=>{m.crates.push(null,badCrate);}),'Mechanism crates has a gap at entry 3'],
   ['plate actors [A,null,unknown]',variant(m=>{m.plates[0].actors=['crate-a',null,'ghost'];}),'Plate plate-a actors has a gap at entry 2'],
   ['plate actors [A,B,null,unknown]',variant(m=>{m.plates[0].actors.push(null,'ghost');}),'Plate plate-a actors has a gap at entry 3'],
   ['links [L1,null,invalid]',variant(m=>{m.links=[m.links[0],null,badLink];}),'Mechanism links has a gap at entry 2'],
   ['links [L1,L2,null,invalid]',variant(m=>{m.links.push(null,badLink);}),'Mechanism links has a gap at entry 3'],
   ['links {"1":L1}',variant(m=>{m.links={'1':m.links[0]};}),'Mechanism links is not a list (key "1")'],
   ['9 crates',variant(m=>{m.crates=Array.from({length:9},(_,i)=>({id:'crate-'+i,position:[2+i,.65]}));m.plates[0].actors=['vehicle'];}),'Mechanism crates has more than 8 entries']];
  await page.waitForTimeout(600);
  const kept=async()=>{const e=await ed();return {doc:JSON.stringify(await doc()),revision:e.revision,undo:e.undo,redo:e.redo,key:e.key,library:JSON.stringify(e.library)};};
  const baseline=await kept(),outcomes={},expected={};
  for(const [label,level,reason] of refused){
   expected[label]={message:'Import failed: '+reason+'. The open level and My levels are unchanged.',unchanged:true};
   await button('import');await page.waitForFunction(()=>window.riderCustom.visible&&document.getElementById('rider-custom-file'));
   await page.locator('#rider-custom-file').setInputFiles({name:'ea2-mechanisms.json',mimeType:'application/json',buffer:Buffer.from(JSON.stringify(level))});
   // Refused: the panel shows the error. Imported: the panel closes.
   await page.waitForFunction(()=>document.querySelector('#rider-custom-error')?.textContent||!window.riderCustom.visible,null,{timeout:20000});
   const message=await page.evaluate(()=>window.riderCustom.visible?document.querySelector('#rider-custom-error').textContent:'imported: '+window.riderEditor.message);
   if(await page.evaluate(()=>window.riderCustom.visible)){await page.getByRole('button',{name:'Close import',exact:true}).click();await page.waitForFunction(()=>!window.riderCustom.visible);}
   await refocused();
   outcomes[label]={message,unchanged:JSON.stringify(await kept())===JSON.stringify(baseline)};
  }
  measurements.mechanism_refusals=outcomes;
  assert.deepEqual(outcomes,expected,'each malformed mechanism list is refused with its cause and changes neither the open level, its Undo history nor My levels');
  // The unchanged fixture still imports with its mechanisms.
  // Editor/compiler 13 (O2) opens them as crate/plate/gate objects that compile to exactly that data.
  const o2=require('./mechanism_editor.cjs');
  await importText(JSON.stringify(mech),'ea2-mechanisms.json');await settle();d=await doc();
  assert.equal(d.mechanisms,undefined);assert.deepEqual(o2.runtime(d),mech.mechanisms);
  cases.push('sparse_mechanism_lists_refused');
  const authored=await o2({page,ed,doc,key,button,at,world,canvas,settle,snapshot,unchanged,edit,importText,exportFile,out,measurements});
  cases.push(...authored.cases);
  cases.push(...await require('./gadget_editor.cjs')({page,ed,doc,key,button,at,canvas,settle,snapshot,unchanged,edit,importText,exportFile,out,measurements}));
  cases.push(...await require('./gadget_drive.cjs')({page,ed,doc,key,button,at,canvas,settle,snapshot,unchanged,edit,importText,exportFile,out,measurements}));
  cases.push(...await require('./gadget_breaks.cjs')({page,ed,doc,key,button,at,canvas,settle,edit,importText,out,measurements}));
  cases.push(...await require('./gadget_chain.cjs')({page,ed,doc,key,button,at,canvas,settle,edit,importText,out,measurements}));
  cases.push(...await require('./course_effects.cjs')({page,ed,doc,key,button,at,canvas,settle,edit,out}));
  cases.push(...await require('./last_path.cjs')({page,ed,doc,key,button,at,canvas,settle,snapshot,unchanged,edit,importText,out,measurements}));
  assert.deepEqual(errors,[]);
  fs.writeFileSync(path.join(out,'objects-result.json'),JSON.stringify({source_sha:sha,run_id:runId,browser:browser.version(),status:'PASS',cases,measurements},null,2));
  console.log(JSON.stringify({status:'PASS',cases,measurements}));
 }catch(e){
  if(errors.length)console.error('Page errors:\n'+errors.join('\n'));
  console.error('Last console lines:\n'+logs.join('\n'));
  if(browser)for(const context of browser.contexts())for(const page of context.pages()){
   console.error('State: '+JSON.stringify(await page.evaluate(()=>({editor:window.riderEditor&&{...window.riderEditor,buttons:undefined,library:undefined},doc:window.riderEditorDoc&&{objects:window.riderEditorDoc.objects?.slice(0,12)}})).catch(()=>null)));
   await page.screenshot({path:path.join(out,'objects-failed.png')}).catch(()=>{});
  }
  throw e;
 }
 finally{if(browser)await browser.close();await new Promise(r=>server.close(r));}
})().catch(e=>{console.error(e);process.exitCode=1;});
