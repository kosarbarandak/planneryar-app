/**
 * agent.js — اجنت پلنریار (فایل جدا)
 * مسیر: src/P_project/static/js/agent.js  یا  static/js/agent.js روی سرور
 * API: /api/agent/pishnahad, /api/agent/chat, /api/agent/tarikhche, /api/agent/hazf_hame
 */
(function () {
  "use strict";

  const API_PISH = "/api/agent/pishnahad";
  const API_CHAT = "/api/agent/chat";
  const API_TARIKH = "/api/agent/tarikhche";
  const API_HAZF = "/api/agent/hazf_hame";

  const MAP = {
    negahban_mali: { href: "/mali", icon: "💰" },
    hamrah_period: { href: "/period", icon: "🌸" },
    yadavar: { href: "/barname", icon: "📅" },
    pishnahad_roozane: { href: "/", icon: "✨" },
  };

  function el(id) { return document.getElementById(id); }

  function safeFetch(url, opts) {
    return fetch(url, Object.assign({ credentials: "same-origin", headers: { "Content-Type": "application/json" } }, opts || {}));
  }

  function escapeHtml(s) {
    return String(s || "").replace(/&/g, "&amp;").replace(/</g, "&lt;").replace(/>/g, "&gt;").replace(/"/g, "&quot;");
  }

  function renderCards(list) {
    const box = el("agent-cards");
    if (!box) return;
    box.innerHTML = "";
    if (!list || !list.length) {
      box.innerHTML = '<p class="tanzim-tozih" style="font-size:11px;color:var(--matn-2)">فعلاً پیشنهاد خاصی نیست — کارت بزن یا عادت بساز تا همراه پیشنهاد بده.</p>';
      return;
    }
    list.forEach(function (it) {
      const meta = MAP[it.daste] || { href: "/", icon: "•" };
      const card = document.createElement("article");
      card.className = "jabe agent-card";
      card.style.cssText = "display:flex;gap:10px;align-items:center;padding:12px 14px;margin-bottom:10px;border-radius:14px";
      card.innerHTML =
        '<span style="font-size:18px;flex:0 0 auto">' + meta.icon + '</span>' +
        '<p style="flex:1;margin:0;line-height:1.9;font-size:12.5px;color:var(--matn)">' + escapeHtml(it.onvan) + '</p>' +
        '<a class="bazeh-dokme" href="' + meta.href + '" style="flex:0 0 auto;font-size:11px">برو</a>';
      box.appendChild(card);
    });
  }

  function loadPishnahad() {
    safeFetch(API_PISH)
      .then(function (r) { return r.json(); })
      .then(function (j) {
        if (j && j.ok) renderCards(j.pishnahadha);
        else renderCards([]);
      })
      .catch(function () { renderCards([]); });
  }

  // ---- چت ----
  function appendLog(who, text) {
    const log = el("agent-chat-log");
    if (!log) return;
    const row = document.createElement("div");
    row.style.cssText = "padding:8px 10px;border-radius:10px;margin:6px 0;line-height:1.9;font-size:12px;max-width:88%";
    if (who === "me") {
      row.style.cssText += ";margin-left:auto;background:var(--asli,#7c5cff);color:#fff";
    } else {
      row.style.cssText += ";background:var(--sath-2,#f3f4f6);color:var(--matn,#111)";
      row.style.border = "1px solid var(--khat, #e5e7eb)";
    }
    row.textContent = text;
    log.appendChild(row);
    log.scrollTop = log.scrollHeight;
  }

  function sendChat() {
    const inp = el("agent-chat-input");
    const btn = el("agent-chat-send");
    if (!inp || !btn) return;
    const payam = inp.value.trim();
    if (!payam) return;
    if (payam.length > 500) { alert("پیام طولانیه"); return; }
    appendLog("me", payam);
    inp.value = "";
    btn.disabled = true;
    btn.textContent = "…";
    safeFetch(API_CHAT, { method: "POST", body: JSON.stringify({ payam: payam }) })
      .then(function (r) { return r.json().then(function (j) { return { ok: r.ok, j: j }; }); })
      .then(function (res) {
        if (res.j && res.j.matn) appendLog("agent", res.j.matn);
        else if (res.j && res.j.khata) appendLog("agent", res.j.khata);
        else appendLog("agent", "خطا در پاسخ");
        loadTarikhche();
      })
      .catch(function () { appendLog("agent", "ارتباط برقرار نشد"); })
      .finally(function () { btn.disabled = false; btn.textContent = "ارسال"; });
  }

  function bindChat() {
    const inp = el("agent-chat-input");
    const btn = el("agent-chat-send");
    const form = el("agent-chat-form");
    if (!inp || !btn) return;
    if (form) {
      form.addEventListener("submit", function (e) { e.preventDefault(); sendChat(); });
    } else {
      btn.addEventListener("click", sendChat);
      inp.addEventListener("keydown", function (e) { if (e.key === "Enter") { e.preventDefault(); sendChat(); } });
    }
  }

  // ---- بایگانی ----
  function renderTarikhche(rows) {
    const box = el("agent-tarikhche-list");
    const wrap = el("agent-tarikhche");
    const count = el("agent-tarikhche-count");
    if (!box) return;
    box.innerHTML = "";
    if (count) count.textContent = rows ? rows.length : 0;
    if (!rows || !rows.length) {
      box.innerHTML = '<p class="tanzim-tozih" style="font-size:11px;color:var(--matn-2)">هنوز سوالی نپرسیدی — اولین سوال را بالا بپرس</p>';
      if (wrap) wrap.style.display = "";
      return;
    }
    if (wrap) wrap.style.display = "";
    rows.forEach(function (r) {
      const item = document.createElement("div");
      item.style.cssText = "border:1px solid var(--khat,#e5e7eb);border-radius:12px;padding:10px 12px;margin-bottom:8px;background:var(--sath-2)";
      item.innerHTML =
        '<div style="font-size:11px;color:var(--matn-2);margin-bottom:4px">' + escapeHtml(r.tarikh) + ' · ' + escapeHtml(r.manba) + '</div>' +
        '<div style="font-size:12px;color:var(--matn);margin-bottom:4px"><b>پرسیدی:</b> ' + escapeHtml(r.payam) + '</div>' +
        '<div style="font-size:12px;color:var(--matn);line-height:1.9"><b>جواب:</b> ' + escapeHtml(r.pasokh) + '</div>';
      box.appendChild(item);
    });
  }

  function loadTarikhche() {
    safeFetch(API_TARIKH)
      .then(function (r) { return r.json(); })
      .then(function (j) {
        if (j && j.ok) renderTarikhche(j.tarikhche);
        else renderTarikhche([]);
      })
      .catch(function () { renderTarikhche([]); });
  }

  function hazfHame() {
    if (!confirm("همه تاریخچه حذف شود؟")) return;
    const btn = el("agent-hazf-hame");
    if (btn) { btn.disabled = true; btn.textContent = "…"; }
    safeFetch(API_HAZF, { method: "POST", body: JSON.stringify({}) })
      .then(function (r) { return r.json(); })
      .then(function (j) {
        if (j && j.ok) {
          loadTarikhche();
          const log = el("agent-chat-log");
          if (log) log.innerHTML = "";
        } else alert(j.khata || "خطا");
      })
      .catch(function () { alert("ارتباط برقرار نشد"); })
      .finally(function () { if (btn) { btn.disabled = false; btn.textContent = "حذف همه"; } });
  }

  function openModal(){ const m=el("agent-modal"); if(!m) return; m.hidden=false; m.setAttribute("aria-hidden","false"); document.body.style.overflow="hidden"; loadPishnahad(); loadTarikhche(); }
  function closeModal(){ const m=el("agent-modal"); if(!m) return; m.hidden=true; m.setAttribute("aria-hidden","true"); document.body.style.overflow=""; }

  function bindAgentUI(){
    bindChat();
    const ref = el("agent-refresh");
    if (ref) ref.addEventListener("click", function () { loadPishnahad(); loadTarikhche(); });
    const hazf = el("agent-hazf-hame");
    if (hazf) hazf.addEventListener("click", hazfHame);
    const tog = el("agent-tarikhche-toggle");
    if (tog) tog.addEventListener("click", function () {
      const box = el("agent-tarikhche");
      if (!box) return;
      const isHidden = box.style.display === "none";
      box.style.display = isHidden ? "" : "none";
      tog.textContent = isHidden ? "پنهان کردن" : "نمایش بایگانی";
      if (isHidden) loadTarikhche();
    });
    const sticker = el("agent-sticker");
    const modal = el("agent-modal");
    const closeBtn = el("agent-modal-close");
    const backdrop = el("agent-modal-backdrop");
    if (sticker && modal) sticker.addEventListener("click", openModal);
    else if (sticker) sticker.addEventListener("click", function(){ alert("پنجره اجنت یافت نشد"); });
    if (closeBtn) closeBtn.addEventListener("click", closeModal);
    if (backdrop) backdrop.addEventListener("click", closeModal);
    document.addEventListener("keydown", function(e){ if(e.key==="Escape"){ const m=el("agent-modal"); if(m && !m.hidden) closeModal(); }});
  }
  if (document.readyState === "loading") {
    document.addEventListener("DOMContentLoaded", function () { loadPishnahad(); loadTarikhche(); bindAgentUI(); });
  } else {
    loadPishnahad(); loadTarikhche(); bindAgentUI();
  }

  window.PlannerAgent = { loadPishnahad: loadPishnahad, loadTarikhche: loadTarikhche, sendChat: sendChat };
})();
