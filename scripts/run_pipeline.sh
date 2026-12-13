#!/usr/bin/env bash
# Menjalankan pipeline Data Engineer, mencatat log eksekusi dan resource,
# menulis status pipeline, lalu memperbarui halaman web di Apache.
set -uo pipefail


PROJECT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
WEB_DATA="$PROJECT_DIR/web/data"
LOG_FILE="$PROJECT_DIR/logs/pipeline.log"


mkdir -p "$PROJECT_DIR/logs" "$WEB_DATA"
cd "$PROJECT_DIR"


echo "================================" >> "$LOG_FILE"
echo "Pipeline started: $(date)" >> "$LOG_FILE"


# 1. Pipeline Data Engineer (lanjut mencatat walaupun gagal)
if bash "$PROJECT_DIR/scripts/data_engineer_pipeline.sh" >> "$LOG_FILE" 2>&1; then
    HASIL="OK"
else
    HASIL="GAGAL"
    echo "data_engineer_pipeline.sh GAGAL" >> "$LOG_FILE"
fi


PROCESSED="$PROJECT_DIR/data/latest/processed"
if [[ -d "$PROCESSED" ]]; then
    cp -L "$PROCESSED/air_quality_latest.csv" "$WEB_DATA/air_quality.csv"
    cp -L "$PROCESSED/web_access_latest.csv" "$WEB_DATA/web_access.csv"
    cp -L "$PROCESSED/summary_latest.csv" "$WEB_DATA/summary.csv"
    chmod -R o+rX "$WEB_DATA"
    echo "CSV updated successfully" >> "$LOG_FILE"


    # 2. Status kesehatan pipeline untuk web
    BACKUP_TERAKHIR="$(ls -t "$PROJECT_DIR"/backups/*.tar.gz 2>/dev/null | head -n 1 | xargs -r basename)"
    if curl -4 -s -o /dev/null --connect-timeout 10 --max-time 20 "https://air-quality-api.open-meteo.com/v1/air-quality?latitude=-7.2575&longitude=112.7521&current=pm2_5"; then
        KONEKSI="Online"
    else
        KONEKSI="Offline"
    fi
    CPU="$(LC_ALL=C top -bn2 -d0.5 | grep 'Cpu(s)' | tail -n 1 | awk -F',' '{for (i=1;i<=NF;i++) if ($i ~ /id/) {gsub(/[^0-9.]/, "", $i); printf "%.1f%%", 100-$i}}')"
        RAM="$(free -m | awk '/Mem:/ {print $3 "/" $2 " MB"}')"
    {
        echo "kunci,nilai"
        echo "Status pipeline,$HASIL"
        echo "Koneksi API,$KONEKSI"
        echo "Waktu eksekusi,${SECONDS} detik"
        echo "Pemakaian CPU,${CPU:-tidak terbaca}"
        echo "Pemakaian RAM,${RAM:-tidak terbaca}"
        echo "Update terakhir,$(date '+%Y-%m-%d %H:%M:%S')"
        echo "Backup terakhir,${BACKUP_TERAKHIR:-Belum ada}"
    } > "$PROCESSED/status.csv"
else
    echo "Processed directory not found" >> "$LOG_FILE"
fi


# 3. Catat pemakaian resource
bash "$PROJECT_DIR/scripts/monitor.sh"


# 4. Perbarui halaman web di Apache
if bash "$PROJECT_DIR/scripts/generate_web.sh" >> "$LOG_FILE" 2>&1; then
    echo "Web updated" >> "$LOG_FILE"
else
    echo "generate_web.sh GAGAL" >> "$LOG_FILE"
fi


echo "Pipeline finished: $(date) [$HASIL]" >> "$LOG_FILE"
[[ "$HASIL" == "OK" ]]
