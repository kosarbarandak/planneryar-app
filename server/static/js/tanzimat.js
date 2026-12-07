async function beferest(masir, badan) {
  const pasokh = await fetch(masir, {
    method: "POST",
    headers: { "Content-Type": "application/json" },
    body: JSON.stringify(badan || {}),
  });
  const j = await pasokh.json();
  if (!pasokh.ok || !j.ok) throw new Error(j.khata || "ذخیره انجام نشد؛ دوباره تلاش کن.");
  return j;
}

let zamanZabt;
function zabtShod() {
  const z = document.getElementById("zabt-tanzim");
  if (!z) return;
  clearTimeout(zamanZabt);
  z.classList.add("zabt--peyda");
  zamanZabt = setTimeout(() => z.classList.remove("zabt--peyda"), 1600);
}

function payamTanzim(matn) {
  const el = document.getElementById("period-tanzim-payam");
  if (el) el.textContent = matn;
  const globalStatus=document.getElementById("settings-status");if(globalStatus)globalStatus.textContent=matn;
}

function namayeshPeriod() {
  namayeshTabha();
  const check = document.querySelector('.tanzim-check[data-kelid="period"]');
  const bakhsh = document.getElementById("period-tanzimat");
  if (check && bakhsh) {
    bakhsh.hidden = !check.checked;
    check.setAttribute("aria-expanded", String(check.checked));
    check.setAttribute("aria-controls", "period-tanzimat");
  }
  const alan = document.querySelector('.tanzim-check[data-kelid="period_alan"]');
  const jozeiat = document.getElementById("period-alaan-jozeiat");
  if (alan && jozeiat) {
    jozeiat.hidden = !alan.checked;
    alan.setAttribute("aria-expanded", String(alan.checked));
    alan.setAttribute("aria-controls", "period-alaan-jozeiat");
  }
}

function khataTanzim(err) {
  const matn = err.message || "ارتباط برقرار نشد؛ تغییر ذخیره نشده است.";
  payamTanzim(matn);
  alert(matn);
}

document.querySelectorAll(".tanzim-check").forEach((check) => {
  let darHal = false;
  let entekhab = check.checked;
  check.addEventListener("change", async () => {
    if (darHal) {
      check.checked = entekhab;
      namayeshPeriod();
      return;
    }
    const ghabli = !check.checked;
    entekhab = check.checked;
    darHal = true;
    namayeshPeriod();
    payamTanzim("در حال ذخیره...");
    try {
      await beferest("/api/tanzimat", {
        kelid: check.dataset.kelid,
        meghdar: entekhab ? 1 : 0,
      });
      payamTanzim("ذخیره شد");
      zabtShod();
      // تب بالا بعد از رفرش میاد — مثل قبل
      const tabKeys = ["hadaf","mali","period","tamarkoz","barname","gharardad","darayi","payamak","monasebat","xp"];
      if (tabKeys.includes(check.dataset.kelid)) {
        payamTanzim("ذخیره شد — در حال بروزرسانی تب بالا...");
        setTimeout(() => location.reload(), 650);
      }
    } catch (err) {
      check.checked = ghabli;
      entekhab = ghabli;
      namayeshPeriod();
      khataTanzim(err);
    } finally {
      darHal = false;
    }
  });
});

function voroodiPeriod(id, kelid, tabdil) {
  const el = document.getElementById(id);
  if (!el) return;
  let ghabli = el.value;
  let darHal = false;
  el.addEventListener("change", async () => {
    if (darHal) {
      el.value = ghabli;
      return;
    }
    const jadid = el.value;
    const meghdar = tabdil(jadid);
    if (meghdar === null) {
      el.value = ghabli;
      khataTanzim(new Error("مقدار وارد شده معتبر نیست."));
      return;
    }
    darHal = true;
    const sabtGhabli = ghabli;
    ghabli = jadid;
    payamTanzim("در حال ذخیره...");
    try {
      await beferest("/api/tanzimat", { kelid, meghdar });
      payamTanzim("ذخیره شد");
      zabtShod();
    } catch (err) {
      ghabli = sabtGhabli;
      el.value = sabtGhabli;
      khataTanzim(err);
    } finally {
      darHal = false;
    }
  });
}

voroodiPeriod("period-saat", "period_saat", (value) => {
  if (!/^\d{2}:\d{2}$/.test(value)) return null;
  const [saat, daghighe] = value.split(":").map(Number);
  return saat < 24 && daghighe < 60 ? saat * 60 + daghighe : null;
});
voroodiPeriod("period-yadavari", "period_yadavari", (value) => {
  const adad = Number(value);
  return Number.isInteger(adad) && adad >= 1 && adad <= 7 ? adad : null;
});
namayeshPeriod();

