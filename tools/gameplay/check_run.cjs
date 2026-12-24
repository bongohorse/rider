// Release real-input loop and acknowledged IndexedDB reopen; no injected physics or scoring commands.
const assert=require('node:assert/strict'),fs=require('node:fs'),path=require('node:path'),pointer=require('../gym/pointer.cjs');
const developerTools=require('./player_view.cjs');
// Pickup counts and medal times come from the course file, so editing the course needs no change here.
const course=require('../../main/game/stations/first-run.json'),items=course.coins.items,COINS=items.filter(c=>!c.kind).length,GEMS=items.filter(c=>c.kind==='gem').length,MEDALS=course.medal_times;
module.exports=async function check(browser,base,sha,out){
 const context=await browser.newContext({viewport:{width:1280,height:720}});await context.addInitScript(n=>{window.COINS=n;},COINS);let page;const errors=[],checks=[];
 const report={source_sha:sha,status:'INCOMPLETE',real_device:'NOT RUN',checks,errors};
 async function open(){page=await context.newPage();page.on('pageerror',e=>errors.push(e.message));page.on('console',m=>{if(/ERROR:SCRIPT|ERROR:RESOURCE|ERROR:GAMEOBJECT/.test(m.text()))errors.push(m.text());});await page.goto(new URL('index.html?station=first-run&touch=0',base).href);await page.waitForFunction(()=>window.riderRun?.state==='ready'&&window.riderTelemetry?.sequence>2);assert.equal(await page.evaluate(()=>window.riderBuild),sha);}
 async function key(k){await page.locator('canvas').focus();await page.keyboard.down(k);await pointer.frames(page,{n:4});await page.keyboard.up(k);await pointer.frames(page,{n:4});}
 const state=()=>page.evaluate(()=>window.riderRun);
 const coinState=()=>page.evaluate(()=>window.riderCoins);
 function medal(r){const expected=r.time<=MEDALS.gold?3:r.time<=MEDALS.silver?2:r.time<=MEDALS.bronze?1:0;assert.equal(r.medal,expected);assert.equal(r.has_medals,true);return expected;}
 // The card the player sees (play_bar.js) must say the same as the run state behind it.
 async function card(...expected){const c=page.locator('#rider-playbar .pb-outcome');await c.waitFor({state:'visible'});const text=(await c.innerText()).replace(/\s+/g,' ');for(const e of expected)assert.match(text,e);return text;}
 const NAMES=['Finished!','Bronze medal!','Silver medal!','Gold medal!'];
 async function retryButton(){await page.locator('#rider-playbar .pb-outcome [data-act=again]').click();await page.waitForFunction(()=>window.riderRun.state==='ready');assert.equal(await page.locator('#rider-playbar .pb-outcome').isVisible(),false,'result card closes');}
 async function drive(){await page.keyboard.down('ArrowUp');await page.waitForFunction(()=>['finished','failed'].includes(window.riderRun?.state),null,{timeout:120000});await page.keyboard.up('ArrowUp');assert.equal((await state()).state,'finished');}
 try{
  await open();assert.equal((await state()).official,true);await page.waitForTimeout(2500);assert.equal((await state()).time,0);
  const start=await page.evaluate(()=>window.riderTelemetry.station_distance);assert.ok(Math.abs(start)<.1,'Ready staging pad drift');
  await page.waitForFunction(()=>window.riderCoins?.total===COINS);assert.equal((await coinState()).gem_total,GEMS);assert.equal((await coinState()).gem_bank,0);assert.equal((await coinState()).count,0);assert.equal((await coinState()).bank,0);
  await page.screenshot({path:path.join(out,'run-ready.png')});
  // Unbanked pickups vanish on canonical Retry, while the same sprite-only world is retained.
  const initialGeneration=await page.evaluate(()=>window.riderTelemetry.session_generation);
  await page.keyboard.down('ArrowUp');await page.waitForFunction(()=>window.riderCoins.gems>0,null,{timeout:120000});await page.keyboard.up('ArrowUp');
  const partial=await coinState();assert.ok(partial.gems>0);assert.equal(partial.gem_bank,0);assert.equal(partial.bank,0);await page.screenshot({path:path.join(out,'coins-collected.png')});await key('r');
  await page.waitForFunction(()=>window.riderRun.state==='ready'&&window.riderCoins.count===0&&!window.riderCoins.flash);assert.equal((await coinState()).bank,0);assert.equal(await page.evaluate(()=>window.riderTelemetry.session_generation),initialGeneration);
  assert.equal((await coinState()).gems,0);assert.equal((await coinState()).gem_bank,0);checks.push({name:'gold-and-gems-abandoned-attempt-retry-restores-without-credit',partial});
  await page.keyboard.down('ArrowUp');await page.waitForFunction(()=>window.riderRun.state==='running'&&window.riderRun.time>1);await key('Space');await page.waitForFunction(()=>window.riderRun.state==='paused');await page.keyboard.up('ArrowUp');
  const paused=await state();await page.waitForTimeout(500);assert.equal((await state()).time,paused.time);await key('Space');await page.waitForFunction(()=>window.riderRun.state==='running');
  checks.push({name:'ready-flat-start-and-pause-resume',paused});
  // #668: the gas stays down over Retry. Nothing moves before GO, then the buggy drives without a new press.
  await page.keyboard.down('ArrowUp');await page.waitForFunction(()=>window.riderRun.time>1&&window.riderTelemetry.speed_mps>3);const old=(await state()).id;await page.keyboard.press('r');
  await page.waitForFunction(old=>window.riderRun.id!==old&&window.riderRun.counting,old);assert.equal((await state()).time,0);
  const from=await (await page.waitForFunction(()=>window.riderRun.state==='running'&&{x:window.riderTelemetry.station_distance})).evaluate(v=>v.x);assert.ok(Math.abs(from)<1,'stands while it counts: '+from);
  await page.waitForFunction(()=>window.riderRun.time>.8);const held=await page.evaluate(()=>window.riderTelemetry.speed_mps);await page.keyboard.up('ArrowUp');assert.ok(held>2,'the held gas drives after GO: '+held);checks.push({name:'gas-held-over-retry-drives-at-go',held});
  // Focus loss uses the same acknowledged proxy pause, with explicit resume and cleared keys.
  await page.evaluate(()=>window.dispatchEvent(new Event('blur')));await page.waitForFunction(()=>window.riderRun.state==='paused');const bg=await state();await page.waitForTimeout(300);assert.equal((await state()).time,bg.time);await key('Space');await page.waitForTimeout(1800);
  await drive();await page.waitForFunction(()=>window.riderRun.save==='saved'&&window.riderRun.best>0&&window.riderCoins.save==='saved'&&window.riderCoins.bank===COINS);const firstGems=(await coinState()).gems;assert.ok(firstGems>0);assert.equal((await coinState()).gem_bank,firstGems);assert.equal((await coinState()).gem_earned,firstGems);const first=await state();assert.equal(first.time,first.best);assert.equal((await coinState()).count,COINS);assert.match(await page.evaluate(()=>window.riderRunUI.coins),RegExp(`Coins ${COINS}/${COINS}`));assert.equal(first.highest_medal,medal(first));if(first.medal===3){assert.equal(first.next_time,0);assert.match(await page.evaluate(()=>window.riderRunUI.next),/All target times beaten/);}else{assert.ok(first.next_time>0);assert.match(await page.evaluate(()=>window.riderRunUI.next),/Next:/);}await card(RegExp(NAMES[first.medal]),RegExp(first.time.toFixed(2).replace('.','\\.')+' s'),/New best time!/,first.medal===3?/All target times beaten/:/needs [\d.]+ s/,RegExp(`${COINS}/${COINS}`));const finishCount=await page.evaluate(()=>window.riderTelemetry.finish_count);
  // The world runs on after the finish until the buggy has braked to a stop (#742).
  await page.waitForFunction(()=>window.riderTimeState?.paused);assert.ok(Math.abs(await page.evaluate(()=>window.riderTelemetry.speed_mps))<1,'the buggy brakes to a stop after the finish');const stopped=await page.evaluate(()=>window.riderTelemetry.station_distance);await page.waitForTimeout(600);assert.equal(await page.evaluate(()=>window.riderTelemetry.station_distance),stopped);assert.equal((await state()).time,first.time);assert.equal(await page.evaluate(()=>window.riderTelemetry.finish_count),finishCount);assert.equal((await coinState()).bank,COINS);
  await page.screenshot({path:path.join(out,'run-finished.png')});checks.push({name:'directed-finish-once-unrounded-best-acknowledged',first});
  const generation=await page.evaluate(()=>window.riderTelemetry.session_generation);await retryButton();await page.waitForFunction(id=>window.riderRun.state==='ready'&&window.riderRun.id!==id,first.id);assert.equal(await page.evaluate(()=>window.riderTelemetry.session_generation),generation);assert.equal((await state()).best,first.best);await page.waitForFunction(()=>window.riderCoins.count===0);assert.equal((await coinState()).bank,COINS);
  // Slower valid finish cannot downgrade the acknowledged best.
  await page.keyboard.down('ArrowUp');await page.waitForFunction(()=>window.riderRun.time>.3);await page.keyboard.up('ArrowUp');await page.waitForFunction(()=>window.riderRun.time>24,null,{timeout:120000});await drive();await page.waitForFunction(()=>window.riderRun.save==='saved'&&window.riderCoins.save==='saved'&&window.riderCoins.bank===2*COINS);assert.equal((await state()).best,first.best);assert.equal((await state()).new_best,false);assert.equal(medal(await state()),0);assert.equal((await state()).highest_medal,first.highest_medal);assert.match(await page.evaluate(()=>window.riderRunUI.medal),/Completed - no medal/);await card(/Finished!/,RegExp('Best '+first.best.toFixed(2).replace('.','\\.')+' s'));checks.push({name:'same-world-retry-and-slower-finish-no-downgrade',state:await state()});
  // A value tuned after the end of a run waits for the next attempt; it must not follow the player out of the developer tools.
  await developerTools(page,true);const ended=await state();await page.locator('#rider-playbar [data-act=tuning]').click();await page.locator('#rider-playbar .pb-tunepanel .tr').first().click({position:{x:12,y:11}});
  await page.waitForFunction(()=>window.riderTuning?.rows?.length);await developerTools(page,false);await page.waitForFunction(id=>window.riderRun?.state==='ready'&&window.riderRun.official&&window.riderRun.id!==id,ended.id);
  // The world still ran when the value was tuned, so the last sample of the old attempt may say modified.
  await page.waitForFunction(()=>window.riderTelemetry.modified===false);assert.equal((await state()).official,true);checks.push({name:'tuning-after-the-finish-stays-in-the-developer-tools'});
  await page.close();await open();assert.equal((await state()).best,first.best);assert.equal((await state()).highest_medal,first.highest_medal);assert.equal((await coinState()).bank,2*COINS);assert.equal((await coinState()).gem_bank,firstGems);checks.push({name:'close-reopen-loads-acknowledged-best',state:await state()});
  // Tune the real native look menu at READY. Appearance must not change scoring identity/world.
  const cosmetic=await page.evaluate(()=>({id:window.riderRun.id,generation:window.riderTelemetry.session_generation,shapes:window.riderTelemetry.terrain_shapes}));
  async function tapCanvas(x,y){const p=await page.locator('canvas').evaluate((c,p)=>{const r=c.getBoundingClientRect();return {x:r.x+p.x/c.width*r.width,y:r.y+p.y/c.height*r.height};},{x,y});await pointer.tap(page,p);await pointer.frames(page,{n:6});}
  const size=await page.locator('canvas').evaluate(c=>({w:c.width,h:c.height}));
  await tapCanvas(576,size.h-40);await tapCanvas(size.w-436+316,16+104+12);await page.keyboard.type('1.2');await key('Enter');
  const footer=16+Math.min(580,size.h-96)-22;await pointer.frames(page,{n:12});await tapCanvas(size.w-436+344,footer);
  assert.equal((await state()).official,true);assert.equal((await state()).id,cosmetic.id);assert.equal(await page.evaluate(()=>window.riderTelemetry.session_generation),cosmetic.generation);assert.equal(await page.evaluate(()=>window.riderTelemetry.terrain_shapes),cosmetic.shapes);
  checks.push({name:'native-terrain-look-apply-preserves-official-identity-and-world',state:await state()});
  // Custom preset/assists are practice for the entire attempt, even if changed back.
  for(const k of ['c','p','x','t','b','g','v','o'])await key(k);
  assert.equal((await state()).official,true,'measuring keys must not devalue a run in the player view');assert.equal(await page.evaluate(()=>(window.riderTimeState||{step:1}).step),1);assert.equal(await page.evaluate(()=>!!window.riderFreeCam?.on),false,'free camera in the player view');checks.push({name:'player-view-ignores-measuring-keys'});
  // Slow motion from the developer tools must not follow the player back into the game.
  await developerTools(page,true);await page.locator('canvas').focus();await key('x');await page.waitForFunction(()=>window.riderTimeState?.step===.5&&!window.riderRun.official);
  await developerTools(page,false);await page.waitForFunction(()=>window.riderRun?.official&&window.riderRun.state==='ready'&&window.riderTimeState.step===1);checks.push({name:'player-view-returns-to-an-official-run'});
  await developerTools(page,true);await page.locator('canvas').focus();
  await key('c');await key('c');await page.waitForFunction(()=>!window.riderRun.official);await drive();assert.equal((await state()).best,first.best);assert.equal((await state()).official,false);assert.equal((await state()).medal,0);assert.match(await page.evaluate(()=>window.riderRunUI.medal),/Practice - no medal awarded/);assert.equal((await state()).highest_medal,first.highest_medal);assert.equal((await coinState()).bank,2*COINS);assert.equal((await coinState()).gem_bank,firstGems);assert.equal((await coinState()).count,COINS);assert.match(await page.evaluate(()=>window.riderRunUI.coins),/practice, not banked/);await card(/Finished!/,/Practice: no medal, no record/);checks.push({name:'changed-assists-practice-cannot-overwrite',state:await state()});
  await key('r');await page.waitForFunction(()=>window.riderRun.state==='ready');
  await key('e');await page.waitForFunction(()=>window.riderEditing===true);await key('e');
  await page.waitForFunction(()=>window.riderEditing===false&&window.riderTelemetry?.custom===true&&window.riderTelemetry.sequence>2);
  assert.equal(await state(),null);await page.waitForFunction(()=>window.riderCoins?.practice&&window.riderCoins.count===0);
  await page.locator('canvas').focus();await page.keyboard.down('ArrowUp');await page.waitForFunction(()=>window.riderTelemetry.finish_done&&window.riderCoins.count===COINS,null,{timeout:120000});await page.keyboard.up('ArrowUp');assert.equal((await coinState()).bank,2*COINS);assert.equal((await coinState()).gem_bank,firstGems);
  checks.push({name:'editor-play-is-custom-and-has-no-official-scoring-authority'});
  await page.close();await open();assert.equal((await state()).best,first.best);
  await page.evaluate(()=>{const sync=FS.syncfs;window.restoreRunSync=()=>FS.syncfs=sync;FS.syncfs=function(populate,cb){if(!populate){setTimeout(()=>{Module._syncTries=0;cb(new Error('injected record sync failure'));},0);return;}return sync.apply(this,arguments);};});
  await drive();assert.ok((await state()).time<first.best,'Fault run must improve the old best');
  await page.waitForFunction(()=>window.riderRun.save.includes('not saved'));assert.equal((await state()).best,first.best);assert.equal((await state()).highest_medal,first.highest_medal);
  await page.waitForFunction(()=>window.riderCoins.save.includes('not saved'));assert.equal((await coinState()).bank,2*COINS);assert.equal((await coinState()).gem_bank,firstGems);assert.equal((await coinState()).count,COINS);
  assert.ok(!(await page.evaluate(()=>window.riderRunUI.detail)).includes('New personal best - saved'));
  assert.doesNotMatch(await card(/not saved/),/New best time/);
  checks.push({name:'failed-browser-sync-keeps-last-acknowledged-best',state:await state()});await page.evaluate(()=>window.restoreRunSync());
  assert.deepEqual(errors,[]);report.status='PASS';return report;
 }catch(e){report.status='FAIL';report.failure=e.stack;if(page){report.state=await state().catch(()=>null);await page.screenshot({path:path.join(out,'run-failure.png')}).catch(()=>{});}throw e;
 }finally{fs.mkdirSync(out,{recursive:true});fs.writeFileSync(path.join(out,'run-results.json'),JSON.stringify(report,null,2));await context.close();}
};
if(require.main===module){const {chromium}=require('playwright');const [base,sha,out]=process.argv.slice(2);fs.mkdirSync(out,{recursive:true});(async()=>{const b=await chromium.launch();try{console.log(JSON.stringify(await module.exports(b,base,sha,out)));}finally{await b.close();}})().catch(e=>{console.error(e);process.exitCode=1;});}
