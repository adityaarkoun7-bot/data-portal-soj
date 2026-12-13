#!/usr/bin/env bash
# ==============================================================================
# generate_web.sh — Generator HTML Statis Dashboard Data Portal (DevOps)
# Membaca dataset bersih (status.csv, api.csv, log.csv) menggunakan awk/Bash,
# menyuntikkan ringkasan data, grafik batang, status kesehatan pipeline, dan
# tautan unduh CSV ke web/template.html -> menghasilkan index.html di Apache.
# ==============================================================================
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_DIR="$(cd "${SCRIPT_DIR}/.." && pwd)"
TEMPLATE_FILE="${TEMPLATE_FILE:-${REPO_DIR}/web/template.html}"
WEB_OUT="${WEB_OUT:-/var/www/html}"
LOG_DIR="${LOG_DIR:-${REPO_DIR}/logs}"

# Deteksi otomatis lokasi folder CSV terbaru:
# 1. Variabel DATA_DIR jika diisi manual
# 2. Folder data/clean/latest (konvensi Data Engineer)
# 3. Folder tanggal terbaru data/clean/YYYY-MM-DD/
# 4. Folder data/latest/processed (hasil data_engineer_pipeline.sh)
# 5. Fallback ke ${WEB_OUT}/data atau ${REPO_DIR}/web/data
resolve_data_dir() {
  if [ -n "${DATA_DIR:-}" ] && [ -d "${DATA_DIR}" ]; then
    echo "${DATA_DIR}"
    return
  fi
  if [ -d "${REPO_DIR}/data/clean/latest" ]; then
    echo "${REPO_DIR}/data/clean/latest"
    return
  fi
  if [ -d "${REPO_DIR}/data/clean" ]; then
    local newest
    newest="$(find "${REPO_DIR}/data/clean" -mindepth 1 -maxdepth 1 -type d | sort | tail -n 1 || true)"
    if [ -n "${newest}" ]; then
      echo "${newest}"
      return
    fi
  fi
  # Struktur Data Engineer: data/YYYY-MM-DD/processed/, dengan link data/latest
  if [ -d "${REPO_DIR}/data/latest/processed" ]; then
    echo "${REPO_DIR}/data/latest/processed"
    return
  fi
  if [ -d "${WEB_OUT}/data" ]; then
    echo "${WEB_OUT}/data"
    return
  fi
  echo "${REPO_DIR}/web/data"
}

DATA_SRC="$(resolve_data_dir)"
NOW_HUMAN="$(date '+%d-%m-%Y %H:%M:%S')"
TMP_DIR="$(mktemp -d)"
trap 'rm -rf "${TMP_DIR}"' EXIT

if [ ! -f "${TEMPLATE_FILE}" ]; then
  echo "[ERROR] Template tidak ditemukan: ${TEMPLATE_FILE}" >&2
  exit 1
fi

mkdir -p "${WEB_OUT}/data" "${WEB_OUT}/assets" "${LOG_DIR}"

# Adapter format Data Engineer:
# data_engineer_pipeline.sh menghasilkan summary_latest.csv
# (kolom: source,metric,count,mean,minimum,maximum). Web butuh CSV dua kolom,
# jadi api.csv dan log.csv dibuat dari ringkasan itu jika belum ada.
SUMMARY_SRC="${DATA_SRC}/summary_latest.csv"
if [ -s "${SUMMARY_SRC}" ] && [ -w "${DATA_SRC}" ]; then
    awk -F',' '
      BEGIN {
        print "label,nilai"
        nama["pm2_5"] = "PM2.5 (µg/m³)"; nama["pm10"] = "PM10 (µg/m³)"
        nama["us_aqi"] = "AQI (standar AS)"; nama["european_aqi"] = "AQI (standar Eropa)"
        nama["carbon_monoxide"] = "CO (mg/m³)"; nama["nitrogen_dioxide"] = "NO₂ (µg/m³)"
        nama["sulphur_dioxide"] = "SO₂ (µg/m³)"; nama["ozone"] = "O₃ (µg/m³)"
      }
      { gsub(/\r/, "") }
      $1 == "air_quality" && $4 != "" {
        label = ($2 in nama) ? nama[$2] : $2
        nilai = $4; if ($2 == "carbon_monoxide") nilai = nilai / 1000
        printf "%s,%.1f\n", label, nilai
      }
    ' "${SUMMARY_SRC}" > "${DATA_SRC}/api.csv"
    awk -F',' '
      BEGIN { print "status,jumlah" }
      { gsub(/\r/, "") }
      $1 == "web_access" && $2 ~ /^status_/ { sub(/^status_/, "", $2); print $2 "," $3 }
    ' "${SUMMARY_SRC}" > "${DATA_SRC}/log.csv"
