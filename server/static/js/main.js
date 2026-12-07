const fa = n => String(n).replace(/\d/g, d => "۰۱۲۳۴۵۶۷۸۹"[d]);

async function beferest(masir, badan) {
  const pasokh = await fetch(masir, {
    method: "POST",
    headers: { "Content-Type": "application/json" },
    body: JSON.stringify(badan || {}),
  });
  return pasokh.json();
}


/* ---------- پیشرفت ---------- */

function beroozresani_pishraft(amar, halat) {
  document.getElementById("navar-por").style.width = amar.darsad + "%";
  document.getElementById("pishraft-adad").textContent =
    fa(amar.shode) + "/" + fa(amar.hame);

  const e = document.getElementById("pishraft-estiker");
  const m = document.getElementById("pishraft-matn");

  if (halat) {
    const jadid = "/static/img/" + halat.tasvir;
    if (!e.getAttribute("src").endsWith(halat.tasvir)) {
      e.src = jadid;
      e.classList.remove("tapesh");
      void e.offsetWidth;
      e.classList.add("tapesh");
    }
    m.textContent = halat.matn;
  }
}


/* ---------- کارها ---------- */

function shomordan() {
  const mohem = document.querySelectorAll("#karha-mohem .kar").length;
  const adi   = document.querySelectorAll("#karha-adi .kar").length;
  const saghf = 3;

  document.getElementById("shomar-mohem").textContent =
    fa(mohem) + " از " + fa(saghf);
  document.getElementById("shomar-adi").textContent = fa(adi);

  const porast = mohem >= saghf;
  document.querySelector('.afzoodan[data-mohem="1"]').hidden = porast;
  document.getElementById("por-mohem").hidden = !porast;
}

function sakhtan_kar(id, onvan, rang, daste_esm) {
  const li = document.createElement("li");
  li.className = "kar";
  li.dataset.id = id;
  li.innerHTML =
    '<button class="tik" aria-label="تیک"></button>' +
    '<span class="kar-onvan"></span>' +
    '<button class="kar-amal kar-farda" title="بنداز فردا">' +
      '<svg viewBox="0 0 24 24" class="ikon ikon--khat"><path d="M13 7l5 5-5 5"/><path d="M6 12h12"/></svg>' +
    "</button>" +
    '<button class="kar-amal kar-hazf" title="حذف">' +
      '<svg viewBox="0 0 24 24" class="ikon ikon--khat"><path d="M6 6l12 12M18 6L6 18"/></svg>' +
    "</button>";
  li.querySelector(".kar-onvan").textContent = onvan;
  if (rang) {
    const barchasb = document.createElement("span");
    barchasb.className = "kar-daste";
    barchasb.textContent = daste_esm;
    barchasb.style.color = rang;
    barchasb.style.background = rang + "22";
    li.querySelector(".kar-onvan").prepend(barchasb);
  }
  return li;
}

function bardashtan(li) {
  li.classList.add("kar--raftan");
  setTimeout(() => { li.remove(); shomordan(); }, 220);
}

document.querySelectorAll(".afzoodan[data-mohem]").forEach((form) => {
  form.addEventListener("submit", async (rooydad) => {
    rooydad.preventDefault();

    const vorodi = form.querySelector(".afzoodan-matn");
    const onvan = vorodi.value.trim();
    if (!onvan) return;

    const mohem = form.dataset.mohem === "1";
    const sel = form.querySelector(".afzoodan-daste");
    const daste_id = sel.value || null;
    const daste_esm = sel.selectedOptions[0].textContent.trim();
    const jozeiat_ja = form.querySelector(".jozeiat-matn");
    const jozeiat = jozeiat_ja ? jozeiat_ja.value.trim() : "";
    const j = await beferest("/api/kar/afzoodan", { onvan, mohem, daste_id, jozeiat });

    if (!j.ok) {
      vorodi.value = "";
      vorodi.placeholder = j.khata;
      return;
    }

    document.getElementById(mohem ? "karha-mohem" : "karha-adi")
            .appendChild(sakhtan_kar(j.id, onvan, j.rang, daste_esm));

    vorodi.value = "";
    if (jozeiat_ja) {
      jozeiat_ja.value = "";
      jozeiat_ja.hidden = true;
    }
    shomordan();
  });
});

