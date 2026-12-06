requestAnimationFrame(() => {
  document.querySelectorAll("[data-darsad]").forEach(n => {
    n.style.width = n.dataset.darsad + "%";
  });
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


document.querySelectorAll(".gharardad-natije").forEach((dokme) => {
  dokme.addEventListener("click", async () => {
    const pasokh = await fetch("/api/gharardad/natije", {
      method: "POST",
      headers: { "Content-Type": "application/json" },
      body: JSON.stringify({ natije: dokme.dataset.natije }),
    });
    const j = await pasokh.json();
    if (!j.ok) {
      alert(j.khata || "خطا");
      return;
    }
    location.reload();
  });
});