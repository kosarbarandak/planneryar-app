document.querySelectorAll(".riz").forEach(r => {
  if (r.classList.contains("riz--zade")) {
    r.style.background = r.dataset.rang;
  }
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


requestAnimationFrame(() => {
  document.querySelectorAll("[data-darsad]").forEach(n => {
    n.style.width = n.dataset.darsad + "%";
  });
});