document.querySelectorAll(".jozeiat-dokme").forEach((dokme) => {
  dokme.addEventListener("click", () => {
    const ja = dokme.closest("form").querySelector(".jozeiat-matn");
    ja.hidden = !ja.hidden;
    if (!ja.hidden) ja.focus();
  });
});

document.addEventListener("click", async (rooydad) => {
  const dokme = rooydad.target.closest(".kar-virayesh");
  if (!dokme) return;
  const li = dokme.closest(".kar");
  if (!li || li.querySelector(".virayesh-ja")) return;

  const ja = document.createElement("div");
  ja.className = "virayesh-ja";
  ja.innerHTML =
    '<input type="text" class="afzoodan-matn virayesh-onvan" maxlength="120">' +
    '<textarea class="jozeiat-matn virayesh-jozeiat" rows="2" maxlength="500"' +
    ' placeholder="جزئیات (اختیاری)..."></textarea>' +
    '<div class="virayesh-dokmeha">' +
      '<button type="button" class="btn btn--asli virayesh-zakhire">ذخیره</button>' +
      '<button type="button" class="btn virayesh-bastan">انصراف</button>' +
    "</div>";
  ja.querySelector(".virayesh-onvan").value = li.dataset.onvan || "";
  ja.querySelector(".virayesh-jozeiat").value = li.dataset.jozeiat || "";
  li.after(ja);
  li.hidden = true;
  ja.querySelector(".virayesh-onvan").focus();

  ja.querySelector(".virayesh-bastan").addEventListener("click", () => {
    ja.remove();
    li.hidden = false;
  });

  ja.querySelector(".virayesh-zakhire").addEventListener("click", async () => {
    const onvan = ja.querySelector(".virayesh-onvan").value.trim();
    if (!onvan) return;
    const javab = await beferest(`/api/kar/${li.dataset.id}/virayesh`, {
      onvan,
      jozeiat: ja.querySelector(".virayesh-jozeiat").value.trim(),
    });
    if (!javab.ok) {
      alert(javab.khata || "خطا");
      return;
    }
    location.reload();
  });
});


/* ---------- عادت‌ها ---------- */

const ROOZHA = JSON.parse(document.getElementById("tarikhhaye-hafte").textContent);
const ROOZ_EMROOZ = Number(document.body.dataset.roozEmrooz);

function rang_zadan(rishe) {
  rishe.querySelectorAll(".adat-noghte").forEach(n => {
    n.style.background = n.dataset.rang;
  });
  rishe.querySelectorAll(".khane").forEach(kh => {
    kh.style.background = kh.classList.contains("khane--zade")
      ? kh.dataset.rang : "";
  });
}

function amar_adat(tedad, behtarin) {
  document.getElementById("adat-emrooz").textContent = fa(tedad);
  if (behtarin !== undefined) {
    document.getElementById("behtarin-streak").textContent = fa(behtarin);
  }
  document.getElementById("adat-khali").hidden =
    document.querySelectorAll(".satr-adat").length > 0;
}

function sakhtan_adat(id, esm, rang) {
  const satr = document.createElement("div");
  satr.className = "satr-adat";
  satr.dataset.id = id;

  let khaneha = "";
  ROOZHA.forEach((tarikh, i) => {
    khaneha +=
      `<button class="khane" data-tarikh="${tarikh}" data-rang="${rang}"` +
      (i > ROOZ_EMROOZ ? " disabled" : "") + ' aria-label="تیک"></button>';
  });

  satr.innerHTML =
    '<span class="adat-esm">' +
      `<i class="adat-noghte" data-rang="${rang}"></i>` +
      '<span class="adat-matn"></span>' +
    "</span>" +
    khaneha +
    '<span class="adat-streak adad">۰</span>' +
    '<button class="adat-hazf" title="حذف عادت">' +
      '<svg viewBox="0 0 24 24" class="ikon ikon--khat"><path d="M6 6l12 12M18 6L6 18"/></svg>' +
    "</button>";

  satr.querySelector(".adat-matn").textContent = esm;
  rang_zadan(satr);
  return satr;
}

