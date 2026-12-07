/* Shared six clock renderers; display only, no session state or storage writes. */
(function(){
 'use strict';
 function ticks(){let s='';for(let i=0;i<60;i++){const a=i*Math.PI/30,r=i%5===0?98:107,x=210+Math.sin(a)*r,y=150-Math.cos(a)*r,X=210+Math.sin(a)*116,Y=150-Math.cos(a)*116;s+='<line class="'+(i%5===0?'major':'tick')+'" x1="'+x+'" y1="'+y+'" x2="'+X+'" y2="'+Y+'"/>';}return s;}
 const scenes={
  1:'<defs><linearGradient id="timerGradUni" x1="0%" y1="0%" x2="100%" y2="0%"><stop offset="0%" stop-color="#c4b5fd"/><stop offset="38%" stop-color="#a0aeff"/><stop offset="68%" stop-color="#7cc4ff"/><stop offset="100%" stop-color="#e9d5ff"/></linearGradient><linearGradient id="timerGradUniV" x1="0%" y1="0%" x2="0%" y2="100%"><stop offset="0%" stop-color="#c4b5fd"/><stop offset="100%" stop-color="#7cc4ff"/></linearGradient></defs><circle class="bezel" cx="210" cy="150" r="130"/><circle class="face" cx="210" cy="150" r="122"/>'+ticks()+'<line class="hand hour" x1="210" y1="150" x2="210" y2="93"/><line class="hand minute" x1="210" y1="150" x2="210" y2="62"/><line class="second" x1="210" y1="166" x2="210" y2="46"/><circle class="accent-fill" cx="210" cy="150" r="5"/>',
  2:'<defs><linearGradient id="timerGradUni" x1="0%" y1="0%" x2="100%" y2="0%"><stop offset="0%" stop-color="#c4b5fd"/><stop offset="38%" stop-color="#a0aeff"/><stop offset="68%" stop-color="#7cc4ff"/><stop offset="100%" stop-color="#e9d5ff"/></linearGradient><linearGradient id="timerGradUniV" x1="0%" y1="0%" x2="0%" y2="100%"><stop offset="0%" stop-color="#c4b5fd"/><stop offset="100%" stop-color="#7cc4ff"/></linearGradient></defs><rect class="bezel" x="33" y="60" width="166" height="180" rx="14"/><rect class="bezel" x="221" y="60" width="166" height="180" rx="14"/><rect class="face" x="39" y="66" width="154" height="82" rx="9"/><rect class="face" x="227" y="66" width="154" height="82" rx="9"/><path class="tick" d="M39 150h154M227 150h154"/><path class="major" d="M34 140v20M198 140v20M222 140v20M386 140v20"/>',
  3:'<defs><linearGradient id="timerGradUni" x1="0%" y1="0%" x2="100%" y2="0%"><stop offset="0%" stop-color="#c4b5fd"/><stop offset="38%" stop-color="#a0aeff"/><stop offset="68%" stop-color="#7cc4ff"/><stop offset="100%" stop-color="#e9d5ff"/></linearGradient><linearGradient id="timerGradUniV" x1="0%" y1="0%" x2="0%" y2="100%"><stop offset="0%" stop-color="#c4b5fd"/><stop offset="100%" stop-color="#7cc4ff"/></linearGradient></defs><circle class="bezel" cx="210" cy="150" r="126"/><path class="accent-fill sector"/><circle class="inset" cx="210" cy="150" r="88"/>',
  4:'<defs><linearGradient id="timerGradUni" x1="0%" y1="0%" x2="100%" y2="0%"><stop offset="0%" stop-color="#c4b5fd"/><stop offset="38%" stop-color="#a0aeff"/><stop offset="68%" stop-color="#7cc4ff"/><stop offset="100%" stop-color="#e9d5ff"/></linearGradient><linearGradient id="timerGradUniV" x1="0%" y1="0%" x2="0%" y2="100%"><stop offset="0%" stop-color="#c4b5fd"/><stop offset="100%" stop-color="#7cc4ff"/></linearGradient></defs><rect class="bezel" x="12" y="48" width="396" height="204" rx="22"/><rect class="inset" x="20" y="56" width="380" height="188" rx="17"/><text x="42" y="89">FOCUS / TIMER</text><circle class="accent-fill" cx="373" cy="85" r="4"/><path class="track" d="M42 219h336"/><path class="accent bar" stroke-width="6" d="M42 219h240"/>',
  5:'<defs><linearGradient id="timerGradUni" x1="0%" y1="0%" x2="100%" y2="0%"><stop offset="0%" stop-color="#c4b5fd"/><stop offset="38%" stop-color="#a0aeff"/><stop offset="68%" stop-color="#7cc4ff"/><stop offset="100%" stop-color="#e9d5ff"/></linearGradient><linearGradient id="timerGradUniV" x1="0%" y1="0%" x2="0%" y2="100%"><stop offset="0%" stop-color="#c4b5fd"/><stop offset="100%" stop-color="#7cc4ff"/></linearGradient></defs><circle class="track" cx="210" cy="150" r="124"/><circle class="accent progress" cx="210" cy="150" r="124" pathLength="100" stroke-width="8" stroke-linecap="round" transform="rotate(-90 210 150)"/><circle class="accent-fill orbit" r="7" cx="210" cy="26"/>',
  6:'<defs><linearGradient id="timerGradUni" x1="0%" y1="0%" x2="100%" y2="0%"><stop offset="0%" stop-color="#c4b5fd"/><stop offset="38%" stop-color="#a0aeff"/><stop offset="68%" stop-color="#7cc4ff"/><stop offset="100%" stop-color="#e9d5ff"/></linearGradient><linearGradient id="timerGradUniV" x1="0%" y1="0%" x2="0%" y2="100%"><stop offset="0%" stop-color="#c4b5fd"/><stop offset="100%" stop-color="#7cc4ff"/></linearGradient></defs><rect class="bezel" x="28" y="55" width="364" height="184" rx="23"/><rect class="inset" x="40" y="67" width="340" height="159" rx="15"/><text x="210" y="199" text-anchor="middle">FOCUS TIMER</text><path class="major" d="M90 247h240"/><circle class="accent-fill" cx="194" cy="261" r="3"/><circle class="accent-fill" cx="210" cy="261" r="3"/><circle class="accent-fill" cx="226" cy="261" r="3"/>'
 };
 function create(host,kind,reduce,clock){
  const type=Number(kind);if(!host||!scenes[type])return null;
  const scene=document.createElement('div');scene.className='timer-scene';scene.dataset.look=String(type);scene.dataset.reduce=String(Boolean(reduce));
  const svg=document.createElementNS('http://www.w3.org/2000/svg','svg');svg.setAttribute('viewBox','0 0 420 300');svg.setAttribute('aria-hidden','true');svg.innerHTML=scenes[type];scene.appendChild(svg);
  clock=clock||document.createElement('span');clock.classList.add('timer-digits');clock.textContent=clock.textContent||'25:00';scene.appendChild(clock);host.replaceChildren(scene);
  const flapParts=[];
  if(type===2){
   ['minutes','separator','seconds'].forEach(function(part){
    const span=document.createElement('span');span.className='timer-flap-part timer-flap-'+part;span.setAttribute('aria-hidden','true');scene.appendChild(span);flapParts.push(span);
   });
  }
  let lastMinute=null;
  function update(seconds,ratio,running){
   const r=Math.max(0,Math.min(1,Number(ratio)||0)),sec=Math.max(0,Number(seconds)||0);
   if(type===2){flapParts[0].textContent=String(Math.floor(sec/60)).padStart(2,'0');flapParts[1].textContent=':';flapParts[2].textContent=String(Math.floor(sec%60)).padStart(2,'0');}
   const hour=svg.querySelector('.hour'),minute=svg.querySelector('.minute'),second=svg.querySelector('.second');
   if(hour)hour.setAttribute('transform','rotate('+((sec/3600)%12*30)+' 210 150)');
   if(minute)minute.setAttribute('transform','rotate('+((sec/60)%60*6)+' 210 150)');
   if(second)second.setAttribute('transform','rotate('+(reduce?0:sec%60*6)+' 210 150)');
   const sector=svg.querySelector('.sector');if(sector){const angle=Math.min(r,0.999999)*Math.PI*2,x=210+126*Math.sin(angle),y=150-126*Math.cos(angle);sector.setAttribute('d',r<=0?'M210 150':'M210 150 L210 24 A126 126 0 '+(r>.5?1:0)+' 1 '+x+' '+y+' Z');}
   const progress=svg.querySelector('.progress');if(progress)progress.setAttribute('stroke-dasharray',(r*100)+' '+(100-r*100));
   const orbit=svg.querySelector('.orbit');if(orbit){const angle=(reduce?0:sec%60)/60*Math.PI*2;orbit.setAttribute('cx',210+124*Math.sin(angle));orbit.setAttribute('cy',150-124*Math.cos(angle));}
   const bar=svg.querySelector('.bar');if(bar)bar.setAttribute('d','M42 219h'+(336*r));
   const m=Math.floor(sec/60);if(type===2&&running&&!reduce&&lastMinute!==null&&lastMinute!==m){scene.classList.remove('timer-flip-change');void scene.offsetWidth;scene.classList.add('timer-flip-change');}lastMinute=m;
  }
  update(1500,.7,false);return {update:update,scene:scene};
 }
 window.TimerAppearance={create:create};
 document.querySelectorAll('[data-look-preview]').forEach(function(host){create(host,host.dataset.lookPreview,true);});
})();
