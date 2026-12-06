async function beferest(masir, badan){
  const r=await fetch(masir,{method:"POST",headers:{"Content-Type":"application/json"},body:JSON.stringify(badan||{})});
  return r.json();
}
document.getElementById("afzoodan-monasebat")?.addEventListener("submit", async e=>{
  e.preventDefault();
  const onvan=document.getElementById("mon-onvan").value.trim();
  const rooz=document.getElementById("mon-rooz").value;
  const mah=document.getElementById("mon-mah").value;
  const saat=document.getElementById("mon-saat").value.trim();
  if(!onvan){ alert("دلیل مناسبت را بنویس"); return; }
  if(!rooz||!mah){ alert("روز و ماه را انتخاب کن"); return; }
  const j=await beferest("/api/monasebat/afzoodan",{onvan, rooz, mah, saat});
  if(!j.ok){ alert(j.khata||"خطا"); return; }
  location.reload();
});
document.addEventListener("click", async e=>{
  const li=e.target.closest(".emtehan-item");
  if(!li) return;
  if(e.target.closest(".mon-hazf")){
    if(!confirm("این مناسبت حذف شود؟")) return;
    const j=await beferest(`/api/monasebat/${li.dataset.id}/hazf`);
    if(!j.ok) return;
    li.remove();
    return;
  }
  if(e.target.closest(".mon-virayesh")){
    document.getElementById("mon-edit-id").value=li.dataset.id;
    const onvan=li.querySelector(".kar-onvan")?.textContent.trim()||"";
    document.getElementById("mon-edit-onvan").value=onvan;
    document.getElementById("mon-edit-rooz").value=li.dataset.rooz||"";
    document.getElementById("mon-edit-mah").value=li.dataset.mah||"";
    document.getElementById("mon-edit-saat").value=li.dataset.saat||"";
    document.getElementById("mon-edit-overlay").classList.add("open");
  }
});
function closeMonEdit(){ document.getElementById("mon-edit-overlay").classList.remove("open"); }
async function saveMonEdit(){
  const id=document.getElementById("mon-edit-id").value;
  const onvan=document.getElementById("mon-edit-onvan").value.trim();
  const rooz=document.getElementById("mon-edit-rooz").value;
  const mah=document.getElementById("mon-edit-mah").value;
  const saat=document.getElementById("mon-edit-saat").value.trim();
  if(!onvan){ alert("دلیل خالی است"); return; }
  const j=await beferest(`/api/monasebat/${id}/virayesh`,{onvan, rooz, mah, saat});
  if(!j.ok){ alert(j.khata||"خطا"); return; }
  location.reload();
}
document.addEventListener("click", e=>{
  if(e.target.id==="mon-edit-overlay") closeMonEdit();
});
document.getElementById("dokme-tam")?.addEventListener("click", async ()=>{
  const s=document.documentElement;
  const j=s.dataset.tam==="dark"?"light":"dark";
  s.dataset.tam=j;
  await beferest("/api/tam",{tam:j});
});
