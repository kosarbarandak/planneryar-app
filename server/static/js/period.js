async function beferest(masir, badan) {
  const pasokh = await fetch(masir, {
    method: "POST",
    headers: { "Content-Type": "application/json" },
    body: JSON.stringify(badan || {}),
  });
  const j = await pasokh.json();
  if (!pasokh.ok || !j.ok) {
    throw new Error(j.khata || "درخواست انجام نشد؛ دوباره بررسی کن.");
  }
  return j;
}

let darHalSabt = false;
let zamanZabt;
const bakhshSabt = document.getElementById("period-sabt");
const neshanSabt = document.getElementById("zabt-period");
const payamKhata = document.getElementById("period-save-error");
const chipha = Array.from(document.querySelectorAll(".chip[data-goroh]"));

function vaziatSabt(matn) {
  if (!neshanSabt) return;
  clearTimeout(zamanZabt);
  neshanSabt.textContent = matn;
  neshanSabt.classList.add("zabt--peyda");
}

function zabtShod() {
  vaziatSabt("ذخیره شد");
  zamanZabt = setTimeout(() => {
    if (neshanSabt) neshanSabt.classList.remove("zabt--peyda");
  }, 1800);
}

function namayeshKhata(err) {
  const matn = err.message || "ارتباط برقرار نشد. برای بررسی ذخیره شدن، صفحه را تازه کن.";
  if (payamKhata) {
    payamKhata.textContent = matn;
    payamKhata.hidden = false;
  } else {
    alert(matn);
  }
  vaziatSabt("ذخیره را بررسی کن");
}

function hamahangEntekhabha(barchasbha) {
  chipha.forEach((chip) => {
    const entekhabha = barchasbha[chip.dataset.goroh] || [];
    const faal = entekhabha.includes(chip.dataset.barchasb);
    chip.classList.toggle("chip--faal", faal);
    chip.setAttribute("aria-pressed", String(faal));
  });
  kholaseGorohha();
}

async function amalBaGhofl(kar) {
  if (darHalSabt) return;
  darHalSabt = true;
  if (bakhshSabt) bakhshSabt.setAttribute("aria-busy", "true");
  if (payamKhata) payamKhata.hidden = true;
  vaziatSabt("در حال ذخیره؛ کمی صبر کن...");
  try {
    await kar();
  } catch (err) {
    namayeshKhata(err);
  } finally {
    darHalSabt = false;
    if (bakhshSabt) bakhshSabt.setAttribute("aria-busy", "false");
  }
}

function vaslChip(chip) {
  chip.addEventListener("click", () => {
    if (!bakhshSabt || !bakhshSabt.dataset.tarikh) {
      namayeshKhata(new Error("تاریخ ثبت مشخص نیست؛ صفحه را تازه کن."));
      return;
    }
    return amalBaGhofl(async () => {
      const j = await beferest("/api/hal/barchasb", {
        goroh: chip.dataset.goroh,
        barchasb: chip.dataset.barchasb,
        tarikh: bakhshSabt.dataset.tarikh,
      });
      if (!j.barchasbha || j.tarikh !== bakhshSabt.dataset.tarikh) {
        throw new Error("پاسخ ذخیره با تاریخ انتخابی هماهنگ نیست؛ صفحه را تازه کن.");
      }
      hamahangEntekhabha(j.barchasbha);
      zabtShod();
    });
  });
}
chipha.forEach(vaslChip);

function kholaseGorohha() {
  document.querySelectorAll(".period-group-list > .period-group").forEach((group) => {
    const kholase = group.querySelector(".period-group-summary");
    if (!kholase) return;
    const values = chipha.filter(c => c.dataset.goroh === group.dataset.group && c.getAttribute("aria-pressed") === "true").map(c => c.dataset.barchasb);
    kholase.textContent = values.length ? values.join("، ") : "ثبت نشده";
  });
}

function vaslDokme(id, masir, porsesh) {
  const dokme = document.getElementById(id);
  if (!dokme) return;
  dokme.addEventListener("click", () => {
    if (darHalSabt || !confirm(porsesh)) return;
    return amalBaGhofl(async () => {
      await beferest(masir);
      location.reload();
    });
  });
}
vaslDokme("dore-shoroo", "/api/period/shoroo", "امروز به عنوان روز اول دوره ثبت شود؟ این دکمه مربوط به امروز است، نه تاریخ انتخاب شده علائم.");
vaslDokme("dore-payan", "/api/period/payan", "امروز به عنوان روز آخر دوره ثبت شود؟ این دکمه مربوط به امروز است.");

