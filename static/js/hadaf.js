const fa = n => String(n).replace(/\d/g, d => "۰۱۲۳۴۵۶۷۸۹"[d]);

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

document.getElementById("afzoodan-hadaf").addEventListener("submit", async (rooydad) => {
  rooydad.preventDefault();
  const vorodi = document.getElementById("hadaf-onvan");
  const onvan = vorodi.value.trim();
  if (!onvan) return;
  const rooz = document.getElementById("mohlat-rooz").value;
  const mah = document.getElementById("mohlat-mah").value;
  const sal = document.getElementById("mohlat-sal").value;
  let mohlat = "";
  if (rooz && mah && sal) {
    mohlat = sal + "-" + do_raghami(mah) + "-" + do_raghami(rooz);
  }
  const j = await beferest("/api/hadaf/afzoodan", { onvan, mohlat });
  if (!j.ok) {
    vorodi.value = "";
    vorodi.placeholder = j.khata;
    return;
  }
  location.href = "/hadaf";
});

function beroozresani_amar(kart, amar) {
  kart.querySelector(".hadaf-por").style.width = amar.darsad + "%";
  kart.querySelector(".hadaf-darsad").textContent = fa(amar.darsad) + "٪";
  kart.querySelector(".hadaf-shomar").textContent = fa(amar.shode) + "/" + fa(amar.hame);
}

function sakhtan_zir(id, onvan, parentId) {
  const li = document.createElement("li");
  if (parentId) {
    li.className = "kar kar--child";
    li.dataset.zir = id;
    li.dataset.parent = parentId;
    li.innerHTML =
      '<button class="tik zir-tik" aria-label="تیک"></button>' +
      '<span class="kar-onvan"></span>' +
      '<button class="kar-amal kar-hazf zir-hazf" title="حذف">' +
        '<svg viewBox="0 0 24 24" class="ikon ikon--khat"><path d="M6 6l12 12M18 6L6 18"/></svg>' +
      "</button>";
  } else {
    li.className = "kar kar--zir";
    li.dataset.zir = id;
    li.innerHTML =
      '<button class="tik zir-tik" aria-label="تیک"></button>' +
      '<span style="width:26px; flex:0 0 26px;"></span>' +
      '<span class="kar-onvan"></span>' +
      '<button class="kar-amal zir-afzoodan-children" title="افزودن زیردسته" data-parent="'+id+'">+</button>' +
      '<button class="kar-amal kar-hazf zir-hazf" title="حذف">' +
        '<svg viewBox="0 0 24 24" class="ikon ikon--khat"><path d="M6 6l12 12M18 6L6 18"/></svg>' +
      "</button>";
  }
  li.querySelector(".kar-onvan").textContent = onvan;
  return li;
}

function ensureChildContainers(kart, parentLi, pid) {
  let list = kart.querySelector(`.zir-children[data-parent="${pid}"]`);
  let form = kart.querySelector(`.zir-afzoodan--child[data-parent="${pid}"]`);
  if (!parentLi) return { list, form };
  if (!parentLi.querySelector(".zir-bazkon")) {
    const spacer = parentLi.querySelector('span[style*="width:26px"]');
    if (spacer) spacer.remove();
    const btn = document.createElement("button");
    btn.className = "zir-bazkon";
    btn.setAttribute("aria-label","باز/بسته");
    btn.innerHTML = '<svg viewBox="0 0 24 24" class="ikon ikon--khat"><path d="M9 6l6 6-6 6"/></svg>';
    parentLi.insertBefore(btn, parentLi.querySelector(".kar-onvan"));
  }
  if (!parentLi.querySelector(".zir-shomar")) {
    const sh = document.createElement("span");
    sh.className="zir-shomar adad";
    sh.textContent = list ? String(list.children.length) : "0";
    parentLi.insertBefore(sh, parentLi.querySelector(".zir-afzoodan-children"));
  }
  parentLi.classList.add("kar--darad-children");
  if (!list) {
    list = document.createElement("ul");
    list.className="karha zir-children";
    list.dataset.parent=pid;
    parentLi.after(list);
  }
  if (!form) {
    form = document.createElement("form");
    form.className="afzoodan zir-afzoodan zir-afzoodan--child";
    form.dataset.parent=pid;
    form.innerHTML='<input type="text" class="afzoodan-matn" placeholder="زیردسته..." maxlength="120"><button type="submit" class="afzoodan-dokme">افزودن</button>';
    list.after(form);
  }
  return { list, form };
}

