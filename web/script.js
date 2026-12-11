// 1. Aliran angin halus & partikel udara latar belakang hero (tanpa mouse tracking)
(function initSoftWindBackdrop() {
  const canvas = document.getElementById("wind-bg");
  if (!canvas) return;
  const ctx = canvas.getContext("2d");
  if (!ctx) return;

  const reducedMotion = matchMedia("(prefers-reduced-motion: reduce)").matches;
  const palette = ["#0ea5e9", "#38bdf8", "#2563eb", "#7dd3fc", "#60a5fa"];

  const streams = [
    { yFrac: 0.16, speed: 95,  len: 260, amp: 14, freq: 0.005,  width: 1.5, alpha: 0.26, color: "14, 165, 233", offset: 0.10, curl: true },
    { yFrac: 0.34, speed: 120, len: 300, amp: 16, freq: 0.0044, width: 1.3, alpha: 0.18, color: "56, 189, 248", offset: 0.56, curl: false },
    { yFrac: 0.58, speed: 105, len: 250, amp: 14, freq: 0.0052, width: 1.4, alpha: 0.20, color: "37, 99, 235",  offset: 0.30, curl: true },
    { yFrac: 0.78, speed: 130, len: 310, amp: 18, freq: 0.0046, width: 1.6, alpha: 0.24, color: "14, 165, 233", offset: 0.74, curl: false }
  ];

  let width = 0;
  let height = 0;
  let motes = [];

  function build() {
    const dpr = Math.min(window.devicePixelRatio || 1, 2);
    const rect = canvas.parentElement.getBoundingClientRect();
    width = rect.width;
    height = rect.height;

    canvas.width = Math.max(1, Math.floor(width * dpr));
    canvas.height = Math.max(1, Math.floor(height * dpr));
    ctx.setTransform(dpr, 0, 0, dpr, 0, 0);

    const count = width < 640 ? 22 : 38;
    motes = [];
    for (let i = 0; i < count; i++) {
      const s1 = Math.abs(Math.sin((i + 1) * 91.7) * 10000) % 1;
      const s2 = Math.abs(Math.sin((i + 1) * 47.3) * 10000) % 1;
      const s3 = Math.abs(Math.sin((i + 1) * 17.9) * 10000) % 1;
      motes.push({
        startX: s1,
        yFrac: 0.08 + s2 * 0.82,
        speed: 28 + s3 * 46,
        amp: 8 + s1 * 15,
        freq: 0.0045 + s2 * 0.0045,
        size: 1.3 + s3 * 2.1,
        alpha: 0.16 + s1 * 0.32,
        phase: s2 * Math.PI * 2,
        color: palette[i % palette.length]
      });
    }
  }

  function render(timeMs) {
    const t = timeMs * 0.001;
    ctx.clearRect(0, 0, width, height);

    ctx.lineCap = "round";
    for (let i = 0; i < streams.length; i++) {
      const s = streams[i];
      const span = width + s.len * 1.4;
      const headX = ((t * s.speed + s.offset * span) % span) - s.len * 0.2;
      const tailX = headX - s.len;
      const baseY = s.yFrac * height;
      const phase = t * 0.95 + i * 1.6;

      const waveY = (x) => baseY + Math.sin(x * s.freq - phase) * s.amp;
      const grad = ctx.createLinearGradient(tailX, baseY, headX, baseY);
      grad.addColorStop(0, `rgba(${s.color}, 0)`);
      grad.addColorStop(0.3, `rgba(${s.color}, ${s.alpha * 0.55})`);
      grad.addColorStop(0.72, `rgba(${s.color}, ${s.alpha})`);
      grad.addColorStop(1, `rgba(${s.color}, 0)`);

      ctx.strokeStyle = grad;
      ctx.lineWidth = s.width;
      ctx.beginPath();
      const steps = 24;
      for (let p = 0; p <= steps; p++) {
        const px = tailX + (s.len * p) / steps;
        const py = waveY(px);
        if (p === 0) ctx.moveTo(px, py);
        else ctx.lineTo(px, py);
      }
      if (s.curl) {
        const endY = waveY(headX);
        ctx.quadraticCurveTo(headX + 10, endY - 3, headX + 4, endY - 12);
      }
      ctx.stroke();
    }

    const pad = 36;
    const span = width + pad * 2;
    for (let i = 0; i < motes.length; i++) {
      const m = motes[i];
      const x = ((t * m.speed + m.startX * span) % span) - pad;
      const y = m.yFrac * height + Math.sin(x * m.freq - t * 1.2 + m.phase) * m.amp;
      const edgeFade = Math.sin(Math.max(0, Math.min(1, x / Math.max(width, 1))) * Math.PI);
      const breath = 0.65 + 0.35 * Math.sin(t * 1.8 + m.phase);

      ctx.globalAlpha = m.alpha * edgeFade * breath;
      ctx.fillStyle = m.color;
      ctx.beginPath();
      ctx.arc(x, y, m.size * (0.75 + 0.45 * breath), 0, Math.PI * 2);
      ctx.fill();
    }
    ctx.globalAlpha = 1;
  }

  let rafId = 0;
  function loop(now) {
    if (!document.hidden) render(now);
    rafId = requestAnimationFrame(loop);
  }

  build();
  if (reducedMotion) {
    render(2400);
  } else {
    rafId = requestAnimationFrame(loop);
  }

  let resizeTimer = 0;
  window.addEventListener("resize", () => {
    clearTimeout(resizeTimer);
    resizeTimer = setTimeout(() => {
      build();
      if (reducedMotion) render(2400);
    }, 120);
  });

  window.addEventListener("beforeunload", () => cancelAnimationFrame(rafId));
})();