document.getElementById("afzoodan-adat").addEventListener("submit", async (rooydad) => {
  rooydad.preventDefault();

  const vorodi = rooydad.target.querySelector(".afzoodan-matn");
  const esm = vorodi.value.trim();
  if (!esm) return;

  const j = await beferest("/api/adat/afzoodan", { esm });

  if (!j.ok) {
    vorodi.value = "";
    vorodi.placeholder = j.khata;
    return;
  }

  document.getElementById("jadval-badane")
          .appendChild(sakhtan_adat(j.id, esm, j.rang));

  vorodi.value = "";
  amar_adat(document.getElementById("adat-emrooz").textContent);
});


/* ---------- کلیک روی کل صفحه ---------- */

document.addEventListener("click", async (rooydad) => {

  const li = rooydad.target.closest(".kar");
  if (li) {
    const id = li.dataset.id;

    if (rooydad.target.closest(".tik")) {
      const j = await beferest(`/api/kar/${id}/tik`);
      if (!j.ok) return;
      li.classList.toggle("kar--shode", j.zade);
      beroozresani_pishraft(j.amar, j.halat);
      return;
    }
    if (rooydad.target.closest(".kar-hazf")) {
      const j = await beferest(`/api/kar/${id}/hazf`);
      if (!j.ok) return;
      bardashtan(li);
      beroozresani_pishraft(j.amar, null);
      return;
    }
    if (rooydad.target.closest(".kar-farda")) {
      const j = await beferest(`/api/kar/${id}/farda`);
      if (!j.ok) return;
      bardashtan(li);
      return;
    }
    return;
  }

  const satr = rooydad.target.closest(".satr-adat");
  if (satr) {
    const id = satr.dataset.id;

    const khane = rooydad.target.closest(".khane");
    if (khane && !khane.disabled) {
      const j = await beferest(`/api/adat/${id}/tik`, { tarikh: khane.dataset.tarikh });
      if (!j.ok) return;

      khane.classList.toggle("khane--zade", j.zade);
      khane.style.background = j.zade ? khane.dataset.rang : "";

      const s = satr.querySelector(".adat-streak");
      s.textContent = fa(j.streak);
      s.classList.toggle("adat-streak--faal", j.streak > 0);

      amar_adat(j.tedad_emrooz);
      return;
    }

    if (rooydad.target.closest(".adat-hazf")) {
      const j = await beferest(`/api/adat/${id}/hazf`);
      if (!j.ok) return;
      satr.classList.add("satr-adat--raftan");
      setTimeout(() => { satr.remove(); amar_adat(j.tedad_emrooz); }, 220);
      return;
    }
  }
});


/* ---------- حال و خواب ---------- */

document.getElementById("hal-menu").addEventListener("click", async (rooydad) => {
  const goone = rooydad.target.closest(".hal-goone");
  if (!goone) return;

  const j = await beferest("/api/hal", { nomre: Number(goone.dataset.nomre) });
  if (!j.ok) return;

  document.querySelectorAll(".hal-goone").forEach(g => {
    g.classList.remove("hal-goone--faal");
  });
  goone.classList.add("hal-goone--faal");

  goone.classList.remove("tapesh");
  void goone.offsetWidth;
  goone.classList.add("tapesh");

  document.getElementById("hal-matn").textContent = j.matn;
});

const khabVorodi = document.getElementById("khab-vorodi");
let khabZamanzan = null;
khabVorodi.addEventListener("input", () => {
  clearTimeout(khabZamanzan);
  khabZamanzan = setTimeout(async () => {
    const meghdar = khabVorodi.value.trim().replace(/[۰-۹]/g, r => "۰۱۲۳۴۵۶۷۸۹".indexOf(r)).replace("/", ".");
    if (meghdar === "") return;
    const j = await beferest("/api/khab", { saat: meghdar });
    if (!j.ok) {
      khabVorodi.value = "";
      khabVorodi.placeholder = j.khata;
      return;
    }
    neshan_dadan_zabt();
  }, 800);
});

