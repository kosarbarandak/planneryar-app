document.querySelectorAll(".khane-noghte").forEach(n => {
  n.style.background = n.dataset.rang;
});

requestAnimationFrame(() => {
  document.querySelectorAll(".khane-por").forEach(n => {
    n.style.width = n.dataset.darsad + "%";
  });
});

document.querySelectorAll(".mah-select").forEach(s => {
  s.addEventListener("change", () => s.form.submit());
});

document.getElementById("dokme-tam").addEventListener("click", async () => {
  const shakhe = document.documentElement;
  const jadid = shakhe.dataset.tam === "dark" ? "light" : "dark";
  shakhe.dataset.tam = jadid;
  await fetch("/api/tam", {
    method: "POST",
    headers: { "Content-Type": "application/json" },
    body: JSON.stringify({ tam: jadid }),
  });
});

// --- پنجره جزئیات هر روز (کارها + ساعت تایمر) ---
(function(){
  // ساخت المان مودال یک‌بار
  const overlay = document.createElement('div');
  overlay.id = 'mah-modal-overlay';
  overlay.style.cssText = 'position:fixed;inset:0;background:rgba(0,0,0,.55);display:none;align-items:center;justify-content:center;z-index:1000;padding:16px';
  overlay.innerHTML = `
    <div id="mah-modal" style="background:var(--sath,#1c2530);color:var(--matn,#e6edf5);border:1px solid var(--khat-2,#3a4a5c);border-radius:14px;max-width:520px;width:100%;max-height:85vh;overflow:auto;padding:18px;position:relative">
      <button id="mah-modal-close" style="position:absolute;left:12px;top:12px;background:none;border:none;color:inherit;font-size:22px;cursor:pointer" aria-label="بستن">×</button>
      <h3 id="mah-modal-title" style="margin:0 0 12px;font-size:16px"></h3>
      <div id="mah-modal-karha" style="display:grid;gap:8px;margin:12px 0"></div>
      <div id="mah-modal-tamarkoz" style="margin:12px 0;padding:10px;border:1px dashed var(--khat-2,#3a4a5c);border-radius:10px"></div>
      <div id="mah-modal-empty" style="display:none;color:var(--matn-3,#8a9bb0);font-size:13px">کاری برای این روز ثبت نشده</div>
    </div>
  `;
  document.body.appendChild(overlay);
  const titleEl = overlay.querySelector('#mah-modal-title');
  const karhaEl = overlay.querySelector('#mah-modal-karha');
  const tamEl = overlay.querySelector('#mah-modal-tamarkoz');
  const emptyEl = overlay.querySelector('#mah-modal-empty');
  function close(){ overlay.style.display='none'; document.body.style.overflow=''; }
  overlay.addEventListener('click', e=>{ if(e.target===overlay) close(); });
  overlay.querySelector('#mah-modal-close').addEventListener('click', close);
  document.addEventListener('keydown', e=>{ if(e.key==='Escape' && overlay.style.display!=='none') close(); });

  function fa(n){ return String(n).replace(/\d/g, d=>"۰۱۲۳۴۵۶۷۸۹"[d]); }

  document.querySelectorAll('.khane-mah:not(.khane-mah--khali)').forEach(cell=>{
    cell.style.cursor='pointer';
    cell.addEventListener('click', ()=>{
      const tarikh = cell.dataset.tarikh || cell.querySelector('.khane-rooz')?.textContent.trim() || '';
      // عنوان
      titleEl.textContent = 'جزئیات ' + (cell.dataset.tarikhFa || tarikh);
      // کارها: از data-karha اگر mah.html جدید داد، وگرنه از DOM بخوان
      let karha = [];
      try {
        if(cell.dataset.karha) karha = JSON.parse(cell.dataset.karha);
      } catch(e){}
      if(!karha.length){
        cell.querySelectorAll('.khane-kar').forEach(el=>{
          karha.push({onvan: el.textContent.trim(), shode: el.classList.contains('khane-kar--shode')});
        });
        const bishtar = cell.querySelector('.khane-bishtar');
        if(bishtar) karha.push({onvan: bishtar.textContent.trim(), shode:false, extra:true});
      }
      karhaEl.innerHTML = '';
      if(karha.length){
        emptyEl.style.display='none';
        karha.forEach(k=>{
          const row=document.createElement('div');
          row.style.cssText='display:flex;justify-content:space-between;align-items:center;padding:8px 10px;border:1px solid var(--khat-2,#2b394a);border-radius:9px;background:var(--sath-2,#1e2a38)';
          const t=document.createElement('span'); t.textContent=k.onvan; if(k.shode) t.style.textDecoration='line-through';
          const s=document.createElement('span'); s.textContent=k.shode?'✓ انجام':'○';
          s.style.color=k.shode?'#6ee7a3':'#8a9bb0';
          row.appendChild(t); row.appendChild(s);
          karhaEl.appendChild(row);
        });
      } else {
        emptyEl.style.display='block';
      }
      // تایمر: از data-tamarkoz
      let jam=0, per=[];
      try{
        jam = parseInt(cell.dataset.tamarkozJam||'0',10);
        if(cell.dataset.tamarkozPer) per = JSON.parse(cell.dataset.tamarkozPer);
      }catch(e){}
      if(!jam && !per.length){
        // اگر data نبود، از وجود کلاس‌ها حدس بزن
        tamEl.innerHTML = '<div style="font-size:13px;color:var(--matn-3)">تایمری برای این روز ثبت نشده</div>';
      } else {
        let html = `<div style="font-weight:700;margin-bottom:6px">⏱ جمع تمرکز: ${fa(jam)} دقیقه</div>`;
        if(per.length){
          html += '<div style="display:grid;gap:6px">';
          per.forEach(p=>{
            html += `<div style="display:flex;justify-content:space-between;font-size:13px"><span>${p.barchasb}</span><span class="adad">${fa(p.daghighe)} دقیقه</span></div>`;
          });
          html += '</div>';
        }
        tamEl.innerHTML = html;
      }
      overlay.style.display='flex';
      document.body.style.overflow='hidden';
    });
  });
})();