function toggleAccordion(li) {
  if (!li.classList.contains("kar--zir") && !li.classList.contains("kar--child")) return;
  const zid = li.dataset.zir;
  const kart = li.closest(".hadaf-kart");
  const childList = kart.querySelector(`.zir-children[data-parent="${zid}"]`);
  const childForm = kart.querySelector(`.zir-afzoodan--child[data-parent="${zid}"]`);
  if (!childList && !childForm) return;
  const isOpen = li.classList.toggle("kar--baz");
  if (childList) childList.classList.toggle("kar--baz", isOpen);
  if (childForm) {
    childForm.classList.toggle("kar--baz", isOpen);
    // اگر بستیم و ورودی خالیه، پاک کن
    if (!isOpen) {
      const inp = childForm.querySelector(".afzoodan-matn");
      if (inp && !inp.value.trim()) inp.value="";
    } else {
      setTimeout(()=> childForm.querySelector(".afzoodan-matn")?.focus(), 50);
    }
  }
  const icon = li.querySelector(".zir-bazkon .ikon");
  if (icon) icon.style.transform = isOpen ? "rotate(90deg)" : "";
}

// --- سابمیت همه فرم‌های زیرهدف (ریشه و فرزند) با delegation ---
document.addEventListener("submit", async (rooydad) => {
  const form = rooydad.target.closest(".zir-afzoodan");
  if (!form) return;
  rooydad.preventDefault();
  const kart = form.closest(".hadaf-kart");
  if (!kart) return;
  const vorodi = form.querySelector(".afzoodan-matn");
  const onvan = vorodi.value.trim();
  if (!onvan) {
    // اگر خالی سابمیت شد، ببندش
    const pid = form.dataset.parent;
    if (pid) {
      form.classList.remove("kar--baz");
      const pLi = kart.querySelector(`.kar[data-zir="${pid}"]`);
      const lst = kart.querySelector(`.zir-children[data-parent="${pid}"]`);
      // اگر لیست خالی بود و تازه ساخته بودیم، ببند
      const isEmpty = lst && lst.children.length===0;
      if (isEmpty) {
        if (pLi) pLi.classList.remove("kar--baz");
        if (lst) lst.classList.remove("kar--baz");
      }
    }
    return;
  }
  const parentId = form.dataset.parent || null;
  const payload = parentId ? { onvan, parent_id: parseInt(parentId,10) } : { onvan };
  let j;
  try {
    j = await beferest(`/api/hadaf/${kart.dataset.id}/zir`, payload);
  } catch(e){
    j = { ok:false, khata:"خطا در ارتباط" };
  }
  if (!j.ok) {
    vorodi.placeholder = j.khata || "خطا";
    vorodi.value="";
    // اگر ستون parent_id هنوز روی سرور نیست، خطا می‌دهد - به کاربر بگو
    if (j.khata && j.khata.includes("parent_id")) {
      alert("دیتابیس هنوز به‌روز نشده — لطفا یک بار صفحه را رفرش کن یا بگو تا چک کنم");
    }
    return;
  }
  if (parentId) {
    let list = kart.querySelector(`.zir-children[data-parent="${parentId}"]`);
    let cForm = kart.querySelector(`.zir-afzoodan--child[data-parent="${parentId}"]`);
    const parentLi = kart.querySelector(`.kar[data-zir="${parentId}"]`);
    // اگر نداشتیم، بساز (حالت اولین فرزند بدون کلیک +)
    if (!list || !cForm) {
      const ensured = ensureChildContainers(kart, parentLi, parentId);
      list = ensured.list; cForm = ensured.form;
    }
    if (list) {
      list.appendChild(sakhtan_zir(j.id, onvan, parentId));
      list.classList.add("kar--baz");
      if (parentLi) parentLi.classList.add("kar--baz","kar--darad-children");
      const sh = parentLi ? parentLi.querySelector(".zir-shomar") : null;
      if (sh) sh.textContent = String(list.children.length);
      if (cForm) cForm.classList.add("kar--baz");
    }
  } else {
    const rootList = kart.querySelector(".zirha--root");
    if (rootList) rootList.appendChild(sakhtan_zir(j.id, onvan, null));
    else {
      const fallback = kart.querySelector(".zirha");
      if (fallback) fallback.appendChild(sakhtan_zir(j.id, onvan, null));
    }
  }
  vorodi.value = "";
  // فوکوس را نگه دار برای افزودن سریع بعدی (فقط برای فرزند)
  if (parentId) {
    vorodi.focus();
  }
  beroozresani_amar(kart, j.amar);
});

