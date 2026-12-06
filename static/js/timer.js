/* One tab, one owner-scoped session. Absolute elapsed time survives navigation. */
(function(){
 'use strict';
 const root=document.getElementById('timer-panel');if(!root)return;
 const storageKey='planner-timer-v1:'+root.dataset.owner;
 const mode=document.getElementById('timer-mode'),minutes=document.getElementById('tamarkoz-daghighe');
 const target=document.getElementById('tamarkoz-baraye'),free=document.getElementById('timer-free-title');
 const start=document.getElementById('tamarkoz-shoroo'),pause=document.getElementById('tamarkoz-maks');
 const finish=document.getElementById('tamarkoz-payan'),discard=document.getElementById('timer-discard');
 const clock=document.getElementById('tamarkoz-saat'),phase=document.getElementById('tamarkoz-faz');
 const reduceMotion=root.dataset.timerReduce==='1'||Boolean(window.matchMedia&&window.matchMedia('(prefers-reduced-motion: reduce)').matches);
 const visual=window.TimerAppearance?window.TimerAppearance.create(document.getElementById('timer-clock-host'),Number(root.dataset.timerLook)||1,reduceMotion,clock):null;
 if(visual)root.classList.add('timer-visual-ready');
 const cap=180*60000;let state=null,busy=false,audio=null,storageOK=true;
 function fa(value){return String(value).replace(/\d/g,function(d){return '۰۱۲۳۴۵۶۷۸۹'[d];});}
 function en(value){return String(value).trim().replace(/[۰-۹]/g,function(c){return String('۰۱۲۳۴۵۶۷۸۹'.indexOf(c));}).replace(/[٠-٩]/g,function(c){return String('٠١٢٣٤٥٦٧٨٩'.indexOf(c));});}
 function persist(){try{if(state)sessionStorage.setItem(storageKey,JSON.stringify(state));else sessionStorage.removeItem(storageKey);}catch(e){storageOK=false;}}
 function elapsed(){if(!state)return 0;const max=state.mode==='makous'?state.limit:cap;return Math.min(max,Math.max(0,state.elapsed+(state.running?Math.max(0,Date.now()-state.since):0)));}
 function closed(){return document.body.classList.contains('rooz--ghofl');}
 function announce(text){phase.textContent=text;}
 function render(){
  const idle=en(minutes.value);const preview=mode.value==='makous'&&/^\d+$/.test(idle)&&Number(idle)>=1&&Number(idle)<=180?Number(idle)*60000:0;
  const value=state?(state.mode==='makous'?Math.max(0,state.limit-elapsed()):elapsed()):preview;
  const sec=state&&state.mode==='makous'?Math.ceil(value/1000):Math.floor(value/1000);
  if(visual)visual.update(sec,state?(state.mode==='makous'?value/state.limit:(elapsed()%60000)/60000):1,Boolean(state&&state.running));
  clock.textContent=String(Math.floor(sec/60)).padStart(2,'0')+':'+String(sec%60).padStart(2,'0');
  const subject=document.getElementById('timer-target-status');
  if(subject){
   const name=state?(state.label||((state.kind==='kar'||state.kind==='adat')?state.targetText:'')||'ثبت مستقل'):(target.value==='azad'?(free.value.trim()||'عنوان دلخواه را وارد کن'):target.value?(target.selectedOptions[0]||{}).textContent:'ثبت مستقل');
   const subjectText=(state?(state.pending?'در انتظار ثبت برای: ':state.running?'در حال اندازه گیری برای: ':'نوبت مکث شده برای: '):'ثبت زمان برای: ')+name;
   if(subject.textContent!==subjectText)subject.textContent=subjectText;
  }
  const locked=Boolean(state&&state.running&&state.mode==='makous');document.body.classList.toggle('tamarkoz-ghofl',locked);
  mode.disabled=target.disabled=free.disabled=minutes.disabled=Boolean(state)||busy;
  root.querySelectorAll('[data-timer-mode]').forEach(function(button){button.disabled=mode.disabled;button.setAttribute('aria-pressed',String(button.dataset.timerMode===mode.value));});
  document.querySelectorAll('.tamarkoz-pish').forEach(function(b){b.disabled=Boolean(state)||busy;});
  minutes.closest('[data-timer-minutes]').hidden=(state?state.mode:mode.value)==='kornometr';
  free.closest('label').hidden=target.value!=='azad';
  start.disabled=busy||closed()||Boolean(state&&(state.running||state.pending));
  start.textContent=state?'ادامه':'شروع';pause.disabled=busy||!state||!state.running;
  finish.disabled=busy||!state;discard.disabled=busy||!state;
  finish.textContent=busy?'در حال ثبت...':state&&state.pending?'تلاش دوباره برای ثبت':'پایان و ثبت';
 }
 function freeze(){if(state&&state.running){state.elapsed=elapsed();state.running=false;state.since=0;persist();}render();}
 function beep(){
  try{if(!audio)return;for(let i=0;i<3;i++){const o=audio.createOscillator(),g=audio.createGain();o.frequency.value=820;g.gain.setValueAtTime(.2,audio.currentTime+i*.45);g.gain.exponentialRampToValueAtTime(.001,audio.currentTime+i*.45+.3);o.connect(g).connect(audio.destination);o.start(audio.currentTime+i*.45);o.stop(audio.currentTime+i*.45+.32);}}catch(e){}
 }
 function payload(){return {csrf:root.dataset.csrf,darkhast:state.key,halat:state.mode,daghighe:Math.floor(state.elapsed/60000),tarikh:state.date,hadaf_noe:state.kind,hadaf_id:state.ref,barchasb:state.label};}
 async function save(){
  if(!state||busy)return;freeze();
  if(state.elapsed<60000){announce('مدت کمتر از یک دقیقه است؛ ثبت نمی شود. می توانی ادامه بدهی یا نوبت را کنار بگذاری.');render();return;}
  state.pending=true;persist();busy=true;render();announce('در حال ارسال مدت؛ تا تایید سرور ثبت شده محسوب نمی شود.');
  try{
   const response=await fetch('/api/tamarkoz/sabt',{method:'POST',headers:{'Content-Type':'application/json'},body:JSON.stringify(payload())});
   const result=await response.json();if(!response.ok||!result.ok)throw new Error(result.khata||'پاسخ معتبر دریافت نشد؛ دوباره تلاش کن.');
   const n=result.daghighe;state=null;persist();document.getElementById('tamarkoz-jam').textContent=fa(result.jam);
   announce('ثبت شد: '+fa(n)+' دقیقه؛ تاریخ شروع نوبت '+fa(result.tarikh)+'.');
  }catch(error){announce('ثبت تایید نشد: '+(error.message||'ارتباط برقرار نشد')+' نوبت محفوظ است؛ دوباره برای ثبت تلاش کن.');}
  finally{busy=false;render();}
 }
 function makeKey(){const data=new Uint8Array(16);if(!window.crypto||!crypto.getRandomValues)throw new Error('مرورگر از شناسه امن پشتیبانی نمی کند.');crypto.getRandomValues(data);return Array.from(data,function(n){return n.toString(16).padStart(2,'0');}).join('');}
 start.addEventListener('click',function(){
  if(busy||closed())return;
  if(!state){
   let n=0;if(mode.value==='makous'){const text=en(minutes.value);if(!/^\d+$/.test(text)||Number(text)<1||Number(text)>180){announce('دقیقه را به صورت عدد صحیح بین ۱ تا ۱۸۰ وارد کن.');return;}n=Number(text);}
   let kind=target.value,ref=null,label='';
   if(kind.indexOf(':')!==-1){const parts=kind.split(':');kind=parts[0];ref=Number(parts[1]);}
   if(kind==='azad'){label=free.value.trim();if(!label){announce('عنوان دلخواه را وارد کن.');return;}}
   try{state={version:1,key:makeKey(),mode:mode.value,limit:n*60000,elapsed:0,since:0,running:false,pending:false,date:root.dataset.date,kind:kind,ref:ref,label:label,targetText:target.selectedOptions[0].textContent};}catch(e){announce(e.message);return;}
  }
  if(state.pending||state.running)return;
  state.running=true;state.since=Date.now();persist();
  try{if(!audio)audio=new (window.AudioContext||window.webkitAudioContext)();audio.resume().catch(function(){});}catch(e){}
  announce((state.mode==='makous'?'شمارش معکوس':'کرنومتر')+' در حال اجرا'+(state.label?' برای '+state.label:state.targetText?' · '+state.targetText:'')+(storageOK?'':'؛ ذخیره مرورگر در دسترس نیست، از صفحه خارج نشو.'));render();
 });
 pause.addEventListener('click',function(){freeze();announce('مکث شد؛ زمان مکث حساب نمی شود.');});
 finish.addEventListener('click',save);
 discard.addEventListener('click',function(){if(state&&!busy&&confirm('این نوبت بدون ثبت کنار گذاشته شود؟')){state=null;persist();render();announce('نوبت کنار گذاشته شد؛ چیزی ثبت نشد.');}});
 mode.addEventListener('change',render);target.addEventListener('change',render);free.addEventListener('input',render);minutes.addEventListener('input',render);
 root.querySelectorAll('[data-timer-mode]').forEach(function(button){button.addEventListener('click',function(e){e.stopPropagation(); if(!state&&!busy){mode.value=button.dataset.timerMode;render();}});});
 document.querySelectorAll('.tamarkoz-pish').forEach(function(button){button.addEventListener('click',function(){if(!state){minutes.value=button.dataset.d;render();}});});
 function guard(event){if(state&&state.running&&state.mode==='makous'&&!root.contains(event.target)){event.preventDefault();event.stopImmediatePropagation();announce('برای رفتن به بخش دیگر، اول مکث یا پایان و ثبت را بزن.');}}
 document.addEventListener('click',guard,true);
 document.addEventListener('keydown',function(event){if(event.key==='Enter'||event.key===' ')guard(event);},true);
 document.addEventListener('visibilitychange',function(){if(document.hidden&&state&&state.running&&state.mode==='makous'){freeze();announce('با خروج از صفحه، شمارش معکوس مکث شد.');}});
 window.addEventListener('pagehide',function(){if(state&&state.mode==='makous')freeze();else persist();});
 window.addEventListener('beforeunload',function(event){if(state&&state.running&&state.mode==='makous'){event.preventDefault();event.returnValue='';}});
 new MutationObserver(function(){if(closed()&&state&&state.running){freeze();announce('روز بسته شده؛ نوبت مکث شد. برای ادامه یا ثبت، روز را باز کن.');}}).observe(document.body,{attributes:true,attributeFilter:['class']});
 try{
  const saved=JSON.parse(sessionStorage.getItem(storageKey)||'null');
  if(saved){
   const valid=saved.version===1&&/^[a-f0-9]{32}$/.test(saved.key)&&['makous','kornometr'].includes(saved.mode)&&Number.isFinite(saved.elapsed)&&saved.elapsed>=0&&saved.elapsed<=cap&&Number.isFinite(saved.since)&&saved.since>=0&&Number.isFinite(saved.limit)&&saved.limit>=0&&saved.limit<=cap&&typeof saved.date==='string'&&['','kar','adat','azad'].includes(saved.kind);
   if(!valid)throw new Error('invalid state');state=saved;
   // همیشه مکث کن تا با کلیک کرنومتر خودکار شروع نشود — فقط با «شروع»
   freeze();
   mode.value=state.mode;minutes.value=String(state.limit/60000);
   const choice=state.kind==='kar'||state.kind==='adat'?state.kind+':'+state.ref:state.kind;
   if(!Array.from(target.options).some(function(o){return o.value===choice;})){const option=document.createElement('option');option.value=choice;option.textContent=state.targetText||'انتخاب نوبت قبلی';target.appendChild(option);}
   target.value=choice;free.value=state.label||'';
   announce(state.pending?'مدت نوبت محفوظ است، اما ثبت آن تایید نشده؛ برای ثبت دوباره تلاش کن.':state.running?'کرنومتر از نوبت قبلی همچنان ادامه دارد.':'نوبت قبلی بازیابی و مکث شده است؛ می توانی ادامه بدهی یا ثبت کنی.');
  }
 }catch(e){state=null;try{sessionStorage.removeItem(storageKey);}catch(ignore){}announce('وضعیت قبلی قابل بازیابی نبود؛ رکورد تازه ای ثبت نشده است.');}
 render();
 setInterval(function(){if(state&&state.running){render();if(elapsed()>=(state.mode==='makous'?state.limit:cap)){freeze();beep();save();}}},500);
})();
