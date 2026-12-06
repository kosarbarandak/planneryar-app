async function beferest(masir, badan) {
  const pasokh = await fetch(masir, {
    method: "POST",
    headers: { "Content-Type": "application/json" },
    body: JSON.stringify(badan || {}),
  });
  return pasokh.json();
}

function do_raghami(n) {
  return String(n).padStart(2, "0");
}

document.getElementById("afzoodan-kelas").addEventListener("submit", async (rooydad) => {
  rooydad.preventDefault();

  const vorodi = document.getElementById("kelas-onvan");
  const onvan = vorodi.value.trim();
  if (!onvan) return;

  const j = await beferest("/api/barname/afzoodan", {
    onvan,
    rooz: document.getElementById("kelas-rooz").value,
    shoroo: document.getElementById("kelas-shoroo").value,
    payan: document.getElementById("kelas-payan").value,
    makan: document.getElementById("kelas-makan").value.trim(),
  });

  if (!j.ok) {
    alert(j.khata || "خطا");
    return;
  }
  location.reload();
});

document.getElementById("afzoodan-emtehan").addEventListener("submit", async (rooydad) => {
  rooydad.preventDefault();

  const vorodi = document.getElementById("emtehan-onvan");
  const onvan = vorodi.value.trim();
  if (!onvan) return;

  const rooz = document.getElementById("emtehan-rooz").value;
  const mah = document.getElementById("emtehan-mah").value;
  const sal = document.getElementById("emtehan-sal").value;

  let tarikh = "";
  if (rooz && mah && sal) {
    tarikh = sal + "-" + do_raghami(mah) + "-" + do_raghami(rooz);
  }

  const j = await beferest("/api/emtehan/afzoodan", { onvan, tarikh });
  if (!j.ok) {
    alert(j.khata || "خطا");
    return;
  }
  location.reload();
});

document.addEventListener("click", async (rooydad) => {

  const kelas = rooydad.target.closest(".kelas-item");
  if (kelas && rooydad.target.closest(".kelas-hazf")) {
    if (!confirm("این مورد از برنامه هفتگی حذف شود؟")) return;
    const j = await beferest(`/api/barname/${kelas.dataset.id}/hazf`);
    if (!j.ok) return;
    location.reload();
    return;
  }
  if (kelas && rooydad.target.closest(".kelas-virayesh")) {
    const onvanEl = kelas.querySelector(".kelas-onvan");
    const saatEl = kelas.querySelector(".kelas-saat");
    const makanEl = kelas.querySelector(".kelas-makan");
    const curOnvan = onvanEl ? onvanEl.textContent.trim() : "";
    const curMakan = makanEl ? makanEl.textContent.trim() : "";
    let curSh = "", curPa = "";
    if (saatEl) {
      const raw = saatEl.textContent;
      // convert persian digits to english then split
      const eng = raw.replace(/[۰-۹]/g, d => "0123456789"["۰۱۲۳۴۵۶۷۸۹".indexOf(d)]);
      const parts = eng.split("تا");
      curSh = (parts[0]||"").trim();
      if (parts[1]) curPa = parts[1].trim();
    }
    // find rooz index by closest barname-rooz order
    let roozIdx = 0;
    const roozEl = kelas.closest(".barname-rooz");
    if (roozEl) {
      const all = [...document.querySelectorAll(".barname-rooz")];
      // need mapping to 0..6 based on actual roozhaye_hafte order, but fallback to index in DOM
      // try to read from header text: we approximate via position in week array
      const header = roozEl.querySelector(".barname-rooz-sar span");
      const map = {"شنبه":0,"یکشنبه":1,"دوشنبه":2,"سه‌شنبه":3,"چهارشنبه":4,"پنج‌شنبه":5,"جمعه":6};
      if (header) {
        const txt = header.textContent.trim();
        if (map[txt] !== undefined) roozIdx = map[txt];
      }
    }
    document.getElementById("kelas-edit-id").value = kelas.dataset.id;
    document.getElementById("kelas-edit-onvan").value = curOnvan;
    document.getElementById("kelas-edit-rooz").value = String(roozIdx);
    document.getElementById("kelas-edit-shoroo").value = curSh;
    document.getElementById("kelas-edit-payan").value = curPa;
    document.getElementById("kelas-edit-makan").value = curMakan;
    document.getElementById("kelas-edit-overlay").classList.add("open");
    return;
  }

  const emtehan = rooydad.target.closest(".emtehan-item");
  if (emtehan && rooydad.target.closest(".emtehan-hazf")) {
    if (!confirm("این یادآوری حذف شود؟")) return;
    const j = await beferest(`/api/emtehan/${emtehan.dataset.id}/hazf`);
    if (!j.ok) return;
    emtehan.remove();
    return;
  }
  if (emtehan && rooydad.target.closest(".emtehan-virayesh")) {
    const onvanEl = emtehan.querySelector(".kar-onvan");
    const curOnvan = onvanEl ? onvanEl.textContent.trim() : "";
    const curTar = emtehan.dataset.tarikh || "";
    document.getElementById("emtehan-edit-id").value = emtehan.dataset.id;
    document.getElementById("emtehan-edit-onvan").value = curOnvan;
    document.getElementById("emtehan-edit-tarikh").value = curTar;
    document.getElementById("emtehan-edit-overlay").classList.add("open");
    return;
  }
});

function closeKelasEdit(){ document.getElementById("kelas-edit-overlay").classList.remove("open"); }
function closeEmtehanEdit(){ document.getElementById("emtehan-edit-overlay").classList.remove("open"); }
async function saveKelasEdit(){
  const id=document.getElementById("kelas-edit-id").value;
  const onvan=document.getElementById("kelas-edit-onvan").value.trim();
  const rooz=document.getElementById("kelas-edit-rooz").value;
  const shoroo=document.getElementById("kelas-edit-shoroo").value;
  const payan=document.getElementById("kelas-edit-payan").value;
  const makan=document.getElementById("kelas-edit-makan").value.trim();
  if(!onvan){ alert("عنوان خالی است"); return; }
  const j=await beferest(`/api/barname/${id}/virayesh`, {onvan, rooz, shoroo, payan, makan});
  if(!j.ok){ alert(j.khata||"خطا"); return; }
  location.reload();
}
async function saveEmtehanEdit(){
  const id=document.getElementById("emtehan-edit-id").value;
  const onvan=document.getElementById("emtehan-edit-onvan").value.trim();
  const tarikh=document.getElementById("emtehan-edit-tarikh").value.trim();
  if(!onvan){ alert("عنوان خالی است"); return; }
  if(!tarikh){ alert("تاریخ را وارد کن"); return; }
  const j=await beferest(`/api/emtehan/${id}/virayesh`, {onvan, tarikh});
  if(!j.ok){ alert(j.khata||"خطا"); return; }
  location.reload();
}
// close on overlay click
document.addEventListener("click", e=>{
  if(e.target.id==="kelas-edit-overlay") closeKelasEdit();
  if(e.target.id==="emtehan-edit-overlay") closeEmtehanEdit();
});

document.getElementById("dokme-tam").addEventListener("click", async () => {
  const shakhe = document.documentElement;
  const jadid = shakhe.dataset.tam === "dark" ? "light" : "dark";
  shakhe.dataset.tam = jadid;
  await beferest("/api/tam", { tam: jadid });
});