document.addEventListener("click", async (rooydad) => {
  const kart = rooydad.target.closest(".hadaf-kart");
  if (!kart) {
    // کلیک بیرون همه کارت‌ها: همه فرم‌های خالی فرزند را ببند
    document.querySelectorAll(".zir-afzoodan--child.kar--baz").forEach(f=>{
      const inp=f.querySelector(".afzoodan-matn");
      if(inp && !inp.value.trim()){
        f.classList.remove("kar--baz");
        const pid=f.dataset.parent;
        const lst=document.querySelector(`.zir-children[data-parent="${pid}"]`);
        const pLi=document.querySelector(`.kar[data-zir="${pid}"]`);
        if(lst && lst.children.length===0){
          lst.classList.remove("kar--baz");
          if(pLi) pLi.classList.remove("kar--baz");
        }
      }
    });
    return;
  }

  // دکمه + زیردسته: باز/بسته کردن فرم زیردسته (حتی اگر اولین فرزند باشد)
  const addChildBtn = rooydad.target.closest(".zir-afzoodan-children");
  if (addChildBtn) {
    const pid = addChildBtn.dataset.parent;
    const parentLi = kart.querySelector(`.kar[data-zir="${pid}"]`);
    const ensured = ensureChildContainers(kart, parentLi, pid);
    const list = ensured.list;
    const form = ensured.form;
    const isOpen = parentLi.classList.contains("kar--baz");
    if (isOpen) {
      // اگر باز بود و ورودی خالیه، ببند
      const inp = form.querySelector(".afzoodan-matn");
      if (inp && !inp.value.trim()) {
        parentLi.classList.remove("kar--baz");
        list.classList.remove("kar--baz");
        form.classList.remove("kar--baz");
        // اگر هیچ فرزندی ندارد، آیکن را به حالت اول برگردان (اختیاری)
      } else {
        form.querySelector(".afzoodan-matn")?.focus();
      }
    } else {
      parentLi.classList.add("kar--baz");
      list.classList.add("kar--baz");
      form.classList.add("kar--baz");
      setTimeout(()=> form.querySelector(".afzoodan-matn")?.focus(), 50);
    }
    return;
  }

  const li = rooydad.target.closest(".kar");
  if (li) {
    const zirId = li.dataset.zir;
    if (rooydad.target.closest(".zir-tik")) {
      const j = await beferest(`/api/zir/${zirId}/tik`);
      if (!j.ok) return;
      li.classList.toggle("kar--shode", j.zade);
      if (j.ancestors && Array.isArray(j.ancestors)) {
        j.ancestors.forEach(a=>{
          const pLi = kart.querySelector(`.kar[data-zir="${a.id}"]`);
          if(pLi) pLi.classList.toggle("kar--shode", a.zade);
        });
      }
      beroozresani_amar(kart, j.amar);
      return;
    }
    if (rooydad.target.closest(".zir-hazf")) {
      const j = await beferest(`/api/zir/${zirId}/hazf`);
      if (!j.ok) return;
      const childList = kart.querySelector(`.zir-children[data-parent="${zirId}"]`);
      const childForm = kart.querySelector(`.zir-afzoodan--child[data-parent="${zirId}"]`);
      if (childList) childList.remove();
      if (childForm) childForm.remove();
      const wasChild = li.dataset.parent;
      li.remove();
      if (wasChild) {
        const pLi = kart.querySelector(`.kar[data-zir="${wasChild}"]`);
        const pList = kart.querySelector(`.zir-children[data-parent="${wasChild}"]`);
        if (pLi) {
          const cnt = pList ? pList.children.length : 0;
          const sh = pLi.querySelector(".zir-shomar");
          if (sh) sh.textContent = String(cnt);
          if (cnt===0) {
            pLi.classList.remove("kar--darad-children","kar--baz");
            const b = pLi.querySelector(".zir-bazkon");
            if(b) {
              const spacer=document.createElement("span");
              spacer.style.cssText="width:26px; flex:0 0 26px;";
              b.replaceWith(spacer);
            }
            if(sh) sh.remove();
            if(pList) pList.remove();
            const pf=kart.querySelector(`.zir-afzoodan--child[data-parent="${wasChild}"]`);
            if(pf) pf.remove();
          }
        }
      }
      beroozresani_amar(kart, j.amar);
      return;
    }
    if (li.classList.contains("kar--zir") || li.classList.contains("kar--child")) {
      if (rooydad.target.closest(".zir-bazkon") || rooydad.target.closest(".kar-onvan")) {
        toggleAccordion(li);
        return;
      }
      if (!rooydad.target.closest("button")) {
        // فقط اگرchildren دارد، کلیک روی ردیف باز کند
        const hasChildren = li.classList.contains("kar--darad-children") || kart.querySelector(`.zir-children[data-parent="${li.dataset.zir}"]`);
        if (hasChildren) {
          toggleAccordion(li);
          return;
        }
      }
    }
    if (rooydad.target.closest(".zir-bazkon")) {
      const pLi = rooydad.target.closest(".kar");
      if (pLi) toggleAccordion(pLi);
      return;
    }
    return;
  }

  if (rooydad.target.closest(".hadaf-arshiv")) {
    const j = await beferest(`/api/hadaf/${kart.dataset.id}/arshiv`);
    if (!j.ok) return;
    kart.remove();
    return;
  }
  if (rooydad.target.closest(".hadaf-hazf")) {
    if (!confirm("این هدف و همه زیرهدف‌هایش حذف شود؟")) return;
    const j = await beferest(`/api/hadaf/${kart.dataset.id}/hazf`);
    if (!j.ok) return;
    kart.remove();
    return;
  }
});

