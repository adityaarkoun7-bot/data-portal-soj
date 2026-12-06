// 1. Animasi teks mengetik
const kalimat = ["ditarik otomatis.", "dibersihkan dengan Bash.", "dicadangkan dengan aman.", "tampil di Apache."];
const el = document.getElementById("typed");
if (!matchMedia("(prefers-reduced-motion: reduce)").matches) {
  let k = 0, i = 0, hapus = false;
  (function ketik() {
    const teks = kalimat[k];
    i += hapus ? -1 : 1;
    el.textContent = teks.slice(0, i);
    let jeda = hapus ? 35 : 70;
    if (!hapus && i === teks.length) { hapus = true; jeda = 1600; }
    else if (hapus && i === 0) { hapus = false; k = (k + 1) % kalimat.length; }
    setTimeout(ketik, jeda);
  })();
}

// 2. Data contoh, dipakai kalau file CSV belum ada
const contoh = {
  status: [["Koneksi","Online"],["Update terakhir","05-12-2026 20:00"],["CPU","18%"],["Backup","Berhasil"]],
  api: [["Item A",42],["Item B",67],["Item C",30],["Item D",55]],
  log: [["200",128],["304",36],["404",9],["500",2]]
};

// 3. Baca CSV (baris pertama = judul kolom, 2 kolom, isi tanpa koma)
async function baca(nama) {
  try {
    const r = await fetch(`data/${nama}.csv`, { cache: "no-store" });
    if (!r.ok) throw new Error();
    const baris = (await r.text()).trim().split(/\r?\n/).slice(1).map(b => b.split(",").map(s => s.trim()));
    if (!baris.length) throw new Error();
    return { baris, asli: true };
  } catch {
    return { baris: contoh[nama], asli: false };
  }
}

function buat(tag, kelas, teks) {
  const e = document.createElement(tag);
  if (kelas) e.className = kelas;
  if (teks !== undefined) e.textContent = teks;
  return e;
}

function grafik(id, baris) {
  const max = Math.max(...baris.map(b => Number(b[1]) || 0), 1);
  document.getElementById(id).replaceChildren(...baris.map(([label, nilai]) => {
    const row = buat("div", "row"), track = buat("div", "track"), bar = buat("span", "bar");
    bar.style.width = ((Number(nilai) || 0) / max * 100) + "%";
    track.append(bar);
    row.append(buat("span", "", label), track, buat("span", "", nilai));
    return row;
  }));
}

async function muat() {
  const [status, api, log] = await Promise.all(["status", "api", "log"].map(baca));
  document.getElementById("cards").replaceChildren(...status.baris.map(([k, v]) => {
    const c = buat("div", "card");
    c.append(buat("small", "", k), buat("b", "", v));
    return c;
  }));
  grafik("api", api.baris);
  grafik("log", log.baris);
  const jumlah = [status, api, log].filter(d => d.asli).length;
  document.getElementById("mode").textContent =
    jumlah === 3 ? "● Data asli dari pipeline" :
    jumlah === 0 ? "Menampilkan DATA CONTOH" : "Sebagian masih DATA CONTOH";
}
muat();
setInterval(muat, 60000); // muat ulang data tiap 1 menit