document.querySelectorAll(".daste-hazf").forEach((dokme) => {
  let darHal = false;
  dokme.addEventListener("click", async () => {
    if (darHal) return;
    const radif = dokme.closest(".daste-radif");
    if (!radif || !confirm("این دسته حذف شود؟ کارهایش بی دسته می شوند ولی پاک نمی شوند.")) return;
    darHal = true;
    try {
      await beferest(`/api/daste/${radif.dataset.id}/hazf`);
      radif.remove();
      const khali = document.getElementById("daste-khali");
      if (khali) khali.hidden = document.querySelectorAll(".daste-radif").length > 0;
    } catch (err) {
      khataTanzim(err);
    } finally {
      darHal = false;
    }
  });
});

document.querySelectorAll(".kar-daste").forEach((n) => {
  n.style.color = n.dataset.rang;
  n.style.background = n.dataset.rang + "22";
});

const dokmeTam = document.getElementById("dokme-tam");
if (dokmeTam) {
  let darHal = false;
  dokmeTam.addEventListener("click", async () => {
    if (darHal) return;
    darHal = true;
    const shakhe = document.documentElement;
    const ghabli = shakhe.dataset.tam;
    const jadid = ghabli === "dark" ? "light" : "dark";
    shakhe.dataset.tam = jadid;
    try {
      await beferest("/api/tam", { tam: jadid });
    } catch (err) {
      shakhe.dataset.tam = ghabli;
      khataTanzim(err);
    } finally {
      darHal = false;
    }
  });
}


function namayeshTabha() {
 const nav=document.querySelector('.settings-tabs');if(!nav)return;
 nav.hidden=false;
 const enabled={general:true,monasebat:true,timer:Boolean(document.querySelector('.tanzim-check[data-kelid="tamarkoz"]')?.checked),period:Boolean(document.querySelector('.tanzim-check[data-kelid="period"]')?.checked)};
 document.querySelectorAll('[data-feature-hint]').forEach(function(el){el.hidden=!(el.dataset.featureHint==='tamarkoz'?enabled.timer:enabled.period);});
 function show(name,focus){
  if(!enabled[name])name='general';nav.dataset.active=name;
  nav.querySelectorAll('[data-settings-tab]').forEach(function(button){const active=button.dataset.settingsTab===name;button.hidden=!enabled[button.dataset.settingsTab];button.setAttribute('aria-selected',String(active));button.tabIndex=active?0:-1;if(active&&focus)button.focus();});
  document.querySelectorAll('[data-settings-panel]').forEach(function(panel){panel.hidden=panel.dataset.settingsPanel!==name;});
 }
 if(nav.dataset.ready!=='true'){
  nav.dataset.ready='true';
  nav.addEventListener('click',function(event){const button=event.target.closest('[data-settings-tab]');if(!button)return;nav.dataset.active=button.dataset.settingsTab;history.replaceState(null,'','#'+button.dataset.settingsTab);namayeshTabha();});
  document.querySelectorAll('[data-settings-go]').forEach(function(button){button.addEventListener('click',function(){nav.dataset.active=button.dataset.settingsGo;history.replaceState(null,'','#'+button.dataset.settingsGo);namayeshTabha();document.getElementById('settings-tab-'+nav.dataset.active).focus();});});
  nav.addEventListener('keydown',function(event){if(!['ArrowLeft','ArrowRight','Home','End'].includes(event.key))return;const buttons=Array.from(nav.querySelectorAll('[data-settings-tab]')).filter(function(b){return !b.hidden;});let i=buttons.indexOf(document.activeElement);if(event.key==='Home')i=0;else if(event.key==='End')i=buttons.length-1;else i=(i+(event.key==='ArrowLeft'?1:-1)+buttons.length)%buttons.length;event.preventDefault();buttons[i].click();buttons[i].focus();});
  window.addEventListener('hashchange',function(){nav.dataset.active=location.hash.slice(1);namayeshTabha();});
  nav.dataset.active=location.hash.slice(1)||'general';
 }
 show(nav.dataset.active||'general',false);
}

(function(){
 const radios=Array.from(document.querySelectorAll('input[name="timer_zaher"]'));if(!radios.length)return;
 let saved=radios.find(function(r){return r.checked;})?.value||'1',busy=false;
 const status=document.getElementById('timer-style-status');
 radios.forEach(function(radio){radio.addEventListener('change',async function(){
  if(!radio.checked||busy)return;const choice=radio.value;busy=true;radios.forEach(function(r){r.disabled=true;});status.textContent='در حال ذخیره ظاهر ساعت...';
  try{await beferest('/api/tanzimat',{kelid:'timer_zaher',meghdar:Number(choice)});saved=choice;status.textContent='ظاهر ساعت ذخیره شد.';zabtShod();}
  catch(error){radios.forEach(function(r){r.checked=r.value===saved;});status.textContent=error.message||'ذخیره نشد؛ دوباره تلاش کن.';}
  finally{busy=false;radios.forEach(function(r){r.disabled=false;});}
 });});
})();
namayeshTabha();