fi

# status.csv ditulis run_pipeline.sh (SysAdmin). Jika belum ada di DATA_SRC,
# pakai yang paling baru dari folder data lain.
if [ ! -s "${DATA_SRC}/status.csv" ] && [ -w "${DATA_SRC}" ]; then
  STATUS_FOUND="$(ls -t "${REPO_DIR}"/data/*/processed/status.csv "${REPO_DIR}"/data/clean/*/status.csv 2>/dev/null | head -n 1 || true)"
  if [ -n "${STATUS_FOUND}" ] && [ "${STATUS_FOUND}" != "${DATA_SRC}/status.csv" ]; then
    cp "${STATUS_FOUND}" "${DATA_SRC}/status.csv"
  fi
fi

# Salin CSV asli dari DATA_SRC ke WEB_OUT/data agar bisa diunduh lewat Web Server
copy_csv_if_exists() {
  local name="$1"
  local src="${DATA_SRC}/${name}.csv"
  local dst="${WEB_OUT}/data/${name}.csv"
  if [ -f "${src}" ] && [ -s "${src}" ]; then
    if [ "$(cd "$(dirname "${src}")" && pwd)/$(basename "${src}")" != "$(cd "$(dirname "${dst}")" && pwd)/$(basename "${dst}")" ]; then
      cp "${src}" "${dst}"
    fi
    return 0
  fi
  return 1
}

LIVE_COUNT=0
STATUS_LIVE=0
API_LIVE=0
LOG_LIVE=0

if copy_csv_if_exists "status"; then STATUS_LIVE=1; LIVE_COUNT=$((LIVE_COUNT + 1)); fi
if copy_csv_if_exists "api";    then API_LIVE=1;    LIVE_COUNT=$((LIVE_COUNT + 1)); fi
if copy_csv_if_exists "log";    then LOG_LIVE=1;    LIVE_COUNT=$((LIVE_COUNT + 1)); fi

# Data contoh fallback jika CSV pipeline belum tersedia
STATUS_CSV="${TMP_DIR}/status.csv"
API_CSV="${TMP_DIR}/api.csv"
LOG_CSV="${TMP_DIR}/log.csv"

if [ "${STATUS_LIVE}" -eq 1 ]; then
  cp "${WEB_OUT}/data/status.csv" "${STATUS_CSV}"
else
  cat << EOF > "${STATUS_CSV}"
kunci,nilai
Koneksi API,Online
Update Terakhir,${NOW_HUMAN}
Kategori Udara,Baik (AQI 38)
Status Backup,Berhasil
EOF
fi

if [ "${API_LIVE}" -eq 1 ]; then
  cp "${WEB_OUT}/data/api.csv" "${API_CSV}"
else
  cat << 'EOF' > "${API_CSV}"
label,nilai
PM2.5 (µg/m³),14.2
PM10 (µg/m³),26.8
NO₂ (µg/m³),18.5
Ozon O₃ (µg/m³),48.0
SO₂ (µg/m³),6.4
Indeks AQI,38
EOF
fi

if [ "${LOG_LIVE}" -eq 1 ]; then
  cp "${WEB_OUT}/data/log.csv" "${LOG_CSV}"
else
  cat << 'EOF' > "${LOG_CSV}"
status,jumlah
200,142
304,38
404,7
500,1
EOF
fi

# 1. Generate badge status kesehatan pipeline
BADGE_FILE="${TMP_DIR}/badge.html"
if [ "${LIVE_COUNT}" -eq 3 ]; then
  cat << 'EOF' > "${BADGE_FILE}"
          <p id="mode" class="badge is-live">
            <span class="status-dot" aria-hidden="true"></span>
            <span>Data asli dari pipeline aktif (Bash HTML)</span>
          </p>
EOF
elif [ "${LIVE_COUNT}" -gt 0 ]; then
  cat << EOF > "${BADGE_FILE}"
          <p id="mode" class="badge">
            <span class="status-dot" aria-hidden="true"></span>
            <span>Sebagian data asli (${LIVE_COUNT}/3 CSV aktif)</span>
          </p>
EOF
else
  cat << 'EOF' > "${BADGE_FILE}"
          <p id="mode" class="badge">
            <span class="status-dot" aria-hidden="true"></span>
            <span>Mode contoh · Menunggu CSV pipeline</span>
          </p>
EOF
fi