const abVorodi = document.getElementById("ab-vorodi");
const abAdad = document.getElementById("ab-adad");
const abMinus = document.getElementById("ab-minus");
const abPlus = document.getElementById("ab-plus");
let abZamanzan = null;
function setAbDisplay(n){
  if(abAdad) abAdad.textContent = fa(Math.max(0, Math.min(30, n)));
}
if(abVorodi){
abVorodi.addEventListener("input", () => {
  clearTimeout(abZamanzan);
  abZamanzan = setTimeout(async () => {
    const meghdar = abVorodi.value.trim().replace(/[۰-۹]/g, r => "۰۱۲۳۴۵۶۷۸۹".indexOf(r));
    if (meghdar === "") return;
    const j = await beferest("/api/ab", { meghdar });
    if (!j.ok) {
      abVorodi.value = "";
      if(abAdad) abAdad.textContent = fa(0);
      abVorodi.placeholder = j.khata;
      return;
    }
    setAbDisplay(j.meghdar);
    abVorodi.value = j.meghdar;
    neshan_dadan_zabt();
  }, 800);
});
}
function setAb(n){
  n = Math.max(0, Math.min(30, parseInt(n,10)||0));
  abVorodi.value = n;
  setAbDisplay(n);
}
if(abMinus && abPlus){
  abMinus.addEventListener("click", async ()=>{
    let cur = parseInt(abVorodi.value||0,10); if(isNaN(cur)) cur=0;
    setAb(cur-1);
    const j = await beferest("/api/ab", { meghdar: abVorodi.value });
    if(j && j.ok) setAbDisplay(j.meghdar);
    neshan_dadan_zabt();
  });
  abPlus.addEventListener("click", async ()=>{
    let cur = parseInt(abVorodi.value||0,10); if(isNaN(cur)) cur=0;
    setAb(cur+1);
    const j = await beferest("/api/ab", { meghdar: abVorodi.value });
    if(j && j.ok) setAbDisplay(j.meghdar);
    neshan_dadan_zabt();
  });
}

document.querySelectorAll(".chip[data-goroh]").forEach((chip) => {
  chip.addEventListener("click", async () => {
    const j = await beferest("/api/hal/barchasb", {
      goroh: chip.dataset.goroh,
      barchasb: chip.dataset.barchasb,
    });
    if (!j.ok) return;
    chip.classList.toggle("chip--faal", j.zade);
  });
});

document.querySelectorAll(".keyfiat-goone").forEach((kashi) => {
  kashi.addEventListener("click", async () => {
    const faal_bood = kashi.classList.contains("hal-goone--faal");
    const keyfiat = faal_bood ? "" : kashi.dataset.keyfiat;
    const j = await beferest("/api/khab", { keyfiat });
    if (!j.ok) return;
    document.querySelectorAll(".keyfiat-goone").forEach(c => c.classList.remove("hal-goone--faal"));
    if (!faal_bood) kashi.classList.add("hal-goone--faal");
    neshan_dadan_zabt();
  });
});

const zohrVorodi = document.getElementById("zohr-vorodi");
let zohrZamanzan = null;
zohrVorodi.addEventListener("input", () => {
  clearTimeout(zohrZamanzan);
  zohrZamanzan = setTimeout(async () => {
    const meghdar = zohrVorodi.value.trim().replace(/[۰-۹]/g, r => "۰۱۲۳۴۵۶۷۸۹".indexOf(r)).replace("/", ".");
    const j = await beferest("/api/khab", { zohr: meghdar });
    if (!j.ok) {
      zohrVorodi.value = "";
      zohrVorodi.placeholder = j.khata;
      return;
    }
    neshan_dadan_zabt();
  }, 800);
});