document.querySelectorAll(".period-hazf").forEach((dokme) => {
  dokme.addEventListener("click", () => {
    if (darHalSabt || !confirm("این دوره از تاریخچه حذف شود؟")) return;
    const radif = dokme.closest(".period-radif");
    if (!radif) return;
    return amalBaGhofl(async () => {
      await beferest(`/api/period/${radif.dataset.id}/hazf`);
      location.reload();
    });
  });
});

const dokmeTam = document.getElementById("dokme-tam");
if (dokmeTam) {
  dokmeTam.addEventListener("click", () => amalBaGhofl(async () => {
    const shakhe = document.documentElement;
    const jadid = shakhe.dataset.tam === "dark" ? "light" : "dark";
    await beferest("/api/tam", { tam: jadid });
    shakhe.dataset.tam = jadid;
    zabtShod();
  }));
}

window.addEventListener("beforeunload", (event) => {
  if (!darHalSabt && !noteDirty()) return;
  event.preventDefault();
  event.returnValue = "";
});


const customForm = document.getElementById("period-custom-form");
if (customForm) {
  customForm.addEventListener("submit", (event) => {
    event.preventDefault();
    const input = document.getElementById("period-custom-name");
    const esm = input.value.trim();
    if (!esm || !bakhshSabt) return;
    return amalBaGhofl(async () => {
      const j = await beferest("/api/period/alamat-delkhah", { esm, tarikh: bakhshSabt.dataset.tarikh });
      let chip = chipha.find(c => c.dataset.goroh === "delkhah" && c.dataset.barchasb === j.esm);
      if (!chip) {
        chip = document.createElement("button");
        chip.type = "button";
        chip.className = "chip period-option";
        chip.dataset.goroh = "delkhah";
        chip.dataset.barchasb = j.esm;
        const label = document.createElement("span");
        label.className = "period-option-label";
        label.textContent = j.esm;
        chip.appendChild(label);
        document.getElementById("period-custom-options").appendChild(chip);
        chipha.push(chip);
        vaslChip(chip);
      }
      chip.classList.add("chip--faal");
      chip.setAttribute("aria-pressed", "true");
      input.value = "";
      kholaseGorohha();
      zabtShod();
    });
  });
}

const noteInput = document.getElementById("period-note");
const noteStatus = document.getElementById("period-note-status");
const noteRetry = document.getElementById("period-note-retry");
let noteSaved = noteInput ? noteInput.value : "";
let noteSending = false;
let noteTimer;
function noteDirty() {
  return noteSending || Boolean(noteInput && noteInput.value !== noteSaved);
}
async function saveNote() {
  if (!noteInput || !bakhshSabt || noteSending || noteInput.value === noteSaved) return;
  const value = noteInput.value;
  noteSending = true;
  if (noteStatus) noteStatus.textContent = "در حال ذخیره یادداشت...";
  if (noteRetry) noteRetry.hidden = true;
  let ok = false;
  try {
    await beferest("/api/period/yaddasht", { matn: value, tarikh: bakhshSabt.dataset.tarikh });
    noteSaved = value;
    ok = true;
    if (noteStatus) noteStatus.textContent = noteInput.value === noteSaved ? "یادداشت ذخیره شد" : "تغییر جدید در انتظار ذخیره...";
  } catch (err) {
    if (noteStatus) noteStatus.textContent = "ذخیره یادداشت تایید نشد: " + err.message;
    if (noteRetry) noteRetry.hidden = false;
  } finally {
    noteSending = false;
    if (ok && noteInput.value !== noteSaved) {
      clearTimeout(noteTimer);
      noteTimer = setTimeout(saveNote, 400);
    }
  }
}
if (noteInput) {
  noteInput.addEventListener("input", () => {
    clearTimeout(noteTimer);
    if (noteStatus) noteStatus.textContent = noteInput.value === noteSaved ? "" : "در انتظار ذخیره...";
    noteTimer = setTimeout(saveNote, 800);
  });
  noteInput.addEventListener("blur", saveNote);
}
if (noteRetry) noteRetry.addEventListener("click", saveNote);