// 2. Highlight link navbar aktif mengikuti posisi scroll
(function initActiveNav() {
  const links = [...document.querySelectorAll("nav .nav-links a")];
  const sections = links
    .map(a => document.querySelector(a.getAttribute("href")))
    .filter(Boolean);
  if (!sections.length || !("IntersectionObserver" in window)) return;

  const observer = new IntersectionObserver((entries) => {
    for (const entry of entries) {
      if (!entry.isIntersecting) continue;
      const id = `#${entry.target.id}`;
      links.forEach(a => a.classList.toggle("active", a.getAttribute("href") === id));
    }
  }, { rootMargin: "-35% 0px -55% 0px" });

  sections.forEach(sec => observer.observe(sec));
})();

// 3. Animasi teks mengetik di hero
const kalimat = [
  "di-generate otomatis oleh Bash script.",
  "ditarik terjadwal dari API kualitas udara.",
  "dicadangkan aman dengan rsync via SSH.",
  "di-deploy otomatis lewat Git Hook."
];
const typedEl = document.getElementById("typed");
if (typedEl && !matchMedia("(prefers-reduced-motion: reduce)").matches) {
  let k = 0, i = 0, hapus = false;
  (function ketik() {
    const teks = kalimat[k];
    i += hapus ? -1 : 1;
    typedEl.textContent = teks.slice(0, i);
    let jeda = hapus ? 30 : 62;
    if (!hapus && i === teks.length) {
      hapus = true;
      jeda = 1700;
    } else if (hapus && i === 0) {
      hapus = false;
      k = (k + 1) % kalimat.length;
    }
    setTimeout(ketik, jeda);
  })();
}

// 4. Sinkronisasi ringan jika file CSV di server diperbarui saat tab sedang terbuka
//    (Konten utama sudah di-generate statis oleh scripts/generate_web.sh di sisi Bash)
async function cekCsv(nama, wajibAngka = false) {
  try {
    const r = await fetch(`data/${nama}.csv`, { cache: "no-store" });
    if (!r.ok) return null;
    const mentah = (await r.text()).trim().split(/\r?\n/).slice(1).filter(Boolean);
    if (!mentah.length) return null;
    const baris = mentah.map(b => b.split(",").map(s => s.trim()));
    const valid = baris.every(cols => {
      if (cols.length < 2 || !cols[0]) return false;
      if (wajibAngka) {
        const n = Number(cols[1]);
        return !Number.isNaN(n) && n >= 0;
      }
      return true;
    });
    return valid ? baris : null;
  } catch {
    return null;
  }
}

function buat(tag, kelas, teks) {
  const e = document.createElement(tag);
  if (kelas) e.className = kelas;
  if (teks !== undefined) e.textContent = teks;
  return e;
}

function kelasBarLog(kode) {
  const s = String(kode).trim();
  if (s.startsWith("2")) return "bar is-ok";
  if (s.startsWith("3")) return "bar is-info";
  if (s.startsWith("4")) return "bar is-warn";
  if (s.startsWith("5")) return "bar is-err";
  return "bar";
}

function renderBar(id, baris, tipe) {
  const target = document.getElementById(id);
  const statEl = document.getElementById(`${id}-stat`);
  if (!target || !baris) return;

  const nilaiList = baris.map(b => Number(b[1]) || 0);
  const max = Math.max(...nilaiList, 1);
  if (statEl) {
    statEl.textContent = tipe === "log"
      ? `${nilaiList.reduce((a, b) => a + b, 0)} request`
      : `Tertinggi ${max}`;
  }

  target.replaceChildren(...baris.map(([label, nilai]) => {
    const num = Number(nilai) || 0;
    const row = buat("div", "row");
    const track = buat("div", "track");
    const bar = buat("span", tipe === "log" ? kelasBarLog(label) : "bar");
    bar.style.width = `${(num / max) * 100}%`;
    track.append(bar);
    row.append(buat("span", "row-label", label), track, buat("span", "row-val", String(nilai)));
    return row;
  }));
}

async function segarkanJikaAdaCsvBaru() {
  const [status, api, log] = await Promise.all([
    cekCsv("status", false),
    cekCsv("api", true),
    cekCsv("log", true)
  ]);

  if (status) {
    const cardsEl = document.getElementById("cards");
    if (cardsEl) {
      cardsEl.replaceChildren(...status.map(([k, v], idx) => {
        const c = buat("div", "card glass");
        c.append(buat("span", "card-index", `0${idx + 1}`), buat("small", "", k), buat("b", "", v));
        return c;
      }));
    }
  }
  if (api) renderBar("api", api, "api");
  if (log) renderBar("log", log, "log");

  const aktif = [status, api, log].filter(Boolean).length;
  if (aktif === 3) {
    const modeEl = document.getElementById("mode");
    if (modeEl) {
      modeEl.className = "badge is-live";
      modeEl.replaceChildren(
        buat("span", "status-dot"),
        buat("span", "", "Data asli dari pipeline aktif (Bash HTML)")
      );
    }
  }
}

// Jalankan penyegaran latar belakang tiap 60 detik bila disajikan lewat HTTP/Apache
if (location.protocol.startsWith("http")) {
  setInterval(segarkanJikaAdaCsvBaru, 60000);
}
