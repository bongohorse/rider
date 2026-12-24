// UI commands only. The loader admits courses and owns progress, pause and world changes.
(() => {
 if (window.riderLevelMenu) return;
 const request=(action,id)=>{window.riderMobile?.clear();window.riderLevelsRequest={action,id};};
 const style=document.createElement('style');style.textContent=`
 body.rider-editing #rider-level-actions,body.rider-tuning #rider-level-actions,#rider-levels[hidden],#rider-level-actions[hidden]{display:none!important}
 body.rider-portrait #rider-levels{visibility:hidden!important}
 #rider-levels{--ink:#0d0f13;--muted:#a4a9b6;--accent:#ffd23f;--go:#4fe08a;--disp:"Baloo 2",system-ui,sans-serif;--body:"Nunito",system-ui,sans-serif;
  position:fixed;inset:0;z-index:1200;background:radial-gradient(120% 90% at 50% 0,#2f3442,#15171d 75%);color:#f6f3ee;font:700 15px var(--body);overflow:auto;padding:20px max(18px,env(safe-area-inset-left));box-sizing:border-box;touch-action:pan-y}
 #rider-levels .level-heading{max-width:1040px;margin:auto;display:flex;align-items:center;justify-content:space-between;gap:16px}
 #rider-levels h1{font:800 32px/1.1 var(--disp);margin:4px 0}#rider-levels .level-status{max-width:1040px;margin:4px auto 18px;color:var(--muted)}
 #rider-levels .level-grid{max-width:1040px;margin:auto;display:grid;grid-template-columns:repeat(3,minmax(0,1fr));gap:18px}
 #rider-levels article{background:linear-gradient(#343844,#22252c);border:2px solid var(--ink);box-shadow:0 5px 0 var(--ink),0 12px 26px #0006;border-radius:20px;overflow:hidden;display:flex;flex-direction:column}
 #rider-levels .level-view{position:relative;height:140px;border-bottom:2px solid var(--ink);background:#7fb4dc center 62%/cover}#rider-levels svg.level-road{position:absolute;inset:0;width:100%;height:100%;display:block}
 #rider-levels article.locked .level-view{filter:grayscale(.85) brightness(.55)}
 #rider-levels .level-medal{position:absolute;right:12px;top:12px;width:46px;height:46px;border-radius:50%;box-sizing:border-box;border:2px solid var(--ink);box-shadow:0 3px 0 var(--ink),inset 0 0 0 4px #ffffff4d;background:var(--m);display:grid;place-items:center;color:#2a2210}#rider-levels .level-medal svg{width:24px;height:24px}
 #rider-levels .level-info{padding:14px 16px 12px;flex:1}#rider-levels h2{font:800 21px/1.15 var(--disp);margin:0 0 6px}#rider-levels p{margin:4px 0;font-size:14px;color:var(--muted)}
 #rider-levels button,#rider-level-actions button{font:800 16px "Baloo 2",system-ui,sans-serif;min-height:44px;padding:8px 18px;border:2px solid #0d0f13;border-radius:12px;background:#393e4a linear-gradient(#ffffff1c,#ffffff00 55%);box-shadow:0 3px 0 #0d0f13;color:#f6f3ee;cursor:pointer}
 #rider-levels button:active,#rider-level-actions button:active{transform:translateY(2px);box-shadow:0 1px 0 #0d0f13}#rider-levels button:focus-visible{outline:3px solid var(--accent);outline-offset:2px}
 #rider-levels article button{margin:0 16px 18px;background-color:var(--go);color:var(--ink)}#rider-levels button:disabled,#rider-level-actions button:disabled{background:#2a2e37;color:#8b909d;cursor:default}
 body.rider-levels-open #rider-freecam-button{display:none!important}
 #rider-level-actions{position:fixed;right:12px;bottom:60px;z-index:450;display:flex;gap:8px}
 #rider-level-actions.touch-driving{bottom:calc(clamp(64px,18vh,100px) + max(8px,env(safe-area-inset-bottom)) + 12px)}
 #rider-levels .level-fps{max-width:1040px;margin:26px auto 8px;display:flex;flex-wrap:wrap;align-items:center;gap:12px 20px}
 #rider-levels .level-fps h2{width:100%;margin:0}#rider-levels .level-fps p{width:100%;margin:0}
 #rider-levels .fps-grid{display:grid;grid-template-columns:repeat(3,44px);gap:6px}#rider-levels .fps-grid button{min-width:44px;padding:0}
 #rider-levels .level-fps button[aria-pressed=true]{background-color:var(--accent);color:var(--ink)}
 @media(max-width:650px){#rider-levels .level-grid{grid-template-columns:1fr}#rider-levels{padding-top:12px}#rider-levels h1{font-size:24px}#rider-levels .level-view{height:110px}#rider-level-actions{bottom:150px;right:8px}#rider-level-actions button{font-size:14px;padding:6px 12px}}
 @media(max-height:500px) and (min-width:651px){#rider-levels{padding-top:10px}#rider-levels h1{font-size:24px}#rider-levels .level-status{margin-bottom:10px}#rider-levels .level-view{height:88px}#rider-levels .level-info{padding:8px 14px}#rider-levels article button{margin-bottom:12px}}
 `;document.head.append(style);
 const root=document.createElement('section');root.id='rider-levels';root.hidden=true;root.setAttribute('role','dialog');root.setAttribute('aria-modal','true');root.setAttribute('aria-label','Choose a level');
 const heading=document.createElement('div');heading.className='level-heading';const title=document.createElement('h1');title.textContent='Choose a level';heading.append(title);
 const close=document.createElement('button');close.textContent='Back';close.onclick=()=>request('close');heading.append(close);root.append(heading);
 const status=document.createElement('p');status.className='level-status';root.append(status);const grid=document.createElement('div');grid.className='level-grid';root.append(grid);
 // #444: FPS counter ON/OFF, nine positions and a reset. The loader stores them with the cap (player settings);
 // dragging the counter on screen stores the same normalised position.
 const fps=document.createElement('section');fps.className='level-fps';fps.setAttribute('aria-label','FPS counter');
 const fpsTitle=document.createElement('h2');fpsTitle.textContent='FPS counter';
 const fpsToggle=document.createElement('button');fpsToggle.type='button';fpsToggle.dataset.fps='toggle';
 fpsToggle.onclick=()=>request('fps_counter',fpsToggle.getAttribute('aria-pressed')==='true'?'off':'on');
 const fpsGrid=document.createElement('div');fpsGrid.className='fps-grid';fpsGrid.setAttribute('role','group');fpsGrid.setAttribute('aria-label','Counter position');
 const PRESETS=[['top_left','Top left','\u2196'],['top','Top','\u2191'],['top_right','Top right','\u2197'],['left','Left','\u2190'],['center','Centre','\u2022'],
  ['right','Right','\u2192'],['bottom_left','Bottom left','\u2199'],['bottom','Bottom','\u2193'],['bottom_right','Bottom right','\u2198']];
 const fpsPresets=PRESETS.map(([id,label,mark])=>{const b=document.createElement('button');b.type='button';b.dataset.fpsPreset=id;b.textContent=mark;
  b.setAttribute('aria-label',label);b.title=label;b.onclick=()=>request('fps_counter',id);fpsGrid.append(b);return b;});
 const fpsReset=document.createElement('button');fpsReset.type='button';fpsReset.textContent='Reset position';fpsReset.onclick=()=>request('fps_counter','reset');
 const fpsNote=document.createElement('p');fpsNote.textContent='Or drag the counter on screen. A short tap on it still switches the frame-rate cap.';
 fps.append(fpsTitle,fpsToggle,fpsGrid,fpsReset,fpsNote);root.append(fps);
 const showFps=s=>{fpsToggle.textContent='Counter '+(s.visible?'ON':'OFF');fpsToggle.setAttribute('aria-pressed',String(!!s.visible));
  for(const b of fpsPresets)b.setAttribute('aria-pressed',String(b.dataset.fpsPreset===s.preset));};
 showFps({visible:true,preset:'top_left'});
 const actions=document.createElement('div');actions.id='rider-level-actions';const open=document.createElement('button');open.textContent='Levels';open.onclick=()=>request('open');const next=document.createElement('button');next.textContent='Next Level';next.hidden=true;next.onclick=()=>request('next');actions.append(open,next);(document.getElementById('app-container')||document.body).append(root);document.body.append(actions);
 // Ground and edge of the road per world, as its material draws them.
 const GROUND={meadow:['#5b3f2b','#6fbf3a'],quarry:['#8a6a45','#e0c48c'],volcano:['#33262b','#ff7a3c'],city:['#4a4e59','#aeb6c4']};
 let signature='',wasOpen=false;
 const api=window.riderLevelMenu={setFps(s){if(s&&typeof s==='object')showFps(s);},render(view){
  actions.classList.toggle('touch-driving',!!window.riderMobile?.enabled);
  document.body.classList.toggle('rider-levels-open',!!view.open);
  root.hidden=!view.open;actions.hidden=view.open||view.loading||!!window.riderEditing;
  next.hidden=!view.next_enabled;status.textContent=view.status==='saved'?'Finish a level to unlock the next. Medals and Wonder Gems are optional.':view.status;
  const key=JSON.stringify([view.courses,view.loading,!!window.riderWorlds]);
  if(key!==signature){signature=key;grid.replaceChildren();
   for(const [i,c] of view.courses.entries()){
    const card=document.createElement('article');card.className=c.unlocked?'':'locked';card.dataset.course=c.id;
    // The world behind the course and its road in front (#742); riderWorlds arrives with the first opening.
    const scene=document.createElement('div');scene.className='level-view';const picture=window.riderWorlds?.[c.world];if(picture)scene.style.backgroundImage=`url(${picture})`;
    const ns='http://www.w3.org/2000/svg',svg=document.createElementNS(ns,'svg');svg.setAttribute('class','level-road');svg.setAttribute('viewBox','0 0 300 100');svg.setAttribute('preserveAspectRatio','none');svg.setAttribute('aria-label',c.name+' terrain preview');svg.setAttribute('role','img');
    const xs=c.preview.map(p=>p[0]),ys=c.preview.map(p=>p[1]),xmin=Math.min(...xs),xrange=Math.max(...xs)-xmin||1,ymin=Math.min(...ys),yrange=Math.max(4,Math.max(...ys)-ymin);
    const points=c.preview.slice().sort((a,b)=>a[0]-b[0]).map(p=>[300*(p[0]-xmin)/xrange,88-34*(p[1]-ymin)/yrange]),[ground,edge]=GROUND[c.world]||GROUND.meadow;
    const terrain=document.createElementNS(ns,'polygon');terrain.setAttribute('points',[[-5,110],[-5,points[0]?.[1]??88],...points,[305,points.at(-1)?.[1]??88],[305,110]].map(p=>p.join(',')).join(' '));terrain.setAttribute('fill',ground);terrain.setAttribute('stroke',edge);terrain.setAttribute('stroke-width','4');terrain.setAttribute('vector-effect','non-scaling-stroke');svg.append(terrain);scene.append(svg);
    if(c.medal>0){const m=document.createElement('div');m.className='level-medal';m.style.setProperty('--m',['','#d98a4b','#d5dde6','#ffd23f'][c.medal]);m.innerHTML=window.riderUI?.icon('star')||'';scene.append(m);}
    card.append(scene);
    const info=document.createElement('div');info.className='level-info';const name=document.createElement('h2');name.textContent=`${c.number||i+1}. ${c.name}`;info.append(name);
    for(const text of [c.completed?'Completed':c.unlocked?'Ready to drive':`Locked — finish ${c.requires||view.courses[i-1]?.name||'the previous level'}`,`Best ${c.best>0?c.best.toFixed(2)+' s':'--'} · Medal ${['None','Bronze','Silver','Gold'][c.medal]}`,`Wonder Gems ${c.gems}/${c.total_gems}`,c.record_status==='saved'?'':c.record_status]){if(text){const p=document.createElement('p');p.textContent=text;info.append(p);}}
    card.append(info);const play=document.createElement('button');play.textContent=c.unlocked?'Play '+c.name:'Locked';play.disabled=!c.unlocked||view.loading;play.onclick=()=>request('play',c.id);card.append(play);grid.append(card);
   }
  }
  if(view.open&&!wasOpen){window.riderMobile?.clear();close.focus();}
  if(!view.open&&wasOpen)document.querySelector('canvas')?.focus();wasOpen=view.open;
 }};
 root.addEventListener('keydown',e=>{if(e.key==='Escape'){request('close');e.preventDefault();}if(e.key==='Tab'){const buttons=[...root.querySelectorAll('button:not(:disabled)')],first=buttons[0],last=buttons.at(-1);if(e.shiftKey&&document.activeElement===first){last.focus();e.preventDefault();}else if(!e.shiftKey&&document.activeElement===last){first.focus();e.preventDefault();}}});
})();