document.querySelectorAll(".saat-khab").forEach((vorodi) => {
  let zaman = null;
  vorodi.addEventListener("input", () => {
    clearTimeout(zaman);
    zaman = setTimeout(async () => {
      const j = await beferest("/api/khab", {
        sotoon: vorodi.dataset.sotoon,
        meghdar: vorodi.value.trim(),
      });
      if (!j.ok) {
        vorodi.value = "";
        vorodi.placeholder = j.khata;
        return;
      }
      neshan_dadan_zabt();
    }, 800);
  });
});


/* ---------- یادداشت ---------- */

let zamanzan = null;

function neshan_dadan_zabt() {
  const z = document.getElementById("zabt");
  z.classList.add("zabt--peyda");
  setTimeout(() => z.classList.remove("zabt--peyda"), 1600);
}

async function zakhire_matnha() {
  await beferest("/api/matnha", {
    che_adami: document.getElementById("che-adami").value,
    zehn_dargir: document.getElementById("zehn-dargir").value,
  });
  neshan_dadan_zabt();
}

["che-adami", "zehn-dargir"].forEach(shenase => {
  document.getElementById(shenase).addEventListener("input", () => {
    clearTimeout(zamanzan);
    zamanzan = setTimeout(zakhire_matnha, 900);
  });
});


/* ---------- پایان روز ---------- */

document.getElementById("dokme-tamam").addEventListener("click", async (rooydad) => {
  const dokme = rooydad.currentTarget;
  const j = await beferest("/api/tamam");
  if (!j.ok) return;

  dokme.classList.toggle("dokme-payan--shode", j.tamam);
  dokme.querySelector(".dokme-payan-estiker").innerHTML = j.tamam
    ? '<img class="payan-ikon" alt="" src="/static/img/estiker/mah.png">'
    : '<svg viewBox="0 0 24 24" class="ikon ikon--khat payan-tik"><path d="M5 13l4.5 4.5L19 7"/></svg>';
  dokme.querySelector(".dokme-payan-matn").textContent =
    j.tamam ? "امروز بسته شد" : "امروز تمام";

  document.body.classList.toggle("rooz--ghofl", j.tamam);

  const payam = document.getElementById("payan-payam");
  payam.textContent = j.payam;
  payam.hidden = !j.tamam;

  document.getElementById("payan-rahnama").hidden = !j.tamam;
});


/* ---------- تم ---------- */

document.getElementById("dokme-tam").addEventListener("click", async () => {
  const shakhe = document.documentElement;
  const jadid = shakhe.dataset.tam === "dark" ? "light" : "dark";
  shakhe.dataset.tam = jadid;
  await beferest("/api/tam", { tam: jadid });
});


/* ---------- شروع ---------- */

rang_zadan(document);

document.querySelectorAll(".adat-streak").forEach(s => {
  s.classList.toggle("adat-streak--faal", s.textContent.trim() !== "۰");
});

const navar = document.getElementById("navar-por");
requestAnimationFrame(() => { navar.style.width = navar.dataset.darsad + "%"; });


document.querySelectorAll(".kar-daste").forEach((n) => {
  n.style.color = n.dataset.rang;
  n.style.background = n.dataset.rang + "22";
});


document.querySelectorAll(".afzoodan-daste").forEach((sel) => {
  sel.addEventListener("change", async () => {
    if (sel.value === "__modiriat__") {
      window.location.href = "/tanzimat";
      return;
    }
    if (sel.value !== "__jadid__") return;
    const esm = (prompt("اسم دسته جدید:") || "").trim();
    if (!esm) { sel.value = ""; return; }

    const j = await beferest("/api/daste/afzoodan", { esm });
    if (!j.ok) { sel.value = ""; return; }

    document.querySelectorAll(".afzoodan-daste").forEach((s) => {
      const o = document.createElement("option");
      o.value = j.id;
      o.textContent = j.esm;
      s.insertBefore(o, s.querySelector('option[value="__jadid__"]'));
    });
    sel.value = j.id;
  });
});

