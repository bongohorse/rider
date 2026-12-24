// A browser starts sound only during an input. Defold asks for it only on a mouse press or touch of the canvas, so
// mobile.js does it for keys and the page's own buttons. Loads the real mobile.js in a stubbed page (touch off); the
// real browser path is the gym case a10, whose first key comes after Defold's own try was refused.
const {test}=require('node:test');
const assert=require('node:assert/strict');
const fs=require('node:fs');
const path=require('node:path');
const vm=require('node:vm');
const source=fs.readFileSync(path.join(__dirname,'../../main/game/mobile.js'),'utf8');

function load(){
  const listeners={};
  const window={addEventListener(type,handler,capture){(listeners[type]??=[]).push({handler,capture});}};
  vm.runInNewContext(source,{window,document:{hidden:false,addEventListener(){}},screen:{},URLSearchParams,performance:{now:()=>0},
    navigator:{maxTouchPoints:0,userAgent:'node'},location:{search:'?touch=0'}});
  // Only listeners that no button can keep the event from.
  return {window,fire(type){for(const l of listeners[type]||[])if(l.capture===true)l.handler({type});}};
}
const context=state=>({state,calls:0,resume(){assert.equal(typeof this.calls,'number');this.calls++;return Promise.resolve();}});

test('a key, a press and a release each start a sound that stands',()=>{
  for(const type of ['keydown','pointerdown','pointerup'])for(const state of ['suspended','interrupted']){
    const page=load(),audioCtx=context(state);
    page.window._dmJSDeviceShared={audioCtx};
    page.fire(type);
    assert.equal(audioCtx.calls,1,type+' '+state);
  }
});

test('every input tries again until the sound runs, then none does',()=>{
  const page=load(),audioCtx=context('suspended');
  page.window._dmJSDeviceShared={audioCtx,resumePending:true};
  page.fire('keydown');page.fire('keydown');
  assert.equal(audioCtx.calls,2);
  audioCtx.state='running';page.fire('keydown');page.fire('pointerdown');page.fire('pointerup');
  assert.equal(audioCtx.calls,2);
});

test('no sound device, a refused or a missing promise never throws',async()=>{
  const seen=[],record=reason=>seen.push(reason);
  process.on('unhandledRejection',record);
  try{
    for(const shared of [undefined,{},{audioCtx:{state:'suspended',resume(){return undefined;}}},
      {audioCtx:{state:'closed',resume(){return Promise.reject(new Error('closed'));}}}]){
      const page=load();page.window._dmJSDeviceShared=shared;page.fire('keydown');
    }
    for(let i=0;i<3;i++)await new Promise(resolve=>setImmediate(resolve));
  }finally{process.off('unhandledRejection',record);}
  assert.deepEqual(seen,[]);
});
