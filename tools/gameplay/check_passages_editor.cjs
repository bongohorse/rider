// #175 passages through real pointer and keyboard input: a ready passage opens the course where it is clicked and the rest
// moves on (one Undo step); a stretch of the course is kept, named, still there after a reload, placed in another level,
// deleted; the placed copy stays and drives.
const assert=require('node:assert/strict'),path=require('node:path'),pointer=require('../gym/pointer.cjs');
module.exports=async function(h){
 const {page,ed,doc,key,played,importText,settle,revision,button,canvas,edit,out,cases,measurements}=h;
 const level=(id,name)=>JSON.stringify({schema:1,units:'metres',id,name,spawn:[0,2],start_speed:0,run_in:0,run_out:0,bounds:[-20,70,-10,22],chains:[[[60,0],[-10,0]]],
  editor:{editor_version:13,compiler_version:13,revision:1,next_id:3,sampling:{tolerance:.005,max_segment:.5},objects:[{id:'o1',type:'line',points:[[-10,0],[60,0]]},{id:'o2',type:'coin',position:[40,1],pickup_id:'coin-o2'}],connections:[],start:{position:[0,2],speed:0},finish:{position:[55,0],direction:1}}});
 const screen=async q=>{const s=(await ed()).screen;return canvas(s.ox+q[0]*s.ppm_x,s.oy+q[1]*s.ppm_y);};
 const click=async q=>{const p=await screen(q);await page.mouse.move(p.x,p.y);await pointer.frames(page,{n:2});await page.mouse.down();await pointer.frames(page);await page.mouse.up();await pointer.frames(page);};
 const terrain=d=>d.objects.filter(o=>o.type==='line'||o.type==='curve');
 const own=()=>page.evaluate(()=>[...document.querySelectorAll('#rider-chrome [data-cmd^="pass_take:own"]')].map(b=>({cmd:b.dataset.cmd,name:b.querySelector('.nm').textContent})));
 await importText(level('passages-a','Passages A'),'passages-a.json');await key('Home');await settle();
 // A ready passage in the middle of the ground.
 const first=(await ed()).revision;await button('pass_take:table');assert.equal((await ed()).tool,'passage');assert.match((await ed()).message,/Table jump/);
 const p=await screen([20,1]);await page.mouse.move(p.x,p.y);await pointer.frames(page,{n:3});assert.equal((await ed()).revision,first,'the preview changes nothing');
 await page.screenshot({path:path.join(out,'passages-preview.png')});
 await click([20,1]);await revision(first+1);let d=await doc();
 assert.equal(terrain(d).length,3);assert.equal(d.connections.length,2);assert.equal(d.finish.position[0],84);assert.deepEqual(d.objects.find(o=>o.id==='o2').position,[69,1]);assert.match((await ed()).message,/moved on/);
 assert.equal((await ed()).errors.length,0);await page.screenshot({path:path.join(out,'passages-placed.png')});
 await key('z',['Control']);await settle();d=await doc();assert.equal(terrain(d).length,1);assert.equal(d.finish.position[0],55);await key('y',['Control']);await settle();
 // Keep the jump as an own passage: drag along it.
 await button('pass_cut');const kept=(await ed()).revision;
 const a=await screen([18,1]),b=await screen([51,1]);await page.mouse.move(a.x,a.y);await pointer.frames(page,{n:2});await page.mouse.down();await pointer.frames(page);
 for(let i=1;i<=8;i++){await page.mouse.move(a.x+(b.x-a.x)*i/8,a.y+(b.y-a.y)*i/8);await pointer.frames(page,1);}
 await page.mouse.up();await pointer.frames(page,{n:4});await settle();
 assert.equal((await ed()).revision,kept,'keeping a stretch changes the course');assert.equal((await ed()).tool,'passage');let mine=await own();assert.equal(mine.length,1,(await ed()).message);
 // Its name: typed into the field, Enter gives the keyboard back.
 const field=page.locator('#rider-chrome .pass-name');await field.click();await page.keyboard.press('Control+a');await page.keyboard.type('My big jump');await page.keyboard.press('Enter');await pointer.frames(page,{n:4});await settle();
 assert.equal((await own())[0].name,'My big jump');await page.screenshot({path:path.join(out,'passages-own.png')});
 await page.waitForFunction(()=>!window.riderEditor.dirty&&window.riderCustom.syncState()==='saved',null,{timeout:10000});
 // After a reload it is still there and goes into another level.
 await page.reload();await page.waitForFunction(()=>window.riderEditor?.mode==='edit'||window.riderTelemetry?.sequence>2,null,{timeout:60000});await page.locator('canvas').focus();
 if(await page.evaluate(()=>window.riderEditor?.mode!=='edit'))await key('e');await edit();
 await importText(level('passages-b','Passages B'),'passages-b.json');await key('Home');await settle();
 const cmd=mine[0].cmd,again=(await ed()).revision;await button(cmd);mine=await own();assert.deepEqual(mine,[{cmd,name:'My big jump'}]);
 await click([59.8,.5]);await revision(again+1);d=await doc();assert.ok(Math.abs(d.finish.position[0]-88)<.6,'FINISH at '+d.finish.position[0]);assert.match((await ed()).message,/FINISH moved/);
 assert.ok(d.objects.filter(o=>o.type==='coin').length>=4,'the coins came along');assert.equal((await ed()).errors.length,0);const placed=JSON.stringify(d.objects);
 // Two presses in a row delete the entry, any press in between takes the first back; the placed copy stays.
 const trash=page.locator('#rider-chrome [data-pdrop]'),tab=page.locator('#rider-chrome [data-tab=pass]');
 for(const [i,button] of [trash,tab,trash,trash].entries()){const r=await button.boundingBox();await page.mouse.move(r.x+r.width/2,r.y+r.height/2);await page.mouse.down();await pointer.frames(page);await page.mouse.up();await pointer.frames(page,{n:3});if(i<3)assert.equal((await own()).length,1,'deleted by press '+(i+1));}
 await settle();assert.equal((await own()).length,0);assert.equal(JSON.stringify((await doc()).objects),placed);assert.equal((await ed()).tool,'select');
 await key('Home');await settle();await key('e');await played('passages-b');assert.equal((await ed()).message,'','a note of the editor stays in the editor');await page.keyboard.down('ArrowUp');
 try{await page.waitForFunction(()=>window.riderTelemetry.station_distance>70,null,{timeout:25000});}finally{await page.keyboard.up('ArrowUp');}
 await page.screenshot({path:path.join(out,'passages-driven.png')});const far=await page.evaluate(()=>window.riderTelemetry.station_distance);await key('e');await edit();
 measurements.passages={kept_objects:JSON.parse(placed).length-2,driven_m:far};
 cases.push('g175_passages_place_keep_name_reload_delete_and_drive');
};