const gharardadForm = document.getElementById("gharardad-form");
if (gharardadForm) {
  gharardadForm.addEventListener("submit", async (rooydad) => {
    rooydad.preventDefault();
    const matn = document.getElementById("gharardad-matn").value.trim();
    if (!matn) return;
    const pasokh = await fetch("/api/gharardad/sabt", {
      method: "POST",
      headers: { "Content-Type": "application/json" },
      body: JSON.stringify({ matn }),
    });
    const j = await pasokh.json();
    if (!j.ok) {
      alert(j.khata || "خطا");
      return;
    }
    location.reload();
  });
}

const tamarkozSaat = document.getElementById("tamarkoz-saat");
if (tamarkozSaat) {
  let darHal = false;
  let shomar = null;
  let payanZaman = 0;
  let mandeSaniye = 0;
  let kolSaniye = 0;
  let barchasb = "";
  let biroonRafte = false;
  let onvanAsli = document.title;
  let cheshmak = null;

  const fazJa = document.getElementById("tamarkoz-faz");
  const dShoroo = document.getElementById("tamarkoz-shoroo");
  const dMaks = document.getElementById("tamarkoz-maks");
  const dPayan = document.getElementById("tamarkoz-payan");
  const vDaghighe = document.getElementById("tamarkoz-daghighe");
  const vBaraye = document.getElementById("tamarkoz-baraye");

  function raghamFa(n) {
    return String(n).replace(/\d/g, (r) => "۰۱۲۳۴۵۶۷۸۹"[r]);
  }

  function raghamEn(matn) {
    return String(matn).replace(/[۰-۹]/g, (r) => "۰۱۲۳۴۵۶۷۸۹".indexOf(r));
  }

  function namayesh() {
    const m = String(Math.floor(mandeSaniye / 60)).padStart(2, "0");
    const s = String(mandeSaniye % 60).padStart(2, "0");
    tamarkozSaat.textContent = m + ":" + s;
  }

  function ghoflKon(roshan) {
    document.body.classList.toggle("tamarkoz-ghofl", roshan);
  }

  async function zakhire(daghighe) {
    if (daghighe < 1) return;
    const pasokh = await fetch("/api/tamarkoz/sabt", {
      method: "POST",
      headers: { "Content-Type": "application/json" },
      body: JSON.stringify({ daghighe, barchasb }),
    });
    const j = await pasokh.json();
    if (j.ok) {
      document.getElementById("tamarkoz-jam").textContent = raghamFa(j.jam);
    }
  }

  function istadan() {
    clearInterval(shomar);
    darHal = false;
    ghoflKon(false);
    dShoroo.disabled = false;
    dMaks.disabled = true;
  }

  function azNo() {
    istadan();
    mandeSaniye = 0;
    kolSaniye = 0;
    dPayan.disabled = true;
    fazJa.textContent = "دقیقه را وارد کن و شروع بزن";
    namayesh();
  }

  function zang() {
    try {
      const ctx = new (window.AudioContext || window.webkitAudioContext)();
      for (let i = 0; i < 3; i++) {
        const osc = ctx.createOscillator();
        const vol = ctx.createGain();
        osc.frequency.value = 820;
        vol.gain.setValueAtTime(0.4, ctx.currentTime + i * 0.5);
        vol.gain.exponentialRampToValueAtTime(0.01, ctx.currentTime + i * 0.5 + 0.35);
        osc.connect(vol).connect(ctx.destination);
        osc.start(ctx.currentTime + i * 0.5);
        osc.stop(ctx.currentTime + i * 0.5 + 0.4);
      }
    } catch (e) {}
    if (navigator.vibrate) navigator.vibrate([300, 150, 300, 150, 400]);
    let rooshan = false;
    clearInterval(cheshmak);
    cheshmak = setInterval(() => {
      rooshan = !rooshan;
      document.title = rooshan ? "⏰ تمام شد!" : onvanAsli;
    }, 700);
    setTimeout(() => {
      clearInterval(cheshmak);
      document.title = onvanAsli;
    }, 10000);
  }

  function tik() {
    mandeSaniye = Math.max(0, Math.round((payanZaman - Date.now()) / 1000));
    namayesh();
    if (mandeSaniye <= 0) {
      istadan();
      dPayan.disabled = true;
      fazJa.textContent = "تمام شد! ثبت شد ✅ آفرین";
      zang();
      zakhire(Math.round(kolSaniye / 60));
      kolSaniye = 0;
      mandeSaniye = 0;
    }
  }

  dShoroo.addEventListener("click", () => {
    if (darHal) return;

    if (mandeSaniye <= 0) {
      const adad = parseInt(raghamEn(vDaghighe.value.trim()), 10);
      if (!adad || adad < 1 || adad > 180) {
        alert("عدد دقیقه را بین ۱ تا ۱۸۰ بنویس (مثلاً 25 یا 90)");
        return;
      }
      kolSaniye = adad * 60;
      mandeSaniye = kolSaniye;

      barchasb = vBaraye.value;
      if (barchasb === "__digar__") {
        barchasb = (prompt("برای چی تمرکز می‌کنی؟") || "").trim().slice(0, 60);
      }
    }

    darHal = true;
    biroonRafte = false;
    payanZaman = Date.now() + mandeSaniye * 1000;
    dShoroo.disabled = true;
    dMaks.disabled = false;
    dPayan.disabled = false;
    fazJa.textContent = barchasb ? "تمرکز روی: " + barchasb : "در حال تمرکز...";
    ghoflKon(true);
    shomar = setInterval(tik, 500);
    namayesh();
  });

  dMaks.addEventListener("click", () => {
    mandeSaniye = Math.max(0, Math.round((payanZaman - Date.now()) / 1000));
    istadan();
    fazJa.textContent = "مکث شد — ادامه را با «شروع» بزن";
  });

  dPayan.addEventListener("click", async () => {
    if (darHal) {
      mandeSaniye = Math.max(0, Math.round((payanZaman - Date.now()) / 1000));
    }
    const gozashte = Math.floor((kolSaniye - mandeSaniye) / 60);
    await zakhire(gozashte);
    azNo();
    fazJa.textContent = gozashte >= 1
      ? "ثبت شد: " + raghamFa(gozashte) + " دقیقه"
      : "چیزی برای ثبت نبود";
  });

  document.querySelectorAll(".tamarkoz-pish").forEach((dokme) => {
    dokme.addEventListener("click", () => {
      vDaghighe.value = dokme.dataset.d;
    });
  });

  document.addEventListener("click", (rooydad) => {
    if (!darHal) return;
    if (rooydad.target.closest(".jabe--tamarkoz")) return;
    rooydad.preventDefault();
    rooydad.stopPropagation();
    alert("وسط تمرکزی! اول «مکث» یا «پایان و ثبت» را بزن.");
  }, true);

  document.addEventListener("visibilitychange", () => {
    if (document.hidden && darHal) {
      mandeSaniye = Math.max(0, Math.round((payanZaman - Date.now()) / 1000));
      istadan();
      biroonRafte = true;
      fazJa.textContent = "مکث شد — ادامه را با «شروع» بزن";
    } else if (!document.hidden && biroonRafte) {
      biroonRafte = false;
      alert("وسط تمرکز بیرون رفتی! تایمر مکث شد — ادامه را با «شروع» بزن.");
    }
  });

  window.addEventListener("beforeunload", (rooydad) => {
    if (darHal) {
      rooydad.preventDefault();
      rooydad.returnValue = "";
    }
  });
}

document.querySelectorAll(".azad-dokme, .azad-bargasht").forEach((dokme) => {
  dokme.addEventListener("click", async () => {
    if (dokme.dataset.noe === "kharab" &&
        !confirm("امروز به‌عنوان «روز خراب» ثبت شود؟ در آمار حساب نمی‌شود و زنجیره‌ات نمی‌شکند.")) return;
    const pasokh = await fetch("/api/rooz/azad", {
      method: "POST",
      headers: { "Content-Type": "application/json" },
      body: JSON.stringify({ noe: dokme.dataset.noe }),
    });
    const j = await pasokh.json();
    if (!j.ok) {
      alert(j.khata || "خطا");
      return;
    }
    location.reload();
  });
});
