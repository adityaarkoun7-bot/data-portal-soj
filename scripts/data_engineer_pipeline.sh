#!/usr/bin/env bash


# ==================================================
# DATA ENGINEER PIPELINE
# Public API + Apache Web Server Access Log
# Location: Surabaya, Indonesia
# ==================================================


set -Eeuo pipefail


# --------------------------------------------------
# 1. PROJECT CONFIGURATION
# --------------------------------------------------


ROOT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"


TIMEZONE="Asia/Jakarta"


RUN_DATE="$(TZ="$TIMEZONE" date +%F)"
RUN_ID="$(TZ="$TIMEZONE" date +%Y%m%d_%H%M%S)"


API_URL="https://air-quality-api.open-meteo.com/v1/air-quality"


LATITUDE="-7.2575"
LONGITUDE="112.7521"


# Lokasi access log bisa diubah saat script dijalankan.
APACHE_LOG="${APACHE_LOG:-/var/log/apache2/access.log}"


DATA_DIR="$ROOT_DIR/data/$RUN_DATE"


RAW_DIR="$DATA_DIR/raw"
PROCESSED_DIR="$DATA_DIR/processed"


mkdir -p "$RAW_DIR" "$PROCESSED_DIR"


# Nama file berdasarkan waktu eksekusi.
RAW_API="$RAW_DIR/air_quality_${RUN_ID}.json"
AQI_CSV="$PROCESSED_DIR/air_quality_${RUN_ID}.csv"
WEB_CSV="$PROCESSED_DIR/web_access_${RUN_ID}.csv"
SUMMARY_CSV="$PROCESSED_DIR/summary_${RUN_ID}.csv"




# --------------------------------------------------
# 2. CHECK REQUIRED PROGRAMS
# --------------------------------------------------


echo "========================================"
echo "DATA ENGINEER PIPELINE"
echo "========================================"


echo "[1] Memeriksa kebutuhan program..."


for cmd in curl jq awk sort uniq tail date mkdir mv ln; do


    if ! command -v "$cmd" >/dev/null 2>&1; then


        echo "ERROR: Program $cmd belum terinstal."
        exit 1


    fi


done


echo "Semua program tersedia."




# --------------------------------------------------
# 3. NETWORK CHECK
# --------------------------------------------------


echo ""
echo "[2] Memeriksa konektivitas jaringan..."


HTTP_STATUS="$(
    curl -sS \
    --connect-timeout 10 \
    --max-time 20 \
    -o /dev/null \
    -w "%{http_code}" \
    -G "$API_URL" \
    --data-urlencode "latitude=$LATITUDE" \
    --data-urlencode "longitude=$LONGITUDE" \
    --data-urlencode "hourly=pm2_5" \
    --data-urlencode "forecast_days=1" \
    --data-urlencode "timezone=$TIMEZONE" \
    --data-urlencode "domains=cams_global" || true
)"


if [[ "$HTTP_STATUS" != "200" ]]; then


    echo "ERROR: API tidak dapat diakses."
    echo "HTTP Status: $HTTP_STATUS"


    exit 1


fi


echo "Koneksi API berhasil."
echo "HTTP Status: $HTTP_STATUS"




# --------------------------------------------------
# 4. DATA INGESTION - PUBLIC API
# --------------------------------------------------


echo ""
echo "[3] Mengambil data kualitas udara Surabaya..."


RAW_TMP="${RAW_API}.tmp"


curl --fail \
     --silent \
     --show-error \
     --retry 2 \
     --connect-timeout 10 \
     --max-time 60 \
     -G "$API_URL" \
     --data-urlencode "latitude=$LATITUDE" \
     --data-urlencode "longitude=$LONGITUDE" \
     --data-urlencode "hourly=pm2_5,pm10,us_aqi,european_aqi,carbon_monoxide,nitrogen_dioxide,sulphur_dioxide,ozone" \
     --data-urlencode "forecast_hours=24" \
     --data-urlencode "timezone=$TIMEZONE" \
     --data-urlencode "domains=cams_global" \
     -o "$RAW_TMP"


# Memastikan data JSON memiliki variabel yang dibutuhkan.
jq -e '
    (.hourly.time | type == "array")
    and
    (.hourly.pm2_5 | type == "array")
    and
    (.hourly.pm10 | type == "array")
