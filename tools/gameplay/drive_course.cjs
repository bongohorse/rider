// Real keyboard or touch driver for the shipped courses: full throttle, slowing down where a course asks for it.
// Returns once the attempt ends; the caller asserts the outcome. It only reads published telemetry.
const PLAN={'rolling-hills':[[206,227,6]],'ridge-run':[[286,304,6]]}; // [from, to] in course metres, speed in m/s
module.exports=async function driveCourse(page,{touch=false,timeout=120000}={}){
 const read=()=>page.evaluate(()=>{const t=window.riderTelemetry,r=window.riderRun;return {seq:t.sequence,x:t.station_distance+t.spawn_x,v:t.speed_mps,station:t.station,state:r?.state,now:performance.now()};});
 let pedals;
 if(touch){
  const cdp=await page.context().newCDPSession(page),at={};
  for(const c of ['throttle','brake']){const b=await page.locator(`[data-command="${c}"]`).boundingBox();if(!b)throw Error(c+' zone missing');at[c]={x:b.x+b.width/2,y:b.y+b.height/2,id:c==='throttle'?1:2};}
  let held='';
  pedals=async name=>{if(name===held)return;if(held)await cdp.send('Input.dispatchTouchEvent',{type:'touchEnd',touchPoints:[]});if(name)await cdp.send('Input.dispatchTouchEvent',{type:'touchStart',touchPoints:[at[name]]});held=name;};
 }else{
  await page.locator('canvas').focus();const keys={throttle:'ArrowUp',brake:'ArrowDown'};let held='';
  pedals=async name=>{if(name===held)return;if(held)await page.keyboard.up(keys[held]);if(name)await page.keyboard.down(keys[name]);held=name;};
 }
 const end=Date.now()+timeout;let last;
 try{while(Date.now()<end){
  const s=await read();if(s.state==='finished'||s.state==='failed')return s.state;
  if(!last||s.seq!==last.seq)last=s;
  // Telemetry is sampled; carry the position forward to now.
  const x=last.x+last.v*Math.min(.3,(s.now-last.now)/1000),zone=(PLAN[s.station]||[]).find(z=>x>=z[0]&&x<z[1]);
  await pedals(!zone||s.v<zone[2]?'throttle':s.v>zone[2]+1?'brake':'');
  await page.waitForTimeout(16);
 }throw Error('course not finished in '+timeout+' ms');}finally{await pedals('');}
};