# 2. Generate kartu Ringkasan Sistem dari status.csv memakai awk
CARDS_FILE="${TMP_DIR}/cards.html"
awk -F',' '
  function esc(s) {
    gsub(/&/, "\\&amp;", s); gsub(/</, "\\&lt;", s); gsub(/>/, "\\&gt;", s); return s
  }
  NR == 1 { next }
  NF >= 2 {
    gsub(/\r/, "");
    k = $1; v = $2;
    gsub(/^[ \t]+|[ \t]+$/, "", k);
    gsub(/^[ \t]+|[ \t]+$/, "", v);
    if (k == "") next;
    idx++;
    printf "        <div class=\"card glass\"><span class=\"card-index\">%02d</span><small>%s</small><b>%s</b></div>\n", idx, esc(k), esc(v);
  }
' "${STATUS_CSV}" > "${CARDS_FILE}"

# 3. Generate grafik Parameter Kualitas Udara dari api.csv memakai awk
API_CHART_FILE="${TMP_DIR}/api_chart.html"
API_MAX="$(awk -F',' '
  NR == 1 { next }
  NF >= 2 { gsub(/\r/, ""); val = $2 + 0; if (val > m) m = val }
  END { print (m > 0 ? m : 1) }
' "${API_CSV}")"

awk -F',' -v max="${API_MAX}" '
  function esc(s) {
    gsub(/&/, "\\&amp;", s); gsub(/</, "\\&lt;", s); gsub(/>/, "\\&gt;", s); return s
  }
  NR == 1 { next }
  NF >= 2 {
    gsub(/\r/, "");
    lbl = $1; raw = $2;
    gsub(/^[ \t]+|[ \t]+$/, "", lbl);
    gsub(/^[ \t]+|[ \t]+$/, "", raw);
    if (lbl == "") next;
    num = raw + 0;
    pct = (num / max) * 100;
    if (pct < 0) pct = 0;
    if (pct > 100) pct = 100;
    printf "            <div class=\"row\"><span class=\"row-label\">%s</span><div class=\"track\"><span class=\"bar\" style=\"width:%.1f%%\"></span></div><span class=\"row-val\">%s</span></div>\n", esc(lbl), pct, esc(raw);
  }
' "${API_CSV}" > "${API_CHART_FILE}"

# 4. Generate grafik Status HTTP Apache dari log.csv memakai awk
LOG_CHART_FILE="${TMP_DIR}/log_chart.html"
LOG_MAX="$(awk -F',' '
  NR == 1 { next }
  NF >= 2 { gsub(/\r/, ""); val = $2 + 0; if (val > m) m = val }
  END { print (m > 0 ? m : 1) }
' "${LOG_CSV}")"

LOG_TOTAL="$(awk -F',' '
  NR == 1 { next }
  NF >= 2 { gsub(/\r/, ""); sum += ($2 + 0) }
  END { printf "%.0f", sum }
' "${LOG_CSV}")"

awk -F',' -v max="${LOG_MAX}" '
  function esc(s) {
    gsub(/&/, "\\&amp;", s); gsub(/</, "\\&lt;", s); gsub(/>/, "\\&gt;", s); return s
  }
  NR == 1 { next }
  NF >= 2 {
    gsub(/\r/, "");
    code = $1; raw = $2;
    gsub(/^[ \t]+|[ \t]+$/, "", code);
    gsub(/^[ \t]+|[ \t]+$/, "", raw);
    if (code == "") next;
    num = raw + 0;
    pct = (num / max) * 100;
    if (pct < 0) pct = 0;
    if (pct > 100) pct = 100;
    cls = "bar";
    if (code ~ /^2/) cls = "bar is-ok";
    else if (code ~ /^3/) cls = "bar is-info";
    else if (code ~ /^4/) cls = "bar is-warn";
    else if (code ~ /^5/) cls = "bar is-err";
    printf "            <div class=\"row\"><span class=\"row-label\">%s</span><div class=\"track\"><span class=\"%s\" style=\"width:%.1f%%\"></span></div><span class=\"row-val\">%s</span></div>\n", esc(code), cls, pct, esc(raw);
  }
' "${LOG_CSV}" > "${LOG_CHART_FILE}"