' "$RAW_TMP" >/dev/null


mv "$RAW_TMP" "$RAW_API"


echo "Data mentah API berhasil disimpan."




# --------------------------------------------------
# 5. DATA CLEANING - AIR QUALITY
# JSON TO CSV
# --------------------------------------------------


echo ""
echo "[4] Membersihkan data kualitas udara..."


AQI_TMP="${AQI_CSV}.tmp"


jq -r '


    (
        [
            "timestamp",
            "pm2_5",
            "pm10",
            "us_aqi",
            "european_aqi",
            "carbon_monoxide",
            "nitrogen_dioxide",
            "sulphur_dioxide",
            "ozone"
        ] | @csv
    ),


    (
        .hourly as $h


        | range(0; ($h.time | length)) as $i


        | [
            $h.time[$i],
            ($h.pm2_5[$i] // ""),
            ($h.pm10[$i] // ""),
            ($h.us_aqi[$i] // ""),
            ($h.european_aqi[$i] // ""),
            ($h.carbon_monoxide[$i] // ""),
            ($h.nitrogen_dioxide[$i] // ""),
            ($h.sulphur_dioxide[$i] // ""),
            ($h.ozone[$i] // "")
        ] | @csv
    )


' "$RAW_API" |


awk -F, '


    NR == 1 {
        print
        next
    }


    NF == 9 {
        print
    }


' > "$AQI_TMP"


if [[ ! -s "$AQI_TMP" ]]; then


    echo "ERROR: CSV kualitas udara kosong."
    exit 1


fi


mv "$AQI_TMP" "$AQI_CSV"


echo "Data kualitas udara berhasil diubah menjadi CSV."




# --------------------------------------------------
# 6. DATA INGESTION - APACHE ACCESS LOG
# --------------------------------------------------


echo ""
echo "[5] Mengambil access log Apache..."


if [[ ! -r "$APACHE_LOG" ]]; then


    echo "ERROR: Access log tidak ditemukan atau tidak dapat dibaca."
    echo "Lokasi: $APACHE_LOG"


    exit 1


fi


echo "Access log berhasil ditemukan."




# --------------------------------------------------
# 7. DATA CLEANING - APACHE ACCESS LOG
# --------------------------------------------------


echo ""
echo "[6] Membersihkan access log menggunakan AWK..."


WEB_TMP="${WEB_CSV}.tmp"


awk -F '"' '


BEGIN {


    print "\"timestamp\",\"method\",\"path\",\"status\",\"bytes\""


}


{


    # Bagian pertama berisi alamat dan waktu.
    prefix = $1


    # Bagian kedua berisi HTTP request.
    request = $2


    # Bagian ketiga berisi HTTP status dan ukuran.
    response = $3


    # Mengambil timestamp di dalam tanda kurung siku.
    if (match(prefix, /\[[^]]+\]/)) {


        timestamp = substr(prefix, RSTART + 1, RLENGTH - 2)


    } else {


        next


    }


    # Membersihkan spasi request.
    sub(/^[[:space:]]+/, "", request)
    sub(/[[:space:]]+$/, "", request)


    request_count = split(request, req, /[[:space:]]+/)


    if (request_count < 2) {
        next
    }


    method = req[1]
    path = req[2]


    # Menghapus query string.
    sub(/\?.*$/, "", path)


    # Mengambil HTTP status dan ukuran respons.
    sub(/^[[:space:]]+/, "", response)


    response_count = split(response, resp, /[[:space:]]+/)


    status = resp[1]
    bytes = resp[2]


    # Validasi HTTP status.
    if (status !~ /^[0-9][0-9][0-9]$/) {
        next
    }


    # Jika ukuran tidak tersedia, biarkan kosong.
    if (bytes !~ /^[0-9]+$/) {
        bytes = ""
    }


    # Mengamankan nilai untuk CSV.
    gsub(/"/, "\"\"", timestamp)
    gsub(/"/, "\"\"", method)
    gsub(/"/, "\"\"", path)


    # Hanya menyimpan data yang diperlukan.
    # IP dan user-agent tidak dimasukkan.
    printf "\"%s\",\"%s\",\"%s\",%s,%s\n", \
        timestamp, method, path, status, bytes


}


' "$APACHE_LOG" > "$WEB_TMP"


if [[ ! -s "$WEB_TMP" ]]; then


    echo "ERROR: Tidak ada data Apache yang dapat diolah."
    exit 1


fi


mv "$WEB_TMP" "$WEB_CSV"


echo "Access log berhasil dibersihkan menjadi CSV."




# --------------------------------------------------
# 8. STATISTICAL SUMMARY - AIR QUALITY
# --------------------------------------------------


echo ""
echo "[7] Menghitung statistik kualitas udara..."


SUMMARY_TMP="${SUMMARY_CSV}.tmp"


{


    echo "source,metric,count,mean,minimum,maximum"


    for SPEC in \
        "pm2_5:2" \
        "pm10:3" \
        "us_aqi:4" \
        "european_aqi:5" \
        "carbon_monoxide:6" \
        "nitrogen_dioxide:7" \
        "sulphur_dioxide:8" \
        "ozone:9"


    do


        METRIC="${SPEC%%:*}"
        COLUMN="${SPEC##*:}"


        awk -F, \
            -v metric="$METRIC" \
            -v column="$COLUMN" '


        NR == 1 {
            next
        }


        {


            value = $column


            gsub(/"/, "", value)


            if (value ~ /^-?[0-9]+([.][0-9]+)?$/) {


                value += 0


                sum += value
                count++


                if (count == 1 || value < minimum) {
                    minimum = value
                }


                if (count == 1 || value > maximum) {
                    maximum = value
                }


            }


        }


        END {


            if (count > 0) {


                printf "air_quality,%s,%d,%.2f,%.2f,%.2f\n", \
                    metric, count, sum/count, minimum, maximum


            } else {


                printf "air_quality,%s,0,,,\n", metric


            }


        }


        ' "$AQI_CSV"


    done




    # --------------------------------------------------
    # 9. STATISTICAL SUMMARY - WEB ACCESS
    # --------------------------------------------------


    # Menghitung total request.
    TOTAL_REQUESTS="$(
        awk 'END { print (NR > 0 ? NR - 1 : 0) }' "$WEB_CSV"
    )"


    printf "web_access,total_requests,%s,,,\n" "$TOTAL_REQUESTS"




    # Menghitung jumlah setiap HTTP status.
    tail -n +2 "$WEB_CSV" |


    awk -F, '


        {
            status = $4
            gsub(/"/, "", status)
            print status
        }


    ' |


    sort |


    uniq -c |


    sort -nr |


    awk '


        {
            printf "web_access,status_%s,%d,,,\n", $2, $1
        }


    '


} > "$SUMMARY_TMP"


mv "$SUMMARY_TMP" "$SUMMARY_CSV"


echo "Statistik berhasil dihitung."




# --------------------------------------------------
# 10. MEMBUAT FILE TERBARU
# --------------------------------------------------


echo ""
echo "[8] Memperbarui penunjuk data terbaru..."


PROCESSED_DIR="$DATA_DIR/processed"


ln -sfn "$(basename "$RAW_API")" \
    "$RAW_DIR/air_quality_latest.json"


ln -sfn "$(basename "$AQI_CSV")" \
    "$PROCESSED_DIR/air_quality_latest.csv"


ln -sfn "$(basename "$WEB_CSV")" \
    "$PROCESSED_DIR/web_access_latest.csv"


ln -sfn "$(basename "$SUMMARY_CSV")" \
    "$PROCESSED_DIR/summary_latest.csv"


# Link menuju folder tanggal terakhir.
if [[ -e "$ROOT_DIR/data/latest" && ! -L "$ROOT_DIR/data/latest" ]]; then


    echo "ERROR: data/latest sudah ada dan bukan symbolic link."
    exit 1


fi


ln -sfn "$RUN_DATE" "$ROOT_DIR/data/latest"




# --------------------------------------------------
# 11. HASIL AKHIR
# --------------------------------------------------


echo ""
echo "========================================"
echo "DATA PIPELINE BERHASIL DIJALANKAN"
echo "========================================"


echo "Tanggal: $RUN_DATE"


echo ""
echo "Data API:"
echo "$AQI_CSV"


echo ""
echo "Data Apache:"
echo "$WEB_CSV"


echo ""
echo "Ringkasan statistik:"
echo "$SUMMARY_CSV"


echo ""
cat "$SUMMARY_CSV"


echo ""
echo "Pipeline selesai."