// ESC و کلیک بیرون برای بستن فرم خالی
document.addEventListener("keydown", (e)=>{
  if (e.key==="Escape") {
    document.querySelectorAll(".zir-afzoodan--child.kar--baz").forEach(f=>{
      const inp=f.querySelector(".afzoodan-matn");
      if(inp && !inp.value.trim()){
        f.classList.remove("kar--baz");
        const pid=f.dataset.parent;
        const lst=document.querySelector(`.zir-children[data-parent="${pid}"]`);
        const pLi=document.querySelector(`.kar[data-zir="${pid}"]`);
        if(lst && lst.children.length===0){
          lst.classList.remove("kar--baz");
          if(pLi) pLi.classList.remove("kar--baz");
        }
        inp.blur();
      }
    });
  }
});
// اگر فوکوس از فرم خالی رفت بیرون، بعد از کمی ببند
document.addEventListener("focusout", (e)=>{
  const form = e.target.closest(".zir-afzoodan--child");
  if (!form) return;
  setTimeout(()=>{
    if (!form.contains(document.activeElement)) {
      const inp=form.querySelector(".afzoodan-matn");
      if(inp && !inp.value.trim() && form.classList.contains("kar--baz")){
        // اگر هنوز باز است و خالیه، ببند (فقط اگر کلیک بیرون بود)
        // اجازه می‌دهیم کاربر دوباره + بزند تا باز شود
        // اینجا نبندیم خودکار - فقط با ESC یا کلیک بیرون
      }
    }
  }, 150);
});

requestAnimationFrame(() => {
  document.querySelectorAll(".hadaf-por").forEach((n) => {
    n.style.width = n.dataset.darsad + "%";
  });
});

document.getElementById("dokme-tam").addEventListener("click", async () => {
  const shakhe = document.documentElement;
  const jadid = shakhe.dataset.tam === "dark" ? "light" : "dark";
  shakhe.dataset.tam = jadid;
  await beferest("/api/tam", { tam: jadid });
});