# 5. Generate kartu tautan unduh dataset bersih (CSV)
DOWNLOADS_FILE="${TMP_DIR}/downloads.html"
write_dl_card() {
  local filename="$1"
  local title="$2"
  local desc="$3"
  local is_live="$4"
  local fpath="${WEB_OUT}/data/${filename}"

  if [ "${is_live}" -eq 1 ] && [ -f "${fpath}" ]; then
    local rows size_bytes
    rows=$(( $(wc -l < "${fpath}") - 1 ))
    [ "${rows}" -lt 0 ] && rows=0
    size_bytes="$(wc -c < "${fpath}" | tr -d ' ')"
    cat << EOF >> "${DOWNLOADS_FILE}"
          <a class="dl-card glass" href="data/${filename}" download="${filename}">
            <div class="dl-top">
              <span class="dl-file">${filename}</span>
              <span class="dl-state is-live">Tersedia · ${rows} baris (${size_bytes} B)</span>
            </div>
            <strong>${title}</strong>
            <small>${desc}</small>
            <span class="dl-cta">Unduh CSV ↓</span>
          </a>
EOF
  else
    cat << EOF >> "${DOWNLOADS_FILE}"
          <a class="dl-card glass is-pending" href="data/${filename}" download="${filename}">
            <div class="dl-top">
              <span class="dl-file">${filename}</span>
              <span class="dl-state">Menunggu pipeline</span>
            </div>
            <strong>${title}</strong>
            <small>${desc}</small>
            <span class="dl-cta">Unduh setelah pipeline berjalan</span>
          </a>
EOF
  fi
}

: > "${DOWNLOADS_FILE}"
write_dl_card "api.csv"    "Dataset Kualitas Udara"    "Rata-rata polutan udara dan AQI Surabaya dari Open-Meteo" "${API_LIVE}"
write_dl_card "log.csv"    "Dataset Log Apache"        "Rekap kode status HTTP dari access.log Web Server lokal" "${LOG_LIVE}"
write_dl_card "status.csv" "Status Kesehatan Pipeline" "Ringkasan konektivitas, waktu eksekusi, CPU &amp; backup" "${STATUS_LIVE}"

# 6. Susun index.html utuh dari template.html menggunakan awk (aman dari karakter khusus)
OUT_HTML_TMP="${TMP_DIR}/index.html"
awk \
  -v badge_file="${BADGE_FILE}" \
  -v cards_file="${CARDS_FILE}" \
  -v api_file="${API_CHART_FILE}" \
  -v log_file="${LOG_CHART_FILE}" \
  -v dl_file="${DOWNLOADS_FILE}" \
  -v gen_at="Terakhir di-generate: ${NOW_HUMAN}" \
  -v api_stat="Tertinggi ${API_MAX}" \
  -v log_stat="${LOG_TOTAL} request" '
  function dump(path,    line) {
    while ((getline line < path) > 0) print line;
    close(path);
  }
  /<!--MODE_BADGE-->/        { dump(badge_file); next }
  /<!--STATUS_CARDS-->/      { dump(cards_file); next }
  /<!--API_CHART-->/         { dump(api_file);   next }
  /<!--LOG_CHART-->/         { dump(log_file);   next }
  /<!--DATASET_DOWNLOADS-->/ { dump(dl_file);    next }
  {
    gsub(/<!--GENERATED_AT-->/, gen_at);
    gsub(/<!--API_STAT-->/, api_stat);
    gsub(/<!--LOG_STAT-->/, log_stat);
    print;
  }
' "${TEMPLATE_FILE}" > "${OUT_HTML_TMP}"

# 7. Salin aset statis ke WEB_OUT jika target berbeda dengan REPO_DIR/web
SRC_WEB_REAL="$(cd "${REPO_DIR}/web" && pwd)"
DST_WEB_REAL="$(cd "${WEB_OUT}" && pwd)"
if [ "${SRC_WEB_REAL}" != "${DST_WEB_REAL}" ]; then
  for asset in style.css script.js favicon.svg geist.woff2 geist-LICENSE.txt; do
    [ -f "${SRC_WEB_REAL}/${asset}" ] && cp "${SRC_WEB_REAL}/${asset}" "${DST_WEB_REAL}/${asset}"
  done
  if [ -d "${SRC_WEB_REAL}/assets" ]; then
    cp -r "${SRC_WEB_REAL}/assets/." "${DST_WEB_REAL}/assets/"
  fi
fi

# Pasang index.html secara atomik agar Apache tidak melayani file setengah jadi
mv "${OUT_HTML_TMP}" "${WEB_OUT}/index.html"
chmod 644 "${WEB_OUT}/index.html" 2>/dev/null || true

echo "[${NOW_HUMAN}] [OK] HTML generated -> ${WEB_OUT}/index.html (sumber CSV: ${DATA_SRC}, aktif: ${LIVE_COUNT}/3)" | tee -a "${LOG_DIR}/web_generate.log"
